"""Generates the 1024x1024 opaque App Store icon for IdeaMemo.

Usage:  python tools/make_icon.py
Output: IdeaMemo/Assets.xcassets/AppIcon.appiconset/AppIcon.png
Requires Pillow (`pip install pillow`).
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

SIZE = 1024
TOP = (246, 156, 98)
BOTTOM = (221, 86, 40)
ACCENT = (237, 115, 61)
CARD = (255, 255, 255)
LINE = (232, 226, 220)


def find_font() -> str:
    candidates = [
        "C:/Windows/Fonts/segoeuib.ttf",
        "C:/Windows/Fonts/arialbd.ttf",
        "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
    ]
    for path in candidates:
        if Path(path).exists():
            return path
    raise FileNotFoundError("No bold font found; edit find_font() with a local font path")


def build() -> Image.Image:
    # 1. Vertical gradient background.
    img = Image.new("RGB", (SIZE, SIZE), BOTTOM)
    draw = ImageDraw.Draw(img)
    for y in range(SIZE):
        t = y / (SIZE - 1)
        color = tuple(int(TOP[i] + (BOTTOM[i] - TOP[i]) * t) for i in range(3))
        draw.line([(0, y), (SIZE, y)], fill=color)

    # 2. Soft translucent decorative circles.
    decor = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    decor_draw = ImageDraw.Draw(decor)
    decor_draw.ellipse([640, -140, 1180, 400], fill=(255, 255, 255, 26))
    decor_draw.ellipse([-260, 700, 300, 1260], fill=(255, 255, 255, 20))
    decor_draw.ellipse([780, 760, 1040, 1020], fill=(255, 255, 255, 18))
    img = Image.alpha_composite(img.convert("RGBA"), decor)

    # 3. Card with soft shadow.
    left, top, right, bottom = 232, 156, 792, 816
    shadow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(
        [left, top + 30, right, bottom + 30], radius=96, fill=(90, 30, 0, 110)
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(38))
    img = Image.alpha_composite(img, shadow)

    card = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    ImageDraw.Draw(card).rounded_rectangle([left, top, right, bottom], radius=96, fill=CARD + (255,))
    img = Image.alpha_composite(img, card)

    # 4. Content on the card: "#" mark + three memo lines.
    draw = ImageDraw.Draw(img)
    font = ImageFont.truetype(find_font(), 250)
    draw.text((318, 196), "#", font=font, fill=ACCENT)

    for index, width in enumerate((380, 380, 250)):
        y = 520 + index * 74
        draw.rounded_rectangle([318, y, 318 + width, y + 26], radius=13, fill=LINE)

    # 5. Opaque RGB output (App Store icons must not contain alpha).
    return img.convert("RGB")


def main() -> None:
    root = Path(__file__).resolve().parent.parent
    output = root / "IdeaMemo" / "Assets.xcassets" / "AppIcon.appiconset" / "AppIcon.png"
    icon = build()
    icon.save(output, "PNG", optimize=True)
    print(f"wrote {output} ({output.stat().st_size} bytes, mode={icon.mode}, size={icon.size})")


if __name__ == "__main__":
    main()
