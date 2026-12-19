# l513t (Main, 10:20): a pharmacist who double-launches the app, or launches it while the last window is closing, must not meet an unexpected-error dialog.
# l513u (Main, 10:43): the second copy gets a deadline of a few seconds and its exit code is recorded, because a copy that lingers is a failure even if it
# eventually dies. The second process says, from itself, which branch it took, and this driver reads that trace and asserts it says the lock was taken.
# A crash written by the second process is a failure. The database is read the way a backup tool reads it: an exclusive open cannot succeed while a copy
# holds the till open, so the earlier exclusive check could only ever fail and proved nothing about the second copy.
param(
  [Parameter(Mandatory=$true)][string]$Exe,
  [Parameter(Mandatory=$true)][string]$OutDir
)
$ErrorActionPreference='Continue'
. "$PSScriptRoot/lib.ps1"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
function Say($m){
  # l513am (Main, 13:31): a logging helper that writes into the pipeline makes every function that logs and returns a value return its log lines as well.
  Lib-Say $OutDir $m | Out-Null
  Write-Host $m
}
$fails=0
$deadlineSeconds = 5

# The product writes both traces into %TEMP%. They are cleared first so nothing from an earlier launch can answer for this one.
$trace = Join-Path $env:TEMP 'OneForAllGood-single-instance.log'
$crash = Join-Path $env:TEMP 'OneForAllGood-crash.log'
foreach($f in @($trace,$crash)){
  try{ if(Test-Path $f){ Remove-Item $f -Force } }
  catch{ Say ("FAIL an old product trace could not be cleared, so this proof would be poisoned: " + $f + " - " + $_.Exception.Message); $fails++ }
}

$till = Lib-StartTill $Exe $OutDir
if(-not $till){ Say 'RESULT second-launch fails=1'; exit 1 }
$p = $till.Proc
Say 'PASS the first copy is running'

# the second copy, launched exactly as a person would launch it again
$env:POS_UI_STATE=Join-Path $OutDir 'state-second.json'
$second = Start-Process -FilePath $Exe -PassThru
$secondId = $second.Id
Say ("INFO the second copy is pid " + $secondId)
$exited = $second.WaitForExit($deadlineSeconds*1000)
if(-not $exited){
  Say ("FAIL the second copy is still running " + $deadlineSeconds + " seconds after it was launched")
  $fails++
  try{ $second.Kill($true) }catch{ Say ("WARN the lingering second copy could not be killed: " + $_.Exception.Message) }
  $second.WaitForExit(10000) | Out-Null
}else{ Say ("PASS the second copy left within " + $deadlineSeconds + " seconds") }

$code = $null
try{
  $second.Refresh()
  if($second.HasExited){ $code = $second.ExitCode }
}catch{ Say ("FAIL the second copy's exit code could not be read: " + $_.Exception.Message); $fails++ }
if($null -eq $code){ Say 'FAIL the second copy left no exit code behind'; $fails++ }
else{
  Say ("INFO the second copy left with exit code " + $code)
  if($code -ne 0){ Say ("FAIL the second copy left with exit code " + $code + " instead of 0"); $fails++ }
  else{ Say 'PASS the second copy left with exit code 0' }
}

# what the second process itself said it did
$mine = @()
if(Test-Path $trace){
  $traceCopy = Join-Path $OutDir 'second-launch-single-instance.log'
  Copy-Item $trace $traceCopy -Force
  Say ("COPIED second-launch-single-instance.log (" + (Get-Item $traceCopy).Length + " bytes)")
  $mine = @(Get-Content $trace | Where-Object { $_ -match ("pid=" + $secondId + "( |$)") })
}else{ Say ("FAIL the product wrote no single-instance trace at " + $trace); $fails++ }
if($mine.Count -eq 0){ Say ("FAIL the second copy said nothing about the branch it took (pid " + $secondId + ")"); $fails++ }
else{
  foreach($l in $mine){ Say ("TRACE " + $l) }
  if(@($mine | Where-Object { $_ -match "the lock '.*' is taken" }).Count -eq 0){ Say 'FAIL the second copy did not say it found the lock taken'; $fails++ }
  else{ Say 'PASS the second copy said the lock was taken, so it took the second-launch branch and not the first-copy path' }
  if(@($mine | Where-Object { $_ -match 'brought the running window forward|no window answered' }).Count -eq 0){ Say 'FAIL the second copy did not say what the forward request did'; $fails++ }
  else{ Say 'PASS the second copy said what the forward request did' }
  if(@($mine | Where-Object { $_ -match 'leaving with exit code 0|closes itself' }).Count -eq 0){ Say 'FAIL the second copy did not say how it left'; $fails++ }
  else{ Say 'PASS the second copy said how it left' }
}

# a crash written by the second copy is a failure, whatever the exit code says
if(Test-Path $crash){
  $crashCopy = Join-Path $OutDir 'second-launch-crash.log'
  Copy-Item $crash $crashCopy -Force
  Say ("COPIED second-launch-crash.log (" + (Get-Item $crashCopy).Length + " bytes)")
  $badCrash = @(Get-Content $crash | Where-Object { $_ -match ("pid=" + $secondId + "( |$)") })
  if($badCrash.Count -gt 0){ Say ("FAIL the second copy wrote a crash: " + ($badCrash -join ' ; ')); $fails++ }
  else{ Say 'PASS the second copy wrote no crash' }
}else{ Say 'PASS the second copy wrote no crash (there is no crash log)' }

# a dialog saying the program is already open is acceptable; an unexpected-error dialog is not
$rootEl=[System.Windows.Automation.AutomationElement]::RootElement
$dialogs=@()
foreach($w in @($rootEl.FindAll($TS::Children,[System.Windows.Automation.Condition]::TrueCondition))){
  try{ if($w.Current.ProcessId -eq $p.Id -or $w.Current.ProcessId -eq $secondId){ $dialogs += ($w.Current.Name + '|' + $w.Current.ClassName) } }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
}
Say ("INFO windows belonging to the app: " + ($dialogs -join ' ; '))
$bad = @($dialogs | Where-Object { $_ -match 'error|خطأ|Unexpected' })
if($bad.Count -gt 0){ Say ("FAIL an unexpected-error window appeared: " + ($bad -join ' ; ')); $fails++ }
else{ Say 'PASS no unexpected-error window appeared' }

$p.Refresh()
if($p.HasExited){ Say 'FAIL the first copy died when the second one started'; $fails++ }
else{ Say 'PASS the first copy is still running' }

Lib-Shot $p $OutDir 'second-launch-01-first-still-up'

# the file is still readable the way a backup tool reads it, which is the only read a running till can allow
try{
  $db = Lib-TrialDbPath
  $fs = [System.IO.File]::Open($db,'Open','Read',[System.IO.FileShare]'ReadWrite'); $fs.Close()
  Say 'PASS the trial database can still be read while the first copy runs'
}catch{ Say ("FAIL the trial database cannot be read while the first copy runs: " + $_.Exception.Message); $fails++ }

if(-not (Lib-StopTill $p $OutDir)){ Say 'FAIL the trial database was still held after this driver finished'; $fails++ }
Say "RESULT second-launch fails=$fails"
exit $fails
