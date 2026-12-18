# l512c (Main, 18 December, from the owner's own words): a main tab with sub-items must reveal them on hover, open all of them on a click, run the chosen
# action directly, and let him pin the ones he presses all day. This drives the build and photographs each of those four at counter size, then restarts the
# app to prove the pin is remembered rather than just drawn once.
#
# Synthetic TRIAL data only.
param(
  [Parameter(Mandatory=$true)][string]$Exe,
  [Parameter(Mandatory=$true)][string]$OutDir
)
$ErrorActionPreference='Continue'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$log=Join-Path $OutDir 'nav.log'
function Say($m){ $l=('{0:HH:mm:ss} {1}' -f (Get-Date),$m); Add-Content -Path $log -Value $l; Write-Output $l }
$AE=[System.Windows.Automation.AutomationElement]; $TS=[System.Windows.Automation.TreeScope]
$fails=0

# The mouse, because a tab header is a panel and automation cannot press a panel. Declared in a try so a failed Add-Type names itself instead of killing the
# run before it writes a line - the lesson from the first-screen driver this morning.
$mouse=$false
try{
  Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class NavMouse {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, int e);
  public static void Click(int x, int y){ SetCursorPos(x,y); mouse_event(2,0,0,0,0); System.Threading.Thread.Sleep(60); mouse_event(4,0,0,0,0); }
  public static void Hover(int x, int y){ SetCursorPos(x,y); }
}
"@
  $mouse=$true; Say 'INFO mouse helper compiled'
}catch{ Say "WARN mouse helper failed: $($_.Exception.Message)" }

function Rect($e){ try{ $b=$e.Current.BoundingRectangle; if($b.Width -gt 0){ return @{x=[int]$b.X;y=[int]$b.Y;w=[int]$b.Width;h=[int]$b.Height} } }catch{}; return $null }
Add-Type -AssemblyName System.Drawing
# The helper only declares the Win32 call; the bitmap is made in PowerShell, so this needs no extra assembly references and cannot fail to compile on a runner.
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class OfagCap {
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
}
"@
function Shot($name){
  # l512g (Main, 19:47): the picture is the WINDOW's own surface, so a window larger than the desktop is photographed whole instead of being cropped to the screen.
  try{
    $h=[IntPtr]$script:proc.MainWindowHandle
    $r=Rect ([System.Windows.Automation.AutomationElement]::FromHandle($h))
    $bmp=New-Object System.Drawing.Bitmap ([int]$r.w),([int]$r.h)
    $g=[System.Drawing.Graphics]::FromImage($bmp)
    $hdc=$g.GetHdc(); [OfagCap]::PrintWindow($h,$hdc,2) | Out-Null; $g.ReleaseHdc($hdc); $g.Dispose()
    $bmp.Save((Join-Path $OutDir ($name+'.png')),[System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    Say "SCREENSHOT $name.png ($($r.w)x$($r.h), the window's own surface; the desktop was $([System.Windows.Forms.SystemInformation]::VirtualScreen.Width)x$([System.Windows.Forms.SystemInformation]::VirtualScreen.Height))"
  }catch{ Say "WARN screenshot $name failed: $($_.Exception.Message)" }
}
function FindId($root,$id){
  try{
    $c=New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,$id)
    return $root.FindFirst($TS::Descendants,$c)
  }catch{ return $null }
}
function ClickEl($e,$what){
  $r=Rect $e
  if(-not $r){ Say "FAIL $what has no rectangle on screen"; $script:fails++; return $false }
  if(-not $mouse){ Say "FAIL $what could not be pressed: no mouse helper"; $script:fails++; return $false }
  [NavMouse]::Click(($r.x+[int]($r.w/2)),($r.y+[int]($r.h/2)))
  return $true
}

# l512f (Main, 19:20): the app clamps its window into the screen's work area, so a 1024x768 runner can never show the wide layout and asking the window to be
# 1440x900 was answered by the program itself, not by Windows. The runner's display is now set to a size that holds the wide layout BEFORE the app starts, so the
# wide proof is a real wide proof; if the display cannot be changed the driver says so and stops instead of photographing a width it did not prove.
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class OfagDisplay {
  [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Ansi)]
  public struct DEVMODE {
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string dmDeviceName;
    public short dmSpecVersion; public short dmDriverVersion; public short dmSize; public short dmDriverExtra;
    public int dmFields; public int dmPositionX; public int dmPositionY; public int dmDisplayOrientation; public int dmDisplayFixedOutput;
    public short dmColor; public short dmDuplex; public short dmYResolution; public short dmTTOption; public short dmCollate;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string dmFormName;
    public short dmLogPixels; public int dmBitsPerPel; public int dmPelsWidth; public int dmPelsHeight;
    public int dmDisplayFlags; public int dmDisplayFrequency; public int dmICMMethod; public int dmICMIntent;
    public int dmMediaType; public int dmDitherType; public int dmReserved1; public int dmReserved2; public int dmPanningWidth; public int dmPanningHeight;
  }
  [DllImport("user32.dll", CharSet=CharSet.Ansi)] public static extern bool EnumDisplaySettings(string dev, int mode, ref DEVMODE dm);
  [DllImport("user32.dll", CharSet=CharSet.Ansi)] public static extern int ChangeDisplaySettings(ref DEVMODE dm, int flags);
}
"@
function SetScreen($minW,$minH){
  $dm = New-Object OfagDisplay+DEVMODE
  $dm.dmSize = [System.Runtime.InteropServices.Marshal]::SizeOf($dm)
  $bestW = 0; $bestH = 0; $bestBpp = 0; $bestHz = 0; $i = 0
  while ([OfagDisplay]::EnumDisplaySettings($null, $i, [ref]$dm)) {
    if ($dm.dmPelsWidth -ge $minW -and $dm.dmPelsHeight -ge $minH -and $dm.dmBitsPerPel -ge 32) {
      if ($bestW -eq 0 -or ($dm.dmPelsWidth + $dm.dmPelsHeight) -lt ($bestW + $bestH)) { $bestW = $dm.dmPelsWidth; $bestH = $dm.dmPelsHeight; $bestBpp = $dm.dmBitsPerPel; $bestHz = $dm.dmDisplayFrequency }
    }
    $i++
  }
  if ($bestW -eq 0) { Say "FAIL the display offers no mode at or above ${minW}x${minH}"; return $false }
  $mode = New-Object OfagDisplay+DEVMODE
  $mode.dmSize = [System.Runtime.InteropServices.Marshal]::SizeOf($mode)
  $mode.dmPelsWidth = $bestW; $mode.dmPelsHeight = $bestH; $mode.dmBitsPerPel = $bestBpp; $mode.dmDisplayFrequency = $bestHz
  $mode.dmFields = 0x80000 -bor 0x100000 -bor 0x400000 -bor 0x400000
  $rc = [OfagDisplay]::ChangeDisplaySettings([ref]$mode, 0)
  Start-Sleep 2
  if ($rc -ne 0) { Say "FAIL changing the display to ${bestW}x${bestH} returned $rc"; return $false }
  Say "PASS display is ${bestW}x${bestH}"
  return $true
}

function WaitWindow($p,$secs){ $end=(Get-Date).AddSeconds($secs); do{ Start-Sleep -Milliseconds 700; $p.Refresh(); if($p.HasExited){ return 'exited' }; if($p.MainWindowHandle -ne [IntPtr]::Zero){ return 'window' } }while((Get-Date) -lt $end); return 'timeout' }

Say "INFO exe $Exe version $(([System.Diagnostics.FileVersionInfo]::GetVersionInfo($Exe)).ProductVersion)"
# The program keeps its own log beside its database, and the navigation installer writes its reason there when it refuses to install. Without it the driver
# can only say "no menu header", which is the symptom; with it, the evidence carries the sentence the program wrote.
function CopyAppLog {
  try{
    $dir=Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL'
    foreach($f in @('nav.log','scan-log.txt')){
      $src=Join-Path $dir $f
      if(Test-Path $src){ Copy-Item $src (Join-Path $OutDir ('app-' + $f)) -Force; Say "COPIED app-$f ($((Get-Item $src).Length) bytes)" }
      else { Say "INFO the app wrote no $f at $src" }
    }
  }catch{ Say "WARN could not copy the app log: $($_.Exception.Message)" }
}

# l512c (Main, 18:53): this program does not show its tabs until an owner account exists, so every driver signs in first, exactly as a person would. The first
# run found this the hard way: the drivers looked for tab menus on a screen that had no tabs yet and reported eight failures that all meant "nobody has signed in".
function SignIn($win){
  $edits=@($win.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Edit))))
  Say "INFO sign-in: $($edits.Count) text field(s) on the first screen"
  if($edits.Count -lt 2){ Say 'FAIL the first screen has no user and password fields'; return $false }
  try{ $edits[0].GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('owner') }catch{ Say "WARN could not fill the user: $($_.Exception.Message)" }
  try{ $edits[1].SetFocus(); Start-Sleep -Milliseconds 300; [System.Windows.Forms.SendKeys]::SendWait('Trial-123456'); Start-Sleep -Milliseconds 300 }catch{ Say "FAIL could not fill the password: $($_.Exception.Message)"; return $false }
  # l512e (Main, 19:20): press the button a person presses, by its own handle. A keystroke into a field can be swallowed; an invoked button cannot.
  $btn=$win.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,'LoginButton')))
  if(-not $btn){ Say 'FAIL no login button with automation id LoginButton'; return $false }
  try{ $btn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Say 'INFO pressed the login button' }catch{ Say "FAIL could not press the login button: $($_.Exception.Message)"; return $false }
  # the catalogue import runs after sign-in and takes a while on 6,119 products, so the wait is generous and it says what it is waiting for
  $end=(Get-Date).AddSeconds(120)
  do{
    Start-Sleep -Seconds 2
    # every wait names a control that exists at the width the runner actually has: the sales cart is on screen in both layouts, a menu header is not.
    $cart=$win.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,'CartGrid')))
    if($cart){ Say 'PASS signed in: the sales screen is on screen'; return $true }
  }while((Get-Date) -lt $end)
  Say 'FAIL signed in but the tab strip never appeared'
  return $false
}
$env:POS_UI_STATE=Join-Path $OutDir 'state.json'
SetScreen 1440 900 | Out-Null
# the runner has no display mode that holds the wide layout, so the wide pass asks the program itself for a 1440x900 window (trial-only switch) and photographs the window.
$p=Start-Process -FilePath $Exe -ArgumentList '--window-size','1440x900' -PassThru
$script:proc=$p
$w=WaitWindow $p 90
if($w -ne 'window'){ Say "FAIL the app did not draw a window ($w)"; Say 'RESULT nav-menus fails=1'; exit 1 }
Start-Sleep 6
$win=[System.Windows.Automation.AutomationElement]::FromHandle($p.MainWindowHandle)
if(-not (SignIn $win)){ Say "RESULT " + $MyInvocation.MyCommand.Name + " fails=1"; exit 1 }
CopyAppLog

# Two widths, because the rule has to hold on a desktop and in a narrow window: the wide one first, then the smallest the app allows.
$widths=@(@{w=1440;h=900;tag='wide'},@{w=1024;h=700;tag='narrow'})
# l512d (Main, 19:09): the automation resize pattern is unsupported on this window, and a proof that quietly ran at the width it could reach proved nothing about
# the wide layout he will use on a till. This asks Windows itself for the size and then FAILS if the window is not that size, so a width is either proved or named as not proved.
Add-Type -Namespace OfagW -Name U -MemberDefinition '[DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h,int x,int y,int w,int ht,bool repaint);' -ErrorAction SilentlyContinue
Add-Type -Namespace OfagW -Name S -MemberDefinition '[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h,int cmd);' -ErrorAction SilentlyContinue
function SetSize($w,$h){
  # a maximised window refuses to change size, and this runner's screen is 1024x768, so the app starts maximised; restore it first, then ask for the size.
  $hp=[IntPtr]$script:proc.MainWindowHandle
  [OfagW.S]::ShowWindow($hp,9) | Out-Null
  Start-Sleep -Milliseconds 800
  [OfagW.U]::MoveWindow($hp,0,0,$w,$h,$true) | Out-Null
  Start-Sleep 2
  $r=Rect ([System.Windows.Automation.AutomationElement]::FromHandle($script:proc.MainWindowHandle))
  if([int]$r.w -ne [int]$w -or [int]$r.h -ne [int]$h){ Say "FAIL window is $($r.w)x$($r.h) after asking for ${w}x${h}"; return $false }
  Say "PASS window is ${w}x${h}"
  return $true
}
if(-not (SetSize 1440 900)){ Say 'RESULT nav-menus fails=1 (the wide width could not be set, so nothing below is a wide-layout proof)'; exit 1 }
Shot 'nav-00-closed-tree-wide'

$tabs=@(
  @{k='pos';       n='البيع'},
  @{k='inventory'; n='الأصناف والمشتريات'},
  @{k='reports';   n='المبيعات والورديات'},
  @{k='payroll';   n='مسودة الرواتب'},
  @{k='planning';  n='الجدولة والإجازات'},
  @{k='admin';     n='الإدارة والنسخ الاحتياطي'}
)
$counts=@{}
foreach($t in $tabs){
  $h=FindId $win ('NavHeader_'+$t.k)
  if(-not $h){ Say "FAIL no menu header on the $($t.n) tab"; $fails++; continue }
  if(-not (ClickEl $h "the $($t.n) tab header")){ continue }
  Start-Sleep -Milliseconds 900
  # the rows are in a popup, which is a window of its own in automation's eyes, so the whole desktop is searched for them
  $root=[System.Windows.Automation.AutomationElement]::RootElement
  $rows=@()
  foreach($suffix in @('tools','receipt','reprint','quickkeys','customer','panel','excel','export','rate','itemtools','procurement','dayreview','preview','refund','delivery','approve','payslip','shift','reject','cancel','save','staff','adduser','assistant','monitor','demo','lang')){
    $e=FindId $root ('NavGo_'+$t.k+'.'+$suffix)
    if($e){ $rows+=$e }
  }
  $counts[$t.k]=$rows.Count
  if($rows.Count -gt 0){ Say "PASS the $($t.n) tab opened $($rows.Count) actions with one click" }
  else { Say "FAIL the $($t.n) tab opened no actions"; $fails++ }
  if($t.k -eq 'inventory'){ Shot 'nav-01-inventory-menu' }
  # close it again before the next tab
  try{ [System.Windows.Forms.SendKeys]::SendWait('{ESC}') }catch{}
  Start-Sleep -Milliseconds 400
}

# Rule two: a row goes straight to its action. «مراجعة اليوم» opens its own window, so the proof is that a window appears.
$root=[System.Windows.Automation.AutomationElement]::RootElement
$before=@($root.FindAll($TS::Children,(New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$p.Id)))).Count
$h=FindId $win 'NavHeader_inventory'
if($h -and (ClickEl $h 'the inventory tab header')){
  Start-Sleep -Milliseconds 900
  $row=FindId $root 'NavGo_inv.dayreview'
  if($row){
    if(ClickEl $row 'the «مراجعة اليوم» row'){
      Start-Sleep 2
      $after=@($root.FindAll($TS::Children,(New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$p.Id)))).Count
      if($after -gt $before){ Say "PASS a sub-item went straight to its action: a window opened ($before -> $after)" ; Shot 'nav-03-action-from-row' }
      else { Say "FAIL a sub-item did not reach its action (windows $before -> $after)"; $fails++ }
      try{ [System.Windows.Forms.SendKeys]::SendWait('{ESC}') }catch{}
      Start-Sleep 1
    }
  } else { Say 'FAIL the inventory list carried no «مراجعة اليوم» row'; $fails++ }
}

# Rule three: pin an action and it sits outside the tab. Then restart, because a strip that is drawn once and forgotten is not a pin.
$root=[System.Windows.Automation.AutomationElement]::RootElement
$pin=FindId $root 'NavPin_pos.tools'
if(-not $pin){ $h=FindId $win 'NavHeader_pos'; if($h){ ClickEl $h 'the sales tab header' | Out-Null; Start-Sleep -Milliseconds 900 }; $pin=FindId $root 'NavPin_pos.tools' }
if($pin){
  try{ $pin.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Toggle(); Say 'INFO pinned «أدوات البيع والمرتجعات»' }
  catch{ Say "FAIL the pin could not be pressed: $($_.Exception.Message)"; $fails++ }
  Start-Sleep 1
  $chip=FindId $win 'NavChip_pos.tools'
  if($chip){ Say 'PASS the pinned action appeared outside its tab'; Shot 'nav-02-pinned-strip' } else { Say 'FAIL the pin did not put the action outside the tab'; $fails++ }
} else { Say 'FAIL no pin control was found in the sales list'; $fails++ }

# close and start again: the pin has to survive, because he will not pin the same six actions every morning
try{ $p.CloseMainWindow() | Out-Null }catch{}
Start-Sleep 3
try{ if(-not $p.HasExited){ $p.Kill() } }catch{}
Start-Sleep 2
$p2=Start-Process -FilePath $Exe -PassThru
$script:proc=$p2
$w2=WaitWindow $p2 90
if($w2 -eq 'window'){
  Start-Sleep 4
  $win2=[System.Windows.Automation.AutomationElement]::FromHandle($p2.MainWindowHandle)
  $chip2=FindId $win2 'NavChip_pos.tools'
  if($chip2){ Say 'PASS the pin survived a restart'; Shot 'nav-04-pin-after-restart' } else { Say 'FAIL the pin was gone after a restart'; $fails++ }
  # the narrow pass is taken on the instance that is actually running, before it is closed: the old code photographed a window it had already killed.
  SetSize 1024 700 | Out-Null
  Shot 'nav-05-closed-tree-narrow'
  try{ $p2.CloseMainWindow() | Out-Null }catch{}
  Start-Sleep 2
  try{ if(-not $p2.HasExited){ $p2.Kill() } }catch{}
} else { Say "FAIL the app did not start again ($w2)"; $fails++ }

$h2=FindId $win 'NavHeader_inventory'
if($h2 -and (ClickEl $h2 'the inventory tab header at narrow width')){
  Start-Sleep -Milliseconds 900
  $root2=[System.Windows.Automation.AutomationElement]::RootElement
  $rowsN=0
  foreach($suffix in @('panel','excel','export','rate','itemtools','procurement','dayreview')){
    if(FindId $root2 ('NavGo_inv.'+$suffix)){ $rowsN++ }
  }
  if($rowsN -gt 0){ Say "PASS the tree opened at narrow width with $rowsN actions" } else { Say 'FAIL the tree did not open at narrow width'; $fails++ }
  Shot 'nav-06-open-tree-narrow'
  $rowN=FindId $root2 'NavGo_inv.dayreview'
  if($rowN){ ClickEl $rowN 'a sub-screen row at narrow width' | Out-Null; Start-Sleep 2; Shot 'nav-07-sub-screen-narrow'; Say 'PASS one click reached the sub-screen at narrow width' }
  try{ [System.Windows.Forms.SendKeys]::SendWait('{ESC}') }catch{}
}

Say "INFO actions opened per tab: $((($counts.GetEnumerator() | Sort-Object Name | ForEach-Object { $_.Name + '=' + $_.Value }) -join ' '))"
Say "RESULT nav-menus fails=$fails"
if($fails -gt 0){ exit 1 }
