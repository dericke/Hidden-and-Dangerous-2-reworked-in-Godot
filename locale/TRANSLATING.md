# Translating the remake's own texts

`ui_texts.csv` holds the texts that the remake adds. The original game's texts are **not** in it: they come from your
own installation, in the language of that installation. Never copy them into this file.

Columns: `keys,de,en,fr,it,es,cs`. A line with an empty cell is shown in English.

## Rules

- Fill in your language's column. The key is the German sentence and `en` is its English version.
- Don't change `keys` or `de`: the code looks texts up by the key.
- Keep `%s`, `%d`, `%.1f` and `%%` exactly, in the same order as in the key. They are filled in while the game runs.
- Keep line breaks, and leading or trailing spaces.
- Quote a cell that contains a comma, a quote or a line break, and write a quote inside it twice (`""`).
- Save as UTF-8. LibreOffice Calc keeps this intact; Excel often doesn't.

## Check your work

```powershell
tools\godot.cmd --headless --import
tools\godot.cmd --headless -- --autoplay=test_translations
```

The import rebuilds the `ui_texts.*.translation` files; commit them together with the CSV. Then choose your language
in the options and look at the screens: long translations may not fit a button.

A language is only offered if the original texts for it were exported from your installation.

## Limits

- Some screens, mostly in multiplayer, have texts that are not in the table yet and stay German.
- A language that is not one of the columns also needs code: `LANGUAGES` in `src/autoload/settings.gd` and
  `locale/translations` in `project.godot`.
