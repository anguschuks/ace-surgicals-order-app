import os, json, base64, re, struct

H = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(H)

# Built-in copy of the price list (used when the live list can't be reached).
# source/catalog.json is a snapshot of what ACE Quote Desk publishes from GOODS PRICE LIST (selling prices only).
# To refresh it: python3 source/build.py --refresh   (downloads the live list first)
import sys, datetime, urllib.request
CATALOG_URL = 'https://firestore.googleapis.com/v1/projects/ace-quote-desk-ng/databases/(default)/documents/catalog/public'
cat_path = os.path.join(H, 'catalog.json')
if '--refresh' in sys.argv:
    doc = json.load(urllib.request.urlopen(CATALOG_URL, timeout=30))
    live = json.loads(doc['fields']['json']['stringValue'])
    with open(cat_path, 'w', encoding='utf-8') as f:
        json.dump(live, f, ensure_ascii=False)
cat = json.load(open(cat_path, encoding='utf-8'))
CATS = cat['cats']
photos = {int(k): v for k, v in json.load(open(os.path.join(H, 'photos.json'), encoding='utf-8')).items()}
d = cat['items']
try:
    list_date = datetime.datetime.fromisoformat(cat['updated'].replace('Z', '+00:00')).strftime('%d/%m/%Y')
except Exception:
    list_date = datetime.date.today().strftime('%d/%m/%Y')

s = open(os.path.join(H, 'template.html'), encoding='utf-8').read()

logo_jpg = os.path.join(H, 'logo.jpg')
logo_webp = os.path.join(H, 'logo.webp')
if os.path.exists(logo_jpg):
    logo = 'data:image/jpeg;base64,' + base64.b64encode(open(logo_jpg, 'rb').read()).decode()
else:
    logo = 'data:image/webp;base64,' + base64.b64encode(open(logo_webp, 'rb').read()).decode()

s = s.replace('__CATALOG__', open(cat_path, encoding='utf-8').read().strip()).replace('__PHOTOS__', open(os.path.join(H, 'photos.json'), encoding='utf-8').read().strip()).replace('__LOGO__', logo)

# make the whole file pure ASCII so no device can mis-read the encoding
def js_esc(t):
    return ''.join(c if ord(c) < 128 else ''.join('\\u%04x' % u for u in struct.unpack('<%dH' % (len(c.encode('utf-16-le')) // 2), c.encode('utf-16-le'))) for c in t)
def html_esc(t):
    return ''.join(c if ord(c) < 128 else '&#x%x;' % ord(c) for c in t)

out = []
pos = 0
for m in re.finditer(r'(<script>)(.*?)(</script>)|(<style>)(.*?)(</style>)', s, re.S):
    out.append(html_esc(s[pos:m.start()]))
    if m.group(1):
        out.append('<script>' + js_esc(m.group(2)) + '</script>')
    else:
        css = m.group(5)
        assert all(ord(c) < 128 for c in re.sub(r'/\*.*?\*/', '', css, flags=re.S)), 'non-ascii css'
        out.append('<style>' + re.sub(r'[^\x00-\x7f]', '-', css) + '</style>')
    pos = m.end()
out.append(html_esc(s[pos:]))
page = ''.join(out)
assert all(ord(c) < 128 for c in page)

head = '<!doctype html>\n<html lang="en">\n<head>\n<meta charset="utf-8">\n<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">\n'
i = page.index('<svg width="0"')
site = head + page[:i] + '<style>:root{padding-top:env(safe-area-inset-top,0px);padding-bottom:env(safe-area-inset-bottom,0px)}body{margin:0}img{max-width:100%}[hidden]{display:none!important}</style>\n</head>\n<body>\n' + page[i:] + '\n</body>\n</html>\n'
out_path = os.path.join(ROOT, 'index.html')
open(out_path, 'w', encoding='ascii').write(site)
print(f'Built {out_path} ({len(site)} bytes, {len(d)} items, pure ASCII)')
