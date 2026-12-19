# l513o (Main, 09:15): the expiry screen, proved rather than described. The near-expiry list must appear when the horizon reaches the seeded batches and
# must be empty when it does not, so the number in the box is shown to be used rather than decorative. Both states are possible, so both are asserted.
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
$log=Join-Path $OutDir 'expiry.log'
function Say($m){ $l=('{0:HH:mm:ss} {1}' -f (Get-Date),$m); Add-Content -Path $log -Value $l; Write-Output $l }
$AE=[System.Windows.Automation.AutomationElement]; $TS=[System.Windows.Automation.TreeScope]
$fails=0
function Rect($e){ try{ $b=$e.Current.BoundingRectangle; if($b.Width -gt 0){ return @{x=[int]$b.X;y=[int]$b.Y;w=[int]$b.Width;h=[int]$b.Height} } }catch{}; return $null }
function Shot($name){
  try{
    $r=$null
    if($script:proc -and -not $script:proc.HasExited){ try{ $r=Rect ([System.Windows.Automation.AutomationElement]::FromHandle($script:proc.MainWindowHandle)) }catch{} }
    if(-not $r){ $b=[System.Windows.Forms.SystemInformation]::VirtualScreen; $r=@{x=$b.Left;y=$b.Top;w=$b.Width;h=$b.Height} }
    $bmp=New-Object System.Drawing.Bitmap $r.w,$r.h
    $g=[System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($r.x,$r.y,0,0,$bmp.Size)
    $bmp.Save((Join-Path $OutDir ($name+'.png')),[System.Drawing.Imaging.ImageFormat]::Png); Say "SCREENSHOT $name.png"
  }catch{ Say "WARN screenshot $name failed: $($_.Exception.Message)" }
}
function FindId($root,$id){
  try{ return $root.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,$id))) }catch{ return $null }
}

# l512c (Main, 18:53): this program does not show its tabs until an owner account exists, so every driver signs in first, exactly as a person would. The first
# run found this the hard way: the drivers looked for tab menus on a screen that had no tabs yet and reported eight failures that all meant "nobody has signed in".

# l513e (Main, 01:42): when a wait fails the driver says what is actually on screen. Three runs were spent guessing whether an element was missing,
# renamed or behind a dialog; this writes the ids and names it can see into the evidence folder, so the next failure answers that in one line.
function DumpUi($win,$why,$file="ui-dump.txt"){
  try{
    $lines=@("why: $why")
    try{ $lines += "window title: " + $win.Current.Name }catch{ }
    $all=@($win.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))
    $lines += "controls: $($all.Count)"
    foreach($e in $all){
      try{
        $id=$e.Current.AutomationId; $nm=$e.Current.Name; $ct=$e.Current.ControlType.ProgrammaticName
        if($id -or $nm){ $lines += ("{0} id='{1}' name='{2}'" -f $ct,$id,$nm) }
      }catch{ }
    }
    # every top-level window as well, so a modal dialog is visible even when the main window has no such control
    try{
      $tops=@([System.Windows.Automation.AutomationElement]::RootElement.FindAll($TS::Children,[System.Windows.Automation.Condition]::TrueCondition))
      foreach($t in $tops){ try{ $lines += "window id='" + $t.Current.AutomationId + "' name='" + $t.Current.Name + "' class='" + $t.Current.ClassName + "'" }catch{ } }
    }catch{ }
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
    }catch{ }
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
    }catch{ }
    Start-Sleep -Milliseconds 800
  }while((Get-Date) -lt $end)
  Say 'INFO no catalogue dialog appeared'
  return $true
}

function WaitWindow($p,$secs){ $end=(Get-Date).AddSeconds($secs); do{ Start-Sleep -Milliseconds 700; $p.Refresh(); if($p.HasExited){ return 'exited' }; if($p.MainWindowHandle -ne [IntPtr]::Zero){ return 'window' } }while((Get-Date) -lt $end); return 'timeout' }

$barcode='6221113514800'
$unknown='9999999999999'

# l513o (Main, 09:19): the first version of this driver launched the app twice - the helper block it was built from already started it - so the second
# launch came up on a session that was still signed in and found no sign-in fields. This one launches once, and it branches on what is actually on
# screen: a sales screen that is already there means signed in, anything else means fill the form.
$fails=0
Say "INFO exe $Exe"
# l513p (Main, 09:36): the other drivers tell the build where the state file is, and a build with the harness compiled in then skips the trial banner.
# This one did not, so it met the banner and stopped on it. It sets the same variable, and it also dismisses the banner by its own OK button if one
# appears anyway, because an older build has no such hook.
$env:POS_UI_STATE=Join-Path $OutDir 'state.json'
$p=Start-Process -FilePath $Exe -PassThru
$script:proc=$p
if((WaitWindow $p 90) -ne 'window'){ Say 'FAIL the app did not draw a window'; Say 'RESULT expiry fails=1'; exit 1 }
Start-Sleep 4
# dismiss a blocking notice if this build still shows one, by pressing its OK button through automation, and say that it happened
$rootEl=[System.Windows.Automation.AutomationElement]::RootElement
$procCond=[System.Windows.Automation.PropertyCondition]::new($AE::ProcessIdProperty,$p.Id)
foreach($w in @($rootEl.FindAll($TS::Children,$procCond))){
  try{
    if($w.Current.Name -eq 'TRIAL'){
      $ok=$w.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)))
      if($ok){ $ok.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Say 'INFO dismissed the trial notice by its own button'; Start-Sleep 2 }
    }
  }catch{ }
}
$win=[System.Windows.Automation.AutomationElement]::FromHandle($p.MainWindowHandle)

function Ready(){
  try{ return ($null -ne $win.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,'CartGrid')))) }catch{ return $false }
}
$ready=$false
$end=(Get-Date).AddSeconds(20)
do{ if(Ready){ $ready=$true; break }; Start-Sleep -Milliseconds 500 }while((Get-Date) -lt $end)
if($ready){ Say 'PASS the app came up already signed in' }
else{
  if(-not (SignIn $win)){ DumpUi $win 'the first screen is neither a sign-in form nor the sales screen'; Say 'RESULT expiry fails=1'; exit 1 }
}
AnswerCatalogDialog 30 | Out-Null
Start-Sleep 2

$page=FindId $win 'NavPage_ExpiryTab'
if(-not $page){ DumpUi $win 'the expiry page is not on the rail (NavPage_ExpiryTab)'; Say 'FAIL no expiry page on the rail'; Say 'RESULT expiry fails=1'; exit 1 }
try{ $page.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }
catch{ try{ $page.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "WARN could not open the expiry page: $($_.Exception.Message)" } }
Start-Sleep 3

function SetDays($days){
  $box=FindId $win 'ExpiryDays'
  if(-not $box){ DumpUi $win 'the expiry screen carries no day box (ExpiryDays)'; return $false }
  try{ $box.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($days) }catch{ Say "WARN could not set the days: $($_.Exception.Message)"; return $false }
  $save=FindId $win 'ExpirySaveButton'
  if(-not $save){ DumpUi $win 'the expiry screen carries no save button (ExpirySaveButton)'; return $false }
  try{ $save.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "WARN could not press save: $($_.Exception.Message)"; return $false }
  Start-Sleep 3
  return $true
}
function RowCount(){
  $grid=FindId $win 'ExpiryGrid'
  if(-not $grid){ return -1 }
  try{ return @($grid.FindAll($TS::Children,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem)))).Count }catch{ return -1 }
}
function GridText(){
  $grid=FindId $win 'ExpiryGrid'
  if(-not $grid){ return '' }
  $all=@($grid.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))
  return (($all | ForEach-Object { try{ $_.Current.Name }catch{ '' } }) -join ' | ')
}

if(-not (SetDays '500')){ Say 'RESULT expiry fails=1'; exit 1 }
$n = RowCount
$t = GridText
Shot 'expiry-01-near-expiry'
Say "INFO rows at 500 days: $n"
if($n -le 0){ Say 'FAIL the near-expiry list is empty at 500 days, when the seeded batches expire inside it'; $fails++ }
elseif($t -match '2027'){ Say 'PASS the near-expiry list carries the seeded expiry date' }
else{ Say "FAIL the near-expiry rows carry no 2027 expiry: $t"; $fails++ }

if(-not (SetDays '1')){ Say 'RESULT expiry fails=1'; exit 1 }
$n2 = RowCount
Shot 'expiry-02-one-day'
Say "INFO rows at 1 day: $n2"
if($n2 -gt 0){ Say 'FAIL the list still shows rows at a one-day horizon, so the number in the box is not being used'; $fails++ }
else{ Say 'PASS the list is empty at a one-day horizon' }

Say "RESULT expiry fails=$fails"
# l513q (Main, 09:43): the step's status must be the assertions' status. This script used to end without an exit code, and its log carried the wrong
# file name - it was written to purchase-scan.log - so the step looked for a log that was never there and went red on a driver that had passed. Both
# are fixed here: the log is the file the step reads, and the exit code is the number of failures.
exit $fails
