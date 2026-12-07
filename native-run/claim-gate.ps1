param([Parameter(Mandatory=$true)][string[]]$Files)
# l437 (Main, 4:22 PM): a verdict line must never report a number from a source that never counted it. The l437 journeys block made two pixel
# claims and named no counter, so its verdict would have printed pixel_claims=0 pixel_refused=0 whatever it measured. This gate runs before any
# app launch: every file that reads pixels to decide a check must reference both counters, and a file that does not fails the run by name.
# A file that only saves a picture and measures nothing has no claim to count, and is printed as such rather than silently skipped.
$ErrorActionPreference='Stop'
$measure='GetPixel|InkExtent|Read-PngRows|JnInkAt'
$ok=@(); $skipped=@(); $bad=@()
foreach($f in $Files){
  $f=[string]$f
  if(-not (Test-Path $f)){ $bad+=("$f (the file does not exist)"); continue }
  $t=Get-Content -Raw $f
  if($t -notmatch $measure){ $skipped+=$f; continue }
  $hasC=($t -match '(?i)pixel_?claims'); $hasR=($t -match '(?i)pixel_?refused')
  if($hasC -and $hasR){ $ok+=$f; continue }
  $miss=@(); if(-not $hasC){ $miss+='pixel_claims' }; if(-not $hasR){ $miss+='pixel_refused' }
  $bad+=("{0} (reads pixels, does not reference {1})" -f $f, ($miss -join ' or ')) }
"CLAIM GATE: $($ok.Count) file(s) read pixels and count both their claims and their refusals: [$($ok -join ', ')]"
"CLAIM GATE: $($skipped.Count) file(s) take no pixel measurement, so they have no claim to count: [$($skipped -join ', ')]"
if($bad.Count -gt 0){
  foreach($b in $bad){ "CLAIM GATE: FAIL $b" }
  "CLAIM GATE: FAILED, $($bad.Count) file(s) read pixels without counting what they measure; no step was run"
  exit 1 }
"CLAIM GATE: PASSED every file that reads pixels counts its claims and its refusals"
