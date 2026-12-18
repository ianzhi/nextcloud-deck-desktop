#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Ian Zhi
# SPDX-License-Identifier: AGPL-3.0-or-later
"""把一张方形源图做成 macOS 应用图标，并写进 AppIcon.appiconset。

用法：
    python3 tools/make-icon.py <source.png> [--tray]

做三件事：
1. 按 Apple 的图标栅格重新排：1024 画布，内容占 824×824 居中，四周留透明边，
   圆角用 macOS 的超椭圆比例；外面补一层柔和投影 —— macOS 不会替你裁圆角，
   不做这一步图标在 Dock 里就是一张方图。
2. 按 Contents.json 需要的尺寸逐张降采样（不要只给 1024，系统会拿小程序图标时自己缩，
   缩得比 LANCZOS 差很多）。
3. --tray 额外生成菜单栏用的模板图（纯白 + 透明，系统会按亮暗自动反色）。

依赖：Pillow（pip install pillow）。
"""

import json
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ICONSET = os.path.join(
    ROOT, "macos", "Runner", "Assets.xcassets", "AppIcon.appiconset"
)
TRAY = os.path.join(ROOT, "assets", "tray", "tray_icon.png")

# Apple 的 macOS 图标栅格：1024 画布里，图标本体 824×824，圆角半径约 185。
CANVAS = 1024
BODY = 824
RADIUS = 185
SHADOW_BLUR = 12
SHADOW_OFFSET = 6
SHADOW_ALPHA = 90

# 源图本身多半已经带圆角（外面是白底），直接拿去蒙版会在四角露出白边。
# 先往里收一点再缩放，等于把源图的背景铺满 —— 生成式底图的四角就是这样消掉的。
SOURCE_INSET = 0.045


def squircle_mask(size: int, radius: int) -> Image.Image:
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, size - 1, size - 1], radius=radius, fill=255
    )
    return mask


def build_master(source: Image.Image) -> Image.Image:
    """源图 → 1024 透明画布上的圆角图标（带投影）。"""
    src = source.convert("RGB")
    # 裁成正方形（居中裁剪），再往里收一圈去掉源图自带的圆角与白底
    side = int(min(src.size) * (1 - SOURCE_INSET * 2))
    left = (src.width - side) // 2
    top = (src.height - side) // 2
    src = src.crop((left, top, left + side, top + side)).resize(
        (BODY, BODY), Image.LANCZOS
    )

    body = Image.new("RGBA", (BODY, BODY), (0, 0, 0, 0))
    body.paste(src, (0, 0), squircle_mask(BODY, RADIUS))

    canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    offset = (CANVAS - BODY) // 2

    # 投影：拿图标的轮廓做模糊，比给整张图加 box-shadow 自然
    shadow = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    silhouette = Image.new("RGBA", (BODY, BODY), (0, 0, 0, SHADOW_ALPHA))
    shadow.paste(
        silhouette,
        (offset, offset + SHADOW_OFFSET),
        squircle_mask(BODY, RADIUS),
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(SHADOW_BLUR))

    canvas.alpha_composite(shadow)
    canvas.alpha_composite(body, (offset, offset))
    return canvas


def write_iconset(master: Image.Image) -> None:
    with open(os.path.join(ICONSET, "Contents.json"), encoding="utf-8") as f:
        contents = json.load(f)

    targets = set()
    for image in contents["images"]:
        size = int(image["size"].split("x")[0])
        scale = int(image["scale"].rstrip("x"))
        targets.add((size * scale, image["filename"]))

    for pixels, filename in sorted(targets):
        out = master.resize((pixels, pixels), Image.LANCZOS)
        out.save(os.path.join(ICONSET, filename))
        print(f"  {filename:22s} {pixels}×{pixels}")


def write_tray(_master: Image.Image) -> None:
    """菜单栏模板图：三根竖条（品牌的最小形态），纯黑 + alpha。

    模板图不能直接拿应用图标缩 —— 那会变成一个实心方块。
    系统会按菜单栏明暗自动反色，所以这里只画形状，不画颜色。
    """
    size = 44
    icon = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(icon)

    bar_w = 8
    gap = 4
    # 三列的宽度 + 间距在 44 画布里居中，高度略有差别，读起来像看板而不是三条等长的杠
    total = bar_w * 3 + gap * 2
    x = (size - total) // 2
    heights = [26, 32, 24]
    for h in heights:
        y = (size - h) // 2
        draw.rounded_rectangle(
            [x, y, x + bar_w - 1, y + h - 1],
            radius=bar_w // 2,
            fill=(0, 0, 0, 255),
        )
        x += bar_w + gap

    icon.save(TRAY)
    print("  tray_icon.png 44×44（模板图）")


def main() -> None:
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    with Image.open(sys.argv[1]) as src:
        master = build_master(src)
    write_iconset(master)
    if "--tray" in sys.argv:
        write_tray(master)
    print("完成。重新构建应用后生效：flutter build macos --release")


if __name__ == "__main__":
    main()
