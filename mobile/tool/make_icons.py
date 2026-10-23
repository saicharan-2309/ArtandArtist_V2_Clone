"""Makes the Android app icons from the brand logo.

Run from mobile/:  python tool/make_icons.py [logo.png]

Writes the launcher icon (legacy and adaptive), the white notification
icon, and a 512 px Play Store icon to build/store_icon.png. The logo we
have is 71 x 80, so it's enlarged smoothly; pass a larger original (a
1024 px PNG, ideally exported from the vector) for crisp icons.
"""
import os
import sys

from PIL import Image, ImageFilter

RES = 'android/app/src/main/res'
src = sys.argv[1] if len(sys.argv) > 1 else 'assets/images/brand/logo.png'
logo = Image.open(src).convert('RGBA')


def enlarge(im, box):
    """[im] fitted into a [box] square, enlarged in steps and re-sharpened
    so the edges stay clean."""
    w, h = im.size
    scale = box / max(w, h)
    out = im
    while out.width * 2 <= w * scale:
        out = out.resize((out.width * 2, out.height * 2), Image.LANCZOS)
    out = out.resize((round(w * scale), round(h * scale)), Image.LANCZOS)
    r, g, b, a = out.split()
    # Firm up the alpha edge the enlarging softened.
    a = a.filter(ImageFilter.UnsharpMask(radius=2, percent=160, threshold=2))
    return Image.merge('RGBA', (r, g, b, a))


def on_canvas(size, logo_share, background=None):
    canvas = Image.new('RGBA', (size, size), background or (0, 0, 0, 0))
    mark = enlarge(logo, round(size * logo_share))
    canvas.alpha_composite(mark, ((size - mark.width) // 2, (size - mark.height) // 2))
    return canvas


def write(path, im):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.save(path, optimize=True)


densities = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}
for name, d in densities.items():
    # Legacy square icon, white with the logo.
    write(f'{RES}/mipmap-{name}/ic_launcher.png',
          on_canvas(round(48 * d), 0.62, (255, 255, 255, 255)))
    # Adaptive foreground: 108 dp, the logo within the 66 dp safe zone.
    write(f'{RES}/mipmap-{name}/ic_launcher_foreground.png',
          on_canvas(round(108 * d), 0.42))
    # Notification icon: Android shows only its shape, in white.
    mark = on_canvas(round(24 * d), 0.84)
    white = Image.new('RGBA', mark.size, (255, 255, 255, 0))
    white.putalpha(mark.getchannel('A'))
    write(f'{RES}/drawable-{name}/ic_notification.png', white)

os.makedirs(f'{RES}/mipmap-anydpi-v26', exist_ok=True)
with open(f'{RES}/mipmap-anydpi-v26/ic_launcher.xml', 'w') as f:
    f.write('''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
    <monochrome android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
''')
with open(f'{RES}/values/ic_launcher_background.xml', 'w') as f:
    f.write('''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#FFFFFF</color>
    <!-- Tint of the notification icon. -->
    <color name="notification_accent">#0B1B24</color>
</resources>
''')
os.makedirs('build', exist_ok=True)
write('build/store_icon.png', on_canvas(512, 0.62, (255, 255, 255, 255)).convert('RGB'))
print('icons written')
