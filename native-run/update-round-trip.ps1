# l510w (Main, 8:09 PM, 16 December): the update round trip, from the build the download serves now to the build it should serve next.
#
# The old build is installed into a folder of its own and started with the manifest address pointed at the candidate's signed manifest. The app is then
# asked, through its own state channel, to stage the update and then to apply it. Apply swaps the exe on disk and asks the app to exit, which is the
# same path a pharmacist's till takes. What this run asserts is the whole chain, from the app's own answers: the signature verified against the pinned
# key, the version judged newer, the 64 MB payload downloaded and checked against the manifest's sha256, the swap reported, the exe on disk now the new
# bytes, and the new build starting.
#
# Synthetic TRIAL data only. Nothing here touches a real till or a real pharmacy's data.

param(
  [Parameter(Mandatory=$true)][string]$OldZip,
  [Parameter(Mandatory=$true)][string]$OldZipSha,
  [Parameter(Mandatory=$true)][string]$NewExeSha,
  [Parameter(Mandatory=$true)][string]$NewVersion,
  [Parameter(Mandatory=$false)][string]$OldVersion = '',
  [Parameter(Mandatory=$true)][string]$ManifestUrl,
  [Parameter(Mandatory=$true)][string]$OutDir
)

$ErrorActionPreference='Continue'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$log=Join-Path $OutDir 'update-round-trip.log'
function Say($m){ $l=('{0:HH:mm:ss} {1}' -f (Get-Date),$m); Add-Content -Path $log -Value $l; Write-Output $l }
function Shot($name){ try{ $b=[System.Windows.Forms.SystemInformation]::VirtualScreen; $bmp=New-Object System.Drawing.Bitmap $b.Width,$b.Height; $g=[System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($b.Left,$b.Top,0,0,$bmp.Size); $bmp.Save((Join-Path $OutDir ($name+'.png')),[System.Drawing.Imaging.ImageFormat]::Png); Say "SCREENSHOT $name.png" }catch{ Say "WARN screenshot failed: $($_.Exception.Message)" } }
function VerOf($p){ try{ return ([System.Diagnostics.FileVersionInfo]::GetVersionInfo($p)).ProductVersion }catch{ return '' } }
function ShaOf($p){ return (Get-FileHash $p -Algorithm SHA256).Hash.ToLower() }
function WaitWindow($p,$secs){ $end=(Get-Date).AddSeconds($secs); do{ Start-Sleep -Milliseconds 700; $p.Refresh(); if($p.HasExited){ return 'exited' }; if($p.MainWindowHandle -ne [IntPtr]::Zero){ return 'window' } }while((Get-Date) -lt $end); return 'timeout' }
# The app's own state channel: a verb written into <state>.cmd, an answer read back from <state>.cmdresult. It is the same channel the layout runs use.
function StateCmd($verb,$id,$iters){
  try{
    $sf=$env:POS_UI_STATE; if(-not $sf){ return '' }
    $rf="$sf.cmdresult"; Remove-Item $rf -ErrorAction SilentlyContinue
    Set-Content -Path "$sf.cmd" -Value "${verb}:${id}" -Encoding UTF8
    for($i=0;$i -lt $iters;$i++){ Start-Sleep -Milliseconds 300; if(Test-Path $rf){ $r=(Get-Content $rf -Raw).Trim(); Say "INFO state-cmd ${verb} ${id}: in-app result [$r]"; Start-Sleep -Milliseconds 800; return $r } }
    Say "INFO state-cmd ${verb} ${id}: no answer from the app in $([math]::Round($iters*0.3)) s"
    return ''
  }catch{ Say "WARN state-cmd ${verb} failed: $($_.Exception.Message)"; return '' }
}

$fails=0
Say "INFO old zip $OldZip, candidate manifest $ManifestUrl"

# 1. the build the download serves now, verified and installed into its own folder
$got=ShaOf $OldZip
if($got -ne $OldZipSha){ Say "FAIL old zip sha256 $got does not match the pin $OldZipSha"; exit 1 }
Say "PASS old zip sha256 matches the pin ($got)"
$oldDir=Join-Path $OutDir 'old'; New-Item -ItemType Directory -Force -Path $oldDir | Out-Null
Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::ExtractToDirectory((Resolve-Path $OldZip).Path,$oldDir)
$oldExe=(Get-ChildItem $oldDir -Filter *.exe | Select-Object -First 1).FullName
if(-not $oldExe){ Say 'FAIL the old zip carries no exe'; exit 1 }
$installDir=Join-Path $OutDir 'install'; New-Item -ItemType Directory -Force -Path $installDir | Out-Null
$installed=Join-Path $installDir (Split-Path $oldExe -Leaf)
Copy-Item $oldExe $installed -Force
$oldVer=VerOf $installed
Say "INFO installed build: $installed ($((Get-Item $installed).Length) bytes), product version $oldVer, sha256 $(ShaOf $installed)"
# l510x (Main, 12:13 AM, 17 December): this line pinned the installed build to the 1.0.156 family, which was the download when the gate was written. On
# l510x it failed the gate after every real step of the round trip had passed, so the run said nothing about the round trip and everything about the pin.
# It now asserts what the gate exists to prove: the installed build stamps a version at all, and, when the caller names one, that it is that version.
if([string]::IsNullOrWhiteSpace($oldVer)){ Say "FAIL the installed build stamps no product version, so the round trip has no starting version to prove"; $fails++ }
elseif($OldVersion -and -not $oldVer.StartsWith($OldVersion)){ Say "FAIL the installed build is $oldVer, not the $OldVersion this run was asked to start from"; $fails++ }
else { Say "PASS the installed build is the one this run was asked to start from ($oldVer)" }

# 2. start it with the candidate's manifest in front of it
$state=Join-Path $OutDir 'state.json'
$env:POS_UI_STATE=$state
$env:POS_UPDATE_MANIFEST_URL=$ManifestUrl
Say "INFO POS_UPDATE_MANIFEST_URL=$ManifestUrl"
$p=Start-Process -FilePath $installed -PassThru
$w=WaitWindow $p 90
Say "CHECK old build start: $w"
if($w -ne 'window'){ Say "FAIL the installed build did not draw a window ($w)"; $fails++ }
Start-Sleep 4; Shot 'urt-01-old-started'

# 3. stage: the app reads the manifest, verifies the signature against its pinned key, downloads 64 MB and checks the sha256
$staged=''
if($w -eq 'window'){
  $staged=StateCmd 'updatestage' 'l510w' 600
  if($staged -like '*decision=update*'){ Say 'PASS the app judged the signed manifest an update for the build it is running' } else { Say "FAIL the app did not judge the manifest an update: [$staged]"; $fails++ }
  if($staged -like "*manifest_version=$NewVersion*"){ Say "PASS the manifest names version $NewVersion" } else { Say "FAIL the manifest version is not $NewVersion in [$staged]"; $fails++ }
  if($staged -like '*staged=ready*'){ Say 'PASS the payload downloaded and its sha256 matched the manifest' } else { Say "FAIL the payload was not staged: [$staged]"; $fails++ }
  Shot 'urt-02-staged'
}

# 4. apply: the app swaps the exe on disk and asks itself to exit, which is what a till does when it closes after an update
if($staged -like '*staged=ready*'){
  $applied=StateCmd 'updateapply' 'l510w' 600
  if($applied -like '*state=swapped*'){ Say 'PASS the app reported the swap' } else { Say "FAIL the app did not report a swap: [$applied]"; $fails++ }
  $end=(Get-Date).AddSeconds(90); $exited=$false
  do{ Start-Sleep -Milliseconds 700; $p.Refresh(); if($p.HasExited){ $exited=$true } }while(-not $exited -and (Get-Date) -lt $end)
  Say "CHECK the old build exited after the swap: $exited"
  if(-not $exited){ Say 'FAIL the old build was still running 90 s after the swap'; $fails++; try{ Stop-Process -Id $p.Id -Force }catch{} ; Start-Sleep 3 }
  # 5. the bytes on disk are the candidate's, and they start
  $newSha=ShaOf $installed
  $newVer=VerOf $installed
  Say "INFO exe on disk after the swap: product version $newVer, sha256 $newSha"
  if($newSha -eq $NewExeSha){ Say 'PASS the exe on disk is the candidate byte for byte' } else { Say "FAIL the exe on disk is not the candidate (expected $NewExeSha)"; $fails++ }
  if($newVer -like "$NewVersion*"){ Say "PASS the exe on disk reports version $NewVersion" } else { Say "FAIL the exe on disk reports $newVer, not $NewVersion"; $fails++ }
  $p2=Start-Process -FilePath $installed -PassThru
  $w2=WaitWindow $p2 90
  Say "CHECK the updated build starts: $w2"
  if($w2 -eq 'window'){ Say 'PASS the updated build drew a window' } else { Say "FAIL the updated build did not draw a window ($w2)"; $fails++ }
  Start-Sleep 4; Shot 'urt-03-updated-started'
  try{ Stop-Process -Id $p2.Id -Force }catch{}
} else {
  Say 'NOTEXECUTED the apply step: nothing was staged, so there was nothing to swap'
  try{ Stop-Process -Id $p.Id -Force }catch{}
}

Say "RESULT update-round-trip fails=$fails"
exit $fails
