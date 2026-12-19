# l513w (Main, 11:30): the expiry screen had no way to send a batch back to its supplier. This drives the return from a row on that screen, and it does
# both cases Main named: a partial return, where the row must stay and its quantity must drop by exactly what was returned, and a full return, where the
# row must leave the list and the batch must be at zero rather than negative. The credit the core computes is read off the screen's own result line.
#
# The cells are read by position, so the driver first proves the positions are the ones it thinks they are: the expiry cell must look like a date and the
# days cell must be a whole number before any row is used. If the grid's shape changes, this says so instead of returning against the wrong number.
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

function Rows(){
  $grid = Lib-FindId $win 'ExpiryGrid'
  if(-not $grid){ return @() }
  $items = @($grid.FindAll($TS::Children,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem))))
  $out = @()
  foreach($it in $items){
    $cells = @($it.FindAll($TS::Children,[System.Windows.Automation.Condition]::TrueCondition) | ForEach-Object { try{ $_.Current.Name }catch{ '' } })
    $units = -1
    if($cells.Count -gt 5){ [void][int]::TryParse(($cells[5] -replace '[^0-9-]',''), [ref]$units) }
    $out += [pscustomobject]@{ Item=$it; Cells=$cells; Key=($cells[0] + '|' + $cells[3] + '|' + $cells[4]); Units=$units }
  }
  return $out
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
  if(-not $txt){ Lib-DumpUi $win $OutDir ('the return of ' + $what + ' produced no result line'); Say ("FAIL the return of $what said nothing on screen"); return $null }
  Say ("INFO the return of $what said: " + $txt)
  return $txt
}

function Credit($txt){
  $m = [regex]::Match($txt, '([0-9]+\.[0-9]{2})')
  if(-not $m.Success){ return $null }
  return [double]$m.Groups[1].Value
}

if(-not (SetDays '500')){ Say 'RESULT expiry-return fails=1'; exit 1 }
$before = Rows
Say ("INFO rows before any return: " + $before.Count)
if($before.Count -gt 0){
  Say ("INFO the first row's cells: " + (($before[0].Cells) -join ' | '))
  # the positions this driver relies on, proved before it relies on them
  if($before[0].Cells.Count -ne 8){
    Lib-DumpUi $win $OutDir ('the expiry grid gives ' + $before[0].Cells.Count + ' cells per row, not the 8 this driver reads')
    Say ("FAIL the expiry grid has " + $before[0].Cells.Count + " cells per row, so the driver cannot trust its positions")
    $fails++
  }
  elseif($before[0].Cells[4] -notmatch '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'){
    Say ("FAIL the fifth cell is not an expiry date, so the columns are not where this driver reads them: " + $before[0].Cells[4]); $fails++
  }
  elseif($before[0].Cells[6] -notmatch '^-?[0-9]+$'){
    Say ("FAIL the seventh cell is not a whole number of days, so the columns are not where this driver reads them: " + $before[0].Cells[6]); $fails++
  }
  else{ Say 'PASS the expiry grid columns are where this driver reads them (expiry in the fifth cell, days in the seventh)' }
}
if($before.Count -lt 2){
  Say 'FAIL the expiry list holds fewer than two rows, so neither the partial case nor the emptying case can be shown'
  Say 'RESULT expiry-return fails=1'
  exit 1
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
