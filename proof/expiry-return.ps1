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
function Say($m){ Lib-Say $OutDir $m }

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
  try{ return $e.Current.Name }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message); return '' }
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
        }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
      }
    }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    if(-not $found -and $script:win){
      try{
        foreach($w in @($script:win.FindAll($TS::Children,$cond))){
          try{
            $cls=$w.Current.ClassName; $nm=Lib-NormHeader $w.Current.Name
            if($cls -eq '#32770' -or ($want.Length -gt 0 -and $nm.Contains($want))){ $found = $w; break }
          }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
        }
      }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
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
  }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message); return '' }
}

function PressDialogButton($dialog){
  # the error dialog is a message box, whose only button is the one that closes it
  try{
    $btn = $dialog.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)))
    if($btn){ $btn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); return $true }
  }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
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
    try{ $editor = $cell.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Edit))) }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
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
    try{ $editor = $cell.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Edit))) }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    if($editor){ break }
    try{ [System.Windows.Forms.SendKeys]::SendWait('{F2}') }catch{ Say "[$label] WARN could not press F2 on '$id': $($_.Exception.Message)" }
    Start-Sleep -Milliseconds 400
    try{ $editor = $cell.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Edit))) }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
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
  try{ $got = $cell.Current.Name }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
  if($got -eq $value){ Say "[$label] PASS the committed cell '$id' holds what was typed: '$got'"; return $true }
  CellSubtree $label $cell $id
  Say "[$label] FAIL the committed cell '$id' reads back '$got' after typing '$value'"
  return $false
}

function PurchaseBatch($label){
  # l513ad (Main, 12:22): the button lives on the inventory page inside its side panel, which is collapsed until its own toggle is pressed. The proven
  # purchase-scan driver already walks that path; this walks the same one rather than guessing at the button's name.
  $invPage = Lib-FindId $script:win 'NavPage_InventoryTab'
  if(-not $invPage){ Lib-DumpUi $script:win $OutDir "[$label] no inventory page on the rail (NavPage_InventoryTab)"; Say "[$label] FAIL there is no inventory page to open"; return $false }
  try{ $invPage.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }
  catch{ try{ $invPage.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "[$label] WARN could not open the inventory page: $($_.Exception.Message)" } }
  Start-Sleep 3
  $panelBtn = Lib-FindId $script:win 'InvPanelToggleButton'
  if(-not $panelBtn){ Lib-DumpUi $script:win $OutDir "[$label] the inventory page carries no side-panel toggle (InvPanelToggleButton)"; Say "[$label] FAIL no side-panel toggle on the inventory page"; return $false }
  try{
    $pats=@($panelBtn.GetSupportedPatterns() | ForEach-Object { $_.ProgrammaticName })
    if($pats -contains 'TogglePatternIdentifiers.Pattern'){ $panelBtn.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Toggle() }
    elseif($pats -contains 'InvokePatternIdentifiers.Pattern'){ $panelBtn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }
    else{ Say "[$label] FAIL the side-panel toggle supports neither Toggle nor Invoke"; return $false }
  }catch{ Say "[$label] FAIL could not open the side panel: $($_.Exception.Message)"; return $false }
  Start-Sleep 1
  $open=$null; $deadline=(Get-Date).AddSeconds(10)
  do{ $open = Lib-FindId $script:win 'DraftReceiveOpenButton'; if(-not $open){ Start-Sleep -Milliseconds 400 } }while(-not $open -and (Get-Date) -lt $deadline)
  if(-not $open){ Lib-DumpUi $script:win $OutDir "[$label] the side panel carries no receive button (DraftReceiveOpenButton)"; Say "[$label] FAIL no draft-receive button on the inventory page"; return $false }
  try{ $open.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "[$label] FAIL could not press the receive button: $($_.Exception.Message)"; return $false }
  $rw = WaitWindow '*مسودة استلام*' 20
  if(-not $rw){ Lib-DumpUi $script:win $OutDir "[$label] the receive window did not appear"; Say "[$label] FAIL the receive window did not appear"; return $false }
  Say "[$label] PASS the receive window is open"

  $sup = Lib-FindId $rw 'DraftSupplier'
  if(-not $sup){ Lib-DumpUi $rw $OutDir "[$label] the receive window has no supplier box (DraftSupplier)"; Say "[$label] FAIL the supplier box is not on the receive window"; return $false }
  if(-not (Lib-SetField $OutDir $sup "[$label] the supplier box" $script:testSupplier)){ return $false }

  $scan = Lib-FindId $rw 'DraftScanBarcode'
  if(-not $scan){ Lib-DumpUi $rw $OutDir "[$label] the receive window has no scan box (DraftScanBarcode)"; Say "[$label] FAIL the scan box is not on the receive window"; return $false }
  if(-not (Lib-SetField $OutDir $scan "[$label] the receive scan box" $script:testBarcode)){ return $false }
  try{ $scan.SetFocus(); [System.Windows.Forms.SendKeys]::SendWait('{ENTER}') }catch{ Say "[$label] FAIL could not press Enter in the scan box: $($_.Exception.Message)"; return $false }
  Start-Sleep 3
  $rows = @(Lib-FindId $rw 'DraftGrid')
  if($rows.Count -eq 0){ Lib-DumpUi $rw $OutDir "[$label] the receive window has no line grid (DraftGrid)"; Say "[$label] FAIL the line grid is not on the receive window"; return $false }

  $ok = $true
  if(-not (SetCell $label $rw 'DraftCellQty' ([string]$script:testUnits))){ $ok = $false }
  if(-not (SetCell $label $rw 'DraftCellNet' $script:testNet)){ $ok = $false }
  if(-not (SetCell $label $rw 'DraftCellLot' $script:testLot)){ $ok = $false }
  if(-not (SetCell $label $rw 'DraftCellExpiry' $script:testExpiry)){ $ok = $false }
  if(-not $ok){ Lib-DumpUi $rw $OutDir "[$label] the line could not be filled"; return $false }

  $save = Lib-FindId $rw 'DraftSave'
  if(-not $save){ Lib-DumpUi $rw $OutDir "[$label] the receive window has no save button (DraftSave)"; Say "[$label] FAIL the save button is not on the receive window"; return $false }
  $enabled = $true
  try{ $enabled = $save.Current.IsEnabled }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
  if(-not $enabled){
    Lib-DumpUi $rw $OutDir "[$label] the save button is there and disabled"
    Say "[$label] FAIL the save button is disabled, so the line was not accepted"
    return $false
  }
  try{ $save.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "[$label] FAIL the save button is there and enabled but could not be pressed: $($_.Exception.Message)"; return $false }

  # the confirmation is answered by id, and if it never appears the driver says so instead of waiting for a timeout
  $confirm = WaitWindow 'تأكيد الاستلام' 15
  if(-not $confirm){ Lib-DumpUi $rw $OutDir "[$label] pressing save produced no confirmation window"; Say "[$label] FAIL pressing save produced no confirmation window"; return $false }
  $yes = Lib-FindId $confirm 'ConfirmYesButton'
  if(-not $yes){ Lib-DumpUi $confirm $OutDir "[$label] the confirmation has no yes button (ConfirmYesButton)"; Say "[$label] FAIL the confirmation has no ConfirmYesButton"; return $false }
  Say "[$label] PASS the confirmation appeared and carries ConfirmYesButton"
  try{ $yes.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "[$label] FAIL could not press yes: $($_.Exception.Message)"; return $false }
  Start-Sleep 4

  try{ $rw.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{ Say "[$label] WARN the receive window would not close: $($_.Exception.Message)" }
  Start-Sleep 2
  if(-not (OpenExpiry $label)){ Say "[$label] FAIL could not return to the expiry page after the purchase"; return $false }
  return $true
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
    Lib-DumpUi $script:win $OutDir "[$label] the return of $what produced no result line"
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
    }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
  }
  if(-not $grid){ Lib-DumpUi $script:win $OutDir "[$label] the suppliers page carries no grid"; Say "[$label] FAIL the suppliers page carries no grid"; return $null }
  $headers = @($grid.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::HeaderItem))) | ForEach-Object { try{ $_.Current.Name }catch{ '' } })
  Say ("[$label] INFO the suppliers grid headers: " + ($headers -join ' | '))
  $iRet = Lib-HeaderIndex $headers @('مرتجع','returned')
  if($iRet -lt 0){ Say ("[$label] FAIL the suppliers grid does not name a Returned column: " + ($headers -join ' | ')); return $null }
  $items = @($grid.FindAll($TS::Children,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem))))
  $sum = 0.0
  $n = 0
  foreach($it in $items){
    $cells = @($it.FindAll($TS::Children,[System.Windows.Automation.Condition]::TrueCondition) | ForEach-Object { try{ $_.Current.Name }catch{ '' } })
    if($cells.Count -le $iRet){ continue }
    $txt = ($cells[$iRet] -replace '[^0-9\.-]','')
    $v = 0.0
    if([double]::TryParse($txt, [ref]$v)){ $sum += $v; $n++ }
  }
  Say ("[$label] INFO the suppliers page shows " + $items.Count + " supplier(s); " + $n + " Returned figures summing to " + $sum.ToString('0.00'))
  return $sum
}

function FullPass($label){
  $till = Lib-StartTill $Exe $OutDir
  if(-not $till){ Say "[$label] FAIL the till did not start"; $script:fails++; return }
  $script:win = $till.Win
  $script:procId = $till.Proc.Id
  $p = $till.Proc
  DumpControls $script:win 'main-window-controls.txt'
  # l513ac (Main, 12:15): the session will not report the display, so the label carries the app's own measured size instead. The window's size is a fact;
  # the desktop's is not available here.
  $m = Lib-CurrentMode
  if($m.W -gt 0){ $label = "$label $($m.W)x$($m.H)" }
  else{
    try{ $b = $script:win.Current.BoundingRectangle; $label = "$label $([int]$b.Width)x$([int]$b.Height) window, desktop not reported" }
    catch{ $label = "$label size not reported" }
  }
  Say "[$label] INFO ---- the $label layout ----"
  if(-not (OpenExpiry $label)){ $script:fails++; Lib-StopTill $p $OutDir | Out-Null; return }
  if(-not (SetDays $label '500')){ $script:fails++; Lib-StopTill $p $OutDir | Out-Null; return }

  $headers = Headers $script:win
  Say ("[$label] INFO the expiry grid headers: " + ($headers -join ' | '))
  $iName = Lib-HeaderIndex $headers @('اسم','دواء','صنف','name')
  $iExp = Lib-HeaderIndex $headers @('صلاحي','expiry')
  $iUnits = Lib-HeaderIndex $headers @('كمي','units')
  $iDays = Lib-HeaderIndex $headers @('ايام','يوم','days')
  $iLot = Lib-HeaderIndex $headers @('تشغيل','lot')
  Say ("[$label] INFO column positions: name=$iName expiry=$iExp units=$iUnits days=$iDays lot=$iLot")
  if($iName -lt 0 -or $iExp -lt 0 -or $iUnits -lt 0){
    Lib-DumpUi $script:win $OutDir "[$label] the headers do not name the columns this driver reads"
    Say ("[$label] FAIL the headers do not name the name, expiry and units columns: " + ($headers -join ' | '))
    $script:fails++; Lib-StopTill $p $OutDir | Out-Null; return
  }
  Say "[$label] PASS the headers name the columns this driver reads"
  Say ("[$label] INFO this layout " + $(if($iLot -ge 0){ 'shows' } else { 'collapses' }) + " the lot column")

  # --- the refusal: a batch with no purchase record has no supplier to credit, and the stock must not move
  $rows = @(RowsOf $script:win $iName $iExp $iUnits $iLot)
  Say ("[$label] INFO rows before anything: " + $rows.Count)
  if($rows.Count -lt 1){ Say "[$label] FAIL the expiry list is empty, so nothing here can be shown"; $script:fails++; Lib-StopTill $p $OutDir | Out-Null; return }
  $target = $rows[0]
  Say ("[$label] INFO the row the refusal is tried on: " + $target.Key + " with " + $target.Units + " units")
  $null = ReturnUnits $label $target 1 'one unit of an unpurchased batch'
  $dlg = WaitWindow 'لم يتم الإجراء' 15
  if(-not $dlg){
    Lib-DumpUi $script:win $OutDir "[$label] the return of an unpurchased batch produced no refusal dialog"
    Say "[$label] FAIL an unpurchased batch was not refused: no dialog appeared"
    $script:fails++
  }else{
    $txt = DialogText $dlg
    Say ("[$label] INFO the refusal said: " + $txt)
    if($txt -match 'purchase record|مشتريات|شراء'){
      Say "[$label] PASS the product refused the return and said the batch has no purchase record"
    }else{
      Say ("[$label] FAIL the refusal does not name the missing purchase record: " + $txt); $script:fails++
    }
    if(-not (PressDialogButton $dlg)){ Say "[$label] FAIL the refusal dialog could not be dismissed"; $script:fails++ }
    Start-Sleep 2
  }
  $after = @(RowsOf $script:win $iName $iExp $iUnits $iLot)
  $same = @($after | Where-Object { $_.Key -eq $target.Key })[0]
  if(-not $same){ Say ("[$label] FAIL the refused row left the list, so the refusal moved the stock: " + $target.Key); $script:fails++ }
  elseif($same.Units -ne $target.Units){ Say ("[$label] FAIL the refused row now shows " + $same.Units + " units, not " + $target.Units + ", so the refusal moved the stock"); $script:fails++ }
  else{ Say ("[$label] PASS the refusal moved nothing: the row still shows " + $target.Units + " units") }

  # --- the purchase, through the program's own receive window
  if(-not (PurchaseBatch $label)){
    Say "[$label] FAIL the purchase could not be recorded, so the returns cannot be proved in this pass"
    $script:fails++
    Lib-Shot $p $OutDir "expiry-return-$label"
    Lib-StopTill $p $OutDir | Out-Null
    return
  }
  $refresh = Lib-FindId $script:win 'ExpiryRefreshButton'
  if($refresh){ try{ $refresh.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "[$label] WARN could not refresh the list: $($_.Exception.Message)" } }
  Start-Sleep 4
  $rows2 = @(RowsOf $script:win $iName $iExp $iUnits $iLot)
  $bought = @($rows2 | Where-Object { $_.Key -eq ('|' + $script:testExpiry + '|' + $script:testLot) -or ($_.Expiry -eq $script:testExpiry -and $_.Lot -eq $script:testLot) })[0]
  if(-not $bought){
    Lib-DumpUi $script:win $OutDir "[$label] the purchased batch is not on the expiry list after the refresh"
    Say ("[$label] FAIL the purchased batch (lot " + $script:testLot + ", expiry " + $script:testExpiry + ") is not on the expiry list")
    $script:fails++
  }else{
    Say ("[$label] PASS the purchased batch is on the expiry list with " + $bought.Units + " units")
    if($bought.Units -ne $script:testUnits){ Say ("[$label] FAIL the purchased batch shows " + $bought.Units + " units, not " + $script:testUnits); $script:fails++ }

    $returnedBefore = SuppliersReturned $label
    if($null -eq $returnedBefore){ Say "[$label] FAIL the suppliers page could not be read before the returns"; $script:fails++ }
    if(-not (OpenExpiry $label)){ Say "[$label] FAIL could not return to the expiry page"; $script:fails++ }

    # --- the partial return, with the credit asserted as cost x units
    $partUnits = 3
    $txt = ReturnUnits $label $bought $partUnits 'three units of the purchased batch'
    if($txt){
      $want = $script:costPerUnit * $partUnits
      $credit = Credit $txt
      if($null -eq $credit){ Say ("[$label] FAIL the result line carries no credit: " + $txt); $script:fails++ }
      elseif([Math]::Abs($credit - $want) -gt 0.001){ Say ("[$label] FAIL the credit for $partUnits units is $credit and should be $want at $($script:costPerUnit) a unit"); $script:fails++ }
      else{ Say ("[$label] PASS the credit for $partUnits units is $credit, which is $($script:costPerUnit) x $partUnits") }
      $rows3 = @(RowsOf $script:win $iName $iExp $iUnits $iLot)
      $sameRow = @($rows3 | Where-Object { $_.Key -eq $bought.Key })[0]
      if(-not $sameRow){ Say "[$label] FAIL the row left the list after a partial return"; $script:fails++ }
      elseif($sameRow.Units -ne ($script:testUnits - $partUnits)){ Say ("[$label] FAIL the row shows " + $sameRow.Units + " units after returning $partUnits of $($script:testUnits)"); $script:fails++ }
      else{ Say ("[$label] PASS the row shows " + $sameRow.Units + " units after the partial return") }
    }else{ $script:fails++ }

    # --- the full return: the row leaves the list and the credit is the rest
    $rows4 = @(RowsOf $script:win $iName $iExp $iUnits $iLot)
    $left = @($rows4 | Where-Object { $_.Key -eq $bought.Key })[0]
    if(-not $left){ Say "[$label] FAIL the row is gone before the full return could be tried"; $script:fails++ }
    else{
      $rest = $left.Units
      $txt2 = ReturnUnits $label $left $rest 'the rest of the purchased batch'
      if($txt2){
        $want2 = $script:costPerUnit * $rest
        $credit2 = Credit $txt2
        if($null -eq $credit2){ Say ("[$label] FAIL the full return carries no credit: " + $txt2); $script:fails++ }
        elseif([Math]::Abs($credit2 - $want2) -gt 0.001){ Say ("[$label] FAIL the credit for the remaining $rest units is $credit2 and should be $want2"); $script:fails++ }
        else{ Say ("[$label] PASS the credit for the remaining $rest units is $credit2") }
        $rows5 = @(RowsOf $script:win $iName $iExp $iUnits $iLot)
        if(@($rows5 | Where-Object { $_.Key -eq $bought.Key }).Count -gt 0){ Say "[$label] FAIL the row is still listed after its whole quantity went back"; $script:fails++ }
        else{ Say "[$label] PASS the row left the list when its whole quantity went back to the supplier" }
      }else{ $script:fails++ }
    }
  }

  # --- the credit has to be visible where he would look for it
  if($null -ne $returnedBefore){
    $returnedAfter = SuppliersReturned $label
    if($null -eq $returnedAfter){ Say "[$label] FAIL the suppliers page could not be read after the returns"; $script:fails++ }
    else{
      $wantMove = $script:costPerUnit * $script:testUnits
      $moved = $returnedAfter - $returnedBefore
      if([Math]::Abs($moved - $wantMove) -gt 0.001){
        Say ("[$label] FAIL the suppliers page Returned total moved by " + $moved.ToString('0.00') + " and should have moved by " + $wantMove.ToString('0.00'))
        $script:fails++
      }else{
        Say ("[$label] PASS the suppliers page Returned total moved by " + $moved.ToString('0.00') + ", which is every unit that went back at " + $script:costPerUnit + " a unit")
      }
    }
    if(-not (OpenExpiry $label)){ Say "[$label] WARN could not return to the expiry page" }
  }

  Lib-Shot $p $OutDir "expiry-return-$label"
  if(-not (Lib-StopTill $p $OutDir)){ Say "[$label] FAIL the trial database was still held after the pass"; $script:fails++ }
}

# l513ac (Main, 12:15): the display is not enumerated at all in this session, so a mode can neither be listed nor set nor read back. The wide layout is
# therefore not proved by this run, and nothing here is labelled wide. What would prove it: a runner image whose session reports a display, a virtual
# display installed in the image, or a till of his - where the first report back is the widest proof available for free.
$modes = @(Lib-DisplayModes)
$now = Lib-CurrentMode
Say ("INFO the display reports " + $now.W + "x" + $now.H + " and lists " + $modes.Count + " mode(s), so no mode can be set or read back from this session")
Say 'INFO the wide layout is not proved by this run. Nothing in it is labelled wide, and this line is why.'

FullPass 'narrow'

Say "RESULT expiry-return fails=$($script:fails)"
exit $script:fails
