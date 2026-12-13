#!/usr/bin/env python3
"""Builds every app icon from one square picture: assets/icon/app_icon_source.png.

    python tool/make_icons.py

The source is a full-bleed photo (the team huddle in a C, seen from above), so each platform gets it
the way it masks icons:
  iOS          AppIcon.appiconset: full-bleed squares with no transparency; iOS rounds the corners
  Android 8+   adaptive icon: the photo fills the 72 dp the launcher shows (plus a little for the
               parallax wobble) on a 108 dp foreground, over a grass-green background colour
  Android 7-   ic_launcher.png: a rounded square with transparent corners
  Play Store   assets/icon/play_store_512.png and store_listing/app_icon_512.png: a full-bleed
               square, which Play masks itself
  In the app   assets/icon/app_icon_1024.png and app_icon_256.png: rounded squares (the lobby shows
               the 256)

Needs Pillow. The splash logo (splash_logo.png) is not made here.
"""
import os

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, 'assets', 'icon', 'app_icon_source.png')
RES = os.path.join(ROOT, 'android', 'app', 'src', 'main', 'res')
IOS = os.path.join(ROOT, 'ios', 'Runner', 'Assets.xcassets', 'AppIcon.appiconset')

# The adaptive layer is 108 dp; launchers show the middle 72 dp. The photo spans 76 dp so the
# parallax shift never shows the background colour at its edge.
ADAPTIVE_PHOTO = 76 / 108
CORNER = 0.225  # corner radius of the rounded squares, as a share of the side


def square(src, size):
    return src.resize((size, size), Image.LANCZOS)


def rounded(src, size):
    big = size * 4
    mask = Image.new('L', (big, big), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, big - 1, big - 1), radius=int(big * CORNER), fill=255)
    out = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    out.paste(square(src, size), (0, 0), mask.resize((size, size), Image.LANCZOS))
    return out


def adaptive_foreground(src, size):
    out = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    n = round(size * ADAPTIVE_PHOTO)
    off = (size - n) // 2
    out.paste(square(src, n), (off, off))
    return out


def edge_colour(src):
    w, h = src.size
    px = [src.getpixel((x, y)) for x in range(0, w, 6) for y in (2, h - 3)]
    px += [src.getpixel((x, y)) for y in range(0, h, 6) for x in (2, w - 3)]
    return '#%02X%02X%02X' % tuple(sum(p[i] for p in px) // len(px) for i in range(3))


def save(img, *path):
    full = os.path.join(*path)
    img.save(full, optimize=True)
    print(os.path.relpath(full, ROOT), img.size[0])


def main():
    src = Image.open(SRC).convert('RGB')

    icon_dir = os.path.join(ROOT, 'assets', 'icon')
    save(rounded(src, 1024), icon_dir, 'app_icon_1024.png')
    save(rounded(src, 256), icon_dir, 'app_icon_256.png')
    save(adaptive_foreground(src, 1024), icon_dir, 'adaptive_foreground_1024.png')
    # Play wants a 32-bit PNG (with alpha), 512 px, up to 1 MB
    save(square(src, 512).convert('RGBA'), icon_dir, 'play_store_512.png')
    save(square(src, 512).convert('RGBA'), ROOT, 'store_listing', 'app_icon_512.png')

    for folder, dp in (('mdpi', 1), ('hdpi', 1.5), ('xhdpi', 2), ('xxhdpi', 3), ('xxxhdpi', 4)):
        save(rounded(src, round(48 * dp)), RES, 'mipmap-' + folder, 'ic_launcher.png')
        save(adaptive_foreground(src, round(108 * dp)), RES, 'mipmap-' + folder, 'ic_launcher_foreground.png')

    colour = edge_colour(src)
    with open(os.path.join(RES, 'values', 'ic_launcher_background.xml'), 'w', encoding='utf-8', newline='\n') as f:
        f.write('<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
                f'    <color name="ic_launcher_background">{colour}</color>\n</resources>\n')
    print('ic_launcher_background', colour)

    for name in sorted(os.listdir(IOS)):
        if name.endswith('.png'):
            size = Image.open(os.path.join(IOS, name)).size[0]
            save(square(src, size), IOS, name)


if __name__ == '__main__':
    main()
