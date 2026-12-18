# l512b (Main, 9:09 AM, 18 December): the update round trip on the bytes a till installs.
#
# The old driver asked the app through its state channel, which a shipped build does not have, and it set the harness state file - which is the switch
# that makes the app skip its own update check. So it could never work on shipped bytes, and its red marks were about the driver. This one uses only
# what a pharmacist has: the window, the button the app puts in the header when an update is offered, the sentence beside it, and the app's own
# update-check.log beside its data. It asserts what a person sees first and what the log says second, and it says plainly which of the two answered.
#
# Synthetic TRIAL data only.
param(
  [Parameter(Mandatory=$true)][string]$OldZip,
  [Parameter(Mandatory=$true)][string]$OldZipSha,
  [Parameter(Mandatory=$true)][string]$NewExeSha,
  [Parameter(Mandatory=$true)][string]$NewVersion,
  [Parameter(Mandatory=$true)][string]$ManifestUrl,
  [Parameter(Mandatory=$true)][string]$OutDir,
  [string]$OldVersion = ''
)
$ErrorActionPreference='Continue'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing,UIAutomationClient,UIAutomationTypes
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$log=Join-Path $OutDir 'round-trip.log'
function Say($m){ $l=('{0:HH:mm:ss} {1}' -f (Get-Date),$m); Add-Content -Path $log -Value $l; Write-Host $l }
$AE=[System.Windows.Automation.AutomationElement]; $TS=[System.Windows.Automation.TreeScope]
$fails=0
function Shot($name){
  try{ $b=[System.Windows.Forms.SystemInformation]::VirtualScreen; $bmp=New-Object System.Drawing.Bitmap $b.Width,$b.Height
    $g=[System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($b.Left,$b.Top,0,0,$bmp.Size)
    $bmp.Save((Join-Path $OutDir ($name+'.png')),[System.Drawing.Imaging.ImageFormat]::Png); Say "SCREENSHOT $name.png" }catch{ Say "WARN screenshot: $($_.Exception.Message)" } }
function LogDir(){ return (Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL') }
function UpdateLogPath(){ return (Join-Path (LogDir) 'update-check.log') }
function UpdateLogTail($n){ $p=UpdateLogPath; if(Test-Path $p){ return @(Get-Content $p -Tail $n) } else { return @() } }
function WaitFor($what,$secs,[scriptblock]$test){
  $end=(Get-Date).AddSeconds($secs)
  do{ try{ if(& $test){ Say "PASS $what"; return $true } }catch{}; Start-Sleep -Milliseconds 700 }while((Get-Date) -lt $end)
  Say "FAIL $what did not happen within $secs s"; return $false }
function ByIdIn($root,$id){
  try{ $c=New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,$id); return $root.FindFirst($TS::Descendants,$c) }catch{ return $null } }
function MainWindowOf($proc){
  try{ $c=New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$proc.Id)
       $w=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Window)
       $and=New-Object System.Windows.Automation.AndCondition($c,$w)
       $all=@($AE::RootElement.FindAll($TS::Children,$and)); if($all.Count -gt 0){ return $all[0] } }catch{}
  return $null }

# 1. the build the download serves, installed into a folder of its own
Say "STAGE install the old build"
$got=(Get-FileHash $OldZip -Algorithm SHA256).Hash.ToLower()
if($got -ne $OldZipSha.ToLower()){ Say "FAIL old zip sha256 $got is not the pin $OldZipSha"; exit 1 }
Say "PASS old zip sha256 matches the pin ($got)"
Add-Type -AssemblyName System.IO.Compression.FileSystem
$oldDir=Join-Path $OutDir 'old'; New-Item -ItemType Directory -Force -Path $oldDir | Out-Null
[System.IO.Compression.ZipFile]::ExtractToDirectory((Resolve-Path $OldZip).Path,$oldDir)
$oldExe=(Get-ChildItem $oldDir -Filter *.exe | Select-Object -First 1).FullName
$installDir=Join-Path $OutDir 'install'; New-Item -ItemType Directory -Force -Path $installDir | Out-Null
$installed=Join-Path $installDir (Split-Path $oldExe -Leaf)
Copy-Item $oldExe $installed -Force
$oldVer=([System.Diagnostics.FileVersionInfo]::GetVersionInfo($installed)).ProductVersion
Say "INFO installed $installed version $oldVer sha256 $((Get-FileHash $installed -Algorithm SHA256).Hash.ToLower())"
if($OldVersion -and -not $oldVer.StartsWith($OldVersion)){ Say "FAIL the installed build is $oldVer, not $OldVersion"; $fails++ } else { Say "PASS the installed build is the one this run was asked to start from ($oldVer)" }

# 2. start it with the candidate's manifest in front of it, and with NO harness state file - that file is what makes the app skip its own check
Say "STAGE start it with the candidate manifest"
Remove-Item Env:POS_UI_STATE -ErrorAction SilentlyContinue
$env:POS_UPDATE_MANIFEST_URL=$ManifestUrl
Say "INFO POS_UPDATE_MANIFEST_URL=$ManifestUrl, POS_UI_STATE deliberately not set"
$p=Start-Process -FilePath $installed -PassThru
Start-Sleep 5; Shot 'rt-01-started'
# the trial notice is the first window on a machine that has never run the app; it takes Enter and cannot be pressed by automation
[System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep 3; Shot 'rt-02-after-notice'

# 3. the offer the app puts in the header, and the sentence beside it - what a pharmacist sees
Say "STAGE wait for the offer in the header"
$win=MainWindowOf $p
$offer=$null
$found=WaitFor 'the app offered the update in its own header' 120 { $script:win=MainWindowOf $p; $script:offer=ByIdIn $script:win 'LoginUpdateOffer'; if(-not $script:offer){ $script:offer=ByIdIn $script:win 'HeaderUpdateOffer' }; return [bool]$script:offer }
if(-not $found){ Say "INFO update-check.log so far: $((UpdateLogTail 6) -join ' | ')"; Shot 'rt-03-no-offer'; try{ Stop-Process -Id $p.Id -Force }catch{}; Say 'RESULT round-trip-hookless fails=1 (no offer)'; exit 1 }
# l512b (Main, 9:19 AM): the first version of this read whatever carried the id LoginStatus, and in this build that is the version line, so it printed
# "الإصدار 1.0.226.12074" and passed. A check that passes by reading the wrong element will keep passing. The offer's own text is on the offer button
# itself, and that is what a person reads before pressing it, so that is what is asserted: it must name a version, and it must name the candidate.
$offerText=''
try{ $offerText=[string]$offer.Current.Name }catch{}
Say "OFFER button text=[$offerText]"
Shot 'rt-03-offer'
if($offerText -and $offerText -match '1\.0\.'){ Say "PASS the offer names the version it will install: [$offerText]" } else { Say "FAIL the offer carries no version a person can read: [$offerText]"; $fails++ }
if($offerText -and $offerText.Contains($NewVersion.Split('+')[0])){ Say "PASS the offer names the candidate's own version ($NewVersion)" } else { Say "FAIL the offer does not name the candidate version ${NewVersion}: [$offerText]"; $fails++ }

# 4. press it, and let the download, the signature check and the staging happen
Say "STAGE press the offer"
try{ $offer.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Say 'INFO offer pressed' }catch{ Say "FAIL the offer could not be pressed: $($_.Exception.Message)"; $fails++ }
$staged=WaitFor 'the app downloaded, verified and staged the payload' 300 { return ((UpdateLogTail 40) -match 'update_install state=staged ').Count -gt 0 }
Say "INFO update-check.log tail: $((UpdateLogTail 8) -join ' | ')"
Shot 'rt-04-staged'

# 5. close it, so the swap happens on exit the way it does when a till closes
Say "STAGE close it so the swap happens"
try{ $p.CloseMainWindow() | Out-Null }catch{ Say "INFO CloseMainWindow failed: $($_.Exception.Message)" }
$exited=WaitFor 'the old build exited' 120 { $p.Refresh(); return $p.HasExited }
if(-not $exited){ try{ Stop-Process -Id $p.Id -Force }catch{}; Start-Sleep 3 }
Start-Sleep 4
$newSha=(Get-FileHash $installed -Algorithm SHA256).Hash.ToLower()
$newVer=([System.Diagnostics.FileVersionInfo]::GetVersionInfo($installed)).ProductVersion
Say "INFO exe on disk after the close: version $newVer sha256 $newSha"
if($newSha -eq $NewExeSha.ToLower()){ Say 'PASS the exe on disk is the candidate byte for byte' } else { Say "FAIL the exe on disk is not the candidate (expected $NewExeSha)"; $fails++ }
if($newVer.StartsWith($NewVersion)){ Say "PASS the exe on disk reports $NewVersion" } else { Say "FAIL the exe on disk reports $newVer, not $NewVersion"; $fails++ }

# 6. the new build starts
Say "STAGE start the updated build"
$p2=Start-Process -FilePath $installed -PassThru
$drew=WaitFor 'the updated build drew a window' 90 { $p2.Refresh(); return ($p2.MainWindowHandle -ne [IntPtr]::Zero) }
Shot 'rt-05-updated'
try{ Stop-Process -Id $p2.Id -Force }catch{}
$lines=UpdateLogTail 60
Say "INFO update-check.log (last 12): $(($lines | Select-Object -Last 12) -join ' | ')"
if($lines -match 'update_install state=swapped '){ Say 'PASS the app recorded the swap' } else { Say 'FAIL the app recorded no swap'; $fails++ }
Say "RESULT round-trip-hookless fails=$fails"
exit $fails
