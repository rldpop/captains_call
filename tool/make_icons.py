#!/usr/bin/env python3
"""Draws every app icon from code: a deep-green C holding a set of stumps, on gold.

    python tool/make_icons.py

The design is on a 100-unit square (assets/icon/app_icon.svg is the same drawing): a radial gold
background, a C of radius 29 and stroke 13 open to the right with round ends, and three stumps under
one bail, centred on the C's centre. Each platform gets it the way it masks icons:
  iOS          AppIcon.appiconset: full-bleed squares with no transparency; iOS rounds the corners
  Android 8+   adaptive icon: ic_launcher_background (the gold) and ic_launcher_foreground (the C and
               stumps on transparent), sized so the 72 dp the launcher shows matches the icon
  Android 7-   ic_launcher.png: a rounded square with transparent corners
  Play Store   assets/icon/play_store_512.png and store_listing/app_icon_512.png: full-bleed 32-bit
               squares, which Play masks itself
  In the app   assets/icon/app_icon_1024.png and app_icon_256.png: rounded squares (the lobby shows
               the 256)

  Splash       the launch screens before Flutter starts (Android 11 and older, iOS): the rounded icon at
               SPLASH_DP, centred on deep green, so the Flutter intro (lib/splash_intro.dart) starts from
               the same logo in the same place. Android 12+ draws its own from the adaptive layers.

Needs Pillow.
"""
import math
import os

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, 'android', 'app', 'src', 'main', 'res')
IOS = os.path.join(ROOT, 'ios', 'Runner', 'Assets.xcassets', 'AppIcon.appiconset')

GREEN = (0x0B, 0x3D, 0x24)
GOLD_STOPS = ((0.0, (0xFD, 0xE6, 0x8A)), (0.45, (0xFB, 0xBF, 0x24)), (1.0, (0xE0, 0x8E, 0x0B)))
CORNER = 0.225  # corner radius of the rounded squares, as a share of the side
ADAPTIVE_VIEW = 72 / 108  # the share of the adaptive layer that launchers show
DRAW = 2048  # drawing size before downsampling, for smooth edges
SPLASH_DP = 112  # the logo on the launch screens; SplashIntro.startSize in lib/splash_intro.dart


def _lerp_stops(t):
    for (t0, c0), (t1, c1) in zip(GOLD_STOPS, GOLD_STOPS[1:]):
        if t <= t1:
            f = (t - t0) / (t1 - t0)
            return tuple(round(a + (b - a) * f) for a, b in zip(c0, c1))
    return GOLD_STOPS[-1][1]


def gold(size):
    """The radial gold: brightest at (38%, 30%), reaching the last stop at 80% of the side."""
    radius = 0.8 * size
    ramp = Image.radial_gradient('L').resize((round(2 * radius),) * 2, Image.BILINEAR)
    left, top = round(radius - 0.38 * size), round(radius - 0.30 * size)
    dist = ramp.crop((left, top, left + size, top + size))
    lut = [_lerp_stops(min(v / 255, 1.0)) for v in range(256)]
    return Image.merge('RGB', [dist.point([c[i] for c in lut]) for i in range(3)])


def mark(size):
    """The C and the stumps on transparent, on a square of the given size."""
    k = size / 100
    img = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cx = cy = 50
    r, stroke, gap = 29, 13, 48
    outer = r + stroke / 2
    d.arc([(cx - outer) * k, (cy - outer) * k, (cx + outer) * k, (cy + outer) * k],
          start=gap, end=360 - gap, fill=GREEN, width=round(stroke * k))
    for a in (gap, -gap):
        ex, ey = cx + r * math.cos(math.radians(a)), cy + r * math.sin(math.radians(a))
        d.ellipse([(ex - stroke / 2) * k, (ey - stroke / 2) * k, (ex + stroke / 2) * k, (ey + stroke / 2) * k],
                  fill=GREEN)
    spacing, width, height, top = 7.2, 4.4, 27, 35.5
    for i in (-1, 0, 1):
        x = cx + i * spacing - width / 2
        d.rounded_rectangle([x * k, (top + 2.6) * k, (x + width) * k, (top + 2.6 + height) * k],
                            radius=1 * k, fill=GREEN)
    bail_x = cx - spacing - width / 2 - 0.4
    d.rounded_rectangle([bail_x * k, (top - 0.6) * k, (bail_x + 2 * spacing + width + 0.8) * k, (top + 2) * k],
                        radius=1.3 * k, fill=GREEN)
    return img


def full_icon():
    img = gold(DRAW).convert('RGBA')
    img.alpha_composite(mark(DRAW))
    return img


def square(icon, size):
    return icon.resize((size, size), Image.LANCZOS).convert('RGB')


def rounded(icon, size):
    big = size * 4
    m = Image.new('L', (big, big), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, big - 1, big - 1), radius=int(big * CORNER), fill=255)
    out = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    out.paste(square(icon, size), (0, 0), m.resize((size, size), Image.LANCZOS))
    return out


def adaptive_foreground(size):
    out = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    n = round(size * ADAPTIVE_VIEW)
    off = (size - n) // 2
    out.alpha_composite(mark(DRAW).resize((n, n), Image.LANCZOS), (off, off))
    return out


def adaptive_background(size):
    # the gold gradient spans the visible 72 dp, as on the icon; a full-layer gold behind it fills
    # the margin, seen only in the launcher's parallax wobble
    out = gold(size)
    n = round(size * ADAPTIVE_VIEW)
    off = (size - n) // 2
    out.paste(gold(n), (off, off))
    return out


def save(img, *path):
    full = os.path.join(*path)
    img.save(full, optimize=True)
    print(os.path.relpath(full, ROOT), img.size[0])


def main():
    icon = full_icon()

    icon_dir = os.path.join(ROOT, 'assets', 'icon')
    save(rounded(icon, 1024), icon_dir, 'app_icon_1024.png')
    save(rounded(icon, 256), icon_dir, 'app_icon_256.png')
    save(adaptive_foreground(1024), icon_dir, 'adaptive_foreground_1024.png')
    # Play wants a 32-bit PNG (with alpha), 512 px, up to 1 MB
    save(square(icon, 512).convert('RGBA'), icon_dir, 'play_store_512.png')
    save(square(icon, 512).convert('RGBA'), ROOT, 'store_listing', 'app_icon_512.png')

    for folder, dp in (('mdpi', 1), ('hdpi', 1.5), ('xhdpi', 2), ('xxhdpi', 3), ('xxxhdpi', 4)):
        save(rounded(icon, round(48 * dp)), RES, 'mipmap-' + folder, 'ic_launcher.png')
        save(adaptive_foreground(round(108 * dp)), RES, 'mipmap-' + folder, 'ic_launcher_foreground.png')
        save(adaptive_background(round(108 * dp)), RES, 'mipmap-' + folder, 'ic_launcher_background.png')

    for name in sorted(os.listdir(IOS)):
        if name.endswith('.png'):
            size = Image.open(os.path.join(IOS, name)).size[0]
            save(square(icon, size), IOS, name)

    for folder, dp in (('mdpi', 1), ('hdpi', 1.5), ('xhdpi', 2), ('xxhdpi', 3), ('xxxhdpi', 4)):
        save(rounded(icon, round(SPLASH_DP * dp)), RES, 'drawable-' + folder, 'splash_logo.png')
    launch = os.path.join(ROOT, 'ios', 'Runner', 'Assets.xcassets', 'LaunchImage.imageset')
    for scale, suffix in ((1, ''), (2, '@2x'), (3, '@3x')):
        save(rounded(icon, SPLASH_DP * scale), launch, 'LaunchImage' + suffix + '.png')


if __name__ == '__main__':
    main()
