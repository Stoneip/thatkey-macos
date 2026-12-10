#!/usr/bin/env python3
"""Draw the disk-image window background for tools/package-dmg.sh.

Writes <out>.png (540x380) and <out>@2x.png (1080x760); package-dmg.sh combines them into a
multi-resolution TIFF so Finder shows it sharp on Retina displays.

Usage: tools/make-dmg-background.py <out-prefix> [version]
"""
import sys
from PIL import Image, ImageDraw, ImageFont

W, H = 540, 380
LATIN = "/System/Library/Fonts/HelveticaNeue.ttc"
CJK = "/System/Library/Fonts/Hiragino Sans GB.ttc"

prefix = sys.argv[1]
version = sys.argv[2] if len(sys.argv) > 2 else ""


def font(path, size, scale):
    return ImageFont.truetype(path, int(size * scale))


def render(scale):
    img = Image.new("RGB", (W * scale, H * scale), "#fffaf0")
    d = ImageDraw.Draw(img)
    # Soft yellow header band, echoing the keycap icon.
    d.rectangle([0, 0, W * scale, 74 * scale], fill="#ffd84d")

    def centered(text, y, fnt, fill):
        box = d.textbbox((0, 0), text, font=fnt)
        d.text(((W * scale - (box[2] - box[0])) / 2, y * scale), text, font=fnt, fill=fill)

    centered("ThatKey" + (f"  {version}" if version else ""), 18, font(LATIN, 30, scale), "#3a2a00")
    centered("倉頡 · 速成 · 注音 · 拼音", 50, font(CJK, 15, scale), "#5b4300")

    # The installer icon sits at (270, 190) in Finder; label space is below it.
    centered("Double-click  “Install ThatKey”", 262, font(LATIN, 17, scale), "#222222")
    centered("按兩下「Install ThatKey」安裝，然後登出再登入", 288, font(CJK, 14, scale), "#444444")
    centered("macOS says it can't verify it?  Right-click the icon ▸ Open.", 322, font(LATIN, 12, scale), "#777777")
    centered("出現無法驗證的提示：對圖示按右鍵 ▸ 打開", 342, font(CJK, 12, scale), "#777777")
    return img


render(1).save(f"{prefix}.png")
render(2).save(f"{prefix}@2x.png")
