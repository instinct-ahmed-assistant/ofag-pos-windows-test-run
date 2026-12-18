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
Add-Type -Namespace FS -Name W -MemberDefinition '[DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r); public struct RECT { public int Left, Top, Right, Bottom; }' -ErrorAction SilentlyContinue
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
      try{
        $rc=New-Object FS.W+RECT
        if([FS.W]::GetWindowRect($script:proc.MainWindowHandle,[ref]$rc)){ $r=@{x=$rc.Left; y=$rc.Top; w=($rc.Right-$rc.Left); h=($rc.Bottom-$rc.Top)} }
      }catch{ }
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
function WinRect($w){
  try{
    $rc=New-Object FS.W+RECT
    if([FS.W]::GetWindowRect([IntPtr]$w.Current.NativeWindowHandle,[ref]$rc)){ return @{x=$rc.Left; y=$rc.Top; w=($rc.Right-$rc.Left); h=($rc.Bottom-$rc.Top)} }
  }catch{ }
  return $null
}
$btnCond=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)

# 1. every top-level window of this process, named and measured, so the record says what was on screen
foreach($w in ProcWindows()){ $r=WinRect $w; Say "DIAG window [$((WinName $w))] handle=$($w.Current.NativeWindowHandle) rect=$($r.w)x$($r.h)" }

# 2. the trial notice carries an OK. Whatever window carries it is photographed first, then that button is pressed - inside the window it lives in.
$notice=$null
foreach($w in ProcWindows()){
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
} else { Say 'FAIL no window of this process carries an OK button, so the trial notice could not be dismissed'; $fails++ }

# 3. the window behind it: the largest one this process still has, photographed on its own rectangle
$best=$null; $bestArea=0
foreach($w in ProcWindows()){
  $r=WinRect $w
  if(-not $r){ continue }
  $area=[int]$r.w*[int]$r.h
  if($area -gt $bestArea){ $bestArea=$area; $best=@{win=$w; rect=$r} }
}
if($best){
  Say "PASS photographing [$((WinName $best.win))] at $($best.rect.w)x$($best.rect.h)"
  ShotRegion 'fs-03-first-screen' $best.rect
} else { Say 'FAIL no window of this process was left to photograph after the notice'; $fails++ }

if(-not $p.HasExited){ try{ Stop-Process -Id $p.Id -Force }catch{} }
Say "RESULT first-screen fails=$fails"
exit $fails
