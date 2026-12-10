$ErrorActionPreference = 'Stop'
$H = Split-Path -Parent $MyInvocation.MyCommand.Path

$s = [System.IO.File]::ReadAllText((Join-Path $H 'template.html'), [System.Text.Encoding]::UTF8)
$s = $s.Replace("`r`n", "`n")
$searchSym = '<symbol id="i-search"'
$imgSym = '<symbol id="i-image" viewBox="0 0 24 24"><rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="9" cy="10" r="2"/><path d="M21 17l-5-5-9 8"/></symbol>' + "`n" + $searchSym
$idx = $s.IndexOf($searchSym)
if ($idx -ge 0) {
    $s = $s.Substring(0, $idx) + $imgSym + $s.Substring($idx + $searchSym.Length)
}

$d = [System.IO.File]::ReadAllText((Join-Path $H 'products.json'), [System.Text.Encoding]::UTF8) | ConvertFrom-Json
$CATS = [System.Collections.ArrayList]@(
    "Ward Equipment","General Medical Equipment","Maternity & Gynecology","Surgical & Theatre",
    "Surgical Instrument","Radiology & Imaging","Laboratory & Diagnostics","Ophthalmology",
    "Dental & ENT","Apparel & Linens","Consumables & Supplies","Physiotherapy",
    "Models & Charts","Laboratory Glassware","Reagents and Chemicals"
)
foreach ($item in $d) {
    if (-not $CATS.Contains($item.c)) { [void]$CATS.Add($item.c) }
}

function ConvertTo-AsciiJsonString([string]$val) {
    if ($null -eq $val) { return '""' }
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('"')
    for ($i = 0; $i -lt $val.Length; $i++) {
        $ch = $val[$i]
        $code = [int]$ch
        switch ($ch) {
            '"'  { [void]$sb.Append('\"') }
            '\'  { [void]$sb.Append('\\') }
            "`b" { [void]$sb.Append('\b') }
            "`f" { [void]$sb.Append('\f') }
            "`n" { [void]$sb.Append('\n') }
            "`r" { [void]$sb.Append('\r') }
            "`t" { [void]$sb.Append('\t') }
            default {
                if ($code -lt 32 -or $code -ge 128) {
                    [void]$sb.Append(('\u{0:x4}' -f $code))
                } else {
                    [void]$sb.Append($ch)
                }
            }
        }
    }
    [void]$sb.Append('"')
    return $sb.ToString()
}

$catsJson = '[' + (($CATS | ForEach-Object { ConvertTo-AsciiJsonString $_ }) -join ',') + ']'
$rows = foreach ($item in $d) {
    $parts = @(
        [string][int]$item.id,
        [string]$CATS.IndexOf($item.c),
        (ConvertTo-AsciiJsonString $item.n),
        (ConvertTo-AsciiJsonString $item.d),
        [string][int]$item.p
    )
    if ($item.photo -and $item.photo.Trim() -ne '') {
        $parts += (ConvertTo-AsciiJsonString $item.photo)
    }
    '[' + ($parts -join ',') + ']'
}
$dataJson = '[' + ($rows -join ',') + ']'

$logoBytes = [System.IO.File]::ReadAllBytes((Join-Path $H 'logo.webp'))
$logo = 'data:image/webp;base64,' + [Convert]::ToBase64String($logoBytes)

$s = $s.Replace('__CATS__', $catsJson).Replace('__DATA__', $dataJson).Replace('__LOGO__', $logo)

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

$outPath = Join-Path (Split-Path -Parent $H) 'index.html'
[System.IO.File]::WriteAllText($outPath, $site, [System.Text.Encoding]::ASCII)
Write-Host "Built $outPath ($($site.Length) bytes, pure ASCII)"
