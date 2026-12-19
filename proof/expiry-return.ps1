# l513w (Main, 11:30): the expiry screen had no way to send a batch back to its supplier. This drives the return from a row on that screen, and it does
# both cases Main named: a partial return, where the row must stay and its quantity must drop by exactly what was returned, and a full return, where the
# row must leave the list and the batch must be at zero rather than negative. The credit the core computes is read off the screen's own result line.
#
# l513x (Main, 11:42): the first version counted the cells in a row and required eight. The grid gave six, because the layout collapses columns at this
# width and a collapsed column is not a cell, so the driver refused to post anything. A count is the fragile part: the day a column is added it shifts
# silently and the driver returns against the wrong number while still passing its own shape check. The columns are found by their headers now, each one
# is asserted to have been found, and the failure dump carries the headers and every row's cells so the next failure says what it saw.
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

$fails=0
$till = Lib-StartTill $Exe $OutDir
if(-not $till){ Say 'RESULT expiry-return fails=1'; exit 1 }
$p = $till.Proc
$win = $till.Win

$page = Lib-FindId $win 'NavPage_ExpiryTab'
if(-not $page){ Lib-DumpUi $win $OutDir 'the expiry page is not on the rail (NavPage_ExpiryTab)'; Say 'FAIL no expiry page on the rail'; Say 'RESULT expiry-return fails=1'; exit 1 }
try{ $page.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }
catch{ try{ $page.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "WARN could not open the expiry page: $($_.Exception.Message)" } }
Start-Sleep 3

function SetDays($days){
  $box = Lib-FindId $win 'ExpiryDays'
  if(-not $box){ Lib-DumpUi $win $OutDir 'the expiry screen carries no day box (ExpiryDays)'; return $false }
  if(-not (Lib-SetField $OutDir $box 'the days box' $days)){ return $false }
  $save = Lib-FindId $win 'ExpirySaveButton'
  if(-not $save){ Lib-DumpUi $win $OutDir 'the expiry screen carries no save button (ExpirySaveButton)'; return $false }
  try{ $save.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "WARN could not press save: $($_.Exception.Message)"; return $false }
  Start-Sleep 3
  return $true
}

function Headers(){
  $grid = Lib-FindId $win 'ExpiryGrid'
  if(-not $grid){ return @() }
  $h = @($grid.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::HeaderItem))))
  return @($h | ForEach-Object { try{ $_.Current.Name }catch{ '' } })
}

function IndexOfHeader($headers,$patterns){
  for($i=0; $i -lt $headers.Count; $i++){
    foreach($pat in $patterns){ if($headers[$i] -match $pat){ return $i } }
  }
  return -1
}

function CellRows(){
  $grid = Lib-FindId $win 'ExpiryGrid'
  if(-not $grid){ return @() }
  $items = @($grid.FindAll($TS::Children,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem))))
  $out = @()
  foreach($it in $items){
    $cells = @($it.FindAll($TS::Children,[System.Windows.Automation.Condition]::TrueCondition) | ForEach-Object { try{ $_.Current.Name }catch{ '' } })
    $out += [pscustomobject]@{ Item=$it; Cells=$cells }
  }
  return $out
}

function WriteGridFile($why){
  # the difference between six cells and eight is information, so it is written down rather than guessed at
  $lines = @("why: $why", "headers: " + ($script:headers -join ' | '))
  $n = 0
  foreach($r in @(CellRows)){
    $n++
    $lines += ("row $n cells (" + $r.Cells.Count + "): " + ($r.Cells -join ' | '))
  }
  $lines | Out-File -FilePath (Join-Path $OutDir 'expiry-return-grid.txt') -Encoding utf8
  Say ("COPIED expiry-return-grid.txt (" + $lines.Count + " lines)")
}

if(-not (SetDays '500')){ Say 'RESULT expiry-return fails=1'; exit 1 }

# the columns are found by their headers, and each one this driver needs must be found, or it stops before it touches a row
$script:headers = Headers
Say ("INFO the expiry grid headers: " + ($script:headers -join ' | '))
$iName = IndexOfHeader $script:headers @('الدواء','الصنف','^Name$')
$iExp = IndexOfHeader $script:headers @('الصلاحية','^Expiry$')
$iUnits = IndexOfHeader $script:headers @('الكمية','^Units$')
$iDays = IndexOfHeader $script:headers @('الأيام','Days')
$iLot = IndexOfHeader $script:headers @('التشغيلة','^Lot$')
$iStatus = IndexOfHeader $script:headers @('الحالة','Status')
Say ("INFO column positions: name=$iName expiry=$iExp units=$iUnits days=$iDays lot=$iLot status=$iStatus")
if($iName -lt 0 -or $iExp -lt 0 -or $iUnits -lt 0 -or $iDays -lt 0){
  Lib-DumpUi $win $OutDir 'the expiry grid headers do not name the columns this driver reads'
  WriteGridFile 'the headers did not name the name, expiry, units and days columns'
  Say ("FAIL the expiry grid headers do not name the columns this driver reads: " + ($script:headers -join ' | '))
  Say 'RESULT expiry-return fails=1'
  exit 1
}
Say 'PASS the expiry grid headers name the columns this driver reads'

function Rows(){
  $out = @()
  foreach($r in @(CellRows)){
    $cells = $r.Cells
    $lot = ''
    if($iLot -ge 0 -and $cells.Count -gt $iLot){ $lot = $cells[$iLot] }
    $units = -1
    if($cells.Count -gt $iUnits){ [void][int]::TryParse(($cells[$iUnits] -replace '[^0-9-]',''), [ref]$units) }
    $name = ''
    if($cells.Count -gt $iName){ $name = $cells[$iName] }
    $expiry = ''
    if($cells.Count -gt $iExp){ $expiry = $cells[$iExp] }
    $out += [pscustomobject]@{ Item=$r.Item; Cells=$cells; Name=$name; Expiry=$expiry; Lot=$lot; Key=($name + '|' + $expiry + '|' + $lot); Units=$units }
  }
  return $out
}

$before = Rows
Say ("INFO rows before any return: " + $before.Count)
if($before.Count -gt 0){ Say ("INFO the first row's cells: " + (($before[0].Cells) -join ' | ')) }
if($before.Count -gt 0 -and $before[0].Cells.Count -gt $iDays){
  if($before[0].Cells[$iDays] -notmatch '^-?[0-9]+$'){
    Lib-DumpUi $win $OutDir ('the days cell holds "' + $before[0].Cells[$iDays] + '", which is not a number')
    WriteGridFile 'the days cell is not a number, so the headers do not line up with the cells'
    Say ("FAIL the days column holds something that is not a number: " + $before[0].Cells[$iDays])
    $fails++
  }else{ Say 'PASS the days column holds a number, so the headers line up with the cells' }
}
if($before.Count -lt 2){
  Lib-DumpUi $win $OutDir ('the expiry list holds ' + $before.Count + ' row(s) at a 500-day horizon')
  WriteGridFile 'not enough rows to show both cases'
  Say 'FAIL the expiry list holds fewer than two rows, so neither the partial case nor the emptying case can be shown'
  Say 'RESULT expiry-return fails=1'
  exit 1
}

function ReadText($id){
  $e = Lib-FindId $win $id
  if(-not $e){ return '' }
  try{ return $e.Current.Name }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message); return '' }
}

function Return-Units($row,$units,$what){
  try{ $row.Item.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }
  catch{ Say ("FAIL could not select the row to return from: " + $_.Exception.Message); return $null }
  Start-Sleep 1
  $u = Lib-FindId $win 'ExpiryReturnUnits'
  $r = Lib-FindId $win 'ExpiryReturnReason'
  $b = Lib-FindId $win 'ExpiryReturnButton'
  if(-not $u -or -not $r -or -not $b){
    Lib-DumpUi $win $OutDir 'the expiry screen carries no return controls (ExpiryReturnUnits / ExpiryReturnReason / ExpiryReturnButton)'
    Say 'FAIL the return controls are not on the expiry screen'
    return $null
  }
  if(-not (Lib-SetField $OutDir $u 'the units box' ([string]$units))){ return $null }
  if(-not (Lib-SetField $OutDir $r 'the reason box' 'قرب انتهاء الصلاحية')){ return $null }
  try{ $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }
  catch{ Say ("FAIL could not press the return button: " + $_.Exception.Message); return $null }
  Start-Sleep 4
  $txt = ReadText 'ExpiryReturnResult'
  if(-not $txt){
    Lib-DumpUi $win $OutDir ('the return of ' + $what + ' produced no result line')
    Say ("FAIL the return of $what said nothing on screen")
    return $null
  }
  Say ("INFO the return of $what said: " + $txt)
  return $txt
}

function Credit($txt){
  $m = [regex]::Match($txt, '([0-9]+\.[0-9]{2})')
  if(-not $m.Success){ return $null }
  return [double]$m.Groups[1].Value
}

# --- the partial case: the row stays and its quantity drops by exactly what was returned
$part = @($before | Where-Object { $_.Units -ge 3 })[0]
if(-not $part){
  Say 'FAIL no row on the expiry list carries three units or more, so the partial return cannot be shown'; $fails++
}else{
  $want = $part.Units - 2
  $txt = Return-Units $part 2 'two units'
  if($txt){
    $after = Rows
    $same = @($after | Where-Object { $_.Key -eq $part.Key })[0]
    if(-not $same){ Say ("FAIL the row left the list after a partial return of 2 of " + $part.Units + ": " + $part.Key); $fails++ }
    elseif($same.Units -ne $want){ Say ("FAIL the row shows " + $same.Units + " units after returning 2 of " + $part.Units + ", and should show " + $want); $fails++ }
    else{ Say ("PASS a partial return of 2 left " + $want + " units on the row and the row is still listed") }
    $credit = Credit $txt
    if($null -eq $credit){ Say ("FAIL the result line carries no credit amount: " + $txt); $fails++ }
    elseif($credit -le 0){ Say ("FAIL the credit for two units is not a positive amount: " + $txt); $fails++ }
    else{ Say ("PASS the screen reports a credit of " + $credit + " for the two units") }
  }else{ $fails++ }
}

# --- the emptying case: the row leaves the list, and the batch is at zero rather than negative
$before2 = Rows
$empty = @($before2 | Where-Object { $_.Units -ge 1 -and $_.Key -ne $part.Key })[0]
if(-not $empty){
  Say 'FAIL no other row with units is left on the expiry list, so the emptying case cannot be shown'; $fails++
}else{
  $countBefore = $before2.Count
  $txt = Return-Units $empty ([string]$empty.Units) ('the whole ' + $empty.Units + ' units of one batch')
  if($txt){
    $after2 = Rows
    $still = @($after2 | Where-Object { $_.Key -eq $empty.Key })
    if($still.Count -gt 0){
      Say ("FAIL the row is still on the expiry list after its whole quantity was returned, and shows " + $still[0].Units + " units: " + $empty.Key); $fails++
    }else{ Say 'PASS the row left the expiry list when its whole quantity went back to the supplier' }
    if($after2.Count -ne ($countBefore - 1)){
      Say ("FAIL the list holds " + $after2.Count + " rows after emptying one of " + $countBefore + ", and should hold one fewer"); $fails++
    }else{ Say 'PASS the rest of the list is untouched: exactly one row left it' }
    $credit2 = Credit $txt
    if($null -eq $credit2 -or $credit2 -le 0){ Say ("FAIL the emptying return reports no positive credit: " + $txt); $fails++ }
    else{ Say ("PASS the screen reports a credit of " + $credit2 + " for the whole batch") }
  }else{ $fails++ }
}

Lib-Shot $p $OutDir 'expiry-return-01-after-returns'

# l513t (Main, 10:20): the driver leaves nothing behind, and says so in its own log, so the next run inherits nothing.
if(-not (Lib-StopTill $p $OutDir)){ Say 'FAIL the trial database was still held after this driver finished'; $fails++ }
Say "RESULT expiry-return fails=$fails"
exit $fails
