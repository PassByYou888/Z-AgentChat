#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Render the Z-AgentChat application icon (Ember ribbon speech mark).

Requires Pillow at build time only. Outputs:
  assets/zagentchat-1024.png
  assets/zagentchat-256.png
  assets/zagentchat.ico  (16/24/32/48/64/128/256)
"""

from __future__ import annotations

from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter


ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "assets"
S = 1024


def lerp(a: int, b: int, t: float) -> int:
    return int(round(a + (b - a) * t))


def gradient_rect_mask(mask: Image.Image, c1, c2, c3) -> Image.Image:
    """Vertical-diagonal tri-stop gradient clipped by mask."""
    grad = Image.new("RGB", (S, S), c1)
    px = grad.load()
    for y in range(S):
        for x in range(S):
            t = max(0.0, min(1.0, (x * 0.42 + y * 0.78) / S))
            if t < 0.5:
                u = t / 0.5
                px[x, y] = (lerp(c1[0], c2[0], u), lerp(c1[1], c2[1], u), lerp(c1[2], c2[2], u))
            else:
                u = (t - 0.5) / 0.5
                px[x, y] = (lerp(c2[0], c3[0], u), lerp(c2[1], c3[1], u), lerp(c2[2], c3[2], u))
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    solid = grad.convert("RGBA")
    out.paste(solid, (0, 0), mask)
    return out


def rounded_tile() -> Image.Image:
    tile = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(tile)
    # soft outer shadow
    shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.rounded_rectangle((62, 78, 962, 978), radius=226, fill=(8, 5, 4, 150))
    shadow = shadow.filter(ImageFilter.GaussianBlur(34))
    tile.alpha_composite(shadow)
    # deep ink tile with vertical gradient
    tile_mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(tile_mask).rounded_rectangle((52, 52, 972, 972), radius=226, fill=255)
    bg = Image.new("RGB", (S, S), (0, 0, 0))
    bpx = bg.load()
    for y in range(S):
        t = y / (S - 1)
        for x in range(S):
            u = max(0.0, min(1.0, (x * 0.30 + y * 0.70) / S))
            base_r = lerp(47, 20, u)
            base_g = lerp(35, 15, u)
            base_b = lerp(28, 13, u)
            # warm halo behind the mark
            dx = (x - 380) / 620.0
            dy = (y - 330) / 560.0
            glow = max(0.0, 1.0 - (dx * dx + dy * dy)) ** 2 * 0.26
            bpx[x, y] = (
                min(255, int(base_r + 255 * glow)),
                min(255, int(base_g + 118 * glow)),
                min(255, int(base_b + 58 * glow)),
            )
    tile.paste(bg.convert("RGBA"), (0, 0), tile_mask)
    # inner hairline highlight + rim
    d = ImageDraw.Draw(tile)
    d.rounded_rectangle((54, 54, 970, 970), radius=224, outline=(255, 188, 128, 70), width=4)
    d.rounded_rectangle((58, 58, 966, 966), radius=220, outline=(12, 9, 8, 170), width=6)
    return tile


def glyph_mask() -> Image.Image:
    mask = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(mask)
    # folded ribbon Z (top bar, bottom bar, diagonal) + speech tail
    d.rounded_rectangle((268, 300, 762, 416), radius=58, fill=255)
    d.rounded_rectangle((260, 608, 754, 724), radius=58, fill=255)
    d.polygon([(624, 348), (766, 388), (394, 676), (252, 636)], fill=255)
    # speech-bubble tail merged into the lower-left corner
    d.polygon([(292, 678), (232, 786), (388, 716)], fill=255)
    # clean rounded joins with circular end caps on the diagonal
    d.ellipse((584, 330, 720, 466), fill=255)
    d.ellipse((304, 570, 438, 704), fill=255)
    return mask


def build_icon() -> Image.Image:
    icon = rounded_tile()
    mask = glyph_mask()
    # ember glow underneath the ribbon
    glow = mask.filter(ImageFilter.GaussianBlur(26))
    glow_layer = Image.new("RGBA", (S, S), (255, 104, 48, 0))
    glow_layer.putalpha(glow.point(lambda v: int(v * 0.42)))
    icon.alpha_composite(glow_layer)
    # gradient fill clipped to the glyph
    ribbon = gradient_rect_mask(mask, (255, 214, 150), (255, 154, 86), (242, 88, 44))
    icon.alpha_composite(ribbon)
    # top-light sheen along the upper bar
    sheen = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sd = ImageDraw.Draw(sheen)
    sd.rounded_rectangle((300, 316, 730, 340), radius=12, fill=(255, 247, 230, 128))
    sd.polygon([(640, 370), (734, 396), (452, 604), (378, 582)], fill=(255, 247, 230, 34))
    sheen.putalpha(Image.composite(sheen.getchannel("A"), Image.new("L", (S, S), 0), mask))
    icon.alpha_composite(sheen)
    # small cream signal dot in the top-right corner (keeps the silhouette lively at 16 px)
    d = ImageDraw.Draw(icon)
    d.ellipse((758, 214, 838, 294), fill=(255, 243, 227, 255))
    d.ellipse((780, 236, 816, 272), fill=(242, 104, 54, 255))
    return icon


def main() -> None:
    ASSETS.mkdir(parents=True, exist_ok=True)
    icon = build_icon()
    icon.save(ASSETS / "zagentchat-1024.png", "PNG")
    icon.resize((256, 256), Image.Resampling.LANCZOS).save(ASSETS / "zagentchat-256.png", "PNG")
    base = icon.resize((256, 256), Image.Resampling.LANCZOS)
    base.save(
        ASSETS / "zagentchat.ico",
        format="ICO",
        sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)],
    )
    print("icon written:", ASSETS)


if __name__ == "__main__":
    main()