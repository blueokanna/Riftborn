"""Composite the lit mine environments from Riftborn's original Blender renders."""

from math import cos, pi, sin
from pathlib import Path
from random import Random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageOps


ASSETS = Path(__file__).resolve().parents[1] / 'assets/descent'


def coordinates(size):
    width, height = size
    return np.mgrid[0:height, 0:width].astype(np.float32) / np.array([height, width], dtype=np.float32)[:, None, None]


def glow(x, y, cx, cy, sx, sy):
    return np.exp(-((x - cx) / sx) ** 2 - ((y - cy) / sy) ** 2)[..., None]


def save(name, pixels, detail=None, blur=16):
    if detail is not None:
        fill = np.asarray(detail).astype(np.float32)
        halo = np.asarray(detail.filter(ImageFilter.GaussianBlur(blur))).astype(np.float32)
        pixels += fill * .68 + halo * 1.37
    pixels = np.clip(pixels, 0, 255).astype(np.uint8)
    Image.fromarray(pixels).save(ASSETS / f'{name}.webp', quality=91, method=6)


def shaft():
    size = (1800, 1080)
    image = Image.open(ASSETS / 'shaft.webp').convert('RGB').resize(size, Image.Resampling.LANCZOS)
    y, x = coordinates(size)
    pixels = np.asarray(image).astype(np.float32) * np.array([.73, .85, .98], dtype=np.float32)
    aperture = glow(x, y, .699, .405, .135, .245)
    pixels += aperture * [11, 37, 47]
    pixels += glow(x, y, .76, .82, .18, .29) * [0, 17, 25]
    pixels += glow(x, y, .41, .22, .32, .14) * [1, 8, 16]
    detail = Image.new('RGB', size)
    draw = ImageDraw.Draw(detail)
    cx, cy = 1258, 438
    random = Random(883)
    for index in range(44):
        angle = random.random() * 2 * pi
        radius = random.uniform(.55, 1.04)
        px = cx + cos(angle) * 204 * radius
        py = cy + sin(angle) * 254 * radius
        if px > 1450:
            continue
        span = random.uniform(1.5, 6)
        color = (48, 156, 154) if index % 7 else (162, 87, 50)
        draw.line((px, py, px + cos(angle + .4) * span, py + sin(angle + .4) * span), fill=color, width=2)
    for index, width in enumerate((141, 117, 87)):
        box = (cx - width, cy - 191 + index * 19, cx + width, cy + 191 - index * 19)
        draw.arc(box, 124 + index * 14, 246 - index * 15, (36, 109, 117), width=2)
        draw.arc(box, -34 + index * 6, 42, (41, 107, 117), width=1)
    save('shaft-lit', pixels, detail)


def track(name, tint, warm, kind):
    size = (1536, 960)
    width, height = size
    image = ImageOps.fit(Image.open(ASSETS / 'tracks.webp').convert('RGB'), size, method=Image.Resampling.LANCZOS)
    y, x = coordinates(size)
    pixels = np.asarray(image).astype(np.float32)
    luminance = pixels @ np.array([.22, .68, .10], dtype=np.float32)
    pixels = .29 * pixels + luminance[..., None] * .52
    vignette = np.clip(1 - .62 * (abs(x - .5) * 2) ** 1.9 - .31 * (abs(y - .45) * 2) ** 2, .51, 1)
    pixels *= vignette[..., None]
    pixels += glow(x, y, .51, .16, .36, .28) * np.array(tint) * .30
    pixels += glow(x, y, .18, .71, .22, .27) * np.array(warm) * .24
    pixels += glow(x, y, .87, .53, .18, .25) * np.array(tint) * .29
    detail = Image.new('RGB', size)
    draw = ImageDraw.Draw(detail)
    random = Random(763 + kind)
    for side in [-1, 1]:
        edge = width * (.5 + side * .31)
        for band in range(5):
            joint = height * (.16 + .15 * band)
            reach = random.uniform(100, 265)
            path = [(edge, joint), (edge + side * reach * .22, joint - 16),
                    (edge + side * reach * .61, joint - 19), (edge + side * reach, joint - 38)]
            if kind == 1:
                for a in range(3):
                    fracture = [(px + random.uniform(-8, 8), py + a * 7 + random.uniform(-22, 22)) for px, py in path]
                    draw.line(fracture, fill=warm if a == 1 else tint, width=2 if a == 1 else 1)
            elif kind == 2:
                for a in (-10, 0, 10):
                    draw.line([(px, py + a) for px, py in path], fill=tint if a == 0 else warm, width=2)
                for px, py in path[1:]:
                    draw.ellipse((px - 3, py - 3, px + 3, py + 3), fill=tint)
            elif kind == 3:
                for px, py in path[1:]:
                    dx = random.uniform(8, 22) * side
                    dy = random.uniform(21, 51)
                    crystal = [(px, py - dy), (px + dx, py - dy * .27), (px + dx * .32, py + 9), (px - dx * .38, py - 11)]
                    draw.polygon(crystal, fill=tuple(c // 3 for c in tint), outline=tint, width=2)
                    draw.line([crystal[0], crystal[2]], fill=warm, width=1)
            elif band % 2 == 0:
                draw.line(path[:3], fill=tuple(c // 2 for c in tint), width=2)
                px, py = path[0]
                draw.rectangle((px - 3, py - 11, px + 3, py + 11), fill=warm)
        for _ in range(48):
            px = edge + side * random.uniform(-120, 370)
            py = random.uniform(30, height - 25)
            radius = random.uniform(.7, 2.4)
            color = tuple(round(c * random.uniform(.19, .75)) for c in tint)
            draw.ellipse((px - radius, py - radius, px + radius, py + radius), fill=color)
    save(f'track-{name}', pixels, detail, blur=12)


if __name__ == '__main__':
    shaft()
    track('shaft', (58, 144, 149), (138, 82, 49), 0)
    track('furnace', (165, 63, 32), (223, 121, 43), 1)
    track('current', (40, 157, 213), (39, 109, 142), 2)
    track('crystal', (129, 91, 208), (200, 128, 201), 3)
