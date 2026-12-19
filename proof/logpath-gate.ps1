# l513r (Main, 10:05): a literal file name repeated in a driver and in a guard failed three times in one hour, each time turning a passed proof into a red
# step. This gate reads the workflows and refuses any line that names a .log file except the one place the path is decided, so the next disagreement fails
# here, before a dispatch, instead of after a run.
param([string]$Root = '.')
$bad = @()
# Only the workflows that actually run these drivers are in scope: another pipeline that names its own log once, in its own single step, is not this fault.
Get-ChildItem (Join-Path $Root '.github/workflows/*.yml') | Where-Object { (Get-Content $_.FullName -Raw) -match './proof/' } | ForEach-Object {
  $file = $_.Name
  $n = 0
  foreach ($line in Get-Content $_.FullName) {
    $n++
    if ($line -notmatch '\.log') { continue }
    if ($line.TrimStart().StartsWith('#')) { continue }
    if ($line -match 'POS_DRIVER_LOG\s*=\s*Join-Path') { continue }
    $bad += ("{0}:{1}: {2}" -f $file, $n, $line.Trim())
  }
}
if ($bad.Count -gt 0) {
  $bad | ForEach-Object { Write-Host $_ }
  throw ("a workflow names a log file outside the one place that decides it (" + $bad.Count + " line(s))")
}
# l513u (Main, 10:30): a catch that discards its exception is the same class of fault as a log path in two places - it makes a red step unreadable. This
# half of the gate reads every proof script and refuses one.
$silent = @()
Get-ChildItem (Join-Path $Root 'proof/*.ps1') | ForEach-Object {
  $file = $_.Name
  $n = 0
  foreach ($line in Get-Content $_.FullName) {
    $n++
    if ($line -match 'catch\s*\{\s*\}') { $silent += ("{0}:{1}: {2}" -f $file, $n, $line.Trim()) }
    if ($line -match "catch\s*\{\s*return\s+(\`$null|''|\`$false|-1)\s*\}") { $silent += ("{0}:{1}: {2}" -f $file, $n, $line.Trim()) }
  }
}
if ($silent.Count -gt 0) {
  $silent | ForEach-Object { Write-Host $_ }
  throw ("a proof script swallows an exception (" + $silent.Count + " place(s)): a driver may catch, but it must record the exception's own text")
}
"LOGPATH GATE PASSED: the log path is decided in one place per step, and no catch discards its exception"
