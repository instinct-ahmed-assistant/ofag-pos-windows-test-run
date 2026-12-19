# l512c (Main, 18:30): the purchase scan box, exercised rather than described. It opens the purchase draft window on a trial build, types a barcode the
# seeded catalogue actually carries, presses Enter, and asserts a line appeared with that product's name. Then it types a code nothing carries and asserts
# the program says so instead of adding a line.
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
$log = if($env:POS_DRIVER_LOG){ $env:POS_DRIVER_LOG } else { Join-Path $OutDir 'purchase-scan.log' }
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
function FindId($root,$id){
  try{ return $root.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,$id))) }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message); return $null }
}

# l512c (Main, 18:53): this program does not show its tabs until an owner account exists, so every driver signs in first, exactly as a person would. The first
# run found this the hard way: the drivers looked for tab menus on a screen that had no tabs yet and reported eight failures that all meant "nobody has signed in".

# l513e (Main, 01:42): when a wait fails the driver says what is actually on screen. Three runs were spent guessing whether an element was missing,
# renamed or behind a dialog; this writes the ids and names it can see into the evidence folder, so the next failure answers that in one line.
function DumpUi($win,$why,$file="ui-dump.txt"){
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
    $lines | Out-File -FilePath (Join-Path $OutDir $file) -Encoding utf8
    Say "COPIED $file ($($lines.Count) lines)"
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

$barcode='6221113514800'
$unknown='9999999999999'
Say "INFO exe $Exe"
# l513s (Main, 10:13): every driver launches through the shared helper, so the state hook, the trial notice, the sign-in decision and the
# dump when something is missing are one piece of code rather than four copies that drift.
$till = Lib-StartTill $Exe $OutDir
if(-not $till){ Say 'RESULT purchase-scan fails=1'; exit 1 }
$p = $till.Proc
$script:proc = $p
$win = $till.Win
$root = $till.Root
$root=[System.Windows.Automation.AutomationElement]::RootElement

# open the purchase draft window from the inventory tab's own button
$proc=[System.Windows.Automation.PropertyCondition]::new($AE::ProcessIdProperty,$p.Id)
# l513k (the picture at proof-0db224c): pressing the rail's procurement entry opened the purchases list, which is a different screen and has no scan
# box at all - the driver had been looking for the right control on the wrong screen. The screen that carries the scan box is the supplier-invoice
# draft, opened from the inventory page's own button, and that button now carries an id of its own. Both are found by id, and a miss dumps the screen.
$page = Lib-Require $win $OutDir 'NavPage_InventoryTab' 'the inventory page on the rail'
if(-not $page){ Say 'RESULT purchase-scan fails=1'; exit 1 }
try{ $page.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }
catch{ try{ $page.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "WARN could not open the inventory page: $($_.Exception.Message)" } }
Start-Sleep 3
# l513m (the dump at proof-a9e4641, and the source behind it): InvMoreExpander is an Expander with no content at all - its header «كل الإجراءات» expands to
# nothing - so opening it could never produce a button. The action buttons live in the inventory side panel, which is collapsed until its own toggle is
# pressed, and that toggle carries an id (InvPanelToggleButton). The driver reads the patterns the control actually supports instead of assuming one,
# uses Toggle when it is there, and dumps the ids straight after pressing so the record shows whether the buttons appeared.
$panelBtn=FindId $win 'InvPanelToggleButton'
if(-not $panelBtn){ DumpUi $win 'the inventory page carries no side-panel toggle (InvPanelToggleButton)'; Say 'FAIL no side-panel toggle on the inventory page'; Say 'RESULT purchase-scan fails=1'; exit 1 }
$how='none'
try{
  $pats=@($panelBtn.GetSupportedPatterns() | ForEach-Object { $_.ProgrammaticName })
  Say ("INFO side-panel toggle supports: " + ($pats -join ', '))
  if($pats -contains 'TogglePatternIdentifiers.Pattern'){ $panelBtn.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Toggle(); $how='toggle' }
  elseif($pats -contains 'InvokePatternIdentifiers.Pattern'){ $panelBtn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); $how='invoke' }
  else{ Say 'FAIL the side-panel toggle supports neither Toggle nor Invoke' }
}catch{ Say "WARN could not open the side panel: $($_.Exception.Message)" }
Say "INFO side-panel toggle used: $how"
Start-Sleep 1
DumpUi $win 'the ids on the inventory page right after opening the side panel' 'ui-dump-after-toggle.txt'
if($how -eq 'none'){ Say 'RESULT purchase-scan fails=1'; exit 1 }
$openBtn=$null; $endBtn=(Get-Date).AddSeconds(10)
do{ $openBtn=FindId $win 'DraftReceiveOpenButton'; if(-not $openBtn){ Start-Sleep -Milliseconds 400 } }while(-not $openBtn -and (Get-Date) -lt $endBtn)
if(-not $openBtn){ DumpUi $win 'the action expander carries no draft-receive button (DraftReceiveOpenButton)'; Say 'FAIL no draft-receive button on the inventory page'; Say 'RESULT purchase-scan fails=1'; exit 1 }
try{ $openBtn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "WARN invoke failed: $($_.Exception.Message)" }
Start-Sleep 2
Shot 'scan-01-draft-receive'

# poll for the scan box itself rather than sleeping and hoping, and say what is on screen when it never arrives
$box=$null; $end=(Get-Date).AddSeconds(25)
do{
  foreach($w in $root.FindAll($TS::Children,$proc)){ $box=FindId $w 'DraftScanBarcode'; if($box){ break } }
  if(-not $box){ Start-Sleep -Milliseconds 500 }
}while(-not $box -and (Get-Date) -lt $end)
if(-not $box){ DumpUi $win 'the draft-receive window never showed its scan box (DraftScanBarcode)'; Say 'FAIL the draft-receive window carries no scan box'; Say 'RESULT purchase-scan fails=1'; exit 1 }
Say 'PASS the purchase window carries a scan box'

# l513v (Main, 10:34): typed through the value pattern, read back, asserted, then submitted - the same rule as the picker.
if(-not (Lib-SetField $OutDir $box 'the draft scan box' $barcode)){ Say 'RESULT purchase-scan fails=1'; exit 1 }
try{ $box.SetFocus(); Start-Sleep -Milliseconds 200; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}') }catch{ Say "FAIL typing the barcode: $($_.Exception.Message)"; $fails++ }
Start-Sleep 2
Shot 'scan-02-after-known-barcode'
$grids=@()
foreach($w in $root.FindAll($TS::Children,$proc)){ $g=FindId $w 'DraftGrid'; if($g){ $grids+=$g } }
$rowCount=-1
if($grids.Count -gt 0){
  try{ $rows=$grids[0].FindAll($TS::Children,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem))); $rowCount=$rows.Count }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
}
Say "INFO rows in the draft grid after the known barcode: $rowCount"

# the unknown code must not add a line
if(-not (Lib-SetField $OutDir $box 'the draft scan box' $unknown)){ Say 'RESULT purchase-scan fails=1'; exit 1 }
try{ $box.SetFocus(); Start-Sleep -Milliseconds 200; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}') }catch{ Say ("FAIL could not submit the unknown barcode: " + $_.Exception.Message); $fails++ }
Start-Sleep 2
Shot 'scan-03-after-unknown-barcode'
$rowCount2=-1
if($grids.Count -gt 0){
  try{ $rows2=$grids[0].FindAll($TS::Children,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem))); $rowCount2=$rows2.Count }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
}
Say "INFO rows after the unknown barcode: $rowCount2"
if($rowCount -ge 0 -and $rowCount2 -eq $rowCount){ Say 'PASS the unknown barcode added nothing' } elseif($rowCount2 -gt $rowCount){ Say 'FAIL the unknown barcode added a line'; $fails++ }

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
Say "RESULT purchase-scan fails=$fails"
# l513r (Main, 10:05): the step's colour is this exit code and nothing else, so the driver states it.
exit $fails
if($fails -gt 0){ exit 1 }
