# l510zg (Main, 6:26 AM, 17 December): three test hooks were added to the test channel tonight, one of which can create the first owner. A test door that ships is
# worse than no test door, because it is invisible to the pharmacist and known to anyone who reads the repository. This run takes the build the download serves and
# shows, on the running exe, that the three hooks answer nothing at all - while a verb the build does have still answers, so "no answer" cannot be confused with a
# dead app - and that the data-folder override has no effect on where the trial data lives.
#
# Synthetic TRIAL data only.

param(
  [Parameter(Mandatory=$true)][string]$Exe,
  [Parameter(Mandatory=$true)][string]$OutDir
)

$ErrorActionPreference='Continue'
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$log=Join-Path $OutDir 'hooks-absent.log'
function Say($m){ $l=('{0:HH:mm:ss} {1}' -f (Get-Date),$m); Add-Content -Path $log -Value $l; Write-Output $l }
function WaitWindow($p,$secs){ $end=(Get-Date).AddSeconds($secs); do{ Start-Sleep -Milliseconds 600; $p.Refresh(); if($p.HasExited){ return 'exited' }; if($p.MainWindowHandle -ne [IntPtr]::Zero){ return 'window' } }while((Get-Date) -lt $end); return 'timeout' }
function AskVerb($stateFile,$verb,$id,$seconds){
  try{
    Remove-Item "$stateFile.cmdresult" -ErrorAction SilentlyContinue
    Set-Content -Path "$stateFile.cmd" -Value "${verb}:${id}" -Encoding UTF8
    $end=(Get-Date).AddSeconds($seconds)
    do{ Start-Sleep -Milliseconds 300; if(Test-Path "$stateFile.cmdresult"){ return (Get-Content "$stateFile.cmdresult" -Raw).Trim() } }while((Get-Date) -lt $end)
    return ''
  }catch{ Say "WARN asking ${verb} failed: $($_.Exception.Message)"; return '' }
}

$fails=0
$stateFile=Join-Path $OutDir 'state.json'
$baseDir=Join-Path $OutDir 'would-be-second-till'
New-Item -ItemType Directory -Force -Path $baseDir | Out-Null
$env:POS_UI_STATE=$stateFile
$env:OFAG_TRIAL_BASE=$baseDir
Say "INFO starting the shipped build with the test channel on and the data-folder override pointed at $baseDir"
$p=Start-Process -FilePath $Exe -PassThru
$w=WaitWindow $p 90
Say "CHECK the shipped build started: $w"
if($w -ne 'window'){ Say "FAIL the shipped build did not start ($w)"; $fails++; }

# The control first: a verb this build does have. Without it, every "no answer" below could be a dead app.
$control=AskVerb $stateFile 'about' 'control' 20
Say "INFO control verb (about) answered: [$control]"
if($control -like '*about=open*'){ Say 'PASS the app answers a verb it does have, so a missing answer below means a missing verb' } else { Say "FAIL the control verb did not answer, so this run proves nothing about the others: [$control]"; $fails++ }

foreach($v in @(@('datadir',''),@('session','owner:not-a-password'),@('figures',''))){
  $verb=$v[0]; $arg=$v[1]
  $answer=AskVerb $stateFile $verb $arg 8
  if($answer -eq ''){ Say "PASS the shipped build has no '$verb' verb: it answered nothing in 8 seconds, while the control answered in the same channel" }
  else { Say "FAIL the shipped build answered '$verb': [$answer]"; $fails++ }
}

# The data-folder override: if the shipped build honoured it, the trial data would appear under the base this run named.
$under=@(Get-ChildItem -Path $baseDir -Recurse -ErrorAction SilentlyContinue)
Say "INFO files the shipped build created under the override folder: $($under.Count)"
if($under.Count -eq 0){ Say 'PASS the shipped build ignored the data-folder override: nothing was created where it pointed' } else { Say "FAIL the shipped build created $($under.Count) file(s) under the override folder"; $fails++ }

try{ if(-not $p.HasExited){ Stop-Process -Id $p.Id -Force } }catch{}
$verdict = if($fails -eq 0){ 'PASSED' } else { 'FAILED' }
"VERDICT $verdict fails=$fails" | Set-Content -Path (Join-Path $OutDir 'VERDICT.txt') -Encoding UTF8
Say "VERDICT $verdict fails=$fails"
exit $fails
