# l384 drawer-only: the stocktake drawer picker, progress line, caveat, shelf column, filter, approval sentence and Excel export, driven through UI Automation on the released bytes. Synthetic data only.
. (Join-Path $PSScriptRoot 'business-steps.ps1')
function DW_Key($c){ $s=[string]$c; $i=$s.IndexOf(':'); if($i -lt 0){ return '' }; return (BizArNorm $s.Substring(0,$i)) }
function DW_Val($cells,$hdr){ $t=BizArNorm $hdr; foreach($c in @($cells)){ if((DW_Key $c) -eq $t){ $s=[string]$c; return $s.Substring($s.IndexOf(':')+1).Trim() } }; return $null }
function DW_OpenStocktake(){
  if(-not (NavTo @('الأصناف والمشتريات','Products & Purchasing') 'drawer-inv' 'ProductGrid')){ Say 'FAIL drawer: could not open the Products page'; $script:fails++; return $null }
  $b=ProcBtn $main '*الجرد الفعلي*'
  if(-not $b){ [void](Pick 'InvSearchBox' 4); $mx=ById $main 'InvMoreExpander' 4; if($mx){ try{ $mx.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Expand(); $script:moreExpanded=$true; Start-Sleep -Milliseconds 900 }catch{ Say "INFO drawer: expanding the More panel failed: $($_.Exception.Message)" } } else { Say 'INFO drawer: InvMoreExpander not found' }; $b=ProcBtn $main '*الجرد الفعلي*' }
  if(-not $b){ Say 'FAIL drawer: stocktake button not found'; $script:fails++; return $null }
  try{ $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL drawer: invoke stocktake: $($_.Exception.Message)"; $script:fails++; return $null }
  Start-Sleep 3; $sw=$null; $end=(Get-Date).AddSeconds(15); do{ foreach($x in @(AllWinsDeep)){ try{ if(ById $x 'StocktakeBatches' 0){ $sw=$x; break } }catch{} }; if(-not $sw){ Start-Sleep -Milliseconds 600 } }while(-not $sw -and (Get-Date) -lt $end)
  if(-not $sw){ Say 'FAIL drawer: the stocktake window did not open'; $script:fails++; Shot 'drawer-not-open' }
  return $sw }
function DW_Items($sw){
  $names=@(); $cb=ById $sw 'StocktakeShelf' 4; if(-not $cb){ return $null }
  try{ $cb.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Expand(); Start-Sleep -Milliseconds 800
    foreach($w in @(AllWinsDeep)){ $li=@($w.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::ListItem)))); if($li.Count -gt 0){ $names=@($li | ForEach-Object { [string]$_.Current.Name } | Select-Object -Unique); Say "DIAG drawer: UIA ListItems=$($li.Count) distinct=$($names.Count) (each entry is exposed twice, once as the item and once as its inner element; entries are distinct strings so de-duplicated by name)"; break } }
  }catch{ Say "INFO drawer: reading picker items failed: $($_.Exception.Message)" }
  return ,$names }
function DW_Collapse($sw){ $cb=ById $sw 'StocktakeShelf' 2; if($cb){ try{ $cb.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Collapse() }catch{} }; Start-Sleep -Milliseconds 400 }
function DW_Pick($sw,$like){ return (BizPickCombo $sw 'StocktakeShelf' $like $false) }
function DW_Grid($sw){
  $rows=@(RowsIn $sw 'StocktakeLines'); if($rows.Count -eq 1 -and $null -eq $rows[0]){ $rows=@() }
  $out=@(); foreach($r in $rows){ $out+=,@(RowCells $r) }; return ,$out }
function DW_Progress($sw){ $e=ById $sw 'StocktakeShelfProgress' 4; if(-not $e){ return $null }; $t=[string]$e.Current.Name; $n=@([regex]::Matches($t,'\d+') | ForEach-Object { [int]$_.Value }); return @{ text=$t; n=$n } }
function DW_ShelfOf($cells){ $v=DW_Val $cells 'الرف'; if($null -eq $v){ return '' }; return $v }
function DW_Raw($name){ try{ $b=[System.Windows.Forms.SystemInformation]::VirtualScreen; $bmp=New-Object System.Drawing.Bitmap $b.Width,$b.Height; $g=[System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($b.Left,$b.Top,0,0,$bmp.Size); $bmp.Save((Join-Path $OutDir ($name+'.png')),[System.Drawing.Imaging.ImageFormat]::Png); Say "SCREENSHOT $name.png raw capture, no neutralising step, so an open popup stays open" }catch{ Say "WARN raw screenshot $name failed: $($_.Exception.Message)" } }
function DW_Scroller($sw){ try{ foreach($e in @($sw.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){ $ok=$false; try{ $ok=[bool]$e.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern).Current.VerticallyScrollable }catch{}; if($ok){ $r=$e.Current.BoundingRectangle; if($r.Height -gt 300){ return $e } } } }catch{}; return $null }
function DW_Scroll($sw,$pct){ $e=DW_Scroller $sw; if(-not $e){ Say 'INFO drawer: no vertically scrollable area found in the stocktake window'; return $false }; try{ $e.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern).SetScrollPercent(-1,[double]$pct); Start-Sleep -Milliseconds 700; return $true }catch{ Say "INFO drawer: scroll to $pct failed: $($_.Exception.Message)"; return $false } }
function DW_Run(){
  $sw=DW_OpenStocktake; if(-not $sw){ return }
  $title=[string]$sw.Current.Name
  $bg=@(RowsIn $sw 'StocktakeBatches'); Say "DIAG drawer: batch rows=$($bg.Count)"
  if($bg.Count -lt 3){ Say "FAIL drawer: need at least 3 batch rows, found $($bg.Count)"; $script:fails++; BizCloseHard $sw $title 'StocktakeBatches'; return }
  $names=@(); for($i=0;$i -lt 3;$i++){ $c=@(RowCells $bg[$i]); Say "DIAG drawer: batch row $i cells [$($c -join ' | ')]"; $first=[string]$c[0]; $k=$first.IndexOf(':'); if($k -ge 0){ $first=$first.Substring($k+1).Trim() }; $names+=$first }
  Say "DIAG drawer: fixture product names [$($names -join ' | ')]"
  BizCloseHard $sw $title 'StocktakeBatches'
  # step 3: shelves through the app's own item-card save, read back fresh
  $shelfOf=@{ 0='S1'; 1='S2' }
  if(-not (NavTo @('الأصناف والمشتريات','Products & Purchasing') 'drawer-inv2' 'ProductGrid')){ Say 'FAIL drawer: Products page'; $script:fails++; return }
  foreach($i in 0,1){
    $nm=$names[$i]; $sv=$shelfOf[$i]
    if(-not (BizSelectRowByText 'ProductGrid' $nm)){ Say "FAIL drawer: product row [$nm] not found"; $script:fails++; continue }
    $cb=Pick 'ItemCardButton' 5; if(-not $cb){ Say 'FAIL drawer: ItemCardButton not found'; $script:fails++; continue }
    try{ $cb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL drawer: card invoke: $($_.Exception.Message)"; $script:fails++; continue }
    Start-Sleep 2; $cw=FindWinStarts 'بطاقة الصنف' 10; if(-not $cw){ Say 'FAIL drawer: item card did not open'; $script:fails++; continue }
    $ok=BizSetText $cw 'CardShelf' $sv; $sd=$false; if($ok){ $sd=BizInvoke $cw 'CardSave' }; Start-Sleep 1
    Check ($ok -and $sd) "drawer: shelf $sv set and saved through the item card for [$nm]"
    BizCloseHard $cw ([string]$cw.Current.Name) 'CardSave'
    Start-Sleep 1
    $cb=Pick 'ItemCardButton' 5; if($cb){ try{ $cb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{} ; Start-Sleep 2; $cw=FindWinStarts 'بطاقة الصنف' 10
      if($cw){ $e=ById $cw 'CardShelf' 4; $got=''; if($e){ try{ $got=[string]$e.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{ $got=[string]$e.Current.Name } }
        Check ($got -eq $sv) "drawer: reopening the card reads the shelf back as [$sv] (got [$got])"; BizCloseHard $cw ([string]$cw.Current.Name) 'CardSave' } }
  }
  # step 4: draft over the three batches
  $sw=DW_OpenStocktake; if(-not $sw){ return }; $title=[string]$sw.Current.Name
  $bg=@(RowsIn $sw 'StocktakeBatches')
  try{ $bg[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); for($i=1;$i -lt 3;$i++){ $bg[$i].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).AddToSelection() } }catch{ Say "FAIL drawer: selecting three batches: $($_.Exception.Message)"; $script:fails++ }
  Start-Sleep 1; [void](BizSetText $sw 'StocktakeNote' 'synthetic drawer run')
  $bn=ProcBtn $sw '*بدء مسودة*'; if(-not $bn){ Say 'FAIL drawer: begin-draft button not found'; $script:fails++; BizCloseHard $sw $title 'StocktakeBatches'; return }
  try{ $bn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL drawer: begin: $($_.Exception.Message)"; $script:fails++ }; Start-Sleep 3
  $grid=DW_Grid $sw; $A=$grid.Count; Say "DIAG drawer: draft line rows=$A"
  Check ($A -ge 3) "drawer: the draft shows the selected lines (rows $A)"
  $heads=@(BizGridHeaders $sw 'StocktakeLines'); Say "DIAG drawer: line headers [$((($heads | Where-Object { $_ -ne '' })) -join ' | ')]"
  Check ((BizHeaderIndexNorm $heads 'الرف') -ge 0) 'drawer: the lines grid exposes a column headed الرف'
  foreach($g in $grid){ Say "DIAG drawer: line cells [$($g -join ' | ')]" }
  # step 5: picker
  foreach($pc in 100,75){ if(DW_Scroll $sw $pc){ $it0=DW_Items $sw; DW_Raw "drawer-picker-popup-p$pc"; DW_Collapse $sw } }
  $items=DW_Items $sw; DW_Raw 'drawer-picker-popup-current'
  Say "DIAG drawer: picker items ($($items.Count)) [$($items -join ' | ')]"
  Check ($items.Count -ge 1 -and $items[0] -like '*كل الأدراج*') 'drawer: the first picker entry is كل الأدراج'
  $bad=@($items | Select-Object -Skip 1 | Where-Object { $_ -notmatch ': معدود \d+ من \d+$' }); Check ($bad.Count -eq 0) "drawer: every later entry reads <shelf>: معدود N من M or بلا رف: معدود N من M (non-matching: $($bad.Count))"
  $shelves=@($grid | ForEach-Object { DW_ShelfOf $_ } | Where-Object { $_ -ne '' } | Sort-Object -Unique); $nShelf=$shelves.Count; $unloc=@($grid | Where-Object { (DW_ShelfOf $_) -eq '' }).Count
  $expItems=1+$nShelf+$(if($unloc -gt 0){1}else{0})
  Check ($items.Count -eq $expItems) "drawer: picker has $($items.Count) entries; expected 1 + $nShelf drawers + $(if($unloc -gt 0){1}else{0}) for drawer-less lines = $expItems"
  foreach($s in 'S1','S2'){ $m=@($items | Where-Object { $_ -like "${s}: معدود 0 من *" }); Check ($m.Count -eq 1) "drawer: entry for $s present with 0 counted ($($m -join ' / '))" }
  DW_Collapse $sw
  # step 6: progress
  $pr=DW_Progress $sw; $n=@($pr.n); Say "DIAG drawer: progress [$($pr.text)] numbers [$($n -join ',')]"
  Check ($n.Count -eq 9) "drawer: the progress line carries 9 numbers (found $($n.Count))"
  if($n.Count -eq 9){
    $cntd=@($grid | Where-Object { $v=DW_Val $_ 'العد الفعلي'; $v -and $v -match '\d' }).Count
    Check ($n[0] -eq $A) "drawer: progress lines A=$($n[0]) equals grid rows $A"
    Check ($n[1] -eq $cntd) "drawer: progress counted B=$($n[1]) equals grid rows with a count $cntd"
    Check ($n[2] -eq ($A-$cntd)) "drawer: progress uncounted C=$($n[2]) equals A-B $($A-$cntd)"
    Check ($n[3] -eq $nShelf) "drawer: progress drawers D=$($n[3]) equals distinct drawers $nShelf"
    Check ($n[7] -eq $unloc) "drawer: progress drawer-less H=$($n[7]) equals grid rows with no drawer $unloc"
    Check (($n[4] -eq 0) -and ($n[5] -eq 0) -and ($n[6] -eq $nShelf) -and ($n[8] -eq 0)) "drawer: nothing counted yet so E=0 F=0 G=D I=0 (got $($n[4]),$($n[5]),$($n[6]),$($n[8]))" }
  # step 7: caveat
  $cav=$false; try{ foreach($t in @($sw.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Text))))){ if(([string]$t.Current.Name) -like '*لا يثبت أن أحدًا فتحه*'){ $cav=$true; break } } }catch{}
  Check $cav 'drawer: the caveat text (اكتمال سطور درج لا يثبت أن أحدًا فتحه) is present'
  # step 9/10: filters
  $beforeText=$pr.text
  [void](DW_Pick $sw 'S1:*'); Start-Sleep 1; $g1=DW_Grid $sw; $m1=0; foreach($it in $items){ if($it -like 'S1: معدود 0 من *'){ $m1=[int]([regex]::Match($it,'من (\d+)$').Groups[1].Value) } }
  Shot 'drawer-s1-selected'; foreach($pc in 55,70,85,100){ if(DW_Scroll $sw $pc){ DW_Raw "drawer-s1-narrowed-p$pc" } }
  Check (($g1.Count -eq $m1) -and $m1 -ge 1) "drawer: S1 filter shows $($g1.Count) rows, entry said $m1"
  Check (@($g1 | Where-Object { (DW_ShelfOf $_) -ne 'S1' }).Count -eq 0) 'drawer: every row under the S1 filter has الرف = S1'
  $pr2=DW_Progress $sw; Check ($pr2.text -eq $beforeText) 'drawer: the progress line is unchanged by the filter (it summarises the whole count)'
  [void](DW_Pick $sw '*بلا رف*'); Start-Sleep 1; $g2=DW_Grid $sw
  Check ($g2.Count -eq $unloc) "drawer: the drawer-less filter shows $($g2.Count) rows, expected $unloc"
  Check (@($g2 | Where-Object { (DW_ShelfOf $_) -ne '' }).Count -eq 0) 'drawer: every row under the drawer-less filter has an empty الرف'
  [void](DW_Pick $sw '*كل الأدراج*'); Start-Sleep 1; $g3=DW_Grid $sw; Check ($g3.Count -eq $A) "drawer: كل الأدراج restores all $A rows (got $($g3.Count))"
  # step 11: count one line inside S1
  [void](DW_Pick $sw 'S1:*'); Start-Sleep 1; $g1=DW_Grid $sw; $hExp='الرصيد عند بدء الجرد'
  $exp=$null; if($g1.Count -ge 1){ $v=DW_Val $g1[0] $hExp; if($v){ $exp=BizNum $v } }; Say "DIAG drawer: S1 first line expected=[$exp]"
  $rows=@(RowsIn $sw 'StocktakeLines'); if($rows.Count -ge 1 -and $null -ne $rows[0]){ try{ $rows[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{} }; Start-Sleep 1
  if($null -ne $exp -and $exp -ge 1){
    [void](BizSetText $sw 'StocktakeQuantity' ([string]([int]$exp-1))); [void](BizSetText $sw 'StocktakeReason' 'Synthetic count difference')
    $cb2=ProcBtn $sw '*حفظ عد*'; if($cb2){ try{ $cb2.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL drawer: save count: $($_.Exception.Message)"; $script:fails++ }; Start-Sleep 3
      $pr3=DW_Progress $sw; $n3=@($pr3.n); Say "DIAG drawer: progress after one count [$($pr3.text)]"
      if($n3.Count -eq 9){ Check ($n3[1] -eq 1) "drawer: counted B=1 after one saved count (got $($n3[1]))"; Check ($n3[0] -eq $A) 'drawer: lines A unchanged after the count'; if($m1 -gt 1){ Check ($n3[5] -ge 1) "drawer: S1 is now partly counted F=$($n3[5])" } else { Check ($n3[4] -ge 1) "drawer: S1 has one line and is now all counted E=$($n3[4])" } }
      $its=DW_Items $sw; Say "DIAG drawer: picker after count [$($its -join ' | ')]"; DW_Collapse $sw
      Check (@($its | Where-Object { $_ -like "S1: معدود 1 من $m1" }).Count -eq 1) "drawer: the S1 entry now reads S1: معدود 1 من $m1" }
    else { Say 'FAIL drawer: save-count button not found'; $script:fails++ } }
  else { Say 'FAIL drawer: could not read the expected quantity of an S1 line'; $script:fails++ }
  [void](DW_Pick $sw '*كل الأدراج*'); Start-Sleep 1
  # step 12: approval dialog, cancelled
  $prA=DW_Progress $sw; $nA=@($prA.n)
  $ab=ProcBtn $sw '*مراجعة كل السطور*'; if($ab){ try{ $ab.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL drawer: review invoke: $($_.Exception.Message)"; $script:fails++ }; Start-Sleep 3
    $rv=$null; $end=(Get-Date).AddSeconds(12); do{ foreach($x in @(AllWinsDeep)){ try{ if(([string]$x.Current.Name) -like '*مراجعة اعتماد الجرد*'){ $rv=$x; break } }catch{} }; if(-not $rv){ Start-Sleep -Milliseconds 500 } }while(-not $rv -and (Get-Date) -lt $end)
    Check ($null -ne $rv) 'drawer: the approval review window opens'
    if($rv){ $intro=''; foreach($t in @($rv.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Text))))){ $tn=[string]$t.Current.Name; if($tn -like 'راجع كل سطر*'){ $intro=$tn; break } }
      Say "DIAG drawer: review intro [$intro]"; Shot 'drawer-review-dialog'
      if($nA.Count -eq 9){ $want=" أدراج هذا الجرد: $($nA[3])، كل سطورها معدودة: $($nA[4])، جزئية: $($nA[5])، لم تُلمس: $($nA[6])."; Check ($intro.Contains($want.Trim())) "drawer: the approval intro carries the drawer sentence with D=$($nA[3]) E=$($nA[4]) F=$($nA[5]) G=$($nA[6])"
        if($nA[7] -gt 0){ Check ($intro.Contains("$($nA[7]) سطرًا بلا رف (معدود منها $($nA[8]))")) "drawer: the intro carries the drawer-less sentence with H=$($nA[7]) I=$($nA[8])" } }
      $no=ProcBtn $rv '*رجوع*'; if($no){ try{ $no.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{} }; Start-Sleep 2
      $still=$false; foreach($x in @(AllWinsDeep)){ try{ if(([string]$x.Current.Name) -like '*مراجعة اعتماد الجرد*'){ $still=$true } }catch{} }
      Check (-not $still) 'drawer: pressing لا، رجوع للمراجعة closes the review window without approving'
      $g4=DW_Grid $sw; Check ($g4.Count -eq $A) "drawer: the draft is still open with $A lines (got $($g4.Count)); nothing was approved" } }
  else { Say 'FAIL drawer: review button not found'; $script:fails++ }
  BizCloseHard $sw $title 'StocktakeBatches'
  # Excel export, via the app's hook window (temporary synthetic db: drawer-less lines only)
  $file=PassName (Join-Path $OutDir 'drawer-stocktake.xlsx'); if(-not (PassFree $file 'drawer-export')){ return }
  NativeExportClick 'stocktake' 'StocktakeExport' $file @('الصنف','الرف','المتوقع') 3 'drawer-export'
  if(Test-Path $file){ $has=$false; try{ Add-Type -AssemblyName System.IO.Compression.FileSystem; $z=[System.IO.Compression.ZipFile]::OpenRead($file); foreach($en in $z.Entries){ if($en.FullName -eq 'xl/sharedStrings.xml'){ $sr=New-Object System.IO.StreamReader($en.Open()); $t=$sr.ReadToEnd(); $sr.Dispose(); if($t.Contains('بلا رف')){ $has=$true } } }; $z.Dispose() }catch{ Say "INFO drawer: reading export failed: $($_.Exception.Message)" }
    Check $has 'drawer: the exported workbook writes بلا رف for lines with no drawer (read from the xlsx shared strings)' }
  else { Check $false 'drawer: the export file was not produced' }
}
function DrawerOnlyRun(){
  Say 'DIAG drawer-only: starting'
  try{ DW_Run }catch{ Say "FAIL drawer-only: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
  Say "RESULT $(BlockResult $script:fails $script:notexec) drawer-only fails=$($script:fails) notexecuted=$($script:notexec) gates_closed=[$((@($script:closedGates) | Select-Object -Unique) -join ', ')]"; return (Verdict)
}
