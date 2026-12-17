COMBO SKINS (7k)
================

Every folder in here is one combo skin. Pick it in Player Options,
"Combo Skin" (first page, under the judgment skin). The digits are drawn
right after the judgment, like LR2. "Text (default)" uses the theme's text
combo (see "Combo Style" in the Theme options).

Folders whose name starts with "_" or "." are ignored.


LAYOUT
------

  Themes/Res Extensa/ComboSkins/
      My Skin/
          PGREAT 10x3 80ms.png
          GREAT 10x2 120ms.png
          GOOD ...png     (optional, uses GREAT if missing)
          COOL ...png     (optional, O2Jam charts, uses PGREAT if missing)

A picture holds the digits 0 to 9 side by side (10 columns). More rows are
frames of an animation, top to bottom; "80ms" is the time of one whole loop.
An empty (transparent) row makes the number blink. BAD and POOR show no
combo, as in LR2. A judgment with no picture uses the one it falls back to
(GOOD -> GREAT -> PGREAT).

"(res WIDTHxHEIGHT)" in the file name draws the whole picture at that size,
for pictures made for a bigger screen (the theme is laid out for 480 px tall).

"LR2 default" is cut from LR2's own play skin (LR2files/Theme/LR2/Play/frame).
