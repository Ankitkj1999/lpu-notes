#!/usr/bin/env python3
"""Generate Play Store, Web PWA, Android adaptive launcher, and splash icons."""

from __future__ import annotations

import argparse
import math
from pathlib import Path
from PIL import Image, ImageChops

DENSITIES = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}

# Exact charcoal background color from lpunotes_source.png edges (#101010)
BG_COLOR_RGB = (16, 16, 16)
BG_COLOR_RGBA = (16, 16, 16, 255)


def _smoothstep(edge0: float, edge1: float, x: float) -> float:
    if x <= edge0:
        return 0.0
    if x >= edge1:
        return 1.0
    t = (x - edge0) / (edge1 - edge0)
    return t * t * (3.0 - 2.0 * t)


def make_feathered_tile(src: Image.Image, tile_size: int, inner_r_frac: float = 0.72, outer_r_frac: float = 0.98) -> Image.Image:
    """Resize artwork and radially feather edges to transparent for seamless #101010 blending."""
    resized = src.convert("RGBA").resize((tile_size, tile_size), Image.Resampling.LANCZOS)
    mask = Image.new("L", (tile_size, tile_size), 0)
    px = mask.load()
    cx = (tile_size - 1) / 2.0
    cy = (tile_size - 1) / 2.0
    max_r = tile_size / 2.0
    inner_r = max_r * inner_r_frac
    outer_r = max_r * outer_r_frac

    for y in range(tile_size):
        dy = y - cy
        for x in range(tile_size):
            dx = x - cx
            dist = math.hypot(dx, dy)
            alpha = 1.0 - _smoothstep(inner_r, outer_r, dist)
            px[x, y] = int(round(alpha * 255))

    existing_alpha = resized.getchannel("A")
    combined_alpha = ImageChops.multiply(existing_alpha, mask)
    resized.putalpha(combined_alpha)
    return resized


def render_centered_on_canvas(
    tile: Image.Image,
    canvas_size: int,
    background: tuple[int, int, int, int] | None,
) -> Image.Image:
    bg = background if background is not None else (0, 0, 0, 0)
    canvas = Image.new("RGBA", (canvas_size, canvas_size), bg)
    offset = (canvas_size - tile.width) // 2
    canvas.alpha_composite(tile, (offset, offset))
    return canvas


def generate_all(
    source_png: Path,
    res_dir: Path,
    web_dir: Path | None = None,
    playstore_out: Path | None = None,
) -> None:
    src = Image.open(source_png).convert("RGBA")

    # 1. Play Store & full-bleed square master (512x512 opaque #101010 with ~7% breathing room)
    full_tile = make_feathered_tile(src, 476, inner_r_frac=0.80, outer_r_frac=0.98)
    master_512 = render_centered_on_canvas(full_tile, 512, BG_COLOR_RGBA)

    if playstore_out is not None:
        playstore_out.parent.mkdir(parents=True, exist_ok=True)
        master_512.convert("RGB").save(playstore_out, format="PNG")

    # 2. Android legacy mipmap icons (48..192)
    for folder, size in DENSITIES.items():
        out_dir = res_dir / folder
        out_dir.mkdir(parents=True, exist_ok=True)
        resized = master_512.resize((size, size), Image.Resampling.LANCZOS)
        resized.save(out_dir / "ic_launcher.png", format="PNG")
        resized.save(out_dir / "ic_launcher_round.png", format="PNG")

    # 3. Android Adaptive foreground (432x432; 316px tile leaves safe circular breathing room around cap & swoosh)
    adaptive_tile = make_feathered_tile(src, 316, inner_r_frac=0.68, outer_r_frac=0.96)
    fg = render_centered_on_canvas(adaptive_tile, 432, None)
    drawable_dir = res_dir / "drawable"
    drawable_dir.mkdir(parents=True, exist_ok=True)
    fg.save(drawable_dir / "ic_launcher_foreground.png", format="PNG")

    # 4. Android Splash logo (512x512 in drawable-xxhdpi = ~171dp crisp centered emblem)
    splash_tile = make_feathered_tile(src, 464, inner_r_frac=0.68, outer_r_frac=0.96)
    splash_logo = render_centered_on_canvas(splash_tile, 512, None)
    splash_dir = res_dir / "drawable-xxhdpi"
    splash_dir.mkdir(parents=True, exist_ok=True)
    splash_logo.save(splash_dir / "splash_logo.png", format="PNG")

    # 5. Web PWA icons if requested
    if web_dir is not None:
        icons_dir = web_dir / "icons"
        icons_dir.mkdir(parents=True, exist_ok=True)
        master_512.save(icons_dir / "icon-512.png", format="PNG")
        master_512.resize((192, 192), Image.Resampling.LANCZOS).save(
            icons_dir / "icon-192.png", format="PNG"
        )
        master_512.resize((48, 48), Image.Resampling.LANCZOS).save(
            web_dir / "favicon.png", format="PNG"
        )


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--source",
        type=Path,
        default=Path("apps/flutter_app/assets/branding/lpunotes_source.png"),
    )
    parser.add_argument(
        "--res-dir",
        type=Path,
        default=Path("apps/flutter_app/android/app/src/main/res"),
    )
    parser.add_argument(
        "--web-dir",
        type=Path,
        default=None,
    )
    parser.add_argument(
        "--playstore-out",
        type=Path,
        default=None,
    )
    args = parser.parse_args()
    generate_all(args.source, args.res_dir, args.web_dir, args.playstore_out)
    print(f"Generated Android & branding icons in {args.res_dir}")


if __name__ == "__main__":
    main()
