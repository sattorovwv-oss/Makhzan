"""Builds Android launcher icons from the Makhzan logo artwork.

Takes only the logo tile (gold "M" + open book) from the source image, drops
the surrounding backdrop, and writes:
  * legacy icons   mipmap-*/ic_launcher.png      (rounded square)
  * adaptive icons mipmap-*/ic_launcher_foreground.png + background colour
Usage: python tool/make_icon.py <source.jpg>
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

src = Image.open(sys.argv[1]).convert("RGB")
W, H = src.size
k = W / 2000.0  # artwork was laid out on a 2000 px wide canvas

# Inner part of the tile (inside its rounded corners) — contains the whole logo.
inner = src.crop(tuple(round(v * k) for v in (690, 245, 1310, 865)))
inner = inner.resize((1024, 1024), Image.LANCZOS)

# Tile colour sampled near the edges of that crop.
px = [inner.getpixel((x, y)) for x in (40, 984) for y in (40, 512, 984)]
bg = tuple(sum(c[i] for c in px) // len(px) for i in range(3))
hexbg = "#%02X%02X%02X" % bg
print("tile colour", hexbg)

root = "android/app/src/main/res"


def feathered(img, size, feather):
    """img with its border faded to transparent (blends into the bg colour)."""
    img = img.resize((size, size), Image.LANCZOS).convert("RGBA")
    m = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(m)
    d.rectangle([feather, feather, size - feather, size - feather], fill=255)
    m = m.filter(ImageFilter.GaussianBlur(feather / 2))
    img.putalpha(m)
    return img


# ---- adaptive foreground: 108dp canvas, logo inside the 66dp safe zone
for name, px108 in {"mdpi": 108, "hdpi": 162, "xhdpi": 216, "xxhdpi": 324, "xxxhdpi": 432}.items():
    canvas = Image.new("RGBA", (px108, px108), bg + (255,))
    logo = round(px108 * 0.78)  # logo itself ≈ 0.78*0.80 ≈ 62% → inside safe zone
    f = feathered(inner, logo, max(2, logo // 14))
    off = (px108 - logo) // 2
    canvas.alpha_composite(f, (off, off))
    os.makedirs(f"{root}/mipmap-{name}", exist_ok=True)
    canvas.save(f"{root}/mipmap-{name}/ic_launcher_foreground.png")

# ---- legacy icons: rounded square of the tile
big = Image.new("RGBA", (1024, 1024), bg + (255,))
big.alpha_composite(feathered(inner, 900, 60), (62, 62))
mask = Image.new("L", (1024, 1024), 0)
ImageDraw.Draw(mask).rounded_rectangle([0, 0, 1023, 1023], radius=210, fill=255)
big.putalpha(mask)
for name, s in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
    big.resize((s, s), Image.LANCZOS).save(f"{root}/mipmap-{name}/ic_launcher.png")

# Play Store icon (512, no transparency) for later upload.
os.makedirs("assets/branding", exist_ok=True)
store = Image.new("RGB", (512, 512), bg)
store.paste(feathered(inner, 470, 30), (21, 21), feathered(inner, 470, 30))
store.save("assets/branding/play_store_icon_512.png")
big.save("assets/branding/app_icon_1024.png")

# ---- adaptive icon xml + background colour
os.makedirs(f"{root}/mipmap-anydpi-v26", exist_ok=True)
xml = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
    <monochrome android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
"""
open(f"{root}/mipmap-anydpi-v26/ic_launcher.xml", "w").write(xml)
os.makedirs(f"{root}/values", exist_ok=True)
open(f"{root}/values/ic_launcher_background.xml", "w").write(
    f'<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="ic_launcher_background">{hexbg}</color>\n</resources>\n'
)
print("done")
