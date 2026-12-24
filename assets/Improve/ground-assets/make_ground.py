"""Make the tiling ground textures of the Texas map.

Run with Python 3, numpy and Pillow:
    python make_ground.py

Meshy pictures lose their background, so they cannot serve as textures. Only
the tar cracks of cracks_source.png (a Meshy picture) are used, on asphalt.
Outputs grass, dirt, concrete and asphalt under assets/textures/ground.
"""

from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[1] / "textures" / "ground"
SIZE = 256


def noise(rng, cells):
    """Smooth 0..1 noise that repeats at the edges."""
    grid = rng.random((cells, cells))
    at = np.arange(SIZE) * cells / SIZE
    low = at.astype(int)
    part = at - low
    part = part * part * (3 - 2 * part)
    high = (low + 1) % cells
    top = grid[np.ix_(low, low)] * (1 - part) + grid[np.ix_(low, high)] * part
    end = (grid[np.ix_(high, low)] * (1 - part)
           + grid[np.ix_(high, high)] * part)
    return top * (1 - part[:, None]) + end * part[:, None]


def strokes(rng, count, length, spread):
    """Short lines wrapped around the edges, as a 0..1 mask."""
    mask = np.zeros((SIZE, SIZE))
    x, y = rng.random((2, count)) * SIZE
    turn = rng.normal(np.pi / 2, spread, count)
    value = rng.random(count)
    for step in range(length):
        column = (x + np.cos(turn) * step).astype(int) % SIZE
        row = (y + np.sin(turn) * step).astype(int) % SIZE
        mask[row, column] = value
    return mask


def save(name, colour, light):
    """Quantise the light into a few flat tones for the low poly look."""
    light = np.round(light * 7) / 7
    pixels = np.array(colour)[None, None, :] * (.72 + .56 * light[..., None])
    picture = Image.fromarray(np.uint8(np.clip(pixels, 0, 1) * 255))
    picture.save(OUT / f"{name}.png")


def cracks():
    alpha = np.asarray(Image.open(HERE / "cracks_source.png"))[..., 3] / 255
    small = Image.fromarray(np.uint8(alpha * 255)).resize(
        (SIZE, SIZE), Image.LANCZOS)
    mask = np.asarray(small) / 255
    # Fade at the edges so that the tile repeats without a cut.
    edge = np.minimum(np.arange(SIZE), np.arange(SIZE)[::-1]) / 24
    fade = np.clip(edge, 0, 1)
    return mask * fade * fade[:, None]


def main():
    rng = np.random.default_rng(1836)
    OUT.mkdir(parents=True, exist_ok=True)
    patches = noise(rng, 5) * .6 + noise(rng, 13) * .4
    blades = strokes(rng, 5200, 7, .55)
    save("grass", (.52, .50, .32), patches * .45 + blades * .55)
    stones = np.clip(noise(rng, 48) - .74, 0, 1) * 3
    save("dirt", (.60, .50, .37),
         noise(rng, 7) * .5 + noise(rng, 29) * .25 + stones)
    slab = noise(rng, 6) * .4 + noise(rng, 40) * .2 + .3
    joint = np.zeros((SIZE, SIZE))
    for at in range(0, SIZE, SIZE // 4):
        joint[at:at + 2, :] = joint[:, at:at + 2] = .45
    save("concrete", (.52, .51, .48), slab - joint)
    tar = noise(rng, 5) * .4 + noise(rng, 64) * .35 + .2
    save("asphalt", (.255, .255, .265), tar - cracks() * .7)


main()
