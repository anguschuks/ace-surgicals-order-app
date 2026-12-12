$ErrorActionPreference = 'Stop'
$H = Split-Path -Parent $MyInvocation.MyCommand.Path
$ROOT = Split-Path -Parent $H

Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem

function Get-ColIndex([string]$ref) {
    $letters = ($ref -replace '[^A-Za-z]', '').ToUpper()
    $n = 0
    for ($i = 0; $i -lt $letters.Length; $i++) {
        $n = $n * 26 + ([int][char]$letters[$i] - 64)
    }
    return $n - 1
}

function Parse-Price([string]$v) {
    $clean = ($v -replace '[^0-9.]', '')
    if (-not $clean) { return 0 }
    return [int][Math]::Round([double]$clean)
}

function Read-ProductsXlsx([string]$xlsxPath) {
    $zip = [System.IO.Compression.ZipFile]::OpenRead($xlsxPath)
    try {
        $shared = @()
        $ssEntry = $zip.GetEntry('xl/sharedStrings.xml')
        if ($ssEntry) {
            $sr = New-Object System.IO.StreamReader($ssEntry.Open(), [System.Text.Encoding]::UTF8)
            [xml]$ssXml = $sr.ReadToEnd(); $sr.Close()
            $nsS = New-Object System.Xml.XmlNamespaceManager($ssXml.NameTable)
            $nsS.AddNamespace('s', 'http://schemas.openxmlformats.org/spreadsheetml/2006/main')
            foreach ($si in $ssXml.SelectNodes('//s:si', $nsS)) {
                $shared += (($si.SelectNodes('.//s:t', $nsS) | ForEach-Object { $_.InnerText }) -join '')
            }
        }
        $shEntry = $zip.GetEntry('xl/worksheets/sheet1.xml')
        $sr2 = New-Object System.IO.StreamReader($shEntry.Open(), [System.Text.Encoding]::UTF8)
        [xml]$shXml = $sr2.ReadToEnd(); $sr2.Close()
    } finally {
        $zip.Dispose()
    }

    $ns = New-Object System.Xml.XmlNamespaceManager($shXml.NameTable)
    $ns.AddNamespace('s', 'http://schemas.openxmlformats.org/spreadsheetml/2006/main')
    $xmlRows = $shXml.SelectNodes('//s:sheetData/s:row', $ns)
    if ($xmlRows.Count -lt 2) { return $null }

    $parsedRows = New-Object System.Collections.ArrayList
    foreach ($row in $xmlRows) {
        $vals = @{}
        foreach ($c in $row.SelectNodes('s:c', $ns)) {
            $idx = Get-ColIndex ($c.GetAttribute('r'))
            $t = $c.GetAttribute('t')
            if ($t -eq 'inlineStr') {
                $val = (($c.SelectNodes('.//s:t', $ns) | ForEach-Object { $_.InnerText }) -join '')
            } elseif ($t -eq 's') {
                $vNode = $c.SelectSingleNode('s:v', $ns)
                $val = if ($vNode -and $vNode.InnerText -ne '') { $shared[[int]$vNode.InnerText] } else { '' }
            } else {
                $vNode = $c.SelectSingleNode('s:v', $ns)
                $val = if ($vNode) { $vNode.InnerText } else { '' }
            }
            $vals[$idx] = $val.Trim()
        }
        if ($vals.Count -gt 0) { [void]$parsedRows.Add($vals) }
    }

    $header = $parsedRows[0]
    function Find-Col([string]$prefix) {
        foreach ($k in $header.Keys) {
            if ($header[$k].ToLower().StartsWith($prefix)) { return $k }
        }
        return -1
    }
    $ciNo = Find-Col 'no'; $ciC = Find-Col 'category'; $ciN = Find-Col 'product'
    $ciD = Find-Col 'description'; $ciP = Find-Col 'price'; $ciPh = Find-Col 'photo'; $ciSh = Find-Col 'show'
    if ($ciNo -lt 0 -or $ciN -lt 0 -or $ciP -lt 0) { return $null }

    $items = New-Object System.Collections.ArrayList
    for ($r = 1; $r -lt $parsedRows.Count; $r++) {
        $row = $parsedRows[$r]
        $noStr = if ($row.ContainsKey($ciNo)) { $row[$ciNo] } else { '' }
        $prodId = 0; $tmpD = 0.0
        if (-not [double]::TryParse($noStr, [ref]$tmpD)) { continue }
        $prodId = [int]$tmpD
        $name = if ($row.ContainsKey($ciN)) { $row[$ciN] } else { '' }
        $priceStr = if ($row.ContainsKey($ciP)) { $row[$ciP] } else { '' }
        $price = Parse-Price $priceStr
        $show = if ($ciSh -ge 0 -and $row.ContainsKey($ciSh)) { $row[$ciSh] } else { '' }
        if (-not $prodId -or -not $name -or -not $price) { continue }
        if ($show -match '^(no|n|hide|hidden|false|0)$') { continue }

        $cat = if ($ciC -ge 0 -and $row.ContainsKey($ciC) -and $row[$ciC]) { $row[$ciC] } else { 'Other Items' }
        $desc = if ($ciD -ge 0 -and $row.ContainsKey($ciD)) { $row[$ciD] } else { '' }
        $photo = if ($ciPh -ge 0 -and $row.ContainsKey($ciPh)) { $row[$ciPh] } else { '' }
        $obj = [ordered]@{ id = $prodId; c = $cat; n = $name; d = $desc; p = $price }
        if ($photo) { $obj['photo'] = $photo }
        [void]$items.Add([pscustomobject]$obj)
    }
    return $items
}

$xlsxPath = Join-Path $ROOT 'ACE_Surgicals_Products.xlsx'
$jsonPath = Join-Path $H 'products.json'
if (Test-Path $xlsxPath) {
    $d = Read-ProductsXlsx $xlsxPath
    if ($d -and $d.Count -gt 0) {
        $jsonOut = $d | ConvertTo-Json -Depth 4
        [System.IO.File]::WriteAllText($jsonPath, $jsonOut + "`n", (New-Object System.Text.UTF8Encoding($false)))
    }
} else {
    $d = [System.IO.File]::ReadAllText($jsonPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
}

$s = [System.IO.File]::ReadAllText((Join-Path $H 'template.html'), [System.Text.Encoding]::UTF8)
$s = $s.Replace("`r`n", "`n")
$searchSym = '<symbol id="i-search"'
$imgSym = '<symbol id="i-image" viewBox="0 0 24 24"><rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="9" cy="10" r="2"/><path d="M21 17l-5-5-9 8"/></symbol>' + "`n" + $searchSym
$idx = $s.IndexOf($searchSym)
if ($idx -ge 0) {
    $s = $s.Substring(0, $idx) + $imgSym + $s.Substring($idx + $searchSym.Length)
}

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
    if ($item.PSObject.Properties['photo'] -and $item.photo -and $item.photo.Trim() -ne '') {
        $parts += (ConvertTo-AsciiJsonString $item.photo)
    }
    '[' + ($parts -join ',') + ']'
}
$dataJson = '[' + ($rows -join ',') + ']'

$logoJpg = Join-Path $H 'logo.jpg'
$logoWebp = Join-Path $H 'logo.webp'
if (Test-Path $logoJpg) {
    $logo = 'data:image/jpeg;base64,' + [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($logoJpg))
} else {
    $logo = 'data:image/webp;base64,' + [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($logoWebp))
}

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

$outPath = Join-Path $ROOT 'index.html'
[System.IO.File]::WriteAllText($outPath, $site, [System.Text.Encoding]::ASCII)
Write-Host "Built $outPath ($($site.Length) bytes, $($d.Count) items, pure ASCII)"
