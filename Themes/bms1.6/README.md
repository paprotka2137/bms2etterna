# bms1.6

A 7k theme for res extensa in an early-2000s game launcher look: olive and
khaki windows with 1px bevels (light top-left, dark bottom-right), small
sans text, flat buttons that sink when pressed, sunken list fields and a
mustard selection.

Everything the theme shows is drawn in code (Scripts/BMS16Draw.lua) and the
font is DejaVu Sans Condensed (Bitstream Vera license, Fonts/bms16) with the
gothic font's Japanese. No outside art, logos or names.

The features and the Lua logic are Res Extensa's: song select with the
clear ratings, the ranking site (IR, upload, rivals), Recommend, Profile,
Dan courses, Goals, Playlists, the Updates & Addons screen, the BMS
progress bar and the result screen.

The version shown (title menu, top bar, updates) is the game's own,
`ResExtensaVersion` from Themes/_fallback/Scripts/00 ResExtensaVersion.lua,
like Res Extensa ECFN.

Where the look lives:

- Scripts/00 rx_palette.lua: the colors (the names the screens use)
- Scripts/BMS16Draw.lua: panels, fields, windows, buttons, the desktop
- Scripts/ECFNWindow.lua: the 7k tab windows (Ranking, Profile, Recommend...)
