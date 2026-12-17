# l510zd (Main, 6:04 AM, 17 December): backup and restore, end to end, compared the way a pharmacist compares two tills rather than the way a script reads an
# exit code. One till with real-shaped data is backed up; a second, separate install restores that backup; both are then asked the same questions through their own
# channels and the answers must be identical. Then the two failures that matter: a backup cut in half, and a restore killed while it runs. Neither may leave a
# till that looks fine with half a history.
#
# Synthetic TRIAL data only. Two data folders on one machine, which the TRIAL build allows only under the test hook.

param(
  [Parameter(Mandatory=$true)][string]$Exe,
  [Parameter(Mandatory=$true)][string]$ExeSha,
  [Parameter(Mandatory=$true)][string]$SeedExe,
  [Parameter(Mandatory=$true)][string]$SeedSha,
  [Parameter(Mandatory=$true)][string]$OutDir
)

$ErrorActionPreference='Continue'
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$log=Join-Path $OutDir 'backup-restore.log'
function Say($m){ $l=('{0:HH:mm:ss} {1}' -f (Get-Date),$m); Add-Content -Path $log -Value $l; Write-Output $l }
function ShaOf($p){ return (Get-FileHash $p -Algorithm SHA256).Hash.ToLower() }
function WaitWindow($p,$secs){ $end=(Get-Date).AddSeconds($secs); do{ Start-Sleep -Milliseconds 600; $p.Refresh(); if($p.HasExited){ return 'exited' }; if($p.MainWindowHandle -ne [IntPtr]::Zero){ return 'window' } }while((Get-Date) -lt $end); return 'timeout' }
# Every till gets its own state file, so two of them can be asked different questions at once.
function Cmd($stateFile,$verb,$id,$iters){
  try{
    Remove-Item "$stateFile.cmdresult" -ErrorAction SilentlyContinue
    Set-Content -Path "$stateFile.cmd" -Value "${verb}:${id}" -Encoding UTF8
    for($i=0;$i -lt $iters;$i++){ Start-Sleep -Milliseconds 300; if(Test-Path "$stateFile.cmdresult"){ $r=(Get-Content "$stateFile.cmdresult" -Raw).Trim(); Start-Sleep -Milliseconds 500; return $r } }
    return ''
  }catch{ Say "WARN command ${verb} failed: $($_.Exception.Message)"; return '' }
}
function StartTill($folder,$stateFile,$base){
  New-Item -ItemType Directory -Force -Path $folder | Out-Null
  $copy=Join-Path $folder (Split-Path $Exe -Leaf)
  if(-not (Test-Path $copy)){ Copy-Item $Exe $copy -Force }
  $env:POS_UI_STATE=$stateFile
  if($base){ $env:OFAG_TRIAL_BASE=$base } else { Remove-Item Env:\OFAG_TRIAL_BASE -ErrorAction SilentlyContinue }
  $p=Start-Process -FilePath $copy -PassThru
  $w=WaitWindow $p 90
  Say "CHECK till at $folder started: $w"
  Start-Sleep 3
  return $p
}
function StopTill($p){ try{ if($p -and -not $p.HasExited){ Stop-Process -Id $p.Id -Force } }catch{}; Start-Sleep 2 }

$fails=0
Say "SOURCE OF RECORD: the shipped build $Exe (sha256 $ExeSha), seeder $SeedExe (sha256 $SeedSha)"
if((ShaOf $Exe) -ne $ExeSha){ Say "FAIL the build is not the one this run was asked to test"; $fails++ }

# 1. real-shaped data in the default trial folder: the seeder writes products, batches, sales, an open shift
$chars='abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789'
$pwOwner=-join (1..16 | ForEach-Object { $chars[(Get-Random -Maximum $chars.Length)] })
$env:POS_SEED_OWNER_PW=$pwOwner
$seedOut = & $SeedExe 2>&1 | Out-String
Remove-Item Env:\POS_SEED_OWNER_PW -ErrorAction SilentlyContinue
Say "INFO seeder said: $($seedOut.Trim())"
if($seedOut -notmatch 'seeded'){ Say 'FAIL the seeder did not report seeding'; $fails++ }

$backupDir=Join-Path $OutDir 'backups'; New-Item -ItemType Directory -Force -Path $backupDir | Out-Null
$tillA=Join-Path $OutDir 'tillA'; $stateA=Join-Path $OutDir 'stateA.json'
$pA=StartTill $tillA $stateA $null
$signA=Cmd $stateA 'session' "owner:$pwOwner" 60
Say "INFO till A sign-in: $signA"
if($signA -notlike '*session=user=owner*'){ Say "FAIL till A could not sign in: [$signA]"; $fails++ }
$dirA=Cmd $stateA 'datadir' 'a' 30
# l510zg (Main, 6:26 AM, 17 December): on a database that already has an owner, a second sign-in must be a sign-in and nothing else: a wrong password is refused and
# the session that is already open keeps working, so the hook cannot be used to create or elevate anything.
$wrong=Cmd $stateA 'session' 'owner:not-the-password' 40
Say "INFO till A second sign-in with a wrong password: $wrong"
if($wrong -like '*refused*'){ Say 'PASS a wrong password on a till that already has an owner is refused' } else { Say "FAIL a wrong password was not refused: [$wrong]"; $fails++ }
$stillA=Cmd $stateA 'figures' 'a2' 60
if($stillA -eq (Cmd $stateA 'figures' 'a3' 60)){ Say 'PASS the session already open still answers after the refused sign-in' } else { Say 'FAIL the open session stopped answering after a refused sign-in'; $fails++ }
Say "INFO till A data folder: $dirA"

# 2. a closure with a variance, so the backup carries one and the restore can be checked for it
$openA=Cmd $stateA 'closure' 'open=10000' 60
Say "INFO till A open shift: $openA"
$closeA=Cmd $stateA 'closure' 'close=9000' 90
Say "INFO till A close with a deliberate 10.00 shortage: $closeA"

# 3. the numbers a pharmacist would check, and the backup
$figA=Cmd $stateA 'figures' 'a' 60
Say "DIAG till A figures: $figA"
$bkA=Cmd $stateA "backup" $backupDir 240
Say "INFO till A backup: $bkA"
$bkFile=''
if($bkA -match 'path=([^;]+)'){ $bkFile=$Matches[1] }
if(-not $bkFile -or -not (Test-Path $bkFile)){ Say "FAIL no backup file was written: [$bkA]"; $fails++; StopTill $pA }
StopTill $pA

if($bkFile -and (Test-Path $bkFile)){
  $bkSha=ShaOf $bkFile; $bkSize=(Get-Item $bkFile).Length
  Say "INFO backup file $bkFile, sha256 $bkSha, $bkSize bytes"

  # 4. a second, separate install restores it
  $tillB=Join-Path $OutDir 'tillB'; $baseB=Join-Path $OutDir 'dataB'; $stateB=Join-Path $OutDir 'stateB.json'
  $pB=StartTill $tillB $stateB $baseB
  # A fresh install has no users, so the first sign-in has to create the owner; after the restore the backup's own owner is the one that signs in.
  $signB=Cmd $stateB 'session' "owner:$pwOwner" 60
  Say "INFO till B sign-in before the restore: $signB"
  if($signB -notlike '*session=user=owner*'){ Say "FAIL till B could not sign in: [$signB]"; $fails++ }
  $dirB=Cmd $stateB 'datadir' 'b' 30
  Say "INFO till B data folder: $dirB"
  if($dirB -and ($dirB -eq $dirA)){ Say "FAIL till B is reading till A's data folder, so nothing about a restore would be proved"; $fails++ }
  $figB0=Cmd $stateB 'figures' 'b0' 60
  Say "DIAG till B figures before the restore: $figB0"
  $rs=Cmd $stateB 'restore' $bkFile 600
  Say "INFO till B restore: $rs"
  if($rs -like 'restore=restored=yes*'){ Say 'PASS the restore reported success and named a safety copy' } else { Say "FAIL the restore did not report success: [$rs]"; $fails++ }
  if($rs -match 'safety=([^;]+)'){ $safety=$Matches[1]; if(Test-Path $safety){ Say "PASS the safety copy of the till it replaced is on disk ($safety)" } else { Say "FAIL the safety copy named in the answer is not on disk ($safety)"; $fails++ } }
  $figB1=Cmd $stateB 'figures' 'b1' 60
  Say "DIAG till B figures after the restore: $figB1"
  if($figA -and ($figB1 -eq $figA)){ Say 'PASS the restored till answers with the same numbers as the original: shifts, closures with their variances, stock and the balance sheet' }
  else { Say "FAIL the restored till does not agree with the original"; Say "  original: $figA"; Say "  restored: $figB1"; $fails++ }
  if($figB1 -and ($figB1 -ne $figB0)){ Say "PASS the restored till is not simply its old self: the figures changed to the backup's" } else { Say 'FAIL the restored till looks unchanged, so the restore may not have happened'; $fails++ }

  # 5. a backup cut in half: refused, and the till keeps the history it had
  $half=Join-Path $OutDir 'backup-cut-half.db'
  $bytes=[System.IO.File]::ReadAllBytes($bkFile)
  [System.IO.File]::WriteAllBytes($half, $bytes[0..([int]($bytes.Length/2))])
  Say "INFO cut backup written: $half, $((Get-Item $half).Length) bytes of $bkSize"
  $rsHalf=Cmd $stateB 'restore' $half 600
  Say "INFO restore from the cut backup: $rsHalf"
  if($rsHalf -like 'error:*'){ Say 'PASS the cut backup was refused by name instead of half-restored' } else { Say "FAIL a cut backup was not refused: [$rsHalf]"; $fails++ }
  $figB2=Cmd $stateB 'figures' 'b2' 60
  if($figB2 -eq $figB1){ Say 'PASS after the refusal the till still answers with the same numbers it had, so nothing was half-written' } else { Say "FAIL the refused restore changed the till: before [$figB1] after [$figB2]"; $fails++ }
  StopTill $pB

  # 6. a restore killed while it runs: the till must come back as one thing or the other, never a mixture
  $tillC=Join-Path $OutDir 'tillC'; $baseC=Join-Path $OutDir 'dataC'; $stateC=Join-Path $OutDir 'stateC.json'
  $pC=StartTill $tillC $stateC $baseC
  $signC=Cmd $stateC 'session' "owner:$pwOwner" 60
  Say "INFO till C sign-in before the interrupted restore: $signC"
  $figC0=Cmd $stateC 'figures' 'c0' 60
  Say "DIAG till C figures before the interrupted restore: $figC0"
  Remove-Item "$stateC.cmdresult" -ErrorAction SilentlyContinue
  Set-Content -Path "$stateC.cmd" -Value "restore:$bkFile" -Encoding UTF8
  Start-Sleep -Milliseconds 300
  try{ Stop-Process -Id $pC.Id -Force }catch{}
  Say 'INFO killed the till 300 ms into the restore'
  Start-Sleep 3
  $pC2=StartTill $tillC $stateC $baseC
  $signC2=Cmd $stateC 'session' "owner:$pwOwner" 60
  Say "INFO till C sign-in after the interrupted restore: $signC2"
  $figC1=Cmd $stateC 'figures' 'c1' 60
  Say "DIAG till C figures after the interrupted restore: $figC1"
  if($figC1 -eq $figC0){ Say 'PASS after a restore killed mid-way the till came back with its own history, unchanged' }
  elseif($figC1 -eq $figA){ Say 'PASS after a restore killed mid-way the till came back with the whole backup, unchanged from it' }
  else { Say 'FAIL after a restore killed mid-way the till came back as a mixture'; Say "  before: $figC0"; Say "  after:  $figC1"; Say "  backup: $figA"; $fails++ }
  if($figC1 -and ($figC1 -ne '')){ Say 'PASS the till opened and answered after being killed mid-restore' } else { Say 'FAIL the till did not open after being killed mid-restore'; $fails++ }
  StopTill $pC2
}

$verdict = if($fails -eq 0){ 'PASSED' } else { 'FAILED' }
"VERDICT $verdict fails=$fails" | Set-Content -Path (Join-Path $OutDir 'VERDICT.txt') -Encoding UTF8
Say "VERDICT $verdict fails=$fails"
exit $fails
