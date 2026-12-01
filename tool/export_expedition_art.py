"""Export the Blender renders as the WebP assets used by the battle UI."""

from pathlib import Path
from sys import argv

from PIL import Image


if __name__ == '__main__':
    source = Path(argv[1])
    target = Path(__file__).resolve().parents[1] / 'assets' / 'expedition'
    files = [(f'{index:02d}', 'cards') for index in range(18)]
    files.extend((name, '') for name in ['citadel', *(f'arena-{i}' for i in range(4))])
    for name, folder in files:
        destination = target / folder / f'{name}.webp'
        with Image.open(source / f'{name}.png') as image:
            destination.parent.mkdir(parents=True, exist_ok=True)
            image.convert('RGB').save(destination, 'WEBP', quality=88, method=6)
