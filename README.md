# Ruled lines

A KOReader plugin that draws a rule under every text line of reflowable books (EPUB, FB2), like the "Ruled line" option in CrossInk. The rules are drawn over the page. The book file is never changed.

## Screenshots

Taken on a Kindle Paperwhite with *Pride and Prejudice* from [Standard Ebooks](https://standardebooks.org/ebooks/jane-austen/pride-and-prejudice).

| Dotted | Dashed | Solid |
|---|---|---|
| ![Dotted rules](screenshots/dotted.png) | ![Dashed rules](screenshots/dashed.png) | ![Solid rules](screenshots/solid.png) |

The menu, under Typeset → Ruled lines:

<img src="screenshots/menu.png" alt="Ruled lines menu" width="400">

## Install

Copy this folder to `koreader/plugins/ruledlines.koplugin` and restart KOReader. The menu is under Typeset → Ruled lines. The gesture action "Toggle ruled lines" turns the rules on or off.

## Settings

| Setting | Default | Range |
|---|---|---|
| Show ruled lines | on | on, off |
| Style | dotted | dotted, dashed, solid |
| Thickness | 1 px | 1 to 4 px |
| Vertical offset | 0 px | -10 to +10 px, positive moves the rule down |

Each book keeps its own settings. A change from the menu or the gesture applies to the open book only.

- **Use these settings for new books** makes the open book's settings the default for books you haven't changed.
- **Reset this book to the default** drops the open book's settings, so it follows the default again.

## Test

```sh
luajit test/lines_test.lua
luajit test/settings_test.lua
```
