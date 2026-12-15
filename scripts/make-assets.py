#!/usr/bin/env python3
"""从一张原始纸箱图生成 App 需要的资源：纸箱 imageset + App 图标。

用法：python3 scripts/make-assets.py preview/box-raw.png
依赖：Pillow（pip install pillow）
"""
import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "ios" / "PickupPin" / "Assets.xcassets"
FONT_CANDIDATES = [
    "/System/Library/Fonts/SFNSRounded.ttf",
    "/System/Library/Fonts/SFNS.ttf",
    "/System/Library/Fonts/Helvetica.ttc",
]


def crop_square_with_padding(img: Image.Image, pad_ratio: float = 0.08) -> Image.Image:
    img = img.convert("RGBA")
    bbox = img.split()[3].getbbox()
    if bbox:
        img = img.crop(bbox)
    side = int(max(img.size) * (1 + pad_ratio * 2))
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    canvas.paste(img, ((side - img.width) // 2, (side - img.height) // 2), img)
    return canvas


def write_json(path: Path, payload: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n")


def make_parcel_imageset(box: Image.Image) -> None:
    image_set = ASSETS / "ParcelBox.imageset"
    image_set.mkdir(parents=True, exist_ok=True)
    # 58pt 的最大展示尺寸 @3x = 174px，给到 2 倍余量足够细腻
    base = 174
    files = []
    for scale in (1, 2, 3):
        px = base * scale
        name = f"parcel-box@{scale}x.png"
        box.resize((px, px), Image.LANCZOS).save(image_set / name)
        files.append({"filename": name, "idiom": "universal", "scale": f"{scale}x"})
    write_json(image_set / "Contents.json", {"images": files, "info": {"author": "xcode", "version": 1}})


def load_font(size: int) -> ImageFont.FreeTypeFont:
    for path in FONT_CANDIDATES:
        if Path(path).exists():
            try:
                return ImageFont.truetype(path, size)
            except OSError:
                continue
    return ImageFont.load_default()


def make_app_icon(box: Image.Image) -> None:
    size = 1024
    icon = Image.new("RGBA", (size, size), (10, 12, 18, 255))
    draw = ImageDraw.Draw(icon)

    # 竖向渐变底色
    top = (10, 12, 18)
    bottom = (30, 34, 48)
    for y in range(size):
        t = y / (size - 1)
        color = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
        draw.line([(0, y), (size, y)], fill=color)

    # 一团暖光，让冷底色不至于发死
    glow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse((180, 60, 900, 700), fill=(250, 190, 90, 46))
    icon = Image.alpha_composite(icon, glow.filter(ImageFilter.GaussianBlur(120)))

    # 纸箱
    box_px = 600
    parcel = box.resize((box_px, box_px), Image.LANCZOS)
    icon.alpha_composite(parcel, ((size - box_px) // 2, 150))

    # 取件码
    draw = ImageDraw.Draw(icon)
    code = "27-2-0143"
    font = load_font(104)
    bbox = draw.textbbox((0, 0), code, font=font)
    draw.text(
        ((size - (bbox[2] - bbox[0])) / 2 - bbox[0], 790 - bbox[1]),
        code,
        font=font,
        fill=(255, 255, 255, 255),
    )

    out = ASSETS / "AppIcon.appiconset"
    out.mkdir(parents=True, exist_ok=True)
    icon.convert("RGB").save(out / "app-icon-1024.png")
    write_json(
        out / "Contents.json",
        {
            "images": [
                {"filename": "app-icon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}
            ],
            "info": {"author": "xcode", "version": 1},
        },
    )


def make_color_sets() -> None:
    write_json(
        ASSETS / "AccentColor.colorset" / "Contents.json",
        {
            "colors": [
                {
                    "color": {
                        "color-space": "srgb",
                        "components": {"alpha": "1.000", "blue": "0.310", "green": "0.740", "red": "0.980"},
                    },
                    "idiom": "universal",
                }
            ],
            "info": {"author": "xcode", "version": 1},
        },
    )
    write_json(
        ASSETS / "LaunchBackground.colorset" / "Contents.json",
        {
            "colors": [
                {
                    "color": {
                        "color-space": "srgb",
                        "components": {"alpha": "1.000", "blue": "0.071", "green": "0.051", "red": "0.043"},
                    },
                    "idiom": "universal",
                }
            ],
            "info": {"author": "xcode", "version": 1},
        },
    )
    write_json(ASSETS / "Contents.json", {"info": {"author": "xcode", "version": 1}})


def main() -> None:
    source = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "preview" / "box-raw.png"
    if not source.exists():
        raise SystemExit(f"找不到源图：{source}")
    box = crop_square_with_padding(Image.open(source))
    make_parcel_imageset(box)
    make_app_icon(box)
    make_color_sets()
    print(f"资源已写入 {ASSETS}")


if __name__ == "__main__":
    main()
