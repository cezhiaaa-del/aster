import os, re, sys

proj = sys.argv[1]
android = os.path.join(proj, 'android')
APP_ID = 'com.aster.app'

cands = [os.path.join(android, 'app', 'build.gradle.kts'),
         os.path.join(android, 'app', 'build.gradle')]
for p in cands:
    if not os.path.exists(p):
        continue
    kts = p.endswith('.kts')
    eq = ' = ' if kts else ' '
    s = open(p, encoding='utf-8').read()
    s = re.sub(r'applicationId\s*=?\s*"[^"]*"', 'applicationId%s"%s"' % (eq, APP_ID), s)
    # 注意：namespace 保持 flutter create 生成的 com.aster.aster，
    # 这样 AndroidManifest 里的 ".MainActivity" 才能解析到 com.aster.aster.MainActivity。
    if 'pinned-debug.keystore' not in s:
        if kts:
            block = '''
    signingConfigs {
        getByName("debug") {
            storeFile = file("pinned-debug.keystore")
            storePassword = "android"
            keyAlias = "androiddebugkey"
            keyPassword = "android"
        }
    }
'''
        else:
            block = '''
    signingConfigs {
        debug {
            storeFile file("pinned-debug.keystore")
            storePassword "android"
            keyAlias "androiddebugkey"
            keyPassword "android"
        }
    }
'''
        m = re.search(r'android\s*\{', s)
        if not m:
            raise SystemExit('android block not found in ' + p)
        s = s[:m.end()] + block + s[m.end():]
    open(p, 'w', encoding='utf-8').write(s)
    print('patched', p)
    break

manifest = os.path.join(android, 'app', 'src', 'main', 'AndroidManifest.xml')
s = open(manifest, encoding='utf-8').read()
s = re.sub(r'android:label="[^"]*"', 'android:label="Aster"', s)
if 'android.permission.INTERNET' not in s:
    s = s.replace('<application',
                  '    <uses-permission android:name="android.permission.INTERNET" />\n    <application',
                  1)
if 'android.permission.READ_MEDIA_IMAGES' not in s:
    s = s.replace('<application',
                  '    <uses-permission android:name="android.permission.READ_MEDIA_IMAGES" />\n    <application',
                  1)
open(manifest, 'w', encoding='utf-8').write(s)
print('patched manifest')

# ---------- 应用图标 ----------
from PIL import Image

res = os.path.join(android, 'app', 'src', 'main', 'res')
icon_dir = os.path.join(proj, 'app_assets')
icon_only = Image.open(os.path.join(icon_dir, 'icon-only.png')).convert('RGBA')
icon_fg = Image.open(os.path.join(icon_dir, 'icon-foreground.png')).convert('RGBA')
icon_bg = Image.open(os.path.join(icon_dir, 'icon-background.png')).convert('RGB')

legacy = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}
adaptive = {'mdpi': 108, 'hdpi': 162, 'xhdpi': 216, 'xxhdpi': 324, 'xxxhdpi': 432}

for dens, sz in legacy.items():
    d = os.path.join(res, 'mipmap-' + dens)
    os.makedirs(d, exist_ok=True)
    ic = icon_only.resize((sz, sz), Image.LANCZOS)
    ic.save(os.path.join(d, 'ic_launcher.png'))
    ic.save(os.path.join(d, 'ic_launcher_round.png'))

for dens, sz in adaptive.items():
    d = os.path.join(res, 'mipmap-' + dens)
    os.makedirs(d, exist_ok=True)
    icon_bg.resize((sz, sz), Image.LANCZOS).save(os.path.join(d, 'ic_launcher_background.png'))
    icon_fg.resize((sz, sz), Image.LANCZOS).save(os.path.join(d, 'ic_launcher_foreground.png'))

anydpi = os.path.join(res, 'mipmap-anydpi-v26')
os.makedirs(anydpi, exist_ok=True)
adaptive_xml = (
    '<?xml version="1.0" encoding="utf-8"?>\n'
    '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
    '    <background android:drawable="@mipmap/ic_launcher_background" />\n'
    '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
    '</adaptive-icon>\n')
open(os.path.join(anydpi, 'ic_launcher.xml'), 'w', encoding='utf-8').write(adaptive_xml)
open(os.path.join(anydpi, 'ic_launcher_round.xml'), 'w', encoding='utf-8').write(adaptive_xml)
print('icons patched')

# ---------- 去掉启动放大图标：纯色 #f6f4f1 启动页 ----------
SPLASH_BG = '#f6f4f1'
for sub in ('drawable', 'drawable-v21'):
    d = os.path.join(res, sub)
    os.makedirs(d, exist_ok=True)
    open(os.path.join(d, 'launch_background.xml'), 'w', encoding='utf-8').write(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<layer-list xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <item android:drawable="@color/splash_bg" />\n'
        '</layer-list>\n')

open(os.path.join(res, 'drawable', 'splash_blank.xml'), 'w', encoding='utf-8').write(
    '<shape xmlns:android="http://schemas.android.com/apk/res/android">'
    '<size android:width="1dp" android:height="1dp"/>'
    '<solid android:color="@android:color/transparent"/>'
    '</shape>')

vals = os.path.join(res, 'values')
os.makedirs(vals, exist_ok=True)
open(os.path.join(vals, 'colors.xml'), 'w', encoding='utf-8').write(
    '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
    '    <color name="splash_bg">%s</color>\n</resources>\n' % SPLASH_BG)

base_styles = (
    '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
    '    <style name="LaunchTheme" parent="@android:style/Theme.Light.NoTitleBar">\n'
    '        <item name="android:windowBackground">@drawable/launch_background</item>\n'
    '    </style>\n'
    '    <style name="NormalTheme" parent="@android:style/Theme.Light.NoTitleBar">\n'
    '        <item name="android:windowBackground">@color/splash_bg</item>\n'
    '    </style>\n</resources>\n')
v31_styles = (
    '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
    '    <style name="LaunchTheme" parent="@android:style/Theme.Light.NoTitleBar">\n'
    '        <item name="android:windowBackground">@drawable/launch_background</item>\n'
    '        <item name="android:windowSplashScreenBackground">@color/splash_bg</item>\n'
    '        <item name="android:windowSplashScreenAnimatedIcon">@drawable/splash_blank</item>\n'
    '    </style>\n'
    '    <style name="NormalTheme" parent="@android:style/Theme.Light.NoTitleBar">\n'
    '        <item name="android:windowBackground">@color/splash_bg</item>\n'
    '    </style>\n</resources>\n')

for sub in ('values', 'values-night'):
    d = os.path.join(res, sub)
    os.makedirs(d, exist_ok=True)
    open(os.path.join(d, 'styles.xml'), 'w', encoding='utf-8').write(base_styles)

d31 = os.path.join(res, 'values-v31')
os.makedirs(d31, exist_ok=True)
open(os.path.join(d31, 'styles.xml'), 'w', encoding='utf-8').write(v31_styles)
d31n = os.path.join(res, 'values-night-v31')
os.makedirs(d31n, exist_ok=True)
open(os.path.join(d31n, 'styles.xml'), 'w', encoding='utf-8').write(v31_styles)
print('splash patched')