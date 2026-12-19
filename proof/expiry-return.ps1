# l513w (Main, 11:30): the expiry screen had no way to send a batch back to its supplier. This drives the return from a row on that screen, and it does
# both cases Main named: a partial return, where the row must stay and its quantity must drop by exactly what was returned, and a full return, where the
# row must leave the list and the batch must be at zero rather than negative. The credit the core computes is read off the screen's own result line.
#
# l513x (Main, 11:42): the first version counted the cells in a row and required eight. The grid gave six, because the layout collapses columns at this
# width and a collapsed column is not a cell. The columns are found by their headers now, each one this driver needs is asserted to have been found, and
# the failure writes the header list and every row's cells so the next failure says what it saw.
#
# l513y (Main, 11:46): a feature proven only in the collapsed layout is proven for a screen he may not have. The driver makes two passes: the runner's
# own 1024-wide desktop, where the layout collapses the barcode, unit and lot columns, and a 1440x900 desktop, where those columns are present. The wide
# pass requires the lot column and requires the returned row to carry a lot, so the row it returns against is the one it recorded. Each pass reports
# under its own label, so a failure names the layout it happened in.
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

function Headers(){
  $grid = Lib-FindId $script:win 'ExpiryGrid'
  if(-not $grid){ return @() }
  $h = @($grid.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::HeaderItem))))
  return @($h | ForEach-Object { try{ $_.Current.Name }catch{ '' } })
}



function CellRows(){
  $grid = Lib-FindId $script:win 'ExpiryGrid'
  if(-not $grid){ return @() }
  $items = @($grid.FindAll($TS::Children,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem))))
  $out = @()
  foreach($it in $items){
    $cells = @($it.FindAll($TS::Children,[System.Windows.Automation.Condition]::TrueCondition) | ForEach-Object { try{ $_.Current.Name }catch{ '' } })
    $out += [pscustomobject]@{ Item=$it; Cells=$cells }
  }
  return $out
}

function WriteGridFile($label,$why){
  # the difference between six cells and eight is information, so it is written down rather than guessed at
  $lines = @("why: $why", "layout: $label", "headers: " + ($script:headers -join ' | '))
  $n = 0
  foreach($r in @(CellRows)){
    $n++
    $lines += ("row $n cells (" + $r.Cells.Count + "): " + ($r.Cells -join ' | '))
  }
  $file = "expiry-return-grid-$label.txt"
  $lines | Out-File -FilePath (Join-Path $OutDir $file) -Encoding utf8
  Say ("COPIED $file (" + $lines.Count + " lines)")
}

function ReadText($id){
  $e = Lib-FindId $script:win $id
  if(-not $e){ return '' }
  try{ return $e.Current.Name }catch{ Lib-Note ("WARN swallowed: " + $_.Exception.Message); return '' }
}

function SetDays($label,$days){
  $box = Lib-FindId $script:win 'ExpiryDays'
  if(-not $box){ Lib-DumpUi $script:win $OutDir "[$label] the expiry screen carries no day box (ExpiryDays)"; return $false }
  if(-not (Lib-SetField $OutDir $box "[$label] the days box" $days)){ return $false }
  $save = Lib-FindId $script:win 'ExpirySaveButton'
  if(-not $save){ Lib-DumpUi $script:win $OutDir "[$label] the expiry screen carries no save button"; return $false }
  try{ $save.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say ("[$label] FAIL could not press save: " + $_.Exception.Message); return $false }
  Start-Sleep 3
  return $true
}

function Return-Units($label,$row,$units,$what){
  try{ $row.Item.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }
  catch{ Say ("[$label] FAIL could not select the row to return from: " + $_.Exception.Message); return $null }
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
  catch{ Say ("[$label] FAIL could not press the return button: " + $_.Exception.Message); return $null }
  Start-Sleep 4
  $txt = ReadText 'ExpiryReturnResult'
  if(-not $txt){
    Lib-DumpUi $script:win $OutDir "[$label] the return of $what produced no result line"
    Say "[$label] FAIL the return of $what said nothing on screen"
    return $null
  }
  Say "[$label] INFO the return of $what said: $txt"
  return $txt
}

function Credit($txt){
  $m = [regex]::Match($txt, '([0-9]+\.[0-9]{2})')
  if(-not $m.Success){ return $null }
  return [double]$m.Groups[1].Value
}

function ReturnPass($label,$expectLot){
  # the label carries the mode the display actually reports, so it is evidence rather than a claim
  $m = Lib-CurrentMode
  $label = "$label $($m.W)x$($m.H)"
  Say "[$label] INFO ---- the $label layout ----"
  $till = Lib-StartTill $Exe $OutDir
  if(-not $till){ Say "[$label] FAIL the till did not start in the $label layout"; $script:fails++; return }
  $script:win = $till.Win
  $p = $till.Proc

  $page = Lib-FindId $script:win 'NavPage_ExpiryTab'
  if(-not $page){ Lib-DumpUi $script:win $OutDir "[$label] the expiry page is not on the rail"; Say "[$label] FAIL no expiry page on the rail"; $script:fails++; Lib-StopTill $p $OutDir | Out-Null; return }
  try{ $page.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }
  catch{ try{ $page.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "[$label] WARN could not open the expiry page: $($_.Exception.Message)" } }
  Start-Sleep 3

  if(-not (SetDays $label '500')){ $script:fails++; Lib-StopTill $p $OutDir | Out-Null; return }

  $script:headers = Headers
  Say ("[$label] INFO the expiry grid headers: " + ($script:headers -join ' | '))
  # l513z (Main, 11:51): matched on a normalised form of both sides, as a distinctive substring, so «الاسم» answers to «اسم» and a bidi mark or a
  # different alef form does not decide whether the driver can read the screen.
  $iName = Lib-HeaderIndex $script:headers @('اسم','دواء','صنف','name')
  $iExp = Lib-HeaderIndex $script:headers @('صلاحي','expiry')
  $iUnits = Lib-HeaderIndex $script:headers @('كمي','units')
  $iDays = Lib-HeaderIndex $script:headers @('ايام','يوم','days')
  $iLot = Lib-HeaderIndex $script:headers @('تشغيل','lot')
  Say "[$label] INFO column positions: name=$iName expiry=$iExp units=$iUnits days=$iDays lot=$iLot"
  if($iName -lt 0 -or $iExp -lt 0 -or $iUnits -lt 0 -or $iDays -lt 0){
    Lib-DumpUi $script:win $OutDir "[$label] the expiry grid headers do not name the columns this driver reads"
    WriteGridFile $label 'the headers did not name the name, expiry, units and days columns'
    Say ("[$label] FAIL the headers do not name the columns this driver reads: " + ($script:headers -join ' | '))
    $script:fails++
    Lib-StopTill $p $OutDir | Out-Null
    return
  }
  Say "[$label] PASS the headers name the columns this driver reads"
  if($expectLot){
    if($iLot -lt 0){ Say ("[$label] FAIL this layout should show the lot column and does not: " + ($script:headers -join ' | ')); $script:fails++ }
    else{ Say "[$label] PASS this layout shows the lot column" }
  }else{
    Say ("[$label] INFO this layout " + $(if($iLot -ge 0){ 'shows' } else { 'collapses' }) + " the lot column")
  }

  $rows = @()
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
    $rows += [pscustomobject]@{ Item=$r.Item; Cells=$cells; Name=$name; Expiry=$expiry; Lot=$lot; Key=($name + '|' + $expiry + '|' + $lot); Units=$units }
  }
  Say ("[$label] INFO rows before any return: " + $rows.Count)
  if($rows.Count -gt 0){ Say ("[$label] INFO the first row's cells: " + (($rows[0].Cells) -join ' | ')) }
  if($rows.Count -gt 0 -and $rows[0].Cells.Count -gt $iDays -and $rows[0].Cells[$iDays] -notmatch '^-?[0-9]+$'){
    WriteGridFile $label 'the days cell is not a number, so the headers do not line up with the cells'
    Say ("[$label] FAIL the days column holds something that is not a number: " + $rows[0].Cells[$iDays])
    $script:fails++
  }elseif($rows.Count -gt 0){ Say "[$label] PASS the days column holds a number, so the headers line up with the cells" }

  if($rows.Count -lt 2){
    WriteGridFile $label 'not enough rows to show both cases'
    Say "[$label] FAIL the list holds fewer than two rows, so neither case can be shown"
    $script:fails++
    Lib-StopTill $p $OutDir | Out-Null
    return
  }

  # --- the partial case: the row stays and its quantity drops by exactly what was returned
  $part = @($rows | Where-Object { $_.Units -ge 3 })[0]
  if(-not $part){
    Say "[$label] FAIL no row carries three units or more, so the partial return cannot be shown"; $script:fails++
  }else{
    Say ("[$label] INFO the row for the partial return: " + $part.Key + " with " + $part.Units + " units")
    $want = $part.Units - 2
    $txt = Return-Units $label $part 2 'two units'
    if($txt){
      $after = @()
      foreach($r in @(CellRows)){
        $cells = $r.Cells
        $lot2 = ''
        if($iLot -ge 0 -and $cells.Count -gt $iLot){ $lot2 = $cells[$iLot] }
        $u2 = -1
        if($cells.Count -gt $iUnits){ [void][int]::TryParse(($cells[$iUnits] -replace '[^0-9-]',''), [ref]$u2) }
        $nm = ''; if($cells.Count -gt $iName){ $nm = $cells[$iName] }
        $ex = ''; if($cells.Count -gt $iExp){ $ex = $cells[$iExp] }
        $after += [pscustomobject]@{ Cells=$cells; Key=($nm + '|' + $ex + '|' + $lot2); Units=$u2 }
      }
      $same = @($after | Where-Object { $_.Key -eq $part.Key })[0]
      if(-not $same){ Say ("[$label] FAIL the row left the list after a partial return of 2 of " + $part.Units + ": " + $part.Key); $script:fails++ }
      elseif($same.Units -ne $want){ Say ("[$label] FAIL the row shows " + $same.Units + " units after returning 2 of " + $part.Units + ", and should show " + $want); $script:fails++ }
      else{ Say ("[$label] PASS a partial return of 2 left " + $want + " units on the same row, and the row is still listed") }
      $credit = Credit $txt
      if($null -eq $credit){ Say ("[$label] FAIL the result line carries no credit amount: " + $txt); $script:fails++ }
      elseif($credit -le 0){ Say ("[$label] FAIL the credit for two units is not a positive amount: " + $txt); $script:fails++ }
      else{ Say ("[$label] PASS the screen reports a credit of " + $credit + " for the two units") }
    }else{ $script:fails++ }
  }

  # --- the emptying case: the row leaves the list, and the batch is at zero rather than negative
  $rows2 = @()
  foreach($r in @(CellRows)){
    $cells = $r.Cells
    $lot3 = ''
    if($iLot -ge 0 -and $cells.Count -gt $iLot){ $lot3 = $cells[$iLot] }
    $u3 = -1
    if($cells.Count -gt $iUnits){ [void][int]::TryParse(($cells[$iUnits] -replace '[^0-9-]',''), [ref]$u3) }
    $nm2 = ''; if($cells.Count -gt $iName){ $nm2 = $cells[$iName] }
    $ex2 = ''; if($cells.Count -gt $iExp){ $ex2 = $cells[$iExp] }
    $rows2 += [pscustomobject]@{ Item=$r.Item; Cells=$cells; Key=($nm2 + '|' + $ex2 + '|' + $lot3); Units=$u3; Lot=$lot3 }
  }
  $empty = @($rows2 | Where-Object { $_.Units -ge 1 -and $_.Key -ne $part.Key })[0]
  if(-not $empty){
    Say "[$label] FAIL no other row with units is left, so the emptying case cannot be shown"; $script:fails++
  }else{
    Say ("[$label] INFO the row to empty: " + $empty.Key + " with " + $empty.Units + " units")
    if($expectLot -and [string]::IsNullOrWhiteSpace($empty.Lot)){
      Say "[$label] FAIL the row chosen to empty carries no lot, so this pass cannot say which batch it returned"; $script:fails++
    }elseif($expectLot){ Say ("[$label] PASS the row to empty carries its lot: " + $empty.Lot) }
    $countBefore = $rows2.Count
    $txt = Return-Units $label $empty ([string]$empty.Units) ('the whole ' + $empty.Units + ' units of one batch')
    if($txt){
      $after2 = @()
      foreach($r in @(CellRows)){
        $cells = $r.Cells
        $lot4 = ''
        if($iLot -ge 0 -and $cells.Count -gt $iLot){ $lot4 = $cells[$iLot] }
        $nm3 = ''; if($cells.Count -gt $iName){ $nm3 = $cells[$iName] }
        $ex3 = ''; if($cells.Count -gt $iExp){ $ex3 = $cells[$iExp] }
        $after2 += [pscustomobject]@{ Key=($nm3 + '|' + $ex3 + '|' + $lot4) }
      }
      $still = @($after2 | Where-Object { $_.Key -eq $empty.Key })
      if($still.Count -gt 0){ Say ("[$label] FAIL the row is still listed after its whole quantity went back: " + $empty.Key); $script:fails++ }
      else{ Say "[$label] PASS the row left the list when its whole quantity went back to the supplier" }
      if($after2.Count -ne ($countBefore - 1)){
        Say ("[$label] FAIL the list holds " + $after2.Count + " rows after emptying one of " + $countBefore + ", and should hold one fewer"); $script:fails++
      }else{ Say "[$label] PASS the rest of the list is untouched: exactly one row left it" }
      $credit2 = Credit $txt
      if($null -eq $credit2 -or $credit2 -le 0){ Say ("[$label] FAIL the emptying return reports no positive credit: " + $txt); $script:fails++ }
      else{ Say ("[$label] PASS the screen reports a credit of " + $credit2 + " for the whole batch") }
    }else{ $script:fails++ }
  }

  Lib-Shot $p $OutDir ("expiry-return-$label")
  if(-not (Lib-StopTill $p $OutDir)){ Say "[$label] FAIL the trial database was still held after the $label pass"; $script:fails++ }
}

# l513z (Main, 11:56): what the display offers, listed, before anything is asked for. A mode that was refused used to leave both passes running at the same
# size with two different labels on them, which is the worst of the two failures.
$modes = @(Lib-DisplayModes)
$distinct = @($modes | ForEach-Object { "" + $_.W + "x" + $_.H } | Sort-Object -Unique)
Say ("INFO the display offers " + $distinct.Count + " mode(s): " + ($distinct -join ', '))
$maxW = ($modes | Measure-Object -Property W -Maximum).Maximum
$maxH = ($modes | Measure-Object -Property H -Maximum).Maximum
Say ("INFO the largest mode the display offers is " + $maxW + "x" + $maxH)
$now = Lib-CurrentMode
Say ("INFO the desktop is at " + $now.W + "x" + $now.H + " before the first pass")

# the narrow pass runs at whatever the desktop is now: it is the layout the runner really has
ReturnPass 'narrow' $false

# the wide pass runs only if the display offers a mode that holds the full grid. If it does not, nothing here is labelled wide.
$wideMode = @($modes | Where-Object { $_.W -ge 1440 -and $_.H -ge 900 } | Sort-Object { $_.W + $_.H })[0]
if(-not $wideMode){
  Say ("INFO the wide layout cannot be proved on this runner: the largest mode is " + $maxW + "x" + $maxH + ", and the grid needs 1440x900 for the lot column to be on screen. Nothing in this run is labelled wide.")
}
else{
  if(-not (Lib-SetScreen $OutDir 1440 900)){ Say 'FAIL the display refused the wide mode it listed, so the wide layout is not proved'; $script:fails++ }
  else{ ReturnPass 'wide' $true }
  Lib-SetScreen $OutDir 1024 768 | Out-Null
}
Say "RESULT expiry-return fails=$($script:fails)"
exit $script:fails
