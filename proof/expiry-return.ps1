# l513w (Main, 11:30): the expiry screen had no way to send a batch back to its supplier. This drives a supplier return from a row on that screen.
#
# l513ab (Main, 12:06): the trial seed's batches carry no purchase record, so the product refuses every return on them - correctly, because there is no
# supplier to credit. The driver now proves that refusal first, then buys a batch through the program's own receive window with a known cost and quantity,
# and only then returns against it. With a purchase behind it the credit is arithmetic, not something read off the screen: cost per unit times units.
#
# l513aa (Main, 12:09): the receive window's editable cells and its confirmation carry ids, so nothing here is found by position or answered by its text.
#
# The layout: a narrow pass at the runner's own desktop, and a wide pass only if the display lists a mode at or above 1440x900 and reads it back. Every
# line carries the mode actually in effect, so the label is evidence rather than a claim.
#
# Synthetic TRIAL data only.
param(
  [Parameter(Mandatory=$true)][string]$Exe,
  [Parameter(Mandatory=$true)][string]$OutDir
)
$ErrorActionPreference='Continue'
. "$PSScriptRoot/lib.ps1"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
function Say($m){
  # l513al (Main, 13:25): Say used to write into the pipeline, so every function that logged and then returned a value returned its log lines as well -
  # which is how a subtraction met an object array. It writes the log and the console now, and returns nothing.
  Lib-Say $OutDir $m | Out-Null
  Write-Host $m
}

$script:fails = 0
$script:win = $null
$script:procId = 0

# the purchase this driver records, and the arithmetic that follows from it
$script:testSupplier = 'شركة اختبار الموردين'
$script:testBarcode  = '5281018003879'
$script:testLot      = 'PROOF-L513AB'
$script:testExpiry   = '2027-06-30'
$script:testUnits    = 10
$script:testNet      = '50.00'
$script:costPerUnit  = 5.00

function DumpControls($window,$file){
  # l513ad (Main, 12:22): two failures in a row were "the driver looked for a name that was not there". One dump at the start answers that class in seconds.
  try{
    $lines = @("window: " + $window.Current.Name)
    $all = @($window.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))
    foreach($e in $all){
      try{
        $id = $e.Current.AutomationId; $nm = $e.Current.Name
        if($id -or $nm){ $lines += ("{0} id='{1}' name='{2}'" -f $e.Current.ControlType.ProgrammaticName,$id,$nm) }
      }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    }
    $lines | Out-File -FilePath (Join-Path $OutDir $file) -Encoding utf8
    Say ("COPIED " + $file + " (" + $lines.Count + " lines)")
  }catch{ Say ("WARN could not write " + $file + ": " + $_.Exception.Message) }
}

function Headers($window){
  $grid = Lib-FindId $window 'ExpiryGrid'
  if(-not $grid){ return @() }
  $h = @($grid.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::HeaderItem))))
  return @($h | ForEach-Object { try{ $_.Current.Name }catch{ '' } })
}

function CellRows($window){
  $grid = Lib-FindId $window 'ExpiryGrid'
  if(-not $grid){ return @() }
  $items = @($grid.FindAll($TS::Children,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem))))
  $out = @()
  foreach($it in $items){
    $cells = @($it.FindAll($TS::Children,[System.Windows.Automation.Condition]::TrueCondition) | ForEach-Object { try{ $_.Current.Name }catch{ '' } })
    $out += [pscustomobject]@{ Item=$it; Cells=$cells }
  }
  return $out
}

function ReadText($window,$id){
  $e = Lib-FindId $window $id
  if(-not $e){ return '' }
  try{ return $e.Current.Name }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message); return '' }
}

function Credit($txt){
  $m = [regex]::Match($txt, '([0-9]+\.[0-9]{2})')
  if(-not $m.Success){ return $null }
  return [double]$m.Groups[1].Value
}

function WaitWindow($titleLike,$seconds){
  # l513ad (Main, 12:22): the refusal dialog was on screen and the driver said it never appeared, so this polls to the deadline and looks for the window
  # by class as well as by a normalised title, on the desktop and under the main window - a dialog can be parented to either.
  $want = Lib-NormHeader ($titleLike -replace '\*','')
  $end=(Get-Date).AddSeconds($seconds)
  do{
    $cond=New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$script:procId)
    $found = $null
    try{
      $root=[System.Windows.Automation.AutomationElement]::RootElement
      foreach($w in @($root.FindAll($TS::Children,$cond))){
        try{
          $cls=$w.Current.ClassName; $nm=Lib-NormHeader $w.Current.Name
          if($cls -eq '#32770' -or ($want.Length -gt 0 -and $nm.Contains($want))){ $found = $w; break }
        }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
      }
    }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    if(-not $found -and $script:win){
      try{
        foreach($w in @($script:win.FindAll($TS::Children,$cond))){
          try{
            $cls=$w.Current.ClassName; $nm=Lib-NormHeader $w.Current.Name
            if($cls -eq '#32770' -or ($want.Length -gt 0 -and $nm.Contains($want))){ $found = $w; break }
          }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
        }
      }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    }
    if($found){ return $found }
    Start-Sleep -Milliseconds 300
  }while((Get-Date) -lt $end)
  return $null
}

function DialogText($dialog){
  try{
    $all=@($dialog.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))
    return (($all | ForEach-Object { try{ $_.Current.Name }catch{ '' } } | Where-Object { $_ }) -join ' | ')
  }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message); return '' }
}

function PressDialogButton($dialog){
  # the error dialog is a message box, whose only button is the one that closes it
  try{
    $btn = $dialog.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)))
    if($btn){ $btn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); return $true }
  }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
  return $false
}

function CellSubtree($label,$cell,$id){
  # l513ae (Main, 12:31): if the read-back returns a label, the driver is reading the wrong descendant, so the cell's own subtree is written down once
  # rather than guessed at.
  try{
    $lines = @("cell '$id' subtree:")
    foreach($e in @($cell.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){
      try{ $lines += ("{0} id='{1}' name='{2}'" -f $e.Current.ControlType.ProgrammaticName,$e.Current.AutomationId,$e.Current.Name) }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    }
    $file = "cell-$id.txt"
    $lines | Out-File -FilePath (Join-Path $OutDir $file) -Encoding utf8
    Say ("[$label] COPIED " + $file + " (" + $lines.Count + " lines)")
  }catch{ Say ("[$label] WARN could not dump the cell: " + $_.Exception.Message) }
}

function SetCell($label,$window,$id,$value){
  # l513ae (Main, 12:31): a DataGrid cell that is not in edit mode swallows what is typed and keeps its old value, and its display text is the column
  # label. So: enter edit mode, find the editor inside the cell, type into the editor, commit, and read the committed cell back. A cell that never shows
  # an editor is reported with its subtree written down, not typed into.
  $cell = Lib-FindId $window $id
  if(-not $cell){ Say "[$label] FAIL the line grid carries no cell '$id'"; return $false }
  # l513ag (Main, 12:40): the receive window opens modeless, so unless it is brought forward the keystrokes go to whatever had focus before it. The window
  # is activated first, and the cell is entered the way a person enters it - by clicking into it - with F2 as the second attempt.
  try{ $window.SetFocus(); Start-Sleep -Milliseconds 300 }catch{ Say "[$label] WARN could not bring the window forward: $($_.Exception.Message)" }
  $editor = $null
  for($attempt=0; $attempt -lt 3; $attempt++){
    try{ $cell.SetFocus() }catch{ Say "[$label] WARN could not focus the cell '$id': $($_.Exception.Message)" }
    Start-Sleep -Milliseconds 200
    try{ $editor = $cell.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Edit))) }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    if($editor){ break }
    # l513ah (Main, 12:49): before clicking, ask the desktop what is under that point, and after clicking ask what has keyboard focus. Those two lines say
    # whether the coordinates are in the wrong space and whether the grid ever got focus, which is the difference between a click that misses and a click
    # the grid never saw.
    try{
      $r = $cell.Current.BoundingRectangle
      $px = [int]($r.X + $r.Width / 2); $py = [int]($r.Y + $r.Height / 2)
      $under = [System.Windows.Automation.AutomationElement]::FromPoint([System.Windows.Point]::new($px,$py))
      if($under){ Say ("[$label] INFO under the point " + $px + "," + $py + " is " + $under.Current.ControlType.ProgrammaticName + " id='" + $under.Current.AutomationId + "' name='" + $under.Current.Name + "'") }
      else{ Say ("[$label] INFO nothing is under the point " + $px + "," + $py) }
    }catch{ Say ("[$label] WARN could not read what is under the point: " + $_.Exception.Message) }
    $null = Lib-Click $OutDir $cell ("the cell '$id'") $true
    Start-Sleep -Milliseconds 500
    try{
      $gridEl = Lib-FindId $window 'DraftGrid'
      $gridFocus = if($gridEl){ $gridEl.Current.HasKeyboardFocus } else { 'no grid' }
      Say ("[$label] INFO after the click: grid focus=" + $gridFocus + " cell focus=" + $cell.Current.HasKeyboardFocus + " cell focused=" + $cell.Current.IsKeyboardFocusable)
    }catch{ Say ("[$label] WARN could not read the focus state: " + $_.Exception.Message) }
    try{ $editor = $cell.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Edit))) }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    if($editor){ break }
    try{ [System.Windows.Forms.SendKeys]::SendWait('{F2}') }catch{ Say "[$label] WARN could not press F2 on '$id': $($_.Exception.Message)" }
    Start-Sleep -Milliseconds 400
    try{ $editor = $cell.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Edit))) }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    if($editor){ break }
  }
  if(-not $editor){
    CellSubtree $label $cell $id
    Say "[$label] FAIL the cell '$id' never entered edit mode, so nothing was typed into it"
    return $false
  }
  Say "[$label] PASS the cell '$id' is in edit mode and its editor is there"
  if(-not (Lib-SetField $OutDir $editor "[$label] the editor in '$id'" $value)){ return $false }
  try{ $editor.SetFocus(); [System.Windows.Forms.SendKeys]::SendWait('{ENTER}') }catch{ Say "[$label] WARN could not commit '$id' with Enter: $($_.Exception.Message)" }
  Start-Sleep -Milliseconds 600
  $got = ''
  try{ $got = $cell.Current.Name }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
  if($got -eq $value){ Say "[$label] PASS the committed cell '$id' holds what was typed: '$got'"; return $true }
  CellSubtree $label $cell $id
  Say "[$label] FAIL the committed cell '$id' reads back '$got' after typing '$value'"
  return $false
}

function CorePurchase($label){
  # l513ai (Main, 12:49): the receive window's line grid cannot be driven by UI Automation, so the purchase this proof needs is created through the call
  # the window itself makes when it saves - Receive, through the same core the draft window uses - and the report says so rather than implying the window
  # was typed into.
  $out = Join-Path $OutDir 'purchase-selftest.txt'
  if(Test-Path $out){ Remove-Item $out -Force }
  $costMinor = [string][int]($script:costPerUnit * 100)
  # l513aj (Main, 13:01): the password goes to the child through its environment, never through an argument, so it cannot show in a process listing and no
  # log line here can carry it.
  $argLine = '--purchase-selftest "' + $script:testBarcode + '" "' + $script:testLot + '" "' + $script:testExpiry + '" "' + [string]$script:testUnits + '" "' + $costMinor + '" "' + $script:testSupplier + '" "owner" "' + $out + '"'
  Say ("[$label] INFO the purchase hook is run with " + $argLine)
  $proc = $null
  $env:OFAG_SELFTEST_PASSWORD = 'Trial-123456'
  try{ $proc = Start-Process -FilePath $Exe -ArgumentList $argLine -PassThru -Wait }
  catch{ Say "[$label] FAIL could not run the purchase hook: $($_.Exception.Message)"; return $false }
  finally{ Remove-Item Env:\OFAG_SELFTEST_PASSWORD -ErrorAction SilentlyContinue }
  Start-Sleep 2
  # the password must not be anywhere it can be read: not in this log, not in the hook's answer, not in the product's crash log
  $leaks = @()
  foreach($f in @($env:POS_DRIVER_LOG, $out, (Join-Path $env:TEMP 'OneForAllGood-crash.log'))){
    if($f -and (Test-Path $f)){
      try{ if((Get-Content $f -Raw) -match 'Trial-123456'){ $leaks += $f } }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    }
  }
  if($leaks.Count -gt 0){ Say ("[$label] FAIL the password is readable in: " + ($leaks -join ', ')); $script:fails++ }
  else{ Say "[$label] PASS the password appears in no log, no answer file and no crash log" }
  if(-not (Test-Path $out)){ Say ("[$label] FAIL the purchase hook wrote no answer (exit " + $proc.ExitCode + ")"); return $false }
  $txt = (Get-Content $out -Raw).Trim()
  Say ("[$label] INFO the purchase hook said: " + $txt)
  if($txt -like 'ok *'){ Say "[$label] PASS the purchase was recorded through the program's own core call"; return $true }
  Say "[$label] FAIL the purchase hook refused: $txt"
  return $false
}

function RowsOf($window,$iName,$iExp,$iUnits,$iLot){
  $out = @()
  foreach($r in @(CellRows $window)){
    $cells = $r.Cells
    $lot = ''; if($iLot -ge 0 -and $cells.Count -gt $iLot){ $lot = $cells[$iLot] }
    $units = -1
    if($cells.Count -gt $iUnits){ [void][int]::TryParse(($cells[$iUnits] -replace '[^0-9-]',''), [ref]$units) }
    $name = ''; if($cells.Count -gt $iName){ $name = $cells[$iName] }
    $expiry = ''; if($cells.Count -gt $iExp){ $expiry = $cells[$iExp] }
    $out += [pscustomobject]@{ Item=$r.Item; Cells=$cells; Name=$name; Expiry=$expiry; Lot=$lot; Key=($name + '|' + $expiry + '|' + $lot); Units=$units }
  }
  return $out
}

function ReturnUnits($label,$row,$units,$what){
  try{ $row.Item.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }
  catch{ Say "[$label] FAIL could not select the row to return from: $($_.Exception.Message)"; return $null }
  Start-Sleep 1
  $u = Lib-FindId $script:win 'ExpiryReturnUnits'
  $r = Lib-FindId $script:win 'ExpiryReturnReason'
  $b = Lib-FindId $script:win 'ExpiryReturnButton'
  if(-not $u -or -not $r -or -not $b){
    Lib-DumpUi $script:win $OutDir "[$label] the expiry screen carries no return controls"
    Say "[$label] FAIL the return controls are not on the expiry screen"
    return $null
  }
  if(-not (Lib-SetField $OutDir $u "[$label] the units box" ([string]$units))){ return $null }
  if(-not (Lib-SetField $OutDir $r "[$label] the reason box" 'قرب انتهاء الصلاحية')){ return $null }
  try{ $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }
  catch{ Say "[$label] FAIL could not press the return button: $($_.Exception.Message)"; return $null }
  Start-Sleep 4
  $txt = ReadText $script:win 'ExpiryReturnResult'
  if(-not $txt){
    # l513al (Main, 13:25): a refusal is a dialog, not a result line. Waiting for the dialog here is the same read the caller does, done once, so a
    # refused return is no longer reported as a screen that said nothing.
    $dlg = WaitWindow 'لم يتم الإجراء' 10
    if($dlg){
      $dt = DialogText $dlg
      Say "[$label] INFO the return of $what was refused: $dt"
      return $dt
    }
    Lib-DumpUi $script:win $OutDir "[$label] the return of $what produced neither a result line nor a refusal dialog"
    Say "[$label] FAIL the return of $what said nothing on screen"
    return $null
  }
  Say "[$label] INFO the return of $what said: $txt"
  return $txt
}

function OpenExpiry($label){
  $page = Lib-FindId $script:win 'NavPage_ExpiryTab'
  if(-not $page){ Lib-DumpUi $script:win $OutDir "[$label] the expiry page is not on the rail"; return $false }
  try{ $page.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }
  catch{ try{ $page.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "[$label] WARN could not open the expiry page: $($_.Exception.Message)" } }
  Start-Sleep 3
  return $true
}

function SetDays($label,$days){
  $box = Lib-FindId $script:win 'ExpiryDays'
  if(-not $box){ Lib-DumpUi $script:win $OutDir "[$label] the expiry screen carries no day box"; return $false }
  if(-not (Lib-SetField $OutDir $box "[$label] the days box" $days)){ return $false }
  $save = Lib-FindId $script:win 'ExpirySaveButton'
  if(-not $save){ Lib-DumpUi $script:win $OutDir "[$label] the expiry screen carries no save button"; return $false }
  try{ $save.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "[$label] FAIL could not press save: $($_.Exception.Message)"; return $false }
  Start-Sleep 3
  return $true
}

function ParseMoney($raw){
  # l513an (Main, 13:36): the page writes its figure with the culture the till runs in. Stripping everything but digits and full stops glued an Arabic decimal
  # separator into the number and read 50 as 5000. Digits are normalised, a decimal separator is honoured in either script, group separators are dropped, and the
  # value is checked against a sane range before anyone compares it.
  if($null -eq $raw){ return $null }
  $t = ([string]$raw).Trim()
  if($t.Length -eq 0){ return $null }
  $hasDot = $t.Contains('.') -or $t.Contains([string][char]0x066B)
  $commas = ($t.ToCharArray() | Where-Object { $_ -eq ',' -or $_ -eq [char]0x066C }).Count
  $commaIsDecimal = (-not $hasDot) -and ($commas -eq 1) -and ($t -match '[,\u066C][0-9]{1,2}$')
  $sb = New-Object System.Text.StringBuilder
  foreach($ch in $t.ToCharArray()){
    $c = [int]$ch
    if($c -ge 0x0660 -and $c -le 0x0669){ [void]$sb.Append([char]($c - 0x0660 + 48)) }
    elseif($c -ge 0x06F0 -and $c -le 0x06F9){ [void]$sb.Append([char]($c - 0x06F0 + 48)) }
    elseif($ch -eq [char]0x066B -or $ch -eq '.'){ [void]$sb.Append('.') }
    elseif($ch -eq ',' -or $ch -eq [char]0x066C){ if($commaIsDecimal){ [void]$sb.Append('.') } }
    elseif($ch -ge '0' -and $ch -le '9'){ [void]$sb.Append($ch) }
    elseif($ch -eq '-'){ [void]$sb.Append('-') }
  }
  # a currency written with a full stop in it (ج.م) leaves a dot behind the number, so stray and repeated dots are cleaned before the parse
  $clean = $sb.ToString().Trim('.')
  while($clean.Contains('..')){ $clean = $clean.Replace('..', '.') }
  if($clean -eq '' -or $clean -eq '-'){ return $null }
  $v = 0.0
  if(-not [double]::TryParse($clean, [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$v)){ return $null }
  return [double]$v
}

function SuppliersReturned($label){
  # l513af (Main, 11:36): the credit has to be seen to move on the suppliers page itself, not only on the return's own result line. This reads the page:
  # the Returned column, by its header, summed across the rows the page shows.
  $page = Lib-FindId $script:win 'NavPage_SuppliersTab'
  if(-not $page){ Lib-DumpUi $script:win $OutDir "[$label] the suppliers page is not on the rail (NavPage_SuppliersTab)"; Say "[$label] FAIL there is no suppliers page on the rail"; return $null }
  try{ $page.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }
  catch{ try{ $page.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "[$label] WARN could not open the suppliers page: $($_.Exception.Message)" } }
  Start-Sleep 4
  $grid = Lib-FindId $script:win 'SuppliersGrid'
  if(-not $grid){
    # the page builds its list in code, so if the id is not there the first DataGrid on the page is used and said so
    try{
      $grids = @($script:win.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataGrid))))
      if($grids.Count -gt 0){ $grid = $grids[0]; Say ("[$label] INFO the suppliers page carries no SuppliersGrid id; using the first of " + $grids.Count + " DataGrid(s) on the page") }
    }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
  }
  if(-not $grid){ Lib-DumpUi $script:win $OutDir "[$label] the suppliers page carries no grid"; Say "[$label] FAIL the suppliers page carries no grid"; return $null }
  $headers = @($grid.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::HeaderItem))) | ForEach-Object { try{ $_.Current.Name }catch{ '' } })
  Say ("[$label] INFO the suppliers grid headers: " + ($headers -join ' | '))
  $iRet = Lib-HeaderIndex $headers @('مرتجع','returned')
  if($iRet -lt 0){ Say ("[$label] FAIL the suppliers grid does not name a Returned column: " + ($headers -join ' | ')); return $null }
  $items = @($grid.FindAll($TS::Children,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem))))
  $sum = 0.0
  $n = 0
  $unparsed = @()
  $rawSeen = @()
  foreach($it in $items){
    $cells = @($it.FindAll($TS::Children,[System.Windows.Automation.Condition]::TrueCondition) | ForEach-Object { try{ $_.Current.Name }catch{ '' } })
    if($cells.Count -le $iRet){ continue }
    $raw = $cells[$iRet]
    $rawSeen += ("'" + $raw + "'")
    $v = ParseMoney $raw
    if($null -ne $v){
      if($v -lt 0 -or $v -gt 100000000){ Say ("[$label] FAIL the Returned figure read as " + $v + " from the cell text '" + $raw + "', which is not a sane amount"); return $null }
      $sum += $v; $n++
    }
    elseif(([string]$raw).Trim().Length -gt 0){ $unparsed += $raw }
  }
  Say ("[$label] INFO the suppliers page shows " + $items.Count + " supplier(s); the Returned cell text is " + ($rawSeen -join ', '))
  Say ("[$label] INFO " + $n + " Returned figure(s) parsed, summing to " + $sum.ToString('0.00', [System.Globalization.CultureInfo]::InvariantCulture))
  if($unparsed.Count -gt 0){ Say ("[$label] WARN the Returned column holds values that are not numbers: " + ($unparsed -join ' | ')) }
  if($items.Count -gt 0 -and $n -eq 0){ Say ("[$label] FAIL the suppliers page lists " + $items.Count + " supplier(s) and not one Returned figure could be read as a number"); return $null }
  return [double]$sum
}

function StartPass($label){
  $till = Lib-StartTill $Exe $OutDir
  if(-not $till){ Say "[$label] FAIL the till did not start"; return $null }
  $script:win = $till.Win
  $script:procId = $till.Proc.Id
  DumpControls $script:win ("main-window-controls-" + $label.Replace(' ','-') + ".txt")
  $m = Lib-CurrentMode
  if($m.W -gt 0){ return @{ Proc=$till.Proc; Win=$till.Win; Tag="$label $($m.W)x$($m.H)" } }
  try{ $b = $till.Win.Current.BoundingRectangle; return @{ Proc=$till.Proc; Win=$till.Win; Tag="$label $([int]$b.Width)x$([int]$b.Height) window" } }
  catch{ return @{ Proc=$till.Proc; Win=$till.Win; Tag="$label" } }
}

function Columns($tag){
  $headers = Headers $script:win
  Say ("[$tag] INFO the expiry grid headers: " + ($headers -join ' | '))
  $idx = @{
    Name  = (Lib-HeaderIndex $headers @('اسم','دواء','صنف','name'))
    Exp   = (Lib-HeaderIndex $headers @('صلاحي','expiry'))
    Units = (Lib-HeaderIndex $headers @('كمي','units'))
    Days  = (Lib-HeaderIndex $headers @('ايام','يوم','days'))
    Lot   = (Lib-HeaderIndex $headers @('تشغيل','lot'))
  }
  Say ("[$tag] INFO column positions: name=$($idx.Name) expiry=$($idx.Exp) units=$($idx.Units) days=$($idx.Days) lot=$($idx.Lot)")
  if($idx.Name -lt 0 -or $idx.Exp -lt 0 -or $idx.Units -lt 0){
    Lib-DumpUi $script:win $OutDir "[$tag] the headers do not name the columns this driver reads"
    Say ("[$tag] FAIL the headers do not name the name, expiry and units columns: " + ($headers -join ' | '))
    return $null
  }
  Say "[$tag] PASS the headers name the columns this driver reads"
  Say ("[$tag] INFO this layout " + $(if($idx.Lot -ge 0){ 'shows' } else { 'collapses' }) + " the lot column")
  return $idx
}

function FullPass($label){
  # ---- launch 1: the list as it stands before anything is bought, the refusal, and the suppliers figure before any return
  $one = StartPass $label
  if(-not $one){ $script:fails++; return }
  $tag = $one.Tag
  Say "[$tag] INFO ---- $tag, first launch: the refusal ----"
  if(-not (OpenExpiry $tag)){ $script:fails++; Lib-StopTill $one.Proc $OutDir | Out-Null; return }
  if(-not (SetDays $tag '500')){ $script:fails++; Lib-StopTill $one.Proc $OutDir | Out-Null; return }
  $idx = Columns $tag
  if(-not $idx){ $script:fails++; Lib-StopTill $one.Proc $OutDir | Out-Null; return }

  $before = @(RowsOf $script:win $idx.Name $idx.Exp $idx.Units $idx.Lot)
  Say ("[$tag] INFO rows before anything is bought: " + $before.Count)
  # l513ak (Main, 13:15): the baseline is a file the first launch writes and the second reads. An absent baseline is never treated as an empty list.
  $baseline = Join-Path $OutDir 'expiry-baseline.txt'
  if(Test-Path $baseline){ Remove-Item $baseline -Force }
  $before | ForEach-Object { ($_.Key + "`t" + $_.Units) } | Out-File -FilePath $baseline -Encoding utf8
  if(-not (Test-Path $baseline)){ Say ("[$tag] FAIL the first launch could not write the baseline at " + $baseline); $script:fails++ }
  else{ Say ("[$tag] PASS the baseline is written: " + $baseline + " with " + $before.Count + " row(s)") }
  if($before.Count -lt 1){ Say "[$tag] FAIL the expiry list is empty, so nothing here can be shown"; $script:fails++; Lib-StopTill $one.Proc $OutDir | Out-Null; return }
  $beforeKeys = @($before | ForEach-Object { $_.Key })
  $target = $before[0]
  Say ("[$tag] INFO the row the refusal is tried on: " + $target.Key + " with " + $target.Units + " units")
  $null = ReturnUnits $tag $target 1 'one unit of an unpurchased batch'
  $dlg = WaitWindow 'لم يتم الإجراء' 15
  if(-not $dlg){
    Lib-DumpUi $script:win $OutDir "[$tag] the return of an unpurchased batch produced no refusal dialog"
    Say "[$tag] FAIL an unpurchased batch was not refused: no dialog appeared"
    $script:fails++
  }else{
    $txt = DialogText $dlg
    Say ("[$tag] INFO the refusal said: " + $txt)
    if($txt -match 'purchase record|مشتريات|شراء'){ Say "[$tag] PASS the product refused the return and said the batch has no purchase record" }
    else{ Say ("[$tag] FAIL the refusal does not name the missing purchase record: " + $txt); $script:fails++ }
    if(-not (PressDialogButton $dlg)){ Say "[$tag] FAIL the refusal dialog could not be dismissed"; $script:fails++ }
    Start-Sleep 2
  }
  $afterRefusal = @(RowsOf $script:win $idx.Name $idx.Exp $idx.Units $idx.Lot)
  $same = @($afterRefusal | Where-Object { $_.Key -eq $target.Key })[0]
  if(-not $same){ Say ("[$tag] FAIL the refused row left the list, so the refusal moved the stock: " + $target.Key); $script:fails++ }
  elseif($same.Units -ne $target.Units){ Say ("[$tag] FAIL the refused row now shows " + $same.Units + " units, not " + $target.Units); $script:fails++ }
  else{ Say ("[$tag] PASS the refusal moved nothing: the row still shows " + $target.Units + " units") }

  $returnedBefore = SuppliersReturned $tag
  if($null -eq $returnedBefore){ Say "[$tag] FAIL the suppliers page could not be read before the returns"; $script:fails++ }
  if(-not (OpenExpiry $tag)){ Say "[$tag] WARN could not return to the expiry page" }
  if(-not (Lib-StopTill $one.Proc $OutDir)){
    Say "[$tag] FAIL the first launch did not release the trial database, so the second launch would inherit a held file"
    $script:fails++
    return
  }
  Say "[$tag] PASS the first launch is gone and the trial database is free before the purchase"

  # ---- the purchase, through the program's own core call, with the app closed
  if(-not (CorePurchase $tag)){ Say "[$tag] FAIL there is no purchase, so the returns cannot be proved"; $script:fails++; return }

  # ---- launch 2: the purchased row is the one that was not in the list before
  $two = StartPass $label
  if(-not $two){ $script:fails++; return }
  $tag2 = $two.Tag
  Say "[$tag2] INFO ---- $tag2, second launch: the returns ----"
  if(-not (OpenExpiry $tag2)){ $script:fails++; Lib-StopTill $two.Proc $OutDir | Out-Null; return }
  if(-not (SetDays $tag2 '500')){ $script:fails++; Lib-StopTill $two.Proc $OutDir | Out-Null; return }
  $idx2 = Columns $tag2
  if(-not $idx2){ $script:fails++; Lib-StopTill $two.Proc $OutDir | Out-Null; return }
  $now = @(RowsOf $script:win $idx2.Name $idx2.Exp $idx2.Units $idx2.Lot)
  Say ("[$tag2] INFO rows after the purchase: " + $now.Count)
  # l513ak (Main, 13:15): no baseline, no pass. The difference is computed against the file, and an absent or empty file stops this launch rather than
  # making every row look new.
  if(-not (Test-Path $baseline)){
    Say ("[$tag2] FAIL the baseline from the first launch is missing at " + $baseline + ", so this pass cannot tell what the purchase added")
    $script:fails++
    Lib-StopTill $two.Proc $OutDir | Out-Null
    return
  }
  $baselineKeys = @(Get-Content $baseline | Where-Object { $_.Trim().Length -gt 0 } | ForEach-Object { ($_ -split "`t")[0] })
  if($baselineKeys.Count -eq 0){
    Say ("[$tag2] FAIL the baseline at " + $baseline + " holds no rows, so this pass cannot tell what the purchase added")
    $script:fails++
    Lib-StopTill $two.Proc $OutDir | Out-Null
    return
  }
  Say ("[$tag2] INFO the baseline holds " + $baselineKeys.Count + " row(s)")
  $fresh = @($now | Where-Object { $baselineKeys -notcontains $_.Key })
  foreach($f in $fresh){ Say ("[$tag2] INFO the row that was not there before the purchase: " + $f.Key + " with " + $f.Units + " units") }
  if($fresh.Count -ne 1){
    Lib-DumpUi $script:win $OutDir "[$tag2] the purchase added " + $fresh.Count + " rows, not one"
    Say ("[$tag2] FAIL the purchase should add exactly one row to the expiry list and added " + $fresh.Count)
    $script:fails++
    Lib-StopTill $two.Proc $OutDir | Out-Null
    return
  }
  $bought = $fresh[0]
  $startUnits = $bought.Units
  Say ("[$tag2] PASS the purchased batch is on the list and it is the row that was not there before: " + $startUnits + " units")

  # ---- the partial return, with the credit asserted as cost x units
  $partUnits = 3
  if($startUnits -le $partUnits){ Say ("[$tag2] FAIL the purchased row holds " + $startUnits + " units, too few for a partial return of " + $partUnits); $script:fails++ }
  else{
    $txt = ReturnUnits $tag2 $bought $partUnits 'three units of the purchased batch'
    if($txt){
      $want = $script:costPerUnit * $partUnits
      $credit = Credit $txt
      if($null -eq $credit){ Say ("[$tag2] FAIL the result line carries no credit: " + $txt); $script:fails++ }
      elseif([Math]::Abs($credit - $want) -gt 0.001){ Say ("[$tag2] FAIL the credit for $partUnits units is $credit and should be $want"); $script:fails++ }
      else{ Say ("[$tag2] PASS the credit for $partUnits units is $credit, which is $($script:costPerUnit) x $partUnits") }
      $rows3 = @(RowsOf $script:win $idx2.Name $idx2.Exp $idx2.Units $idx2.Lot)
      $sameRow = @($rows3 | Where-Object { $_.Key -eq $bought.Key })[0]
      if(-not $sameRow){ Say "[$tag2] FAIL the row left the list after a partial return"; $script:fails++ }
      elseif($sameRow.Units -ne ($startUnits - $partUnits)){ Say ("[$tag2] FAIL the row shows " + $sameRow.Units + " units after returning $partUnits of $startUnits"); $script:fails++ }
      else{ Say ("[$tag2] PASS the row shows " + $sameRow.Units + " units after the partial return") }

      # ---- the rest, and the row must leave the list
      $rows4 = @(RowsOf $script:win $idx2.Name $idx2.Exp $idx2.Units $idx2.Lot)
      $left = @($rows4 | Where-Object { $_.Key -eq $bought.Key })[0]
      if(-not $left){ Say "[$tag2] FAIL the row is gone before the full return could be tried"; $script:fails++ }
      else{
        $rest = $left.Units
        $txt2 = ReturnUnits $tag2 $left $rest 'the rest of the purchased batch'
        if($txt2){
          $want2 = $script:costPerUnit * $rest
          $credit2 = Credit $txt2
          if($null -eq $credit2){ Say ("[$tag2] FAIL the full return carries no credit: " + $txt2); $script:fails++ }
          elseif([Math]::Abs($credit2 - $want2) -gt 0.001){ Say ("[$tag2] FAIL the credit for the remaining $rest units is $credit2 and should be $want2"); $script:fails++ }
          else{ Say ("[$tag2] PASS the credit for the remaining $rest units is $credit2") }
          $rows5 = @(RowsOf $script:win $idx2.Name $idx2.Exp $idx2.Units $idx2.Lot)
          if(@($rows5 | Where-Object { $_.Key -eq $bought.Key }).Count -gt 0){ Say "[$tag2] FAIL the row is still listed after its whole quantity went back"; $script:fails++ }
          else{ Say "[$tag2] PASS the row left the list when its whole quantity went back to the supplier" }

          # ---- the credit has to be visible where he would look for it
          if($null -ne $returnedBefore){
            $returnedAfter = SuppliersReturned $tag2
            if($null -eq $returnedAfter){ Say "[$tag2] FAIL the suppliers page could not be read after the returns"; $script:fails++ }
            else{
              $wantMove = $credit + $credit2
              $moved = $returnedAfter - $returnedBefore
              if([Math]::Abs($moved - $wantMove) -gt 0.001){
                Say ("[$tag2] FAIL the suppliers page Returned total moved by " + $moved.ToString('0.00') + " and should have moved by " + $wantMove.ToString('0.00'))
                $script:fails++
              }else{
                Say ("[$tag2] PASS the suppliers page Returned total moved by " + $moved.ToString('0.00') + ", which is exactly the two credits")
              }
            }
            if(-not (OpenExpiry $tag2)){ Say "[$tag2] WARN could not return to the expiry page" }
          }
        }else{ $script:fails++ }
      }
    }else{ $script:fails++ }
  }

  Lib-Shot $two.Proc $OutDir "expiry-return-$label"
  if(-not (Lib-StopTill $two.Proc $OutDir)){ Say "[$tag2] FAIL the trial database was still held after the pass"; $script:fails++ }
}

# the session does not report the display, so no mode can be set or read back here. The wide layout is therefore not proved by this run.
$modes = @(Lib-DisplayModes)
$now = Lib-CurrentMode
Say ("INFO the display reports " + $now.W + "x" + $now.H + " and lists " + $modes.Count + " mode(s), so no mode can be set or read back from this session")
Say 'INFO the wide layout is not proved by this run. Nothing in it is labelled wide, and this line is why.'
Say 'GAP the receive window line grid was not driven: four cells, three double-clicks each, none entered edit mode, so the purchase for this proof is created through the program core call instead'

FullPass 'narrow'

Say "RESULT expiry-return fails=$($script:fails)"
exit $script:fails
