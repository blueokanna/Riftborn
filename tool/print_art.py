"""Build the original Riftborn illustrations and platform icons with Pillow."""

from base64 import b64encode
from io import BytesIO
from math import hypot
from pathlib import Path
from random import Random
from textwrap import wrap
from PIL import Image, ImageDraw, ImageColor

root = Path(__file__).resolve().parents[1]
out = root / 'assets/prints'
resample = Image.Resampling.LANCZOS

# Individual line drawings on a 120-unit sheet. A slash starts another stroke.
drawings = [
    ('ff897c', '27,96 55,77 65,24 70,20 68,63 88,25 96,24 81,70 55,77 / 14,101 41,91 110,43'),
    ('ffb55f', '30,77 55,22 91,79 30,77 58,103 91,79 / 55,22 67,70 58,103 / 9,66 42,58 / 66,70 112,46 / 67,72 112,85'),
    ('fa7e70', '45,105 61,49 74,54 59,105 45,105 / 43,31 54,17 97,31 103,44 93,57 43,43 43,31 / 54,17 56,31 103,44 / 17,102 38,87 49,92 / 67,94 91,83 108,90'),
    ('89e2ba', '23,40 47,30 73,40 69,72 47,93 27,72 23,40 / 43,32 65,22 88,34 85,66 74,78 / 66,22 83,14 103,28 101,55 87,73 / 30,46 47,38 65,46 61,68 47,81'),
    ('8bcef4', '24,98 24,42 42,22 83,22 102,42 102,98 / 62,22 62,68 47,84 62,101 78,84 62,68 / 62,39 87,74 / 85,67 93,73 88,84 / 16,98 34,98 / 91,98 110,98'),
    ('85e6db', '41,22 68,16 88,38 88,80 65,102 40,89 29,59 41,22 / 46,28 67,22 81,40 81,78 64,94 45,83 36,59 46,28 / 83,23 100,39 102,75 86,92 / 44,64 73,44 / 49,80 76,61'),
    ('c69af5', '14,91 29,65 44,41 61,40 74,53 82,76 97,80 108,66 / 14,67 29,64 48,85 63,94 83,89 94,70 91,46 106,27'),
    ('dcaff9', '31,85 63,54 70,60 80,48 76,43 87,32 / 80,27 94,23 106,33 104,48 92,56 82,50 80,27 / 31,85 25,95 19,89 25,82 31,85 / 49,81 39,73 40,65 50,61 57,69 55,79 45,88 31,86 26,75'),
    ('d1f7a5', '61,100 47,91 38,70 44,48 60,24 80,48 87,69 77,92 61,100 / 61,91 57,74 63,58 73,47 / 60,24 56,13 / 43,48 31,32 24,30 / 81,47 96,34 101,25'),
    ('ffbc60', '25,90 46,67 68,47 102,25 / 28,84 54,81 77,61 103,35 / 14,104 47,90 84,67 112,39'),
    ('fe8c7e', '17,100 58,50 76,35 80,42 17,100 / 28,109 79,69 98,54 104,62 28,109 / 76,35 80,24 93,19 91,33 80,42 / 98,54 102,43 114,39 110,50 104,62'),
    ('ef7b8f', '29,100 54,61 48,36 54,24 70,50 87,20 93,25 75,62 39,105 29,100 / 42,98 66,98 84,88 91,77 / 19,61 39,65 53,57 / 72,62 102,56 111,60'),
    ('b4ecbf', '24,76 26,54 41,29 66,19 90,32 100,56 97,79 74,101 47,99 24,76 / 26,54 49,57 66,19 / 49,57 68,73 88,60 90,32 / 24,76 47,99 49,57 / 68,73 74,101 97,79 / 88,60 100,56'),
    ('88dae8', '36,24 85,24 85,105 36,105 36,24 / 29,24 92,24 / 30,105 92,105 / 51,55 71,55 76,71 68,82 53,82 45,71 51,55 / 60,29 60,55'),
    ('f6d883', '43,34 61,17 79,34 96,60 79,92 45,92 27,60 43,34 / 43,34 61,48 79,34 / 27,60 61,48 96,60 / 61,48 79,92 / 61,48 45,92 / 39,102 85,102'),
    ('cb99f3', '104,75 88,94 59,101 32,87 20,65 29,42 48,27 73,24 88,40 88,61 74,77 57,77 44,67 46,53 58,45 71,49 73,61 64,66 57,61 / 21,83 31,103 59,110 86,104'),
    ('dbb0f1', '23,87 23,24 102,24 102,87 23,87 / 16,101 29,87 / 111,101 97,87 / 34,25 42,76 50,25 58,76 66,25 74,76 83,25 91,76 / 25,64 44,59 62,65 82,59 99,63'),
    ('d1a9fd', '34,29 59,18 84,32 102,61 84,97 58,110 29,94 19,68 34,29 / 36,77 42,53 56,43 61,61 53,79 36,91 36,77 / 66,74 68,53 79,42 90,58 85,74 66,87 66,74'),
]


def print_card(index, color, drawing):
    tint = ImageColor.getrgb('#' + color)
    rng = Random(83 + index)
    size = 300
    image = Image.new('RGB', (size, size))
    pixels = []
    for y in range(size):
        for x in range(size):
            glow = max(0, 1 - hypot(x-152, y-132)/205) ** 2 * .25
            grain = rng.randrange(-4, 5)
            pixels.append(tuple(round(d + (c-d)*glow) + grain for d,c in zip((20,21,36),tint)))
    image.putdata(pixels)
    ink = ImageDraw.Draw(image, 'RGBA')
    for radius in range(65, 155, 15):
        bounds = (150-radius,146-radius,150+radius,146+radius)
        ink.arc(bounds, 197+index, 339, tint+(45,), 1)
        ink.arc(bounds, 18, 143+index, tint+(35,), 1)
    for _ in range(150):
        ink.point((rng.randrange(size), rng.randrange(size)), tint+(rng.randrange(30,110),))
    if index in {6, 9, 13, 17}:
        for r in (22, 36, 54):
            ink.ellipse((150-r,153-r,150+r,153+r), outline=tint+(135,), width=2)
    for stroke in drawing.split(' / '):
        points = [(int(x)*2.5,int(y)*2.5) for x,y in (p.split(',') for p in stroke.split())]
        if points[0] == points[-1]:
            ink.polygon(points, fill=tint+(44,))
        ink.line(points, fill=tint+(47,), width=12, joint='curve')
        ink.line(points, fill=tint+(240,), width=4, joint='curve')
        ink.line([(x,y-1) for x,y in points], fill=(255,241,211,170), width=1)
    image = image.resize((224,224),resample)
    image.save(out / f'{index:02d}.png', optimize=True)
    encoded = BytesIO()
    image.save(encoded, 'WEBP', quality=88)
    return encoded.getvalue()


def write_runtime_images(prints):
    def literal(data, indent):
        return '\n'.join(f"{indent}'{line}'" for line in wrap(b64encode(data).decode('ascii'), 96))

    mark = BytesIO()
    with Image.open(root / 'assets/riftborn-mark.png') as mark_image:
        mark_image.save(mark, 'WEBP', lossless=True)
    lines = ['// Generated by tool/print_art.py.', 'const encodedPrints = <String>[']
    lines.extend(literal(print_bytes, '  ') + ',' for print_bytes in prints)
    lines.extend(['];', '', 'const encodedMark =', literal(mark.getvalue(), '    ') + ';', ''])
    (root / 'lib/duel/print_images.g.dart').write_text('\n'.join(lines), encoding='utf-8')


def icon():
    image = Image.new('RGB', (1024,1024), '#15192b')
    draw = ImageDraw.Draw(image)
    strokes = (
        ([(48,21),(24,44),(21,48),(21,52),(24,56),(45,77)], '#e8ce8b', 45),
        ([(52,79),(76,56),(79,52),(79,48),(76,44),(55,23)], '#e8ce8b', 45),
        ([(52,33),(40,51),(53,51),(48,67),(61,48),(49,48),(52,33)], '#f6edcf', 35),
    )
    for points, color, width in strokes:
        path = [(round(x*10.24),round(y*10.24)) for x,y in points]
        draw.line(path, fill=color, width=width, joint='curve')
        for x,y in path:
            r = width // 2
            draw.ellipse((x-r,y-r,x+r,y+r), fill=color)
    image.resize((192,192),resample).save(root / 'assets/riftborn-mark.png')
    for density,size in zip(('mdpi','hdpi','xhdpi','xxhdpi','xxxhdpi'),(48,72,96,144,192)):
        image.resize((size,size),resample).save(root / f'android/app/src/main/res/mipmap-{density}/ic_launcher.png')
    for platform in ('ios','macos'):
        for target in (root / f'{platform}/Runner/Assets.xcassets/AppIcon.appiconset').glob('*.png'):
            with Image.open(target) as existing:
                size = existing.size
            image.resize(size,resample).save(target)
    image.resize((256,256),resample).save(root / 'windows/runner/resources/app_icon.ico')


if __name__ == '__main__':
    out.mkdir(parents=True, exist_ok=True)
    prints = [print_card(index, color, drawing) for index, (color, drawing) in enumerate(drawings)]
    icon()
    write_runtime_images(prints)
