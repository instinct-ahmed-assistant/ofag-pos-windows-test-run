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
function Shot($name){
  try{
    # The app's own rectangle when there is one: the runner keeps a console window on top of the desktop, and a picture of the desktop is a picture
    # of that console with the app behind it.
    $r=$null
    if($script:proc -and -not $script:proc.HasExited){
      try{
        Add-Type -Namespace FS -Name W -MemberDefinition '[DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r); public struct RECT { public int Left, Top, Right, Bottom; }' -ErrorAction SilentlyContinue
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
$dlg=$null
foreach($win in $AE::RootElement.FindAll($TS::Children,$cond)){
  $name=''; try{ $name=[string]$win.Current.Name }catch{}
  if($win.Current.NativeWindowHandle -ne $p.MainWindowHandle){ $dlg=$win; Say "DIAG dialog window: [$name] class=$($win.Current.ClassName)" }
}
# l512a (Main, 6:19 AM): the notice is drawn inside the main window, not as a window of its own, so the OK that dismisses it lives in that window's
# tree. The first version looked only for a second top-level window, found none, and photographed the notice twice.
if(-not $dlg){
  $main=$AE::FromHandle($p.MainWindowHandle)
  $btnCond=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)
  foreach($b in $main.FindAll($TS::Descendants,$btnCond)){
    $bn=''; try{ $bn=[string]$b.Current.Name }catch{}
    Say "DIAG main-window button: [$bn]"
    if($bn -eq 'OK' -or $bn -eq 'موافق'){
      try{ $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Say "PASS pressed the notice's own [$bn] button inside the window"; $dlg=$main }catch{ Say "INFO invoke of [$bn] failed: $($_.Exception.Message)" }
      break
    }
  }
}
if($dlg){
  Shot 'fs-02-trial-notice'
  $btnCond=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)
  $pressed=($dlg -eq $main)
  foreach($b in $(if($pressed){ @() } else { $dlg.FindAll($TS::Descendants,$btnCond) })){
    $bn=''; try{ $bn=[string]$b.Current.Name }catch{}
    Say "DIAG dialog button: [$bn]"
    if($bn -eq 'OK' -or $bn -eq 'موافق'){
      try{ $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); $pressed=$true; Say "PASS pressed the notice's own [$bn] button" }catch{ Say "INFO invoke of [$bn] failed: $($_.Exception.Message)" }
      break
    }
  }
  if(-not $pressed){ try{ $dlg.SetFocus(); Start-Sleep -Milliseconds 400; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); $pressed=$true; Say 'INFO no button matched by name, so Enter was sent to the dialog' }catch{} }
  if(-not $pressed){ Say 'FAIL the trial notice could not be dismissed, so the screen behind it was never photographed'; $fails++ }
  Start-Sleep 3
} else { Say 'INFO no second window of this process was found; the app may draw its notice inside the main window' }

# The window behind the notice, at the size the runner gives it.
try{ $p.Refresh(); if(-not $p.HasExited){ Start-Sleep 2; Shot 'fs-03-first-screen' } }catch{}
if(-not $p.HasExited){ try{ Stop-Process -Id $p.Id -Force }catch{} }
Say "RESULT first-screen fails=$fails"
exit $fails
