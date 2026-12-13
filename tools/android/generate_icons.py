#!/usr/bin/env python3
"""Generate Android legacy mipmap icons and adaptive foreground icon from web icon."""

from __future__ import annotations

import argparse
from pathlib import Path
from PIL import Image, ImageDraw

DENSITIES = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}

BRAND_ORANGE = (0xDF, 0x62, 0x24, 255)


def generate_icons(source_png: Path, res_dir: Path) -> None:
    src = Image.open(source_png).convert("RGBA")

    # Legacy launcher icons (ic_launcher.png + ic_launcher_round.png fallback)
    for folder, size in DENSITIES.items():
        out_dir = res_dir / folder
        out_dir.mkdir(parents=True, exist_ok=True)
        resized = src.resize((size, size), Image.Resampling.LANCZOS)
        resized.save(out_dir / "ic_launcher.png", format="PNG")
        resized.save(out_dir / "ic_launcher_round.png", format="PNG")

    # Adaptive icon foreground (432x432 canvas, glyph inside central 66% safe zone)
    canvas_size = 432
    fg = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(fg)

    # White document sheet matching icon-512.png proportions inside 284x284 safe box
    page_left, page_top, page_right, page_bottom = 136, 108, 296, 324
    draw.rectangle([page_left, page_top, page_right, page_bottom], fill=(255, 255, 255, 255))

    # Three burnt-orange note lines inside the sheet
    line_left = 162
    line_h = 18
    draw.rectangle([line_left, 152, 270, 152 + line_h], fill=BRAND_ORANGE)
    draw.rectangle([line_left, 198, 270, 198 + line_h], fill=BRAND_ORANGE)
    draw.rectangle([line_left, 244, 236, 244 + line_h], fill=BRAND_ORANGE)

    drawable_dir = res_dir / "drawable"
    drawable_dir.mkdir(parents=True, exist_ok=True)
    fg.save(drawable_dir / "ic_launcher_foreground.png", format="PNG")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--source",
        type=Path,
        default=Path("apps/flutter_app/web/icons/icon-512.png"),
    )
    parser.add_argument(
        "--res-dir",
        type=Path,
        default=Path("apps/flutter_app/android/app/src/main/res"),
    )
    args = parser.parse_args()
    generate_icons(args.source, args.res_dir)
    print(f"Generated Android launcher icons in {args.res_dir}")


if __name__ == "__main__":
    main()
