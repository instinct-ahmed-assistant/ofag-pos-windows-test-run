# l513q (Main, 09:36): one launch sequence for every driver, so no driver has to remember how the app starts. Three things went wrong in three drivers
# that all had their own copy of this: the state hook was missing, the app was launched twice, and the trial notice was never answered. They live here
# once, and a driver that uses this cannot repeat any of them.
#
# Dot-source it:  . "$PSScriptRoot/lib.ps1"
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes
$AE=[System.Windows.Automation.AutomationElement]; $TS=[System.Windows.Automation.TreeScope]

# l513u (Main, 10:30): a catch that discards its exception makes a red step unreadable - that is what hid the picker's real failure. Every catch in these
# scripts now records the exception's own text here, and a gate refuses a bare catch, so nothing can be swallowed silently again.
$script:LibOut=$null
function Lib-Note($m){ if($script:LibOut){ Lib-Say $script:LibOut $m } }

function Lib-Say($OutDir,$m){
  $script:LibOut=$OutDir
  $log = if($env:POS_DRIVER_LOG){ $env:POS_DRIVER_LOG } else { Join-Path $OutDir 'driver.log' }
  $l=('{0:HH:mm:ss} {1}' -f (Get-Date),$m)
  Add-Content -Path $log -Value $l
  Write-Output $l
}

function Lib-FindId($root,$id){
  try{ return $root.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,$id))) }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message); return $null }
}

function Lib-Rect($e){ try{ $b=$e.Current.BoundingRectangle; if($b.Width -gt 0){ return @{x=[int]$b.X;y=[int]$b.Y;w=[int]$b.Width;h=[int]$b.Height} } }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }; return $null }

function Lib-Shot($proc,$OutDir,$name){
  try{
    $r=$null
    if($proc -and -not $proc.HasExited){ try{ $r=Lib-Rect ([System.Windows.Automation.AutomationElement]::FromHandle($proc.MainWindowHandle)) }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) } }
    if(-not $r){ $b=[System.Windows.Forms.SystemInformation]::VirtualScreen; $r=@{x=$b.Left;y=$b.Top;w=$b.Width;h=$b.Height} }
    $bmp=New-Object System.Drawing.Bitmap $r.w,$r.h
    $g=[System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($r.x,$r.y,0,0,$bmp.Size)
    $bmp.Save((Join-Path $OutDir ($name+'.png')),[System.Drawing.Imaging.ImageFormat]::Png)
    Lib-Say $OutDir "SCREENSHOT $name.png"
  }catch{ Lib-Say $OutDir "WARN screenshot $name failed: $($_.Exception.Message)" }
}

function Lib-DumpUi($win,$OutDir,$why,$file='ui-dump.txt'){
  try{
    $lines=@("why: $why")
    try{ $lines += "window title: " + $win.Current.Name }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    try{ $lines += "signed in already: " + (Lib-SignedIn $win) }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    try{ $lines += "window class: " + $win.Current.ClassName }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    $all=@($win.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))
    $lines += "controls: $($all.Count)"
    foreach($e in $all){ try{ $id=$e.Current.AutomationId; $nm=$e.Current.Name; $ct=$e.Current.ControlType.ProgrammaticName; if($id -or $nm){ $lines += ("{0} id='{1}' name='{2}'" -f $ct,$id,$nm) } }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) } }
    try{ foreach($t in @([System.Windows.Automation.AutomationElement]::RootElement.FindAll($TS::Children,[System.Windows.Automation.Condition]::TrueCondition))){ try{ $lines += "window id='" + $t.Current.AutomationId + "' name='" + $t.Current.Name + "'" }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) } } }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    # every visible label, in one line, because the answer to "which screen am I on" is usually a sentence on the screen rather than a control id
    try{
      $labels=@($all | ForEach-Object { try{ if($_.Current.Name){ $_.Current.Name } }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) } } | Where-Object { $_ } | Select-Object -First 60)
      $lines += ("labels: " + ($labels -join ' / '))
    }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    $lines | Out-File -FilePath (Join-Path $OutDir $file) -Encoding utf8
    Lib-Say $OutDir "COPIED $file ($($lines.Count) lines)"
  }catch{ Lib-Say $OutDir "WARN could not dump the screen: $($_.Exception.Message)" }
}

function Lib-WaitWindow($p,$secs){ $end=(Get-Date).AddSeconds($secs); do{ Start-Sleep -Milliseconds 700; $p.Refresh(); if($p.HasExited){ return 'exited' }; if($p.MainWindowHandle -ne [IntPtr]::Zero){ return 'window' } }while((Get-Date) -lt $end); return 'timeout' }

function Lib-DismissTrialNotice($p,$OutDir){
  # A build without the harness compiles in still shows the trial notice. It is answered by its own button, and the fact that it had to be is logged.
  try{
    $rootEl=[System.Windows.Automation.AutomationElement]::RootElement
    $cond=[System.Windows.Automation.PropertyCondition]::new($AE::ProcessIdProperty,$p.Id)
    foreach($w in @($rootEl.FindAll($TS::Children,$cond))){
      if($w.Current.Name -eq 'TRIAL'){
        $ok=$w.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)))
        if($ok){ $ok.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); $null = Lib-Say $OutDir 'INFO dismissed the trial notice by its own button'; Start-Sleep 2; return $true }
      }
    }
  }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
  return $false
}


# l513v (Main, 10:34): a field that was never filled looks exactly like a feature that does not work. Every value a driver types is now set through the
# control's own value pattern where it has one, read straight back, and the read-back is the assertion - so an empty box can never reach the next step.
function Lib-SetField($OutDir,$control,$what,$value){
  if(-not $control){ $null = Lib-Say $OutDir ("FAIL there is no " + $what + " to type into"); return $false }
  $set = $false
  try{ $control.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($value); $set = $true }
  catch{ $null = Lib-Say $OutDir ("WARN the value pattern refused " + $what + ": " + $_.Exception.Message) }
  if(-not $set){
    try{ $control.SetFocus(); Start-Sleep -Milliseconds 250; [System.Windows.Forms.SendKeys]::SendWait($value); Start-Sleep -Milliseconds 250; $set = $true }
    catch{ $null = Lib-Say $OutDir ("FAIL could not type into " + $what + ": " + $_.Exception.Message); return $false }
  }
  $got = $null
  try{ $got = $control.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{ $null = Lib-Say $OutDir ("WARN could not read " + $what + " back: " + $_.Exception.Message) }
  if($got -eq $value){ $null = Lib-Say $OutDir ("PASS " + $what + " holds what was typed: '" + $got + "'"); return $true }
  $null = Lib-Say $OutDir ("FAIL " + $what + " does not hold what was typed: wanted '" + $value + "', read back '" + $got + "'")
  return $false
}

function Lib-SignedIn($win){ return ($null -ne (Lib-FindId $win 'CartGrid')) }

# Ask for a control by id. If it is not there, the tree, the labels and the signed-in state land in the evidence folder before the driver fails, so no run
# ends without a picture of what was actually on screen.
function Lib-Require($win,$OutDir,$id,$what){
  $found = Lib-FindId $win $id
  if($found){ return $found }
  Lib-DumpUi $win $OutDir ("the driver needed " + $what + " (id " + $id + ") and it is not on this screen")
  $null = Lib-Say $OutDir ("FAIL no " + $what + " on screen (id " + $id + ")")
  return $null
}

function Lib-SignIn($win,$OutDir){
  $edits=@($win.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Edit))))
  $null = Lib-Say $OutDir "INFO sign-in: $($edits.Count) text field(s) on the first screen"
  if($edits.Count -lt 2){ return $false }
  if(-not (Lib-SetField $OutDir $edits[0] 'the username field' 'owner')){ return $false }
  try{ $edits[1].SetFocus(); Start-Sleep -Milliseconds 300; [System.Windows.Forms.SendKeys]::SendWait('Trial-123456'); Start-Sleep -Milliseconds 300; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}') }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message); return $false }
  $end=(Get-Date).AddSeconds(45)
  do{ if(Lib-SignedIn $win){ return $true }; Start-Sleep -Milliseconds 500 }while((Get-Date) -lt $end)
  return $false
}

function Lib-AnswerCatalogDialog($OutDir,$seconds){
  $end=(Get-Date).AddSeconds($seconds)
  do{
    try{
      $b=[System.Windows.Automation.AutomationElement]::RootElement.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,'CatalogKeepMine')))
      if($b){ $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); $null = Lib-Say $OutDir 'PASS answered the catalogue dialog: keep my data'; Start-Sleep 2; return $true }
    }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    Start-Sleep -Milliseconds 800
  }while((Get-Date) -lt $end)
  $null = Lib-Say $OutDir 'INFO no catalogue dialog appeared'
  return $true
}


# l513t (Main, 10:20): a proof that can be poisoned by its own predecessor is not a proof. Every launch now starts from a known state - no leftover copy of
# the app is running, and the trial database file is free - and every driver checks the same thing again when it ends, so the next run inherits nothing.
function Lib-TrialDbPath(){
  return (Join-Path (Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL') 'pharmacy.db')
}

function Lib-KillLeftovers($Exe,$OutDir){
  $name = [System.IO.Path]::GetFileNameWithoutExtension($Exe)
  $left = @(Get-Process -Name $name -ErrorAction SilentlyContinue)
  foreach($proc in $left){
    try{ $null = Lib-Say $OutDir ("INFO killing a leftover copy of the app: pid " + $proc.Id); Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
  }
  if($left.Count -gt 0){ Start-Sleep 2 }
  return $left.Count
}

function Lib-AssertDbFree($OutDir,$when){
  $db = Lib-TrialDbPath
  if(-not (Test-Path $db)){ $null = Lib-Say $OutDir "INFO no trial database yet at $db ($when)"; return $true }
  try{
    $fs = [System.IO.File]::Open($db,'Open','ReadWrite','None')
    $fs.Close()
    $null = Lib-Say $OutDir "PASS the trial database is free ($when): $db"
    return $true
  }catch{
    $null = Lib-Say $OutDir "FAIL the trial database is still held ($when): $db - $($_.Exception.Message)"
    return $false
  }
}

function Lib-StopTill($proc,$OutDir){
  try{ if($proc -and -not $proc.HasExited){ $proc.Kill($true); $proc.WaitForExit(15000) | Out-Null } }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
  Start-Sleep 2
  return (Lib-AssertDbFree $OutDir 'after the driver finished')
}

# Start the till once, answer whatever stands in front of it, and hand back the process and the window. Every driver starts here.
function Lib-StartTill($Exe,$OutDir){
  $env:POS_UI_STATE=Join-Path $OutDir 'state.json'
  Lib-KillLeftovers $Exe $OutDir | Out-Null
  if(-not (Lib-AssertDbFree $OutDir 'before the app starts')){ $null = Lib-Say $OutDir 'FAIL the trial database was held before this run started, so this proof would be poisoned'; return $null }
  $null = Lib-Say $OutDir "INFO exe $Exe"
  $p=Start-Process -FilePath $Exe -PassThru
  if((Lib-WaitWindow $p 90) -ne 'window'){ $null = Lib-Say $OutDir 'FAIL the app did not draw a window'; return $null }
  Start-Sleep 3
  Lib-DismissTrialNotice $p $OutDir | Out-Null
  $win=[System.Windows.Automation.AutomationElement]::FromHandle($p.MainWindowHandle)
  if(Lib-SignedIn $win){ $null = Lib-Say $OutDir 'PASS the app came up already signed in' }
  elseif(Lib-SignIn $win $OutDir){ $null = Lib-Say $OutDir 'PASS signed in: the sales screen is ready' }
  else{ Lib-DumpUi $win $OutDir 'the first screen is neither a sign-in form nor the sales screen'; $null = Lib-Say $OutDir 'FAIL could not reach the sales screen'; return $null }
  Lib-AnswerCatalogDialog $OutDir 30 | Out-Null
  Start-Sleep 2
  return @{ Proc=$p; Win=[System.Windows.Automation.AutomationElement]::FromHandle($p.MainWindowHandle); Root=[System.Windows.Automation.AutomationElement]::RootElement }
}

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
function Lib-DisplayModes(){
  # l513z (Main, 11:56): ask what the display offers instead of asking for a mode and hoping. The runner answered two requests by refusing them and the
  # driver went on to run both passes at whatever the desktop already was, which is a label over a layout it did not produce.
  $out = @()
  $i = 0
  $dm = New-Object OfagDisplay+DEVMODE
  $dm.dmSize = [System.Runtime.InteropServices.Marshal]::SizeOf($dm)
  while ([OfagDisplay]::EnumDisplaySettings($null, $i, [ref]$dm)) {
    $out += [pscustomobject]@{ W=$dm.dmPelsWidth; H=$dm.dmPelsHeight; Bpp=$dm.dmBitsPerPel; Hz=$dm.dmDisplayFrequency }
    $i++
  }
  return $out
}

function Lib-CurrentMode(){
  $dm = New-Object OfagDisplay+DEVMODE
  $dm.dmSize = [System.Runtime.InteropServices.Marshal]::SizeOf($dm)
  if ([OfagDisplay]::EnumDisplaySettings($null, -1, [ref]$dm)) {
    return [pscustomobject]@{ W=$dm.dmPelsWidth; H=$dm.dmPelsHeight; Bpp=$dm.dmBitsPerPel; Hz=$dm.dmDisplayFrequency }
  }
  return [pscustomobject]@{ W=0; H=0; Bpp=0; Hz=0 }
}

function Lib-SetScreen($OutDir,$minW,$minH){
  # picks the smallest mode at or above the size asked for, applies it, and then reads the mode back: a resolution change that silently does nothing is
  # the same lie as a label, so the read-back is the assertion and the caller gets false when it does not match.
  $modes = @(Lib-DisplayModes)
  $cand = @($modes | Where-Object { $_.W -ge $minW -and $_.H -ge $minH } | Sort-Object { $_.W + $_.H }, @{Expression={$_.Bpp};Descending=$true})
  if ($cand.Count -eq 0) {
    $null = Lib-Say $OutDir ("FAIL the display offers no mode at or above " + $minW + "x" + $minH + "; the modes it offers are " + (($modes | ForEach-Object { "" + $_.W + "x" + $_.H }) -join ', '))
    return $false
  }
  $pick = $cand[0]
  $mode = New-Object OfagDisplay+DEVMODE
  $mode.dmSize = [System.Runtime.InteropServices.Marshal]::SizeOf($mode)
  $mode.dmPelsWidth = $pick.W; $mode.dmPelsHeight = $pick.H; $mode.dmBitsPerPel = $pick.Bpp; $mode.dmDisplayFrequency = $pick.Hz
  $mode.dmFields = 0x80000 -bor 0x100000 -bor 0x400000
  $rc = [OfagDisplay]::ChangeDisplaySettings([ref]$mode, 0)
  Start-Sleep 2
  $now = Lib-CurrentMode
  if ($rc -ne 0) { $null = Lib-Say $OutDir ("FAIL changing the display to " + $pick.W + "x" + $pick.H + " returned " + $rc + "; the display is still " + $now.W + "x" + $now.H); return $false }
  if ($now.W -ne $pick.W -or $now.H -ne $pick.H) {
    $null = Lib-Say $OutDir ("FAIL the display was asked for " + $pick.W + "x" + $pick.H + " and reads back " + $now.W + "x" + $now.H)
    return $false
  }
  $null = Lib-Say $OutDir ("PASS display is " + $now.W + "x" + $now.H + " at " + $now.Bpp + " bpp, read back from the display")
  return $true
}

function Lib-NormHeader($t){
  # l513z (Main, 11:51): UI Automation interleaves bidi marks in an RTL grid and Arabic headers differ in their alef, yeh and teh-marbuta forms, so a
  # header is matched on a normalised form of both sides rather than on the exact text.
  if ($null -eq $t) { return '' }
  $s = [string]$t
  $s = $s -replace "[\u200E\u200F\u061C\u0640]", ''
  $s = $s -replace '[\u0623\u0625\u0622]', 'ا'
  $s = $s -replace '\u0649', 'ي'
  $s = $s -replace '\u0629', 'ه'
  $s = $s -replace '\s+', ' '
  return $s.Trim()
}

function Lib-HeaderIndex($headers,$patterns){
  # the patterns are normalised too, and matched as substrings, so «أيام حتى الانتهاء» answers to «ايام» and «الاسم» answers to «اسم»
  $norm = @($headers | ForEach-Object { Lib-NormHeader $_ })
  for ($i = 0; $i -lt $norm.Count; $i++) {
    foreach ($pat in $patterns) {
      $np = Lib-NormHeader $pat
      if ($np.Length -gt 0 -and $norm[$i].Contains($np)) { return $i }
    }
  }
  return -1
}

Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class OfagMouse {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint dwFlags, uint dx, uint dy, uint dwData, UIntPtr dwExtraInfo);
  public static void Click(int x, int y) { SetCursorPos(x, y); mouse_event(0x02, 0, 0, 0, UIntPtr.Zero); mouse_event(0x04, 0, 0, 0, UIntPtr.Zero); }
  public static void DoubleClick(int x, int y) { SetCursorPos(x, y); for (int i = 0; i < 2; i++) { mouse_event(0x02, 0, 0, 0, UIntPtr.Zero); mouse_event(0x04, 0, 0, 0, UIntPtr.Zero); System.Threading.Thread.Sleep(60); } }
}
"@

function Lib-Click($OutDir,$element,$what,$double){
  # l513ag (Main, 12:40): a cell only becomes an editor when the program is actually clicked in it. Focus plus F2 depends on the window being foreground,
  # and a window opened modeless is not; a real click on the cell is what a person does and what the program listens for.
  try{
    $r = $element.Current.BoundingRectangle
    if($r.Width -le 0){ $null = Lib-Say $OutDir ("FAIL " + $what + " has no rectangle to click"); return $false }
    $x = [int]($r.X + $r.Width / 2); $y = [int]($r.Y + $r.Height / 2)
    if($double){ [OfagMouse]::DoubleClick($x,$y) } else { [OfagMouse]::Click($x,$y) }
    $null = Lib-Say $OutDir ("INFO clicked " + $what + " at " + $x + "," + $y + $(if($double){ " (double)" } else { "" }))
    return $true
  }catch{ $null = Lib-Say $OutDir ("FAIL could not click " + $what + ": " + $_.Exception.Message); return $false }
}
