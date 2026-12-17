# l510y (Main, 1:51 AM, 17 December): the tampered package. A manifest that is correctly signed and names the right bytes, pointed at a package that is not those
# bytes (one byte flipped in the middle of the shipped zip). The app must download it, see that the bytes are not the ones the manifest names, refuse it, delete
# it, install nothing, leave the running build exactly as it was and still working, and say so in words a pharmacist can read.
#
# Synthetic TRIAL data only. Nothing here touches a real till or a real pharmacy's data.

param(
  [Parameter(Mandatory=$true)][string]$Exe,
  [Parameter(Mandatory=$true)][string]$ExeSha,
  [Parameter(Mandatory=$true)][string]$ManifestUrl,
  [Parameter(Mandatory=$true)][string]$TamperedSha,
  [Parameter(Mandatory=$true)][string]$OutDir
)

$ErrorActionPreference='Continue'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$log=Join-Path $OutDir 'tamper.log'
function Say($m){ $l=('{0:HH:mm:ss} {1}' -f (Get-Date),$m); Add-Content -Path $log -Value $l; Write-Output $l }
function Shot($name){ try{ $b=[System.Windows.Forms.SystemInformation]::VirtualScreen; $bmp=New-Object System.Drawing.Bitmap $b.Width,$b.Height; $g=[System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($b.Left,$b.Top,0,0,$bmp.Size); $bmp.Save((Join-Path $OutDir ($name+'.png')),[System.Drawing.Imaging.ImageFormat]::Png); Say "SCREENSHOT $name.png" }catch{ Say "WARN screenshot failed: $($_.Exception.Message)" } }
function ShaOf($p){ return (Get-FileHash $p -Algorithm SHA256).Hash.ToLower() }
function WaitWindow($p,$secs){ $end=(Get-Date).AddSeconds($secs); do{ Start-Sleep -Milliseconds 700; $p.Refresh(); if($p.HasExited){ return 'exited' }; if($p.MainWindowHandle -ne [IntPtr]::Zero){ return 'window' } }while((Get-Date) -lt $end); return 'timeout' }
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
Say "SOURCE OF RECORD: the shipped build $Exe (sha256 $ExeSha), a signed manifest at $ManifestUrl that names those bytes, and a package whose bytes are $TamperedSha"

# 1. install the shipped build into its own folder, so "the running build is untouched" can be proved by hashing it afterwards
$dir=Join-Path $OutDir 'install'; New-Item -ItemType Directory -Force -Path $dir | Out-Null
$installed=Join-Path $dir (Split-Path $Exe -Leaf)
Copy-Item $Exe $installed -Force
$before=ShaOf $installed
Say "INFO installed build: $installed ($((Get-Item $installed).Length) bytes), sha256 $before"
if($before -eq $ExeSha){ Say 'PASS the installed build is the shipped build byte for byte' } else { Say "FAIL the installed build is not the shipped build (expected $ExeSha)"; $fails++ }

# 2. start it with the tampered manifest in front of it
$state=Join-Path $OutDir 'state.json'
$env:POS_UI_STATE=$state
$env:POS_UPDATE_MANIFEST_URL=$ManifestUrl
Say "INFO POS_UPDATE_MANIFEST_URL=$ManifestUrl"
# l511d (Main, 9:24 PM, 17 December): on a machine that has never run the program, the trial notice is the first window and the app answers no state command
# while it is up. This run then reported four failures that were all "the app said nothing", which reads as an updater that accepted wrong bytes when in fact it
# was never asked. The notice is dismissed the way a person dismisses it, before any verb is sent.
function DismissNotice($procId){
  try{
    Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes
    $AE2=[System.Windows.Automation.AutomationElement]; $TS2=[System.Windows.Automation.TreeScope]
    $end2=(Get-Date).AddSeconds(20)
    do{
      Start-Sleep -Milliseconds 400
      $c2=New-Object System.Windows.Automation.PropertyCondition($AE2::ProcessIdProperty,$procId)
      $w2=$AE2::RootElement.FindFirst($TS2::Children,$c2)
      if($w2){
        $okc=New-Object System.Windows.Automation.PropertyCondition($AE2::NameProperty,'OK')
        $ok=$w2.FindFirst($TS2::Descendants,$okc)
        if($ok){ try{ $iv=$ok.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern); $iv.Invoke(); Start-Sleep -Seconds 2; return 'dismissed' }catch{} }
      }
    }while((Get-Date) -lt $end2)
  }catch{}
  return 'no notice on screen'
}
# l511d: before anything is asked, say whether these bytes can answer at all. A shipped build carries no channel by design, and five failures about a silent app
# read as an updater that accepted wrong bytes. The honest answer on such bytes is that this proof cannot reach the updater, and it is said once, up front.
try{
  $probe=(& (Join-Path $PSScriptRoot 'harness-probe.ps1') -Exe $installed | Out-String).Trim()
  Say "INFO harness probe on the installed build: [$probe]"
  if($probe -notlike 'HARNESS yes*'){
    Say "NOT APPLICABLE: the installed build carries no state channel ($probe), so this proof cannot ask the updater anything on these bytes. The refusal stays unproved here; run it on a twin of the same commit."
    "NOT APPLICABLE: no state channel on the installed build" | Set-Content -Path (Join-Path $OutDir 'VERDICT.txt') -Encoding UTF8
    exit 0
  }
}catch{ Say "WARN harness probe failed: $($_.Exception.Message)" }
$p=Start-Process -FilePath $installed -PassThru
$w=WaitWindow $p 90
Say "CHECK the app started: $w"
if($w -ne 'window'){ Say "FAIL the app did not draw a window ($w)"; $fails++ }
Start-Sleep 4; Shot 'tamper-01-app-running'
Say "CHECK the trial notice on a fresh profile: $(DismissNotice $p.Id)"

# 3. ask it to stage the update: it reads the signed manifest, downloads the payload and hashes it
$staged=''
if($w -eq 'window'){
  $staged=StateCmd 'updatestage' 'tamper' 900
  # l510za (Main, 2:28 AM, 17 December): StateCmd returns the line it logged as well as the app's answer, so $staged was an array. -like on an array works, which
  # is why the state checks passed, but -match on an array never sets $Matches, so the two extractions below threw and read as "the app said no sentence". The
  # answer is taken as the last element, which is the one the app wrote.
  $staged=@($staged)[-1]
  Shot 'tamper-02-after-stage'
  if($staged -like '*decision=update*'){ Say 'PASS the app judged the signed manifest an update, so the refusal below is about the bytes and not about the version' } else { Say "FAIL the app did not judge the signed manifest an update: [$staged]"; $fails++ }
  if($staged -like "*staged=mismatch*"){ Say 'PASS the app refused the payload: it says the bytes on disk are not the bytes the manifest names' } else { Say "FAIL the app did not report a mismatch: [$staged]"; $fails++ }
  if($staged -like "*$TamperedSha*"){ Say "PASS the refusal names the bytes it actually got ($TamperedSha)" } else { Say "FAIL the refusal does not name the bytes it got: [$staged]"; $fails++ }
  $why=''
  if($staged -match 'why=([^;]*)'){ $why=$Matches[1] }
  Say "DIAG the machine words beside the refusal: [$why]"
  # l510z (Main, 1:51 AM, 17 December): the machine's "why" is for the record; what a pharmacist reads is the sentence, so that is what is asserted here.
  $sentence=''
  if($staged -match 'sentence=([^;]*)'){ $sentence=$Matches[1] }
  Say "DIAG the sentence a person reads: [$sentence]"
  if(-not $sentence){ Say 'FAIL the app answered no sentence for the refusal, so nobody knows what a pharmacist would be told'; $fails++ }
  elseif($sentence -notmatch '[\u0600-\u06FF]'){ Say "FAIL the refusal sentence is not Arabic, so a pharmacist reads machine text: [$sentence]"; $fails++ }
  elseif($sentence -match '\b(mismatch|unreachable|io_error|refused|sha256|state)\b'){ Say "FAIL the refusal sentence carries an internal code instead of words: [$sentence]"; $fails++ }
  else { Say 'PASS the refusal is a sentence in Arabic with no internal code in it, and it says nothing was installed' }
  if($sentence -match 'لم تتغيّر|لم يتغيّر'){ Say 'PASS the sentence says the running build did not change' } else { Say "FAIL the sentence does not say the running build was left alone: [$sentence]"; $fails++ }
}

# 4. nothing was installed: the running build is the same bytes, still on disk, still working
$after=ShaOf $installed
Say "INFO running build after the refusal: sha256 $after"
if($after -eq $ExeSha){ Say 'PASS the running build is untouched, byte for byte' } else { Say "FAIL the running build changed on a refused update ($after)"; $fails++ }
if(Test-Path ($installed + '.old')){ Say 'FAIL a backup of the running exe was made, so something tried to swap it'; $fails++ } else { Say 'PASS no backup was made, so nothing tried to swap the running exe' }
$p.Refresh()
if(-not $p.HasExited){
  $answer=StateCmd 'about' 'after-refusal' 60
  Say "INFO the app still answers after the refusal: [$answer]"
  # l511d (Main, 9:33 PM, 17 December): this passed on the line StateCmd logs when there is NO answer, because that line is a non-empty string. So a build with
  # no channel at all scored "still answers its own channel". It now needs the app's own words, and a build that says nothing is named as that.
  if($answer -like '*about=open*'){ Say 'PASS the app is still running and still answers its own channel after refusing the update' }
  elseif($answer -match 'no answer from the app'){ Say 'FAIL the app answered nothing after the refusal: these bytes carry no state channel, so this proof cannot drive them at all'; $fails++ }
  else { Say "FAIL the app answered something that is not its channel: [$answer]"; $fails++ }
  Shot 'tamper-03-app-after-refusal'
} else { Say 'FAIL the app exited when it refused the update'; $fails++ }
try{ if(-not $p.HasExited){ Stop-Process -Id $p.Id -Force } }catch{}

$verdict = if($fails -eq 0){ 'PASSED' } else { 'FAILED' }
"VERDICT $verdict fails=$fails" | Set-Content -Path (Join-Path $OutDir 'VERDICT.txt') -Encoding UTF8
Say "VERDICT $verdict fails=$fails"
exit $fails
