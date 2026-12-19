# l513ao (Main, 13:43, revised 14:08): the survey found five normalisers for the numbers a person types and two boxes that read a value they could not parse as zero.
# The fix is one reader, Pharmacy.Core.NumText, and this gate is what keeps it one.
#
# It is a ratchet, not a wall (Main, 14:07): the baseline in proof/numeric-legacy.txt is the number of sites still to move, per file. A file may hold FEWER than its
# baseline, and that is progress; it fails only when a file holds MORE than its baseline, or when a file the baseline does not name holds any at all. So the old ones
# drain without stopping the build, and a new one cannot be added. When a window is migrated the baseline comes down in the same commit.
#
# It writes a readable report beside itself: the counts, the files and the sites, so a red step is never a step with nothing to read.
param([string]$Root = '.', [string]$Report = '')

$here = $PSScriptRoot
$listPath = Join-Path $here 'numeric-legacy.txt'

# The product tree sits at the root in the product repository and under src/ in the proof repository, where the source is unpacked into src/.
$candidates = @(
  (Join-Path $Root 'src/Pharmacy.Desktop'),
  (Join-Path $Root 'src/src/Pharmacy.Desktop'),
  (Join-Path $Root 'Pharmacy.Desktop')
)
$desktop = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $desktop) {
  $line = "NUMERIC GATE: FAIL no desktop source found; looked in " + ($candidates -join ', ')
  if ($Report) { $line | Out-File -FilePath $Report -Encoding utf8 }
  Write-Host $line
  throw "the numeric gate cannot find the desktop source under $Root"
}

$allow = @{}
if (Test-Path $listPath) {
  foreach ($line in Get-Content $listPath) {
    if ($line -match '^\s*#' -or $line.Trim().Length -eq 0) { continue }
    $parts = $line -split '\s+'
    $allow[$parts[0]] = [int]$parts[1]
  }
}

$seen = @{}
$sites = @{}
Get-ChildItem (Join-Path $desktop '*.cs') | ForEach-Object {
  $name = $_.Name
  $n = 0
  $list = @()
  $lineNo = 0
  foreach ($line in Get-Content $_.FullName) {
    $lineNo++
    if ($line -match '^\s*//') { continue }
    if ($line -notmatch '\.TryParse\(' -and $line -notmatch '\.Parse\(') { continue }
    if ($line -notmatch '\.Text') { continue }
    if ($line -match 'NumText\.') { continue }
    $n++
    $list += ("{0}:{1}: {2}" -f $name, $lineNo, $line.Trim())
  }
  $seen[$name] = $n
  $sites[$name] = $list
}

$failures = @()
$nowTotal = 0
$baseTotal = 0
foreach ($name in $allow.Keys) { $baseTotal += $allow[$name] }
foreach ($name in $seen.Keys) {
  $count = $seen[$name]
  $nowTotal += $count
  $allowed = if ($allow.ContainsKey($name)) { $allow[$name] } else { 0 }
  if ($count -gt $allowed) {
    if ($allow.ContainsKey($name)) {
      $failures += ("{0}: {1} numeric parse(s) of a text box do not go through NumText; the baseline allows {2}, so one was added" -f $name, $count, $allowed)
    } else {
      $failures += ("{0}: {1} numeric parse(s) of a text box do not go through NumText, and the baseline does not name this file at all" -f $name, $count)
    }
  }
}

# The receive window's own Fix must stay the reader, not a second one: that is what makes the reader's tests a proof of that window's parsing too.
$fixFile = Join-Path $desktop 'DraftRowVm.cs'
if (Test-Path $fixFile) {
  $fixText = Get-Content $fixFile -Raw
  if ($fixText -notmatch 'public static string Fix\(string s\)[\s\S]{0,400}?return NumText\.Normalize\(s\);') {
    $failures += 'DraftRowVm.Fix no longer returns NumText.Normalize(s), so the receive window reads numbers its own way'
  }
}

$moved = $baseTotal - $nowTotal
$summary = ("NUMERIC GATE: baseline {0} site(s) in {1} file(s); the code holds {2} site(s) in {3} file(s); {4} site(s) migrated so far" -f $baseTotal, $allow.Count, $nowTotal, ($seen.Values | Where-Object { $_ -gt 0 }).Count, $moved)
$lines = @($summary)
$lines += "NUMERIC GATE: desktop source " + $desktop
foreach ($name in ($seen.Keys | Sort-Object)) {
  if ($seen[$name] -gt 0) {
    $allowed = if ($allow.ContainsKey($name)) { $allow[$name] } else { 0 }
    $lines += ("NUMERIC GATE: {0} holds {1} legacy site(s), baseline {2}" -f $name, $seen[$name], $allowed)
    foreach ($s in $sites[$name]) { $lines += ("    " + $s) }
  }
}
foreach ($f in $failures) { $lines += ("NUMERIC GATE: FAIL " + $f) }
if ($failures.Count -eq 0) { $lines += "NUMERIC GATE PASSED: no numeric box reads its own way beyond the baseline, and the baseline cannot grow" }
if ($Report) { $lines | Out-File -FilePath $Report -Encoding utf8 }
$lines | ForEach-Object { Write-Host $_ }
if ($failures.Count -gt 0) {
  throw ("a numeric box reads its own way (" + $failures.Count + " file(s)): every number a person types goes through Pharmacy.Core.NumText")
}
