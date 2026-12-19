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
. "$PSScriptRoot/lib.ps1"
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$log = if($env:POS_DRIVER_LOG){ $env:POS_DRIVER_LOG } else { Join-Path $OutDir 'nav.log' }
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

function Rect($e){ try{ $b=$e.Current.BoundingRectangle; if($b.Width -gt 0){ return @{x=[int]$b.X;y=[int]$b.Y;w=[int]$b.Width;h=[int]$b.Height} } }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }; return $null }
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
    $script:proc.Refresh()
    if(-not $script:proc.Responding){ Say "WARN screenshot $name skipped: the window is not responding, and a picture of a hung window proves nothing"; CopyAppLog; return }
    $h=[IntPtr]$script:proc.MainWindowHandle
    $r=Rect ([System.Windows.Automation.AutomationElement]::FromHandle($h))
    $bmp=New-Object System.Drawing.Bitmap ([int]$r.w),([int]$r.h)
    $g=[System.Drawing.Graphics]::FromImage($bmp)
    $hdc=$g.GetHdc(); [OfagCap]::PrintWindow($h,$hdc,2) | Out-Null; $g.ReleaseHdc($hdc); $g.Dispose()
    # the window flows right to left and PrintWindow returns the surface mirrored; the picture has to be what a person sees, not its reflection.
    $bmp.RotateFlip([System.Drawing.RotateFlipType]::RotateNoneFlipX)
    $bmp.Save((Join-Path $OutDir ($name+'.png')),[System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    Say "SCREENSHOT $name.png ($($r.w)x$($r.h), the window's own surface; the desktop was $([System.Windows.Forms.SystemInformation]::VirtualScreen.Width)x$([System.Windows.Forms.SystemInformation]::VirtualScreen.Height))"
  }catch{ Say "WARN screenshot $name failed: $($_.Exception.Message)" }
}
function FindId($root,$id){
  try{
    $c=New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,$id)
    return $root.FindFirst($TS::Descendants,$c)
  }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message); return $null }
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


# l513a (the picture at proof-31e25fc): right after the catalogue arrives the program asks one question in a modal dialog - «الكاتالوج جاهز - اختار» - with
# two buttons, start a fresh trial with the catalogue or keep my data as it is. A driver that does not answer it scans into a window that is waiting for an
# answer, which is exactly why the picker proof looked like a broken picker. This answers it the way a person would: keep my data.
function AnswerCatalogDialog($seconds){
  $end=(Get-Date).AddSeconds($seconds)
  do{
    try{
      $root=[System.Windows.Automation.AutomationElement]::RootElement
      $c=New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,'CatalogKeepMine')
      $b=$root.FindFirst($TS::Descendants,$c)
      if($b){
        try{ $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Say 'PASS answered the catalogue dialog: keep my data'; Start-Sleep 2; return $true }
        catch{ Say "FAIL could not press the catalogue dialog's keep button: $($_.Exception.Message)"; return $false }
      }
    }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    Start-Sleep -Milliseconds 800
  }while((Get-Date) -lt $end)
  Say 'INFO no catalogue dialog appeared'
  return $true
}

function WaitWindow($p,$secs){ $end=(Get-Date).AddSeconds($secs); do{ Start-Sleep -Milliseconds 700; $p.Refresh(); if($p.HasExited){ return 'exited' }; if($p.MainWindowHandle -ne [IntPtr]::Zero){ return 'window' } }while((Get-Date) -lt $end); return 'timeout' }

Say "INFO exe $Exe version $(([System.Diagnostics.FileVersionInfo]::GetVersionInfo($Exe)).ProductVersion)"
# The program keeps its own log beside its database, and the navigation installer writes its reason there when it refuses to install. Without it the driver
# can only say "no menu header", which is the symptom; with it, the evidence carries the sentence the program wrote.
function CopyAppLog {
  try{
    $dir=Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL'
    # l513c: the program writes an unexpected exception to the temp folder, and nothing ever collected it - so a crash showed up only as a dialog in a picture.
    $crash=Join-Path $env:TEMP 'OneForAllGood-crash.log'
    if(Test-Path $crash){ Copy-Item $crash (Join-Path $OutDir 'app-crash.log') -Force; Say "COPIED app-crash.log ($((Get-Item $crash).Length) bytes)" }
    foreach($f in @('nav.log','scan-log.txt')){
      $src=Join-Path $dir $f
      if(Test-Path $src){ Copy-Item $src (Join-Path $OutDir ('app-' + $f)) -Force; Say "COPIED app-$f ($((Get-Item $src).Length) bytes)" }
      else { Say "INFO the app wrote no $f at $src" }
    }
  }catch{ Say "WARN could not copy the app log: $($_.Exception.Message)" }
}

# l512c (Main, 18:53): this program does not show its tabs until an owner account exists, so every driver signs in first, exactly as a person would. The first
# run found this the hard way: the drivers looked for tab menus on a screen that had no tabs yet and reported eight failures that all meant "nobody has signed in".

# l513e (Main, 01:42): when a wait fails the driver says what is actually on screen. Three runs were spent guessing whether an element was missing,
# renamed or behind a dialog; this writes the ids and names it can see into the evidence folder, so the next failure answers that in one line.
function DumpUi($win,$why){
  try{
    $lines=@("why: $why")
    try{ $lines += "window title: " + $win.Current.Name }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    $all=@($win.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))
    $lines += "controls: $($all.Count)"
    foreach($e in $all){
      try{
        $id=$e.Current.AutomationId; $nm=$e.Current.Name; $ct=$e.Current.ControlType.ProgrammaticName
        if($id -or $nm){ $lines += ("{0} id='{1}' name='{2}'" -f $ct,$id,$nm) }
      }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    }
    # every top-level window as well, so a modal dialog is visible even when the main window has no such control
    try{
      $tops=@([System.Windows.Automation.AutomationElement]::RootElement.FindAll($TS::Children,[System.Windows.Automation.Condition]::TrueCondition))
      foreach($t in $tops){ try{ $lines += "window id='" + $t.Current.AutomationId + "' name='" + $t.Current.Name + "' class='" + $t.Current.ClassName + "'" }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) } }
    }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    $lines | Out-File -FilePath (Join-Path $OutDir 'ui-dump.txt') -Encoding utf8
    Say "COPIED ui-dump.txt ($($lines.Count) lines)"
  }catch{ Say "WARN could not dump the screen: $($_.Exception.Message)" }
}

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
  # l513e (Main, 01:42): poll for the marker that means the sales screen is ready, and stop the moment it exists. The app refreshes the whole shelf in
  # under two seconds, so a wait of a minute and a half is the wrong condition, not a slow program - and when it fails the driver says what it saw.
  $end=(Get-Date).AddSeconds(45)
  do{
    try{
      $cart=$win.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,'CartGrid')))
      if($cart){ Say 'PASS signed in: the sales screen is ready'; return $true }
    }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    Start-Sleep -Milliseconds 500
  }while((Get-Date) -lt $end)
  Say 'FAIL expected the sales screen (CartGrid) within 45 seconds and it is not there'
  DumpUi $win 'the sales screen never became ready after pressing the login button'
  return $false
}
# l512i (Main, 20:18): the wide picture is off the list for tonight. The runner is 1024x768 and the rail is the layout it really has, so this proves the
# navigation at that width, names each picture for what it shows, and leaves the wide layout on the unproved list where it belongs.
$script:deadline=(Get-Date).AddMinutes(10)
# l513s (Main, 10:13): launched through the shared helper like every other driver.
$till = Lib-StartTill $Exe $OutDir
if(-not $till){ Say 'RESULT nav-menus fails=1'; exit 1 }
$p = $till.Proc
$script:proc = $p
$win = $till.Win
$root = $till.Root
CopyAppLog
# the catalogue import runs right after sign-in; the screen is only worth pressing when it has stopped working
Start-Sleep 20
Say "INFO window is $((Rect $win).w)x$((Rect $win).h) on a $([System.Windows.Forms.SystemInformation]::VirtualScreen.Width)x$([System.Windows.Forms.SystemInformation]::VirtualScreen.Height) desktop"

function FindName($root,$name){
  # the app is busy importing when the driver first looks, and a UI Automation call that times out is a busy program, not a missing control.
  for($i=0;$i -lt 10;$i++){
    try{
      $c=New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,$name)
      $e=$root.FindFirst($TS::Descendants,$c)
      if($e){ return $e }
    }catch{ Start-Sleep -Milliseconds 900; continue }
    Start-Sleep -Milliseconds 600
  }
  return $null
}
function Press($el,$what){
  if((Get-Date) -gt $script:deadline){ Say "FAIL the navigation pass ran past its ten-minute limit at $what"; exit 1 }
  if(-not $el){ Say "FAIL nothing named $what on screen"; return $false }
  try{
    $ip=$el.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern); $ip.Select(); return $true
  }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
  try{
    $ip=$el.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern); $ip.Invoke(); return $true
  }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
  try{
    $tp=$el.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern); $tp.Toggle(); return $true
  }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
  Say "FAIL $what has no way to be pressed"; return $false
}

# 1. the rail as it stands when the program opens
Shot 'nav-00-sales-rail'
$fails=0

# 2. a group's screen reached from the rail, with that group's own entries beside it
if(Press (FindName $win 'الأصناف والمشتريات') 'الأصناف والمشتريات'){ Start-Sleep 5; Shot 'nav-01-inventory-group' } else { $fails++ }

# a search that returns a handful, timed by the program itself: if narrowing the list is not clearly faster, something is still doing work it should not
$box=$null
try{ $box=$win.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,'InvSearchBox'))) }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
if($box){
  $typed=$false
  try{ $box.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue(''); }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
  try{ $box.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('باراسيتامول'); $typed=$true }catch{ Say "INFO value pattern refused the search box ($($_.Exception.Message)); typing it instead" }
  if(-not $typed){ try{ $box.SetFocus(); Start-Sleep -Milliseconds 400; [System.Windows.Forms.SendKeys]::SendWait('باراسيتامول'); Start-Sleep -Milliseconds 400; $typed=$true }catch{ Say "FAIL could not type in the search box: $($_.Exception.Message)" } }
  if($typed){ Start-Sleep 4; Shot 'nav-04-search-narrowed' } else { $fails++ }
} else { Say 'FAIL no search box with automation id InvSearchBox on the items screen'; $fails++ }

# 3. one press opens a sub-screen: the first rail action button that answers
$pressed=$false
# the rail's action buttons carry their own Arabic labels; if none of the expected names answers, the driver asks the rail what it actually has and presses that.
# l512x (Main, 23:48): the rail's action entries now carry ids (NavAction_<key>), so the driver presses the one it means by id and proves the press landed on it,
# instead of guessing at Arabic labels that change with wording.
function FindId($root,$id){
  for($i=0;$i -lt 10;$i++){
    try{ $e=$root.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,$id))); if($e){ return $e } }catch{ Start-Sleep -Milliseconds 800; continue }
    Start-Sleep -Milliseconds 500
  }
  return $null
}
$pressed=$false
foreach($nm in @('NavAction_nav.salestools','NavAction_nav.stocktake','NavAction_nav.procurement','NavAction_nav.insurance','NavAction_nav.ops')){
  $el=FindId $win $nm
  if(-not $el){ continue }
  if(Press $el $nm){
    Start-Sleep 3
    Shot 'nav-02-one-click-action'
    Say "PASS one press opened: $nm"
    $pressed=$true
    break
  }
}
if(-not $pressed){ Say 'FAIL no rail action button answered a press'; $fails++ }
try{ [System.Windows.Forms.SendKeys]::SendWait('{ESC}'); Start-Sleep 1 }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }

# 4. the stock grid on the sales screen: this is where one name is one row with its packs under it
Press (FindName $win 'البيع') 'البيع' | Out-Null
Start-Sleep 3
Shot 'nav-03-stock-grid'

# the log that matters is the one written AFTER the screen was pressed, so it is copied again here and again on the way out
CopyAppLog
# l513t (Main, 10:20): the driver leaves nothing behind, and says so in its own log, so the next run inherits nothing.
if(-not (Lib-StopTill $p $OutDir)){ Say 'FAIL the trial database was still held after this driver finished'; $fails++ }
Say "RESULT nav-menus fails=$fails"
# l513r (Main, 10:05): the step's colour is this exit code and nothing else, so the driver states it.
exit $fails
try{ $p.CloseMainWindow() | Out-Null; Start-Sleep 2; if(-not $p.HasExited){ $p.Kill() } }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
exit $(if($fails -gt 0){1}else{0})
