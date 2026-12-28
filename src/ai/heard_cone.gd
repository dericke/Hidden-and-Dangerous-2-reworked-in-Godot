class_name HeardCone
extends RefCounted
## Where a soldier believes a shooter is whom he has only heard: a direction and a distance, both somewhat wrong, and how
## wrong they may be. Seen from above this is a piece of a cone that begins at the listener.
##
##  - The first shot gives a wide cone. Each further shot from about the same place narrows it.
##  - Silence widens it again: the shooter may have moved. A shot from another place starts a new one.
##  - Seeing the shooter makes it as narrow as it gets.
##
## The cone always holds the true place, but never has it in the middle: one who searches along the middle would find it.
## How wrong he is, and to which side, stays the same while he listens. A new error for each shot would jump about, and
## the mean of them would give the place away.
##
## Switched in the options (Settings.IMPROVEMENTS) or with `--gunshot_cone=0`: off = every heard shot gives the exact place,
## as in the original. Single player alone.

const FIRST_ANGLE := deg_to_rad(20.0)       ## to each side, after one shot
const BEST_ANGLE := deg_to_rad(4.0)
const WORST_ANGLE := deg_to_rad(35.0)       ## after a long silence
const FIRST_DEPTH := 0.35                   ## the same for the distance, as a share of it. People tell a direction better.
const BEST_DEPTH := 0.08
const WORST_DEPTH := 0.6
const NARROW := 0.6                         ## a further shot: times this
const SHOT_GAP := 0.7                       ## s; shots closer together count as one, such as a burst
const WIDEN_ANGLE := deg_to_rad(1.5)        ## for each second of silence
const WIDEN_DEPTH := 0.025
const MOVED_M := 12.0                       ## a shot this far from the last one is another place
const ERROR_LEAST := 0.35                   ## how far off the middle is, as a share of the half width
const ERROR_MOST := 0.8

var apex := Vector3.ZERO                    ## where he stood when he last heard or saw the shooter
var bearing := 0.0                          ## the middle of the cone; radians in the x-z plane
var reach := 0.0                            ## and its distance
var guess := Vector3.INF                    ## the place he believes in
var shots := 0

var _angle := FIRST_ANGLE
var _depth := FIRST_DEPTH
var _error_angle := 0.0
var _error_depth := 0.0
var _real := Vector3.INF                    ## where the shooter was; to tell whether he has moved, and for nothing else
var _t := -INF                              ## last heard or seen
var _t_shot := -INF


static func switched_on() -> bool:
	return Settings.improvement("gunshot_cone")


## A shot. `now`: seconds of play. Returns the place he now believes in, on the navigation mesh `map` if there is one.
func heard(from: Vector3, at: Vector3, now: float, map := RID()) -> Vector3:
	var moved := not _real.is_finite() or _real.distance_to(at) > MOVED_M
	if not moved and now - _t_shot < SHOT_GAP and guess.is_finite():
		_t = now
		return guess
	if moved:
		_angle = FIRST_ANGLE
		_depth = FIRST_DEPTH
		shots = 1
		# A guess off the map or inside a rock is pulled to the mesh, perhaps far: then another error may be better.
		# For a new cone alone, or he would change sides from shot to shot.
		var best := Vector2.ZERO
		var best_pull := INF
		for i in 5:
			_error_angle = _new_error()
			_error_depth = _new_error()
			_place(from, at, map)
			var pull := _pull()
			if pull < best_pull:
				best_pull = pull
				best = Vector2(_error_angle, _error_depth)
			if pull < 4.0:
				break
		_error_angle = best.x
		_error_depth = best.y
	else:
		_angle = maxf(angle_at(now) * NARROW, BEST_ANGLE)
		_depth = maxf(depth_at(now) * NARROW, BEST_DEPTH)
		shots += 1
	_place(from, at, map)
	_t = now
	_t_shot = now
	return guess


## Hit by the shooter without seeing him. That hurts, but tells no more than he knew: the guess and the cone stay as they
## are. Only one who has no idea yet, or an outdated one, gets a new cone, as wide as after one shot.
func hit(from: Vector3, at: Vector3, now: float, map := RID()) -> Vector3:
	if guess.is_finite() and _real.distance_to(at) <= MOVED_M:
		return guess
	return heard(from, at, now, map)


## He sees the shooter: what he hears next is about there, unless the shooter has moved.
func saw(from: Vector3, at: Vector3, now: float) -> void:
	if not _real.is_finite():
		_error_angle = _new_error()
		_error_depth = _new_error()
	_angle = BEST_ANGLE
	_depth = BEST_DEPTH
	apex = from
	_real = at
	guess = at
	bearing = atan2(at.x - from.x, at.z - from.z)
	reach = _flat(at - from)
	shots = 0
	_t = now


func angle_at(now: float) -> float:
	return minf(_angle + WIDEN_ANGLE * maxf(now - _t, 0.0), WORST_ANGLE)


func depth_at(now: float) -> float:
	return minf(_depth + WIDEN_DEPTH * maxf(now - _t, 0.0), WORST_DEPTH)


func nearest_at(now: float) -> float:
	return reach / (1.0 + depth_at(now))


func farthest_at(now: float) -> float:
	return reach / (1.0 - depth_at(now))


func holds(p: Vector3, now: float) -> bool:
	var d := _flat(p - apex)
	return d >= nearest_at(now) and d <= farthest_at(now) \
		and absf(angle_difference(bearing, atan2(p.x - apex.x, p.z - apex.z))) <= angle_at(now)


## A place to look: anywhere in the cone, at the height of the guess.
func any_place(now: float) -> Vector3:
	var a := bearing + randf_range(-1.0, 1.0) * angle_at(now)
	var d := randf_range(nearest_at(now), farthest_at(now))
	return Vector3(apex.x + sin(a) * d, guess.y, apex.z + cos(a) * d)


func _place(from: Vector3, at: Vector3, map: RID) -> void:
	apex = from
	_real = at
	bearing = atan2(at.x - from.x, at.z - from.z) + _error_angle * _angle
	reach = _flat(at - from) * (1.0 + _error_depth * _depth)
	guess = Vector3(from.x + sin(bearing) * reach, at.y, from.z + cos(bearing) * reach)
	if map.is_valid() and NavigationServer3D.map_get_iteration_id(map) > 0:
		var on_mesh := NavigationServer3D.map_get_closest_point(map, guess)
		if on_mesh != Vector3.ZERO:      # a map without polygons yet (mission start) answers with the origin
			guess = on_mesh


## How far the mesh has pulled the guess away from the middle of the cone.
func _pull() -> float:
	return Vector2(guess.x - apex.x - sin(bearing) * reach, guess.z - apex.z - cos(bearing) * reach).length()


static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


static func _new_error() -> float:
	return randf_range(ERROR_LEAST, ERROR_MOST) * (1.0 if randf() < 0.5 else -1.0)
