"""Export shaft environments and transparent enemy sprites as WebP."""

from pathlib import Path
import sys

from PIL import Image


source = Path(sys.argv[1])
destination = Path(__file__).resolve().parents[1] / 'assets' / 'descent'
destination.mkdir(parents=True, exist_ok=True)
cards = ['card-hammer', 'card-scribe', 'card-ram']
environments = ['shaft', 'tracks', *(f'foe-{index}' for index in range(6))]
for name in cards if '--cards-only' in sys.argv else environments + cards:
    with Image.open(source / f'{name}.png') as image:
        if name.startswith('foe-'):
            image = image.crop(image.getbbox(alpha_only=True))
        else:
            image = image.convert('RGB')
        image.save(destination / f'{name}.webp', quality=89, method=6)
