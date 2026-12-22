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
