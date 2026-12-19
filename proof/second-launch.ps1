# l513t (Main, 10:20): a pharmacist who double-launches the app, or launches it while the last window is closing, must not meet an unexpected-error dialog.
# This starts one copy, starts a second while the first is running, and asserts that the second leaves quietly, that the first is untouched, and that the
# database is still readable afterwards. The friendly path and the file are both asserted, because "it did not crash" is not the same as "it is fine".
param(
  [Parameter(Mandatory=$true)][string]$Exe,
  [Parameter(Mandatory=$true)][string]$OutDir
)
$ErrorActionPreference='Continue'
. "$PSScriptRoot/lib.ps1"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
function Say($m){ Lib-Say $OutDir $m }
$fails=0

$till = Lib-StartTill $Exe $OutDir
if(-not $till){ Say 'RESULT second-launch fails=1'; exit 1 }
$p = $till.Proc
$win = $till.Win
Say 'PASS the first copy is running'

# the second copy, launched exactly as a person would launch it again
$env:POS_UI_STATE=Join-Path $OutDir 'state-second.json'
$second = Start-Process -FilePath $Exe -PassThru
$exited = $second.WaitForExit(20000)
if(-not $exited){ Say 'FAIL the second copy is still running after 20 seconds'; $fails++ }
else{ Say ("PASS the second copy left quietly (exit " + $second.ExitCode + ")") }

# a dialog saying the program is already open is acceptable; an unexpected-error dialog is not
$rootEl=[System.Windows.Automation.AutomationElement]::RootElement
$dialogs=@()
foreach($w in @($rootEl.FindAll($TS::Children,[System.Windows.Automation.Condition]::TrueCondition))){
  try{ if($w.Current.ProcessId -eq $p.Id -or $w.Current.ProcessId -eq $second.Id){ $dialogs += ($w.Current.Name + '|' + $w.Current.ClassName) } }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
}
Say ("INFO windows belonging to the app: " + ($dialogs -join ' ; '))
$bad = @($dialogs | Where-Object { $_ -match 'error|خطأ|Unexpected' })
if($bad.Count -gt 0){ Say ("FAIL an unexpected-error window appeared: " + ($bad -join ' ; ')); $fails++ }
else{ Say 'PASS no unexpected-error window appeared' }

$p.Refresh()
if($p.HasExited){ Say 'FAIL the first copy died when the second one started'; $fails++ }
else{ Say 'PASS the first copy is still running' }

Lib-Shot $p $OutDir 'second-launch-01-first-still-up'

# the file is still readable and the app still answers after the second launch
try{
  $db = Lib-TrialDbPath
  $fs = [System.IO.File]::Open($db,'Open','ReadWrite','None'); $fs.Close()
  Say 'PASS the trial database is readable after the second launch'
}catch{ Say ("FAIL the trial database is not readable after the second launch: " + $_.Exception.Message); $fails++ }

if(-not (Lib-StopTill $p $OutDir)){ Say 'FAIL the trial database was still held after this driver finished'; $fails++ }
Say "RESULT second-launch fails=$fails"
exit $fails
