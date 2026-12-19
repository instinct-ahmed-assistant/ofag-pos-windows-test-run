# l513ao (Main, 13:43): the survey found five different normalisers for the numbers a person types, and two boxes that read a value they could not parse as zero.
# The fix is one reader, Pharmacy.Core.NumText, and this gate is what keeps it one: a numeric parse of a text box in the desktop that does not go through NumText
# is refused, unless the file is listed in proof/numeric-legacy.txt with the exact number of sites still to move. The list has to shrink to nothing, and an entry
# for a file that no longer holds a legacy site fails, so the list cannot outlive the work.
param([string]$Root = '.')

$desktop = Join-Path $Root 'src/Pharmacy.Desktop'
$listPath = Join-Path $PSScriptRoot 'numeric-legacy.txt'
$allow = @{}
if (Test-Path $listPath) {
  foreach ($line in Get-Content $listPath) {
    if ($line -match '^\s*#' -or $line.Trim().Length -eq 0) { continue }
    $parts = $line -split '\s+'
    $allow[$parts[0]] = [int]$parts[1]
  }
}

$bad = @()
$seen = @{}
Get-ChildItem (Join-Path $desktop '*.cs') | ForEach-Object {
  $name = $_.Name
  $n = 0
  $lineNo = 0
  foreach ($line in Get-Content $_.FullName) {
    $lineNo++
    if ($line -match '^\s*//') { continue }
    if ($line -notmatch '\.TryParse\(' -and $line -notmatch '\.Parse\(') { continue }
    if ($line -notmatch '\.Text') { continue }
    if ($line -match 'NumText\.') { continue }
    $n++
    $bad += ("{0}:{1}: {2}" -f $name, $lineNo, $line.Trim())
  }
  $seen[$name] = $n
}

$failures = @()
# l513ap (Main, 13:43): the receive window's own Fix is the reader, not a second one, so the reader's tests are a proof of that window's parsing too. This
# refuses a Fix that stops delegating to NumText, which is how a second normaliser would come back.
$fixFile = Join-Path $desktop 'DraftRowVm.cs'
if (Test-Path $fixFile) {
  $fixText = Get-Content $fixFile -Raw
  if ($fixText -notmatch 'public static string Fix\(string s\)[\s\S]{0,400}?return NumText\.Normalize\(s\);') {
    $failures += 'DraftRowVm.Fix no longer returns NumText.Normalize(s), so the receive window reads numbers its own way'
  }
}

foreach ($name in $seen.Keys) {
  $count = $seen[$name]
  $allowed = if ($allow.ContainsKey($name)) { $allow[$name] } else { 0 }
  if ($count -gt $allowed) {
    $failures += ("{0}: {1} numeric parse(s) of a text box do not go through NumText, {2} allowed by proof/numeric-legacy.txt" -f $name, $count, $allowed)
  }
  elseif ($count -lt $allowed) {
    $failures += ("{0}: proof/numeric-legacy.txt still allows {1} legacy site(s) and the file now holds {2} - the list has to come down with the work" -f $name, $allowed, $count)
  }
}
foreach ($name in $allow.Keys) {
  if (-not $seen.ContainsKey($name)) {
    $failures += ("{0}: proof/numeric-legacy.txt names this file and it holds no legacy site at all" -f $name)
  }
}

if ($failures.Count -gt 0) {
  $bad | ForEach-Object { Write-Host ("  site " + $_) }
  $failures | ForEach-Object { Write-Host $_ }
  throw ("a numeric box reads its own way (" + $failures.Count + " file(s)): every number a person types goes through Pharmacy.Core.NumText")
}
"NUMERIC GATE PASSED: every numeric box either goes through NumText or is counted in proof/numeric-legacy.txt, and the count matches the code"
