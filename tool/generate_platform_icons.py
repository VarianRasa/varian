"""Regenerates all platform launcher & web icons from assets/image/Logo.png."""

import base64
import io
import json
import re
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SOURCE_ICON = ROOT / "assets/image/Logo.png"


def extract_tight_square(src: Image.Image) -> Image.Image:
    rgba = src.convert("RGBA")
    bbox = rgba.getbbox()
    if not bbox:
        return rgba
    cropped = rgba.crop(bbox)
    side = max(cropped.width, cropped.height)
    square = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    square.alpha_composite(
        cropped,
        ((side - cropped.width) // 2, (side - cropped.height) // 2),
    )
    return square


def render_transparent(
    tight_square: Image.Image, size: int, content_scale: float = 0.94
) -> Image.Image:
    inner = max(1, round(size * content_scale))
    resized = tight_square.resize((inner, inner), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    canvas.alpha_composite(resized, ((size - inner) // 2, (size - inner) // 2))
    return canvas


def build_opaque_ios_master(tight_square: Image.Image, size: int = 1024) -> Image.Image:
    rgba = render_transparent(tight_square, size, content_scale=1.0)
    src_px = rgba.load()
    background = (0, 8, 89)
    rgb = Image.new("RGB", (size, size), background)
    dst_px = rgb.load()

    for y in range(size):
        for x in range(size):
            r, g, b, a = src_px[x, y]
            if a >= 255:
                dst_px[x, y] = (r, g, b)
                continue
            alpha = a / 255.0
            dst_px[x, y] = (
                round(r * alpha + background[0] * (1.0 - alpha)),
                round(g * alpha + background[1] * (1.0 - alpha)),
                round(b * alpha + background[2] * (1.0 - alpha)),
            )
    return rgb


def render_maskable(tight_square: Image.Image, size: int) -> Image.Image:
    bg = Image.new("RGBA", (size, size), (6, 53, 135, 255))
    fg = render_transparent(tight_square, size, content_scale=0.78)
    bg.alpha_composite(fg)
    return bg.convert("RGB")


def save_icon(path: Path, image: Image.Image) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, format="PNG", optimize=True)


def render_all() -> None:
    tight = extract_tight_square(Image.open(SOURCE_ICON))

    # Android
    for density, size in {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }.items():
        save_icon(
            ROOT / f"android/app/src/main/res/{density}/ic_launcher.png",
            render_transparent(tight, size, 0.90),
        )

    # iOS (opaque RGB)
    ios_master = build_opaque_ios_master(tight, 1024)
    ios_dir = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    contents = json.loads((ios_dir / "Contents.json").read_text(encoding="utf-8"))
    for item in contents["images"]:
        filename = item.get("filename")
        if not filename:
            continue
        if item.get("idiom") == "ios-marketing":
            pixel_size = 1024
        else:
            match = re.search(r"(\d+(?:\.\d+)?)x\1@(\d+)x", filename)
            if not match:
                continue
            pixel_size = round(float(match.group(1)) * int(match.group(2)))
        resized = (
            ios_master
            if pixel_size == 1024
            else ios_master.resize((pixel_size, pixel_size), Image.Resampling.LANCZOS)
        )
        save_icon(ios_dir / filename, resized)

    # macOS
    mac_dir = ROOT / "macos/Runner/Assets.xcassets/AppIcon.appiconset"
    for size in (16, 32, 64, 128, 256, 512, 1024):
        save_icon(
            mac_dir / f"app_icon_{size}.png",
            render_transparent(tight, size, 0.84),
        )

    # Web
    save_icon(ROOT / "web/favicon.png", render_transparent(tight, 64, 0.96))
    save_icon(ROOT / "web/icons/Icon-192.png", render_transparent(tight, 192, 0.94))
    save_icon(ROOT / "web/icons/Icon-512.png", render_transparent(tight, 512, 0.94))
    save_icon(ROOT / "web/icons/Icon-maskable-192.png", render_maskable(tight, 192))
    save_icon(ROOT / "web/icons/Icon-maskable-512.png", render_maskable(tight, 512))

    buf = io.BytesIO()
    render_transparent(tight, 128, 0.96).save(buf, format="PNG", optimize=True)
    b64 = base64.b64encode(buf.getvalue()).decode("ascii")
    mark_svg = (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128" fill="none">\n'
        f'  <image width="128" height="128" href="data:image/png;base64,{b64}"/>\n'
        "</svg>\n"
    )
    (ROOT / "web/favicon.svg").write_text(mark_svg, encoding="utf-8")

    # Windows ICO
    ico_path = ROOT / "windows/runner/resources/app_icon.ico"
    ico_path.parent.mkdir(parents=True, exist_ok=True)
    render_transparent(tight, 256, 0.92).save(
        ico_path,
        format="ICO",
        sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)],
    )

    # Linux
    save_icon(
        ROOT / "linux/resources/com.example.varian.png",
        render_transparent(tight, 512, 0.90),
    )


if __name__ == "__main__":
    render_all()
