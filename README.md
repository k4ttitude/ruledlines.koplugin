# Ruled lines

A KOReader plugin that draws a rule under every text line of reflowable books (EPUB, FB2), like the "Ruled line" option in CrossInk. The rules are drawn over the page. The book file is never changed.

## Install

Copy this folder to `koreader/plugins/ruledlines.koplugin` and restart KOReader. The menu is under Typeset → Ruled lines. The gesture action "Toggle ruled lines" turns the rules on or off.

## Settings

| Setting | Default | Range |
|---|---|---|
| Show ruled lines | on | on, off |
| Style | dotted | dotted, dashed, solid |
| Thickness | 1 px | 1 to 4 px |
| Vertical offset | 0 px | -10 to +10 px, positive moves the rule down |

Settings apply to every book.

## Test

```sh
luajit test/lines_test.lua
```
