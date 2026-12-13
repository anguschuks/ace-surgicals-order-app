import os, json, base64, re, struct, zipfile
import xml.etree.ElementTree as ET

H = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(H)
NS = '{http://schemas.openxmlformats.org/spreadsheetml/2006/main}'

def parse_price(v):
    s = re.sub(r'[^0-9.]', '', str(v or ''))
    return round(float(s)) if s else 0

def col_index(ref):
    letters = ''.join(ch for ch in ref if ch.isalpha()).upper()
    n = 0
    for ch in letters:
        n = n * 26 + (ord(ch) - 64)
    return n - 1

def read_xlsx(path):
    with zipfile.ZipFile(path, 'r') as z:
        shared = []
        if 'xl/sharedStrings.xml' in z.namelist():
            root = ET.fromstring(z.read('xl/sharedStrings.xml'))
            for si in root.findall(NS + 'si'):
                shared.append(''.join(t.text or '' for t in si.iter(NS + 't')))
        sheet = ET.fromstring(z.read('xl/worksheets/sheet1.xml'))
    rows = []
    for row in sheet.findall(f'.//{NS}sheetData/{NS}row'):
        vals = {}
        for c in row.findall(NS + 'c'):
            idx = col_index(c.attrib.get('r', 'A1'))
            t = c.attrib.get('t', '')
            if t == 'inlineStr':
                val = ''.join(el.text or '' for el in c.iter(NS + 't'))
            elif t == 's':
                v = c.find(NS + 'v')
                val = shared[int(v.text)] if v is not None and v.text is not None else ''
            else:
                v = c.find(NS + 'v')
                val = v.text if v is not None and v.text is not None else ''
            vals[idx] = val.strip()
        if vals:
            rows.append(vals)
    if len(rows) < 2:
        return None
    header = {k: v.lower() for k, v in rows[0].items()}
    def find_col(prefix):
        for k, v in header.items():
            if v.startswith(prefix):
                return k
        return -1
    ci = {k: find_col(p) for k, p in [('no','no'),('c','category'),('n','product'),('d','description'),('p','price'),('ph','photo'),('sh','show')]}
    if ci['no'] < 0 or ci['n'] < 0 or ci['p'] < 0:
        return None
    out = []
    for r in rows[1:]:
        g = lambda k: r.get(ci[k], '').strip() if ci[k] >= 0 else ''
        try:
            pid = int(float(g('no')))
        except ValueError:
            continue
        name = g('n')
        price = parse_price(g('p'))
        if not pid or not name or not price:
            continue
        if re.match(r'^(no|n|hide|hidden|false|0)$', g('sh'), re.I):
            continue
        item = {'id': pid, 'c': g('c') or 'Other Items', 'n': name, 'd': g('d'), 'p': price}
        if g('ph'):
            item['photo'] = g('ph')
        out.append(item)
    return out or None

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
data = cat['items']
d = data
try:
    list_date = datetime.datetime.fromisoformat(cat['updated'].replace('Z', '+00:00')).strftime('%d/%m/%Y')
except Exception:
    list_date = datetime.date.today().strftime('%d/%m/%Y')

s = open(os.path.join(H, 'template.html'), encoding='utf-8').read()
s = s.replace('<symbol id="i-search"', '<symbol id="i-image" viewBox="0 0 24 24"><rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="9" cy="10" r="2"/><path d="M21 17l-5-5-9 8"/></symbol>\n<symbol id="i-search"', 1)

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
