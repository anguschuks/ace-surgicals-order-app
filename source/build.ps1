$ErrorActionPreference = 'Stop'
$H = Split-Path -Parent $MyInvocation.MyCommand.Path
$ROOT = Split-Path -Parent $H


# Built-in copy of the price list = source\catalog.json (a snapshot of what ACE Quote Desk publishes).
# Run with -Refresh to download the live list into catalog.json first.
$CatalogUrl = 'https://firestore.googleapis.com/v1/projects/ace-quote-desk-ng/databases/(default)/documents/catalog/public'
$catPath = Join-Path $H 'catalog.json'
if ($args -contains '-Refresh') {
    $doc = Invoke-RestMethod -Uri $CatalogUrl -UseBasicParsing
    [System.IO.File]::WriteAllText($catPath, $doc.fields.json.stringValue, (New-Object System.Text.UTF8Encoding($false)))
}
$catalogText = [System.IO.File]::ReadAllText($catPath, [System.Text.Encoding]::UTF8).Trim()
$photosText = [System.IO.File]::ReadAllText((Join-Path $H 'photos.json'), [System.Text.Encoding]::UTF8).Trim()
$count = ([regex]::Matches($catalogText, '\[\d+,\d+,')).Count

$s = [System.IO.File]::ReadAllText((Join-Path $H 'template.html'), [System.Text.Encoding]::UTF8)
$s = $s.Replace("`r`n", "`n")
$searchSym = '<symbol id="i-search"'
$imgSym = '<symbol id="i-image" viewBox="0 0 24 24"><rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="9" cy="10" r="2"/><path d="M21 17l-5-5-9 8"/></symbol>' + "`n" + $searchSym
$idx = $s.IndexOf($searchSym)
if ($idx -ge 0) {
    $s = $s.Substring(0, $idx) + $imgSym + $s.Substring($idx + $searchSym.Length)
}

$logoJpg = Join-Path $H 'logo.jpg'
$logoWebp = Join-Path $H 'logo.webp'
if (Test-Path $logoJpg) {
    $logo = 'data:image/jpeg;base64,' + [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($logoJpg))
} else {
    $logo = 'data:image/webp;base64,' + [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($logoWebp))
}

$s = $s.Replace('__CATALOG__', $catalogText).Replace('__PHOTOS__', $photosText).Replace('__LOGO__', $logo)

function Escape-Js([string]$t) {
    $sb = New-Object System.Text.StringBuilder($t.Length + 256)
    for ($i = 0; $i -lt $t.Length; $i++) {
        $code = [int]$t[$i]
        if ($code -lt 128) { [void]$sb.Append($t[$i]) }
        else { [void]$sb.Append(('\u{0:x4}' -f $code)) }
    }
    return $sb.ToString()
}
function Escape-Html([string]$t) {
    $sb = New-Object System.Text.StringBuilder($t.Length + 256)
    for ($i = 0; $i -lt $t.Length; $i++) {
        $code = [int]$t[$i]
        if ($code -lt 128) { [void]$sb.Append($t[$i]) }
        else { [void]$sb.Append(('&#x{0:x};' -f $code)) }
    }
    return $sb.ToString()
}

$rx = [regex]::new('(<script>)(.*?)(</script>)|(<style>)(.*?)(</style>)', [System.Text.RegularExpressions.RegexOptions]::Singleline)
$out = New-Object System.Text.StringBuilder($s.Length + 1024)
$pos = 0
foreach ($m in $rx.Matches($s)) {
    [void]$out.Append((Escape-Html $s.Substring($pos, $m.Index - $pos)))
    if ($m.Groups[1].Success) {
        [void]$out.Append('<script>' + (Escape-Js $m.Groups[2].Value) + '</script>')
    } else {
        $css = $m.Groups[5].Value
        $cssNoComments = [regex]::Replace($css, '/\*.*?\*/', '', [System.Text.RegularExpressions.RegexOptions]::Singleline)
        if ($cssNoComments -match '[^\x00-\x7f]') { throw 'non-ascii css' }
        [void]$out.Append('<style>' + [regex]::Replace($css, '[^\x00-\x7f]', '-') + '</style>')
    }
    $pos = $m.Index + $m.Length
}
[void]$out.Append((Escape-Html $s.Substring($pos)))
$page = $out.ToString()
if ($page -match '[^\x00-\x7f]') { throw 'non-ascii output' }

$head = "<!doctype html>`n<html lang=`"en`">`n<head>`n<meta charset=`"utf-8`">`n<meta name=`"viewport`" content=`"width=device-width,initial-scale=1,viewport-fit=cover`">`n"
$svgIdx = $page.IndexOf('<svg width="0"')
$site = $head + $page.Substring(0, $svgIdx) +
    "<style>:root{padding-top:env(safe-area-inset-top,0px);padding-bottom:env(safe-area-inset-bottom,0px)}body{margin:0}img{max-width:100%}[hidden]{display:none!important}</style>`n</head>`n<body>`n" +
    $page.Substring($svgIdx) + "`n</body>`n</html>`n"

$outPath = Join-Path $ROOT 'index.html'
[System.IO.File]::WriteAllText($outPath, $site, [System.Text.Encoding]::ASCII)
Write-Host "Built $outPath ($($site.Length) bytes, $count items, pure ASCII)"
