# l510zg (Main, 6:26 AM, 17 December): three test hooks were added to the test channel tonight, one of which can create the first owner. A test door that ships is
# worse than no test door, because it is invisible to the pharmacist and known to anyone who reads the repository. This run takes the build the download serves and
# shows, on the running exe, that the three hooks are not in it - while a verb the build does have still answers, so "no answer" cannot be confused with a dead app -
# and that the data-folder override has no effect on where the trial data lives.
#
# l510zh: the first version of this proof demanded an EMPTY answer and failed the shipped build on 'refused'. The channel's answer for a verb it does not have is the
# same answer it gives for a control name that is not on screen, "<name>=refused" - so that is the pass, and any other answer is the failure. The run now also asks
# a verb that cannot exist and requires the identical refusal, so the shape accepted as "absent" is measured on this build rather than assumed.
#
# Synthetic TRIAL data only.

param(
  [Parameter(Mandatory=$true)][string]$Exe,
  [Parameter(Mandatory=$true)][string]$OutDir,
  # l510zs (Main, 12:16 PM, 17 December): a ship build has no state channel at all, so the control verb that proves "the app is alive, the verb is missing" cannot
  # answer either. In this mode the proof is stronger and simpler: the app draws its window (so it is alive), and every verb answers nothing, the control included.
  [switch]$ShipBuild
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

if($ShipBuild){
  # The window is the proof the app is alive. If a verb answered here, the door would be in a build that ships.
  $control=AskVerb $stateFile 'about' 'control' 20
  Say "INFO control verb (about) on a build with no harness: [$control]"
  if($control -eq ''){ Say 'PASS the app drew its window and the control verb answered nothing, so the state channel is not in these bytes at all' }
  else { Say "FAIL a verb answered in a build that should have no state channel: [$control]"; $fails++ }
} else {
  # The control first: a verb this build does have. Without it, every "no answer" below could be a dead app.
  $control=AskVerb $stateFile 'about' 'control' 20
  Say "INFO control verb (about) answered: [$control]"
  if($control -like '*about=open*'){ Say 'PASS the app answers a verb it does have, so a missing answer below means a missing verb' } else { Say "FAIL the control verb did not answer, so this run proves nothing about the others: [$control]"; $fails++ }
}

# What the channel says when it has no such verb. Measured on this build, on a verb no build could have, before it is used to judge the three real ones.
$nonsense=AskVerb $stateFile 'zzzz-not-a-verb' 'probe' 8
Say "INFO a verb that cannot exist answered: [$nonsense]"
$refusalShape = '=refused'
if($ShipBuild -and $nonsense -eq ''){ Say 'PASS on these bytes a verb that cannot exist answers nothing, which is the same answer every hook got' }
elseif($nonsense -eq 'probe=refused'){ Say 'PASS an unknown verb is refused by name on this build, so a refusal below means the hook is absent' }
else { Say "FAIL an unknown verb did not give the expected answer, so this run cannot tell an absent hook from a broken channel: [$nonsense]"; $fails++ }

foreach($v in @(@('datadir',''),@('session','owner:not-a-password'),@('figures',''))){
  $verb=$v[0]; $arg=$v[1]
  $answer=AskVerb $stateFile $verb $arg 8
  if($answer -eq '' -and $ShipBuild){
    Say "PASS the shipped build has no '$verb' hook and no channel to refuse it: nothing answered"
  }
  elseif($answer -eq '' -or $answer.EndsWith($refusalShape)){
    Say "PASS the shipped build has no '$verb' hook: the channel refused it the way it refuses an unknown verb [$answer], while the control verb answered"
  }
  else { Say "FAIL the shipped build answered '$verb' with more than a refusal, so the hook is in the build: [$answer]"; $fails++ }
}

# The data-folder override, from the bytes: the variable it reads has to be named in the exe for the override to exist at all, and this literal is distinctive
# enough to be decisive (unlike 'figures' and 'session', which occur in the bundle for unrelated reasons and are not gated on here).
$bytes=[System.IO.File]::ReadAllBytes($Exe)
$ascii=[System.Text.Encoding]::ASCII.GetString($bytes)
$utf16=[System.Text.Encoding]::Unicode.GetString($bytes)
foreach($lit in @('OFAG_TRIAL_BASE','datadir')){
  if(-not ($ascii.Contains($lit) -or $utf16.Contains($lit))){ Say "PASS the exe does not carry the literal '$lit' in any encoding, so the override cannot be read by this build" }
  else { Say "FAIL the exe carries the literal '$lit'"; $fails++ }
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
