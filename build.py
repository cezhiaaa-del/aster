import os, re
os.chdir('/sdcard/Download/aster')
src = 'www'
h = open(f'{src}/index.html', encoding='utf-8').read()
refs = re.findall(r'<script src="([^"]+)"', h) + re.findall(r'<link[^>]+href="([^"]+\.css)"', h)
for f in refs:
    p = os.path.join(src, f)
    assert os.path.exists(p), 'MISSING ASSET: ' + f
print('refs ok:', len(refs), refs)
