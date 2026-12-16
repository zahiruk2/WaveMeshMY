"""Render the WaveMeshMY app launcher icons with Pillow.

Draws a crisp 1024x1024 master icon and a matching adaptive-icon foreground
at mobile_web_app/assets/icon/. Both feature an emerald-to-teal diagonal
gradient (#0F766E -> #10B981) with a clean white emblem: a water droplet with
cellular radio wave arcs radiating from behind it.

The emblem is supersampled 4x and downscaled with Lanczos filtering so the
arcs and droplet curves stay smooth at the final 1024px size. The foreground
variant scales the emblem into the Android adaptive-icon safe zone so the
launcher mask never clips it.
"""

import argparse
import math
from pathlib import Path

from PIL import Image, ImageDraw

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_OUTPUT_DIR = REPO_ROOT / "mobile_web_app" / "assets" / "icon"

SIZE = 1024
SUPERSCALE = 4
GRADIENT_TOP_LEFT = (15, 118, 110)  # #0F766E teal
GRADIENT_BOTTOM_RIGHT = (16, 185, 129)  # #10B981 emerald
EMBLEM_WHITE = (255, 255, 255, 255)


def _gradient(size: int) -> Image.Image:
    """Diagonal emerald-to-teal gradient, upscaled smoothly to `size`."""
    small = 256
    base = Image.new("RGB", (small, small))
    px = base.load()
    for y in range(small):
        for x in range(small):
            t = (x + y) / (2 * (small - 1))
            px[x, y] = (
                round(
                    GRADIENT_TOP_LEFT[0]
                    + (GRADIENT_BOTTOM_RIGHT[0] - GRADIENT_TOP_LEFT[0]) * t
                ),
                round(
                    GRADIENT_TOP_LEFT[1]
                    + (GRADIENT_BOTTOM_RIGHT[1] - GRADIENT_TOP_LEFT[1]) * t
                ),
                round(
                    GRADIENT_TOP_LEFT[2]
                    + (GRADIENT_BOTTOM_RIGHT[2] - GRADIENT_TOP_LEFT[2]) * t
                ),
            )
    return base.resize((size, size), Image.BILINEAR)


def _polar(cx: float, cy: float, radius: float, angle_deg: float):
    rad = math.radians(angle_deg)
    return (cx + radius * math.cos(rad), cy + radius * math.sin(rad))


def _droplet_polygon(cx: float, cy: float, radius: float):
    """Closed polygon for a teardrop: sharp tip above a round belly.

    Screen coordinates: PIL angle 0 is East, 90 South, 180 West, 270 North.
    The tangent points sit at 270 +/- acos(r/d) from the circle centre and
    the outline sweeps the long way around the belly (through 180, 90, 0).
    """
    tip_gap = 0.35 * radius
    distance = radius + tip_gap
    phi = math.degrees(math.acos(radius / distance))
    tip = (cx, cy - distance)
    left_angle = 270.0 - phi
    right_angle = 270.0 + phi
    points = [tip, _polar(cx, cy, radius, left_angle)]
    step = 2.0
    end_angle = right_angle - 360.0
    angle = left_angle - step
    while angle > end_angle:
        points.append(_polar(cx, cy, radius, angle))
        angle -= step
    points.append(_polar(cx, cy, radius, right_angle))
    return points


def _draw_emblem(canvas: Image.Image, scale: float) -> None:
    """Draw the white droplet + radio wave arcs centred on the canvas."""
    draw = ImageDraw.Draw(canvas)
    size = canvas.width
    cx = cy = size / 2.0
    unit = size * scale

    drop_radius = unit * 0.115
    drop_cy = cy + unit * 0.157
    draw.polygon(
        _droplet_polygon(cx, drop_cy, drop_radius),
        fill=EMBLEM_WHITE,
    )

    arc_width = max(4, round(unit * 0.040))
    for radius_factor in (0.21, 0.31, 0.41):
        radius = unit * radius_factor
        box = [
            cx - radius - arc_width / 2,
            drop_cy - radius - arc_width / 2,
            cx + radius + arc_width / 2,
            drop_cy + radius + arc_width / 2,
        ]
        draw.arc(box, start=205, end=335, fill=EMBLEM_WHITE, width=arc_width)


def _render(emblem_scale: float) -> Image.Image:
    canvas = _gradient(SIZE * SUPERSCALE).convert("RGBA")
    overlay = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    _draw_emblem(overlay, emblem_scale)
    canvas = Image.alpha_composite(canvas, overlay)
    return canvas.resize((SIZE, SIZE), Image.LANCZOS)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=DEFAULT_OUTPUT_DIR,
        help="directory for app_icon.png and app_icon_foreground.png",
    )
    args = parser.parse_args()

    output_dir: Path = args.output_dir
    output_dir.mkdir(parents=True, exist_ok=True)

    icon = _render(emblem_scale=1.0)
    icon_path = output_dir / "app_icon.png"
    icon.save(icon_path, format="PNG", optimize=True)

    foreground = _render(emblem_scale=0.75)
    foreground_path = output_dir / "app_icon_foreground.png"
    foreground.save(foreground_path, format="PNG", optimize=True)

    for path in (icon_path, foreground_path):
        size_kb = path.stat().st_size / 1024
        print(f"wrote {path} ({size_kb:.0f} KB)")


if __name__ == "__main__":
    main()
