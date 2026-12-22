"""Renders the Ordo icon (branding/*.svg geometry) to the platform files.

Run from the repo root: python tool/make_icons.py
"""
from pathlib import Path
from PIL import Image, ImageDraw

INDIGO = (0x43, 0x38, 0xCA, 255)
MINT = (0x5E, 0xEA, 0xD4, 255)
SS = 4  # supersampling
ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / "app"


def mark(img, ox, oy, k, ring, track_alpha, dot):
    """Ring + dot of the 100-unit logo, scaled by k and offset by (ox, oy)."""
    draw = ImageDraw.Draw(img)
    def p(x, y):
        return ox + x * k, oy + y * k
    r, w = 27 * k, 13 * k
    cx, cy = p(50, 50)
    box = [cx - r, cy - r, cx + r, cy + r]
    track = ring[:3] + (int(255 * track_alpha),)
    # PIL strokes grow inward from the box; widen it so the stroke is centered.
    outer = [box[0] - w / 2, box[1] - w / 2, box[2] + w / 2, box[3] + w / 2]
    # Draw the faint track on its own layer: ImageDraw replaces pixels
    # instead of blending.
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(layer).arc(outer, 0, 360, fill=track, width=int(w))
    img.alpha_composite(layer)
    draw.arc(outer, -90, 200, fill=ring, width=int(w))
    for x, y in ((50, 23), (24.63, 40.77)):  # round caps
        ex, ey = p(x, y)
        draw.ellipse([ex - w / 2, ey - w / 2, ex + w / 2, ey + w / 2], fill=ring)
    dx, dy = p(24.63, 40.77)
    draw.ellipse([dx - 9 * k, dy - 9 * k, dx + 9 * k, dy + 9 * k], fill=dot)


def render(size, kind):
    s = size * SS
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    white = (255, 255, 255, 255)
    if kind in ("rounded", "square"):
        k = s / 100
        if kind == "rounded":
            d.rounded_rectangle([0, 0, s - 1, s - 1], radius=24 * k, fill=INDIGO)
        else:
            d.rectangle([0, 0, s, s], fill=INDIGO)
        mark(img, 0, 0, k, white, 0.2, MINT)
    elif kind == "foreground":  # 108-unit canvas, mark scaled 0.9
        k = s / 108 * 0.9
        o = s / 2 - 50 * k
        mark(img, o, o, k, white, 0.2, MINT)
    elif kind == "mono":
        k = s / 108 * 0.9
        o = s / 2 - 50 * k
        black = (0, 0, 0, 255)
        mark(img, o, o, k, black, 0.25, black)
    return img.resize((size, size), Image.LANCZOS)


def main():
    res = APP / "android/app/src/main/res"
    legacy = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
    for dens, px in legacy.items():
        folder = res / f"mipmap-{dens}"
        folder.mkdir(exist_ok=True)
        render(px, "rounded").save(folder / "ic_launcher.png")
        fg = px * 108 // 48
        render(fg, "foreground").save(folder / "ic_launcher_foreground.png")
        render(fg, "mono").save(folder / "ic_launcher_monochrome.png")
    any_dpi = res / "mipmap-anydpi-v26"
    any_dpi.mkdir(exist_ok=True)
    (any_dpi / "ic_launcher.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/ic_launcher_background"/>\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
        '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>\n'
        '</adaptive-icon>\n',
        encoding="utf-8",
    )
    (res / "values/colors.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
        '    <color name="ic_launcher_background">#4338CA</color>\n'
        '</resources>\n',
        encoding="utf-8",
    )
    big = render(256, "rounded")
    big.save(
        APP / "windows/runner/resources/app_icon.ico",
        sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)],
    )
    render(512, "rounded").save(ROOT / "branding/ordo-icon-512.png")


if __name__ == "__main__":
    main()
