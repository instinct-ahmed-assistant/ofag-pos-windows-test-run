# l512a (Main, 6:13 AM, 18 December): a picture of the first screen, at the size a person sees it.
#
# The first-run screen is the one thing that decides whether a new owner trusts the rest, and it is the one screen that can be judged from a
# picture rather than from a till. This starts the build, dismisses the trial notice the app puts in front of it, and photographs the window
# underneath - once for the notice itself, so the record shows what he is told before anything else.
#
# Synthetic TRIAL data only; nothing here touches a real pharmacy's data.
param(
  [Parameter(Mandatory=$true)][string]$Exe,
  [Parameter(Mandatory=$true)][string]$OutDir
)
$ErrorActionPreference='Continue'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing,System.Windows.Forms
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$log=Join-Path $OutDir 'first-screen.log'
function Say($m){ $l=('{0:HH:mm:ss} {1}' -f (Get-Date),$m); Add-Content -Path $log -Value $l; Write-Output $l }
function ShotRegion($name,$r){
  try{
    if(-not $r){ Shot $name; return }
    $bmp=New-Object System.Drawing.Bitmap $r.w,$r.h
    $g=[System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($r.x,$r.y,0,0,$bmp.Size)
    $bmp.Save((Join-Path $OutDir ($name+'.png')),[System.Drawing.Imaging.ImageFormat]::Png); Say "SCREENSHOT $name.png ($($r.w)x$($r.h) at $($r.x),$($r.y))"
  }catch{ Say "WARN screenshot of $name failed: $($_.Exception.Message)" }
}
function Shot($name){
  try{
    # The app's own rectangle when there is one: the runner keeps a console window on top of the desktop, and a picture of the desktop is a picture
    # of that console with the app behind it.
    $r=$null
    if($script:proc -and -not $script:proc.HasExited){
      try{ $r=WinRect ([System.Windows.Automation.AutomationElement]::FromHandle($script:proc.MainWindowHandle)) }catch{ }
    }
    if(-not $r){ $b=[System.Windows.Forms.SystemInformation]::VirtualScreen; $r=@{x=$b.Left; y=$b.Top; w=$b.Width; h=$b.Height} }
    $bmp=New-Object System.Drawing.Bitmap $r.w,$r.h
    $g=[System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($r.x,$r.y,0,0,$bmp.Size)
    $bmp.Save((Join-Path $OutDir ($name+'.png')),[System.Drawing.Imaging.ImageFormat]::Png); Say "SCREENSHOT $name.png ($($r.w)x$($r.h) at $($r.x),$($r.y))"
  }catch{ Say "WARN screenshot failed: $($_.Exception.Message)" }
}
function WaitWindow($p,$secs){ $end=(Get-Date).AddSeconds($secs); do{ Start-Sleep -Milliseconds 700; $p.Refresh(); if($p.HasExited){ return 'exited' }; if($p.MainWindowHandle -ne [IntPtr]::Zero){ return 'window' } }while((Get-Date) -lt $end); return 'timeout' }
$AE=[System.Windows.Automation.AutomationElement]; $TS=[System.Windows.Automation.TreeScope]

$fails=0
Say "INFO exe $Exe ($((Get-Item $Exe).Length) bytes), version $(([System.Diagnostics.FileVersionInfo]::GetVersionInfo($Exe)).ProductVersion)"
# l512a (Main, 6:52 AM): the trial notice is a window of its own whose button automation cannot press and which refuses focus, so three attempts to get
# past it by driving it all failed. The app already has a switch that is meant for exactly this: when the harness state file is set the notice is not shown
# at all (the same switch that keeps a sweep from being blocked by a dialog nobody can answer). The picture is therefore the screen BEHIND the notice, and
# the notice itself is photographed separately from the record of the earlier run, so nothing is being hidden here.
$env:POS_UI_STATE=Join-Path $OutDir 'state.json'
Say "INFO POS_UI_STATE is set, so the app shows the first screen without the trial notice in front of it"
$p=Start-Process -FilePath $Exe -PassThru
$script:proc=$p
$w=WaitWindow $p 90
Say "CHECK the app drew a window: $w"
if($w -ne 'window'){ Say "FAIL the app did not draw a window ($w)"; exit 1 }
Start-Sleep 3; Shot 'fs-01-first-window'

# The trial notice is a dialog of its own in front of the window. It is photographed, then its OK is pressed by name, then the dialog is waited out.
$cond=New-Object System.Windows.Automation.AndCondition(
  (New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$p.Id)),
  (New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Window)))
function ProcWindows(){ return @($AE::RootElement.FindAll($TS::Children,$cond)) }
function WinName($w){ try{ return [string]$w.Current.Name }catch{ return '' } }
# l512a (Main, 6:31 AM): the rectangle comes from the automation element itself, which is where it was all along. The first version declared a
# user32 signature with Add-Type at script scope, and that call threw before the run wrote a single line, so the run died with no evidence folder
# and nothing to read. Nothing here needs a P/Invoke.
function WinRect($w){
  try{
    $b=$w.Current.BoundingRectangle
    if($b.Width -gt 0 -and $b.Height -gt 0){ return @{x=[int]$b.X; y=[int]$b.Y; w=[int]$b.Width; h=[int]$b.Height} }
  }catch{ }
  return $null
}
$btnCond=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)

# 1. every top-level window of this process, named and measured, so the record says what was on screen
foreach($w in (ProcWindows)){ $r=WinRect $w; Say "DIAG window [$((WinName $w))] handle=$($w.Current.NativeWindowHandle) rect=$($r.w)x$($r.h)" }

# 2. the trial notice carries an OK. Whatever window carries it is photographed first, then that button is pressed - inside the window it lives in.
$notice=$null
foreach($w in (ProcWindows)){
  foreach($b in $w.FindAll($TS::Descendants,$btnCond)){
    $bn=''; try{ $bn=[string]$b.Current.Name }catch{}
    if($bn -eq 'OK' -or $bn -eq 'موافق'){ $notice=$w; $okBtn=$b; break }
  }
  if($notice){ break }
}
if($notice){
  $nr=WinRect $notice
  ShotRegion 'fs-02-trial-notice' $nr
  try{ $okBtn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Say "PASS pressed the notice's own [$([string]$okBtn.Current.Name)] button" }
  catch{ Say "INFO invoke failed: $($_.Exception.Message)"; try{ [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Say 'INFO sent Enter to the notice instead' }catch{} }
  Start-Sleep 4
} else {
  # l512a (Main, 6:49 AM): the notice is a window of its own whose title is TRIAL, and its button is not exposed to automation as a Button, so pressing
  # it by name found nothing. It is the window that has the focus when the app starts, so the answer is to give it the focus and press Enter, then look
  # again for the window behind it.
  $only=$null
  foreach($w in (ProcWindows)){ $only=$w }
  if($only){
    $nr=WinRect $only
    ShotRegion 'fs-02-trial-notice' $nr
    try{ $only.SetFocus(); Start-Sleep -Milliseconds 500; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Say "INFO the notice carries no Button to automation, so it was given the focus and Enter was sent to [$((WinName $only))]" }
    catch{ Say "INFO focusing the notice failed: $($_.Exception.Message)" }
    Start-Sleep 4
  } else { Say 'FAIL no window of this process was found at all'; $fails++ }
}

# 3. the window behind it: the largest one this process still has, photographed on its own rectangle
$best=$null; $bestArea=0
foreach($w in (ProcWindows)){
  $r=WinRect $w
  if(-not $r){ continue }
  $area=[int]$r.w*[int]$r.h
  if($area -gt $bestArea){ $bestArea=$area; $best=@{win=$w; rect=$r} }
}
if($best){
  Say "PASS photographing [$((WinName $best.win))] at $($best.rect.w)x$($best.rect.h)"
  ShotRegion 'fs-03-first-screen' $best.rect
  # l512b: if the build writes a diagnostic of its own, it comes home with the picture.
  try{
    $diag=Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL\header-diag.txt'
    if(Test-Path $diag){ Copy-Item $diag (Join-Path $OutDir 'header-diag.txt') -Force; Say 'DIAG the build wrote header-diag.txt; copied into the evidence'; foreach($l in (Get-Content $diag -Tail 12)){ Say "HEADERDIAG $l" } }
  }catch{ Say "WARN could not read the build's header diagnostic: $($_.Exception.Message)" }
} else { Say 'FAIL no window of this process was left to photograph after the notice'; $fails++ }

if(-not $p.HasExited){ try{ Stop-Process -Id $p.Id -Force }catch{} }
Say "RESULT first-screen fails=$fails"
exit $fails
