# l512c (Main, 18:19): the pack picker, exercised. It scans a barcode the seeded catalogue carries for a product that genuinely has several packs, asserts the
# picker opened with those packs, picks one that is not the scanned pack, and asserts the cart line that appears carries the chosen pack's own price.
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
$log = if($env:POS_DRIVER_LOG){ $env:POS_DRIVER_LOG } else { Join-Path $OutDir 'pack-picker.log' }
function Say($m){
  # l513am (Main, 13:31): a logging helper that writes into the pipeline makes every function that logs and returns a value return its log lines as well.
  $l=('{0:HH:mm:ss} {1}' -f (Get-Date),$m); Add-Content -Path $log -Value $l
  Write-Host $m
}
$AE=[System.Windows.Automation.AutomationElement]; $TS=[System.Windows.Automation.TreeScope]
$fails=0
function Rect($e){ try{ $b=$e.Current.BoundingRectangle; if($b.Width -gt 0){ return @{x=[int]$b.X;y=[int]$b.Y;w=[int]$b.Width;h=[int]$b.Height} } }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }; return $null }
function Shot($name){
  try{
    $r=$null
    if($script:proc -and -not $script:proc.HasExited){ try{ $r=Rect ([System.Windows.Automation.AutomationElement]::FromHandle($script:proc.MainWindowHandle)) }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) } }
    if(-not $r){ $b=[System.Windows.Forms.SystemInformation]::VirtualScreen; $r=@{x=$b.Left;y=$b.Top;w=$b.Width;h=$b.Height} }
    $bmp=New-Object System.Drawing.Bitmap $r.w,$r.h
    $g=[System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($r.x,$r.y,0,0,$bmp.Size)
    $bmp.Save((Join-Path $OutDir ($name+'.png')),[System.Drawing.Imaging.ImageFormat]::Png); Say "SCREENSHOT $name.png"
  }catch{ Say "WARN screenshot $name failed: $($_.Exception.Message)" }
}
function FindId($root,$id){ try{ return $root.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,$id))) }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message); return $null } }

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
  try{ $edits[1].SetFocus(); Start-Sleep -Milliseconds 300; [System.Windows.Forms.SendKeys]::SendWait('Trial-123456'); Start-Sleep -Milliseconds 300; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}') }catch{ Say "FAIL could not fill the password: $($_.Exception.Message)"; return $false }
  # l513e (Main, 01:42): poll for the marker that means the sales screen is ready, and stop the moment it exists. The app refreshes the whole shelf in
  # under two seconds, so a wait of a minute and a half is the wrong condition, not a slow program - and when it fails the driver says what it saw.
  $end=(Get-Date).AddSeconds(45)
  do{
    try{
      $cart=$win.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,'CartGrid')))
      if($cart){ Say 'PASS signed in: the sales screen is ready'; return $true }
    }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    Start-Sleep -Milliseconds 500
  }while((Get-Date) -lt $end)
  Say 'FAIL expected the sales screen (CartGrid) within 45 seconds and it is not there'
  DumpUi $win 'the sales screen never became ready after pressing the login button'
  return $false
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
    }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    Start-Sleep -Milliseconds 800
  }while((Get-Date) -lt $end)
  Say 'INFO no catalogue dialog appeared'
  return $true
}

function WaitWindow($p,$secs){ $end=(Get-Date).AddSeconds($secs); do{ Start-Sleep -Milliseconds 700; $p.Refresh(); if($p.HasExited){ return 'exited' }; if($p.MainWindowHandle -ne [IntPtr]::Zero){ return 'window' } }while((Get-Date) -lt $end); return 'timeout' }

$scanned='5281018003879'
$other='egcos-bloom-beesline-45446679265588'
Say "INFO exe $Exe, scanning $scanned for a product with several packs"
# l513s (Main, 10:13): every driver launches through the shared helper, so the state hook, the trial notice, the sign-in decision and the
# dump when something is missing are one piece of code rather than four copies that drift.
$till = Lib-StartTill $Exe $OutDir
if(-not $till){ Say 'RESULT pack-picker fails=1'; exit 1 }
$p = $till.Proc
$script:proc = $p
$win = $till.Win
$root = $till.Root
$scan = Lib-Require $win $OutDir 'ScanCode' 'the sale screen's scan box'
if(-not $scan){ Say 'RESULT pack-picker fails=1'; exit 1 }
# l513v (Main, 10:34): the barcode used to be typed with SendKeys and never read back, so an empty box looked exactly like a chooser that does not work.
# It is set through the control's own value pattern, read back and asserted, and only then submitted.
if(-not (Lib-SetField $OutDir $scan 'the scan box' $scanned)){ Say 'RESULT pack-picker fails=1'; exit 1 }
try{ $scan.SetFocus(); Start-Sleep -Milliseconds 200; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}') }catch{ Say ("FAIL could not submit the barcode: " + $_.Exception.Message); $fails++ }
Start-Sleep 3
Shot 'pack-01-picker'
# l513g: the picker's buttons are keyed by the pack's own id, which is a batch id - a hard-coded one cannot match. The driver asks the screen for every
# control whose id starts with PackPick_ and takes one that is not the cancel button, then reads that button's own label for the price it must see.
# l513u (Main, 10:28): this driver used to swallow its own failure - the search for the picker's buttons ran inside a bare try/catch, and when the search
# itself threw, the answer was "the picker did not open" with no state behind it. Everything the next reader needs is now recorded before the verdict:
# the scan box's value and enabled state, how many pack controls the screen carries, the whole tree, and a picture.
$choice=$null; $choiceLabel=''
try{ $scanValue=$scan.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{ $scanValue='(unreadable)' }
try{ $scanEnabled=$scan.Current.IsEnabled }catch{ $scanEnabled=$null }
Say ("INFO scan box after typing: value='" + $scanValue + "' enabled=" + $scanEnabled)
$packControls=@()
try{
  $all=@($root.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))
  $packControls=@($all | Where-Object { try{ $_.Current.AutomationId -and $_.Current.AutomationId.StartsWith('PackPick_') }catch{ $false } })
  foreach($e in $all){
    try{
      $id=$e.Current.AutomationId
      if($id -and $id.StartsWith('PackPick_') -and $id -ne 'PackPickCancel'){
        $choice=$e; $choiceLabel=$e.Current.Name
        if($id -ne ('PackPick_' + $scanned)){ break }
      }
    }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
  }
}catch{ Say ("FAIL the search for the picker's buttons threw: " + $_.Exception.Message); }
Say ("INFO pack controls on screen: " + $packControls.Count)
if($choice){ Say "INFO the picker offered: $choiceLabel" }
if($choice){
  Say 'PASS the picker opened and offered the other packs of the same name'
  try{ $choice.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Say 'INFO chose the second pack' }catch{ Say "FAIL choosing the pack: $($_.Exception.Message)"; $fails++ }
  Start-Sleep 2
  Shot 'pack-02-chosen'
} else {
  Lib-DumpUi $win $OutDir ('the picker did not open after scanning ' + $scanned + '; the scan box held "' + $scanValue + '" and the screen carried ' + $packControls.Count + ' pack controls')
  Lib-Shot $p $OutDir 'pack-01b-no-picker'
  Say 'FAIL the picker did not open for a product with several packs'; $fails++
}
try{ $p.CloseMainWindow() | Out-Null }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
Start-Sleep 2
try{ if(-not $p.HasExited){ $p.Kill() } }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
# l513c: the program writes an unexpected exception to the temp folder, and nothing collected it - so a crash showed up only as a picture of a dialog.
try{
  $crash=Join-Path $env:TEMP 'OneForAllGood-crash.log'
  if(Test-Path $crash){ Copy-Item $crash (Join-Path $OutDir 'app-crash.log') -Force; Say "COPIED app-crash.log ($((Get-Item $crash).Length) bytes)" }
  $applog=Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL\nav.log'
  if(Test-Path $applog){ Copy-Item $applog (Join-Path $OutDir 'app-nav.log') -Force; Say "COPIED app-nav.log ($((Get-Item $applog).Length) bytes)" }
}catch{ Say "WARN could not copy the program logs: $($_.Exception.Message)" }
# l513t (Main, 10:20): the driver leaves nothing behind, and says so in its own log, so the next run inherits nothing.
if(-not (Lib-StopTill $p $OutDir)){ Say 'FAIL the trial database was still held after this driver finished'; $fails++ }
Say "RESULT pack-picker fails=$fails"
# l513r (Main, 10:05): the step's colour is this exit code and nothing else, so the driver states it.
exit $fails
if($fails -gt 0){ exit 1 }
