#!/usr/bin/env python3
"""Render Data/splash.png (the loading window shown at launch) with the
game's name and version, in the Res Extensa "Poster" look of the title menu:
near-black ground, "res" solid and "extensa" outlined, the version stamped at
an angle in the one lime accent, a white rule along the bottom.

The text is drawn with the theme's own poster bitmap fonts
(Themes/Res Extensa/Fonts/poster, Inter Tight), so it matches the game.
The version comes from APP_DISPLAY_VERSION in the top-level CMakeLists.txt,
so after bumping the version there just run:

    python3 tools/splash/make_splash.py

and commit the new Data/splash.png and Themes/_fallback/Graphics/Common splash.png. Needs Pillow.
"""
import re
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
FONTS = ROOT / "Themes" / "Res Extensa" / "Fonts" / "poster"
# Data/splash.png is shown before the theme loads, then the game swaps in the
# theme's "Common splash" (the _fallback one, as no shipped theme has its own)
OUTS = [ROOT / "Data" / "splash.png", ROOT / "Themes" / "_fallback" / "Graphics" / "Common splash.png"]

W, H = 512, 143  # the loading window's splash area (WindowsResources.rc)
INK = (10, 10, 10, 255)  # title menu ground
WHITE = (255, 255, 255, 255)
LIME = (212, 255, 58, 255)  # rxPalette.lime


def cmake_var(name):
    text = (ROOT / "CMakeLists.txt").read_text()
    m = re.search(r'set\(\s*%s\s+"([^"]*)"\s*\)' % name, text)
    if not m:
        raise SystemExit(f"{name} not found in CMakeLists.txt")
    return m.group(1)


class BitmapFont:
    """A StepMania bitmap font (name.ini + 'name [pN] CxR (doubleres).png' pages)."""

    def __init__(self, name):
        self.glyphs = {}  # char -> (page image, cell box, width in texture px)
        pages = {}
        for png in FONTS.iterdir():
            if not (png.name.startswith(f"{name} [p") and png.suffix == ".png"):
                continue
            m = re.match(r".* \[(p\d+)\] (\d+)x(\d+)", png.stem)
            pages[m.group(1)] = (Image.open(png).convert("RGBA"), int(m.group(2)), int(m.group(3)))
        section, maps, widths = None, {}, {}
        for line in (FONTS / f"{name}.ini").read_text().splitlines():
            line = line.strip()
            if line.startswith("["):
                section = line[1:-1]
                continue
            if section not in pages:
                continue
            m = re.match(r"map U\+([0-9A-Fa-f]+)=(\d+)", line)
            if m:
                maps.setdefault(section, {})[chr(int(m.group(1), 16))] = int(m.group(2))
                continue
            m = re.match(r"(\d+)=(\d+)$", line)
            if m:
                widths.setdefault(section, {})[int(m.group(1))] = int(m.group(2))
        for page, (img, cols, rows) in pages.items():
            cw, ch = img.width // cols, img.height // rows
            for c, i in maps.get(page, {}).items():
                w = widths[page].get(i, cw // 2) * 2  # ini widths are in half (doubleres) units
                x0 = (i % cols) * cw + (cw - w) // 2  # the glyph is centered in its cell
                y0 = (i // cols) * ch
                self.glyphs[c] = (img, (x0, y0, x0 + w, y0 + ch), w)

    def render(self, text, color, tracking=0):
        """The text in color, cropped to its ink, at texture size."""
        parts = [self.glyphs[c] for c in text]
        h = parts[0][1][3] - parts[0][1][1]
        out = Image.new("RGBA", (sum(w for *_, w in parts) + tracking * len(parts) + 4, h), (0, 0, 0, 0))
        x = 0
        for img, box, w in parts:
            out.alpha_composite(img.crop(box), (x, 0))
            x += w + tracking
        alpha = out.getchannel("A")
        tinted = Image.new("RGBA", out.size, color)
        tinted.putalpha(alpha)
        return tinted.crop(alpha.getbbox())


def fit_height(img, h):
    return img.resize((max(1, round(img.width * h / img.height)), h), Image.LANCZOS)


def main():
    version = cmake_var("APP_DISPLAY_VERSION")
    black, outline, heavy = BitmapFont("black"), BitmapFont("outline"), BitmapFont("heavy")

    img = Image.new("RGBA", (W, H), INK)

    # the name, stacked like the title menu poster; heights are of the ink
    # ("res" has no ascenders, so it is drawn by its x-height)
    res = fit_height(black.render("res", WHITE), 44)
    ext = fit_height(outline.render("extensa", WHITE), 50)
    left = 18
    img.alpha_composite(res, (left, 12))
    img.alpha_composite(ext, (left - 1, 62))

    # the version, stamped at an angle in a lime box
    v = fit_height(heavy.render("v" + version, LIME, tracking=4), 15)
    pad_x, pad_y, t = 9, 7, 2
    stamp = Image.new("RGBA", (v.width + 2 * pad_x, v.height + 2 * pad_y), (0, 0, 0, 0))
    ImageDraw.Draw(stamp).rectangle((0, 0, stamp.width - 1, stamp.height - 1), outline=LIME, width=t)
    stamp.alpha_composite(v, (pad_x, pad_y))
    stamp = stamp.rotate(6, resample=Image.BICUBIC, expand=True)
    img.alpha_composite(stamp, (left + res.width + 22, 18))

    # footer, like the title menu's "NOW PLAYING": a white rule, a lime label
    ImageDraw.Draw(img).rectangle((0, 120, W, 121), fill=WHITE)
    label = fit_height(heavy.render("NOW LOADING", LIME, tracking=8), 9)
    img.alpha_composite(label, (left, 127))

    for out in OUTS:
        img.convert("RGB").save(out)
        print(f"wrote {out.relative_to(ROOT)}: res extensa / v{version}")


if __name__ == "__main__":
    main()
