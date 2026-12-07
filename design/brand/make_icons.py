#!/usr/bin/env python3
"""Reproduce the six icons and the comparison from the verified source."""
import argparse
import hashlib
import json
import math
import platform
import struct
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont, PngImagePlugin, features
from PIL import __version__ as pillow_version

SOURCE_SHA256 = "1b0d99d8e833f0902d1b6be1200d2e12133c2b97ba103592dd71b033ea23c324"
EDGE = 1254
SHIFT = 184
WOOD_FROM = 1176
# A conservative trace around the observed outer contour, measured on
# a 620px preview of the 1254px source. This includes both paper silhouettes.
OUTLINE = (
    (88, 360), (93, 350), (216, 259), (230, 255), (244, 255),
    (354, 307), (364, 315), (395, 388), (530, 402), (534, 410),
    (484, 559), (477, 562), (205, 528), (201, 522), (214, 493),
    (132, 508), (126, 506), (88, 369),
)
OUTPUTS = (
    ("web/icons/Icon-192.png", 192, False, "replaced"),
    ("web/icons/Icon-512.png", 512, False, "replaced"),
    ("web/icons/Icon-maskable-192.png", 192, True, "replaced"),
    ("web/icons/Icon-maskable-512.png", 512, True, "replaced"),
    ("web/icons/apple-touch-icon-180.png", 180, False, "new"),
    ("web/favicon.png", 32, False, "replaced"),
)
LANCZOS = Image.Resampling.LANCZOS
DARK = "#15282A"
MUTED = "#3D5958"
BACKGROUND = "#E7EEEB"
PAPER = "#FAFCFB"


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def chunks(path):
    data = path.read_bytes()
    assert data.startswith(b"\x89PNG\r\n\x1a\n")
    offset = 8
    result = []
    while offset < len(data):
        length, kind = struct.unpack_from(">I4s", data, offset)
        result.append(kind.decode())
        offset += 12 + length
    assert offset == len(data) and result[-1] == "IEND"
    return list(dict.fromkeys(result))


def save_png(image, path):
    info = PngImagePlugin.PngInfo()
    # sRGB PNG chunk with perceptual rendering intent.
    info.add(b"sRGB", b"\x00")
    path.parent.mkdir(parents=True, exist_ok=True)
    image.info.clear()
    image.save(path, "PNG", pnginfo=info, compress_level=9)


def get_source(path):
    assert sha256(path) == SOURCE_SHA256, "Original bytes differ from the approved source"
    with Image.open(path) as original:
        original.load()
        assert original.format == "PNG" and original.size == (EDGE, EDGE)
        assert original.mode == "RGB" and "transparency" not in original.info
        assert not ({"iCCP", "sRGB", "gAMA", "cHRM"} & set(chunks(path)))
        # The untagged source is interpreted as sRGB, without changing its RGB values.
        return original.copy()


def maskable_master(source):
    image = Image.new("RGB", source.size)
    image.paste(source.crop((0, SHIFT, EDGE, WOOD_FROM)), (0, 0))
    strip = source.crop((0, WOOD_FROM, EDGE, EDGE))
    strip = strip.resize((EDGE, EDGE - WOOD_FROM + SHIFT), LANCZOS)
    image.paste(strip, (0, WOOD_FROM - SHIFT))
    return image


def outline_for(size):
    return [(x * size / 620, (y * EDGE / 620 - SHIFT) * size / EDGE) for x, y in OUTLINE]


def safe_margin(size):
    center = size / 2
    distances = [math.hypot(x - center, y - center) for x, y in outline_for(size)]
    return size * 0.4 - max(distances)


def mask(size, shape):
    samples = 4
    edge = size * samples
    output = Image.new("L", (edge, edge))
    if shape == "circle":
        ImageDraw.Draw(output).ellipse((0, 0, edge - 1, edge - 1), fill=255)
    elif shape == "round":
        ImageDraw.Draw(output).rounded_rectangle(
            (0, 0, edge - 1, edge - 1), radius=round(edge * 0.24), fill=255
        )
    else:
        # Superellipse with exponent 4. This is an illustration of a squircle,
        # independent of specific OS launcher mask implementations.
        half = edge / 2
        draw = ImageDraw.Draw(output)
        for y in range(edge):
            height = abs((y + 0.5 - half) / half)
            extent = half * (1 - height**4) ** 0.25
            draw.line((math.ceil(half - extent), y, math.floor(half + extent - 1), y), fill=255)
    return output.resize((size, size), LANCZOS)


def masked_paste(board, icon, pos, shape):
    board.paste(icon, pos, mask(icon.width, shape))


def preview_board(source, root, destination, fonts):
    board = Image.new("RGB", (1440, 1470), BACKGROUND)
    draw = ImageDraw.Draw(board)
    label_font, mono_font = fonts

    def label(draw, pos, string, size=20, fill=DARK, mono=False):
        path = mono_font if mono else label_font
        draw.text(pos, string, font=ImageFont.truetype(str(path), size), fill=fill, anchor="lt")

    regular = Image.open(root / "web/icons/Icon-512.png")
    maskable = Image.open(root / "web/icons/Icon-maskable-512.png")
    apple = Image.open(root / "web/icons/apple-touch-icon-180.png")
    favicon = Image.open(root / "web/favicon.png")

    label(draw, (48, 35), "雨つづり。   PWAアイコン比較", 38)
    label(draw, (50, 87), "B-2 窓辺の手紙 — シンプル  /  組み込み前の画像検証", 19, MUTED)

    y = 133
    for x in (48, 390, 732, 1074):
        draw.rounded_rectangle((x, y, x + 318, y + 316), radius=18, fill=PAPER)
    for x, title, detail, icon in (
        (48, "原本", "1254 px → 240 px   0.191×", source),
        (390, "通常版", "512 px → 240 px   0.469×", regular),
        (732, "Maskable版", "512 px → 240 px   0.469×", maskable),
    ):
        label(draw, (x + 20, y + 16), title, 22)
        label(draw, (x + 20, y + 47), detail, 15, MUTED, mono=True)
        board.paste(icon.resize((240, 240), LANCZOS), (x + 39, y + 65))
    label(draw, (1094, y + 16), "Apple Touch / favicon", 22)
    label(draw, (1094, y + 47), "180 px  1×     32 px  3×", 15, MUTED, mono=True)
    board.paste(apple, (1093, y + 95))
    board.paste(favicon.resize((96, 96), Image.Resampling.NEAREST), (1283, y + 95))
    board.paste(favicon, (1315, y + 216))
    label(draw, (1297, y + 254), "32 px 1×", 12, MUTED, mono=True)

    label(draw, (48, 473), "マスクとセーフゾーン", 27)
    label(draw, (48, 509), "512 px版を192 pxで表示（0.375×）。白線は中央直径80％、黄線は封筒と手紙の外周を囲む測定線。", 16, MUTED)
    icon = maskable.resize((192, 192), LANCZOS)
    for index, (title, shape) in enumerate(
        (("円", "circle"), ("角丸正方形", "round"), ("Squircle相当", "squircle"), ("セーフゾーン", None))
    ):
        x = 48 + index * 342
        draw.rounded_rectangle((x, 537, x + 318, 787), radius=18, fill=PAPER)
        label(draw, (x + 20, 551), title, 19)
        pos = (x + 63, 581)
        if shape:
            masked_paste(board, icon, pos, shape)
        else:
            board.paste(icon, pos)
            center = (pos[0] + 96, pos[1] + 96)
            radius = 76.8
            box = (center[0] - radius, center[1] - radius, center[0] + radius, center[1] + radius)
            draw.ellipse(box, outline=DARK, width=4)
            draw.ellipse(box, outline="white", width=2)
            trace = [(pos[0] + x0, pos[1] + y0) for x0, y0 in outline_for(192)]
            draw.line(trace + trace[:1], fill="#F8D15D", width=2, joint="curve")

    label(draw, (48, 811), "実ピクセルでの縮小表示", 27)
    label(draw, (48, 847), "すべて100％。32 pxは制作したfavicon、16 pxはその追加縮小。", 16, MUTED)
    favicon16 = favicon.resize((16, 16), LANCZOS)
    sizes = (
        (512, regular), (192, Image.open(root / "web/icons/Icon-192.png")),
        (180, apple), (128, source.resize((128, 128), LANCZOS)),
        (64, source.resize((64, 64), LANCZOS)), (32, favicon), (16, favicon16),
    )
    # The 512px tile occupies the left side of both bottom rows.
    draw.rounded_rectangle((48, 882, 595, 1440), radius=18, fill=PAPER)
    board.paste(regular, (65, 897))
    label(draw, (65, 1418), "512 px", 14, MUTED, mono=True)
    draw.rounded_rectangle((613, 882, 1392, 1131), radius=18, fill=PAPER)
    x = 631
    for size, small in sizes[1:]:
        board.paste(small, (x, 897))
        label(draw, (x, 1100), f"{size} px", 13, MUTED, mono=True)
        x += max(size, 43) + 18

    label(draw, (613, 1155), "明るい壁紙と暗い壁紙", 24)
    for x, title, color, text_color in (
        (613, "明るい壁紙", "#E8DDD1", DARK), (1009, "暗い壁紙", "#22343A", PAPER)
    ):
        draw.rounded_rectangle((x, 1194, x + 383, 1440), radius=18, fill=color)
        label(draw, (x + 17, 1208), title, 17, text_color)
        for dx, text, img, shape in (
            (30, "通常版", regular, "round"), (200, "Maskable版", maskable, "squircle")
        ):
            masked_paste(board, img.resize((128, 128), LANCZOS), (x + dx, 1250), shape)
            label(draw, (x + dx, 1394), text, 16, text_color)
            label(draw, (x + dx, 1415), "128 px", 12, text_color, mono=True)

    save_png(board, destination)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("source", type=Path, help="Approved app-icon-master.png")
    parser.add_argument("output", type=Path, help="Output directory outside the repository")
    parser.add_argument(
        "--preview-fonts", type=Path, nargs=2, metavar=("JAPANESE", "MONOSPACE"),
        help="Generate the comparison sheet using these two font files",
    )
    args = parser.parse_args()
    if args.preview_fonts and not all(path.is_file() for path in args.preview_fonts):
        parser.error("--preview-fonts requires two existing font files")
    source = get_source(args.source)
    root = args.output
    root.mkdir(parents=True, exist_ok=True)
    master = maskable_master(source)
    save_png(master.copy(), root / "maskable-working-1254.png")
    files = []
    for name, size, is_maskable, change in OUTPUTS:
        expected = (master if is_maskable else source).resize((size, size), LANCZOS)
        path = root / name
        save_png(expected, path)
        with Image.open(path) as saved:
            saved.load()
            assert saved.format == "PNG" and saved.size == (size, size) and saved.mode == "RGB"
            assert saved.info == {"srgb": 0} and chunks(path) == ["IHDR", "sRGB", "IDAT", "IEND"]
            assert ImageChops.difference(saved, expected).getbbox() is None
        if is_maskable:
            # The trace is enclosed by a convex circle if all vertices are inside.
            # Also verify a full opaque contour for the three simulated masks.
            assert safe_margin(size) > 2
            subject = Image.new("L", (size, size))
            ImageDraw.Draw(subject).polygon(outline_for(size), fill=255)
            for shape in ("circle", "round", "squircle"):
                area = mask(size, shape)
                assert ImageChops.multiply(subject, ImageChops.invert(area)).getbbox() is None
        files.append(dict(file=name, px=size, format="PNG/sRGB RGB", bytes=path.stat().st_size,
                          sha256=sha256(path), change=change))
    assert sha256(args.source) == SOURCE_SHA256
    with Image.open(root / "web/favicon.png") as favicon:
        save_png(favicon.resize((16, 16), LANCZOS), root / "favicon-16-preview.png")
    if args.preview_fonts:
        preview_board(source, root, root / "pwa-icon-comparison.png", args.preview_fonts)

    report = {
        "toolchain": {"Python": platform.python_version(), "Pillow": pillow_version,
                      "zlib": features.version("zlib")},
        "source": {"detected_format": "PNG", "px": EDGE, "aspect": "1:1", "mode": "RGB",
                   "color_profile": "untagged; treated as sRGB", "alpha": False,
                   "bytes": args.source.stat().st_size, "sha256": sha256(args.source),
                   "chunks": chunks(args.source)},
        "maskable": {"scale": 1, "x": 0, "y": -SHIFT, "wood_source_top": WOOD_FROM,
                     "wood_source_height": EDGE - WOOD_FROM,
                     "wood_target_height": EDGE - WOOD_FROM + SHIFT,
                     "safe_zone_margins_px": {size: round(safe_margin(size), 2) for size in (512, 192)}},
        "outputs": files,
    }
    (root / "verification.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
