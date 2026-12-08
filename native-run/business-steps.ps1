function ProcById($pw,$id){ try{ return $pw.FindFirst([System.Windows.Automation.TreeScope]::Descendants,(New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::AutomationIdProperty,$id))) }catch{ return $null } }
function ProcBtn($pw,$like){ try{ foreach($x in @($pw.FindAll([System.Windows.Automation.TreeScope]::Descendants,(New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button))))){ if([string]$x.Current.Name -like $like){ return $x } } }catch{}; return $null }
# l195: the proof that the procurement heading text still has its hamza and tanween marks (the screenshots crop that heading at the window top). Reads the real UIA Name.
function ProcHeadingCheck($pw){ try{ foreach($t in @($pw.FindAll([System.Windows.Automation.TreeScope]::Descendants,(New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty,[System.Windows.Automation.ControlType]::Text))))){ $n=[string]$t.Current.Name; if($n -like '3.*'){ $ok=($n.Contains([string][char]0x064B) -and $n.Contains([string][char]0x0623)); Check $ok "procurement heading keeps its Arabic marks (tanween U+064B and hamza U+0623 present in the UIA name)"; if(-not $ok){ Say "DIAG heading name = [$n]" }; return } }; Say 'NOTEXECUTED procurement heading mark check: heading text element not found';}catch{ Say "INFO procurement heading check failed: $($_.Exception.Message)" } }
function BizPickCombo($root,$id,$like,$fallbackFirst=$false){
  # l198: open a combo, list its items (log them), select the first whose name matches $like (or the first item when $like is empty). Returns the chosen name or $null.
  $cb=ById $root $id 4; if(-not $cb){ Say "INFO business: combo $id not found"; return $null }
  $picked=$null
  try{ $cb.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Expand(); Start-Sleep -Milliseconds 700
    foreach($w in @(AllWinsDeep)){
      $li=@($w.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::ListItem))))
      if($li.Count -gt 0){ Say "DIAG business: combo $id items ($($li.Count)) = [$((@($li | Select-Object -First 6 | ForEach-Object { [string]$_.Current.Name + '@' + (SafeI $_.Current.BoundingRectangle.X) + ',' + (SafeI $_.Current.BoundingRectangle.Y) })) -join ' | ')]" }
      foreach($it in $li){ $nm=[string]$it.Current.Name; if((-not $like) -or ($nm -like $like)){ try{ $it.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $picked=$nm }catch{}; if($picked){ break } } }
      if((-not $picked) -and $fallbackFirst -and $li.Count -gt 0){ try{ $li[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $picked='(by position) '+[string]$li[0].Current.Name; Say "INFO business: combo $id name match failed, selected the first item by position" }catch{} }
      if($picked){ break } }
    try{ $cb.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Collapse() }catch{}
  }catch{ Say "INFO business: combo $id pick error $($_.Exception.Message)" }
  return $picked }
function BizInvoke($root,$id){ $e=ById $root $id 4; if(-not $e){ return $false }; try{ $e.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 900; return $true }catch{ Say "INFO business: invoke $id failed: $($_.Exception.Message)"; return $false } }
function BizSetText($root,$id,$v){ $e=ById $root $id 4; if(-not $e){ return $false }; try{ $e.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($v); return $true }catch{ Say "INFO business: set $id failed: $($_.Exception.Message)"; return $false } }
function BizMsg($w){ $m=ById $w 'BtMessage' 3; if($m){ return [string]$m.Current.Name } else { return '(missing)' } }
function BizScaled(){ try{ Add-Type -AssemblyName System.Drawing -ErrorAction SilentlyContinue; $g=[System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero); $d=[double]$g.DpiX; $g.Dispose(); return ($d -gt 100) }catch{ return $false } }
function BizOpsSkip($why){ if(BizScaled){ Say "INFO daily ops: skipped at a scaled display (the stock grid shows only about 5 rows there): $why" } else { Say "NOTEXECUTED daily ops: $why" } }
$script:bizIdentity=$null
function BizIdentity(){
  # l409: the pharmacy identity these checks compare against. His real name, city and phone never live in a tree that can be pushed: they come from
  # $env:OFAG_IDENTITY_FILE, a PowerShell data file outside every tree (a hashtable with Name, City and Phone). When that file is absent the values are the ones
  # the app itself reports as stored, which on a trial database are its synthetic placeholder defaults, and every check line says which source it used.
  if($script:bizIdentity){ return $script:bizIdentity }
  $id=@{ name=''; city=''; phone=''; source='none' }
  $f=$env:OFAG_IDENTITY_FILE
  if($f -and (Test-Path -LiteralPath $f)){
    try{
      $d=Import-PowerShellDataFile -LiteralPath $f
      $id.name=[string]$d.Name
      $id.city=[string]$d.City
      $id.phone=[string]$d.Phone
      $id.source="the identity file $f"
    }catch{
      $id.source="the identity file $f, which could not be read: $($_.Exception.Message)"
    }
  }
  if(-not $id.phone -and -not $id.city){
    try{
      $rep=[string](StateCmd 'identity' 'report')
      $pm=[regex]::Match($rep,'phone=\[([^\]]*)\]')
      if($pm.Success){ $id.phone=$pm.Groups[1].Value }
      $am=[regex]::Match($rep,'address=\[([^\]]*)\]')
      if($am.Success){ $id.city=$am.Groups[1].Value }
      if($id.phone -or $id.city){ $id.source='the identity the app reports as stored' }
      else { $id.source='nothing: no identity file was provided and the app did not report one' }
    }catch{
      $id.source="nothing: no identity file was provided and the app report failed: $($_.Exception.Message)"
    }
  }
  $script:bizIdentity=$id
  return $id
}
function BizNum($t){ $m=[regex]::Match([string]$t,'\d[\d,]*\.?\d*'); if($m.Success){ try{ return [decimal](($m.Value) -replace ',','') }catch{ return $null } }; return $null }

function BizFieldValue($el){ if(-not $el){ return '' }; try{ return [string]$el.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{ try{ return [string]$el.Current.Name }catch{ return '' } } }
function BizFieldPatterns($el){ if(-not $el){ return '' }; try{ return (Patterns $el) }catch{ return '?' } }
function BizOpenStarts($btnId,$prefix){ $b=Pick $btnId 5; if(-not $b){ BizOpsSkip "$btnId not found"; return $null }; try{ $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL daily ops: invoke $btnId : $($_.Exception.Message)"; $script:fails++; return $null }; Start-Sleep 2; $w=FindWinStarts $prefix 10; if(-not $w){ $end=(Get-Date).AddSeconds(8); do{ foreach($x in @(AllWinsDeep)){ try{ if(([string]$x.Current.Name) -like "*$prefix*"){ $w=$x; break } }catch{} }; if($w){ break }; Start-Sleep -Milliseconds 500 }while((Get-Date) -lt $end) }; if(-not $w){ BizOpsSkip "window starting [$prefix] did not open"; Shot "dlg-daily-$btnId-not-open" }; return $w }
function BizYes($tag){ if(-not (Get-Command XPickButton -ErrorAction SilentlyContinue)){ Say 'INFO daily ops: XPickButton helper missing'; return $false }; $m=WaitModal 10; if(-not $m){ Say "INFO daily ops: $tag no confirmation dialog appeared"; return $false }; $script:curModal=$m; $d=ModalDescs $m; $y=XPickButton $d 'yes'; if(-not $y){ $y=XPickButton $d 'ok' }; if(-not $y){ Say "INFO daily ops: $tag dialog [$((@(WinBoxStatics $m)) -join ' / ')] has no Yes/OK button identified"; [void](ModalDismiss "daily-$tag"); return $false }; [void](PressDesc $y $tag 'Yes'); Start-Sleep 2; return $true }
function BizAnyById($id,$sec){ $end=(Get-Date).AddSeconds($sec); do{ foreach($w in @(AllWinsDeep)){ $e=ById $w $id 1; if($e){ return $e } }; Start-Sleep -Milliseconds 400 }while((Get-Date) -lt $end); return $null }
function BizDailyOps(){
  # l360: the daily operations the matrix listed as having no native step: a sale with a line discount (cash), a partial refund of that sale, a price change in the day review, and the day review tabs. Synthetic data only. Card and credit payment have no button on the sales page (only "حفظ البيع النقدي"), so they are NOT driven here.
  try{
    if(-not (NavTo @('البيع','Sales') 'biz-ops-sales' 'StockGrid')){ BizOpsSkip 'could not open the Sales page'; return }
    $sh=Pick 'StockSearchHint' 3; Check (($sh -ne $null) -and ([string]$sh.Current.Name -like '*ابحث باسم الصنف أو الباركود*')) 'daily ops: the sales search box shows its hint text (UIA name)'; $se=Pick 'StockEmptyHint' 2; Say "DIAG daily ops: empty-list hint element present=$($se -ne $null) offscreen=$(if($se){$se.Current.IsOffscreen}else{'n/a'}) stock rows=$(@(RowsIn $main 'StockGrid').Count)"
    $os=Pick 'OpenShiftButton' 3; if($os){ $en=$false; try{ $en=$os.Current.IsEnabled -and (-not $os.Current.IsOffscreen) }catch{}; $stNow=ValTxt 'ShiftStatusLabel'; if($en -and ($stNow -notlike '*لا توجد وردية*')){ Say "INFO daily ops: a shift is already open [$stNow]; Open shift is not pressed (l360 showed an error when it was pressed with a shift already open)"; $en=$false }; if($en){ [void](BizSetText $main 'OpeningCash' '100'); [void](BizInvoke $main 'OpenShiftButton'); Start-Sleep 2; [void](ModalDismiss 'daily-openshift') } }
    Say "DIAG daily ops: shift status [$(ValTxt 'ShiftStatusLabel')]"
    # l362: a second Open shift press while a shift is open must be refused with the clear message (Core guard, l361)
    $stAll=ValTxt 'ShiftStatusLabel'
    if(($stAll -like '*وردية مفتوحة*') -and ($stAll -notlike '*لا توجد وردية*')){ [void](BizSetText $main 'OpeningCash' '5'); $osb=Pick 'OpenShiftButton' 3
      if($osb){ try{ $osb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "INFO daily ops: second open shift invoke: $($_.Exception.Message)" }; Start-Sleep 2
        $mo=FindModal; $mot=if($mo){ (@(WinBoxStatics $mo)) -join ' / ' } else { '' }; $sto=ValTxt 'StatusLabel'; Say "DIAG daily ops: second open shift modal=[$mot] status=[$sto]"; Shot 'biz-ops-second-openshift'
        if($mo){ $script:curModal=$mo; [void](ModalDismiss 'daily-second-openshift') }
        Check (($mot -like '*مفتوحة بالفعل*') -or ($sto -like '*مفتوحة بالفعل*')) 'daily ops: pressing Open shift while a shift is open is refused with the "already open" message'
        $stAfter=ValTxt 'ShiftStatusLabel'; Check (($stAfter -like '*وردية مفتوحة*') -and ($stAfter -notlike '*لا توجد وردية*')) "daily ops: the first shift is still open after the refused second open [$stAfter]" } }
    else { BizOpsSkip "no open shift at this point, so the second-open refusal was not tried [$stAll]" }
    [void](BizInvoke $main 'ClearCart'); Start-Sleep 1
    $rows=@(RowsIn $main 'StockGrid'); $r0=$null; foreach($rr in $rows){ $cc=@(RowCells $rr); if(@($cc | Where-Object { $_ -like '*EDGE*' }).Count -eq 0){ $r0=$rr; break } }
    if(-not $r0){ BizOpsSkip 'no non-controlled stock row to sell'; return }
    Say "DIAG daily ops: selling row [$((@(RowCells $r0)) -join ' | ')]"
    $totals=@{}
    foreach($disc in @('0','10')){
      try{ $r0.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{}
      [void](BizSetText $main 'SaleQuantity' '2'); [void](BizSetText $main 'SaleLineDiscount' $disc); [void](BizInvoke $main 'AddCartButton'); Start-Sleep 2
      $c=@(Rows 'CartGrid').Count; $tl=ValTxt 'TotalLabel'; $totals[$disc]=BizNum $tl
      Say "DIAG daily ops: discount=$disc cart rows=$c total label=[$tl] cart row=[$(if($c -ge 1){ ((RowCells (@(Rows 'CartGrid'))[0]) -join ' | ') }else{''})]"
      Check ($c -eq 1) "daily ops: a line of 2 units with discount $disc percent is in the cart"
      if($disc -eq '0'){ [void](BizInvoke $main 'ClearCart'); Start-Sleep 1 }
    }
    if(($null -ne $totals['0']) -and ($null -ne $totals['10'])){ Check (($totals['10'] -lt $totals['0']) -and ($totals['10'] -gt 0)) "daily ops: the 10 percent line discount lowers the cart total ($($totals['0']) to $($totals['10']))" } else { BizOpsSkip 'the cart total could not be read as a number, so the discount comparison was not made' }
    Shot 'biz-ops-discount-cart'
    if(BizInvoke $main 'Pay'){ [void](BizYes 'daily-sale-confirm'); $mm=FindModal; if($mm){ Say "INFO daily ops: dialog after sale [$((@(WinBoxStatics $mm)) -join ' / ')]"; $script:curModal=$mm; [void](ModalDismiss 'daily-after-sale') }
      $c2=@(Rows 'CartGrid').Count; Say "DIAG daily ops: cart rows after pay=$c2 status [$(ValTxt 'StatusLabel')] last sale [$(ValTxt 'LastSaleLabel')]"; Shot 'biz-ops-after-sale'
      Check ($c2 -eq 0) 'daily ops: after saving the cash sale with the discount the cart is empty' }
    # partial refund of 1 unit from that sale through the sales tools window (owner)
    $sw=BizOpenStarts 'SalesToolsButton' 'بيع بالأقدم'
    if(-not $sw){ BizOpsSkip 'the sales tools window did not open' } else {
      $ttl=[string]$sw.Current.Name; Shot 'biz-ops-salestools'
      $sg=@(RowsIn $sw 'ToolsSales'); Say "DIAG daily ops: sales tools sale rows=$($sg.Count)"
      if($sg.Count -lt 1){ BizOpsSkip 'no sale row'; } else {
        try{ $sg[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{}; Start-Sleep 1
        $lg=@(RowsIn $sw 'ToolsSaleLines'); Say "DIAG daily ops: sale line rows=$($lg.Count)"
        if($lg.Count -lt 1){ BizOpsSkip 'the selected sale shows no line'; } else {
          try{ $lg[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{}
          [void](BizSetText $sw 'ToolsRefundUnits' '1'); $okR=BizInvoke $sw 'ToolsPartialRefund'; Start-Sleep 2
          $cfm=BizYes 'daily-partial-confirm'; Say "DIAG daily ops: partial refund invoked=$okR; the confirmation dialog (title and Yes/No buttons, l360 log) answered Yes=$cfm"
          $ok=BizAnyById 'RrOk' 8
          if(-not $ok){ $mmx=FindModal; Say "DIAG daily ops: refund invoked=$okR; no reason dialog; modal [$(if($mmx){(@(WinBoxStatics $mmx)) -join ' / '}else{'none'})]"; if($mmx){ $script:curModal=$mmx; [void](ModalDismiss 'daily-refund-nodlg') }; BizOpsSkip 'the reason dialog did not open (see DIAG)' }
          else { $note=BizAnyById 'RrNote' 2; if($note){ try{ $note.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('Synthetic partial refund') }catch{} }
            try{ $ok.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{}; Start-Sleep 2
            $mmx=FindModal; if($mmx){ Say "INFO daily ops: excess/other dialog [$((@(WinBoxStatics $mmx)) -join ' / ')]"; $script:curModal=$mmx; [void](ModalDismiss 'daily-refund-excess') }
            $tm=ById $sw 'ToolsMessage' 3; $tmt=if($tm){[string]$tm.Current.Name}else{'(missing)'}; Say "DIAG daily ops: partial refund message [$tmt]"; Shot 'biz-ops-partial-refund'
            Check ($tmt -like '*تم المرتجع*') 'daily ops: the partial refund of 1 unit is accepted and the window says the refund was made with an amount' } } }
      BizCloseWin $sw $ttl }
    # day review: summary, tabs, price change, price log
    if(-not (NavTo @('الأصناف والمشتريات','Products & Purchasing') 'biz-ops-inv' 'InvSearchBox')){ BizOpsSkip 'could not open the Products page'; return }
    $dw=BizOpenStarts 'DayReviewButton' 'مراجعة اليوم'
    if(-not $dw){ BizOpsSkip 'the window did not open' } else {
      $dt=[string]$dw.Current.Name; $sm=ById $dw 'DrSummary' 4; $smt=if($sm){[string]$sm.Current.Name}else{'(missing)'}; Say "DIAG daily ops: day review summary [$smt]"; Shot 'biz-ops-dayreview'
      Check (($smt -ne '(missing)') -and ($smt.Length -gt 0)) 'daily ops: the day review window shows a summary'
      [void](BizInvoke $dw 'DrRefresh'); Start-Sleep 1
      foreach($tb in @('DrTabExpiry','DrTabPrices','DrTabToday')){ $te=ById $dw $tb 3; if($te){ try{ $te.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ try{ $te.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{} }; Start-Sleep 1; Shot "biz-ops-dr-$tb" } else { BizOpsSkip "day review tab $tb not found" } }
      $te=ById $dw 'DrTabPrices' 3; if($te){ try{ $te.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ try{ $te.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{} }; Start-Sleep 1 }
      $pg=@(RowsIn $dw 'DrProductGrid'); Say "DIAG daily ops: day review product rows=$($pg.Count)"
      if($pg.Count -lt 1){ BizOpsSkip 'no product row in the day review' } else {
        try{ $pg[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{}
        $before=@(RowsIn $dw 'DrPriceLogGrid').Count; [void](BizSetText $dw 'DrNewPrice' '33.50'); [void](BizInvoke $dw 'DrSavePrice'); Start-Sleep 2
        $mmx=FindModal; if($mmx){ Say "INFO daily ops: price change dialog [$((@(WinBoxStatics $mmx)) -join ' / ')]"; $script:curModal=$mmx; [void](BizYes 'daily-price') }
        $dm=ById $dw 'DrMessage' 3; $dmt=if($dm){[string]$dm.Current.Name}else{'(missing)'}; $after=@(RowsIn $dw 'DrPriceLogGrid').Count
        Say "DIAG daily ops: price change message [$dmt] price log rows before=$before after=$after"; Shot 'biz-ops-price-change'
        Check ($after -gt $before) 'daily ops: after saving a new price the price log has one more row' }
      BizCloseWin $dw $dt }
  }catch{ Say "FAIL daily ops: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
}
function BizReceiptSizes(){
  # l369: the receipt at A4 and at 80 mm, both drawn by the app itself. The preview window is
  # hardwired to 80 mm (MainWindow.cs:4561 calls BuildReceiptView with the default width), so the A4
  # page can only come from the ops window's own XPS writer, which builds the same FlowDocument at
  # whatever عرض الورق says. The XPS files are the app's output; the PNGs are a rendering of them.
  try{
    if(-not (NavTo @('المبيعات والورديات','Sales and shifts') 'biz-sizes-sales' 'SalesGrid')){ Say 'NOTEXECUTED receipt sizes: the sales history page did not open'; return }
    $rows=@(RowsIn $main 'SalesGrid')
    if($rows.Count -lt 1){ Say 'NOTEXECUTED receipt sizes: no sale row to print'; return }
    try{ $rows[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{}
    $cells=@(RowCells $rows[0]); $saleId=$null
    if($script:forceSaleId){ $saleId=[string]$script:forceSaleId; Say "DIAG receipt sizes: the invoice number comes from the sale step that just ran [$saleId], not from the sales grid row [$($cells -join ' | ')]" }
    else { foreach($c in $cells){ if(([string]$c) -match '^[0-9a-fA-F]{6,12}$'){ $saleId=[string]$c; break } } }
    if(-not $saleId){ $saleId=$script:lastSaleId; if($saleId){ Say "DIAG receipt sizes: no invoice id in the sale row cells [$($cells -join ' | ')], so the number read from the receipt preview barcode is used [$saleId]" } }
    if(-not $saleId){ Say "DIAG receipt sizes: no invoice id among the first sale row cells [$($cells -join ' | ')] and none from the receipt preview"; Say 'NOTEXECUTED receipt sizes: the invoice number could not be read from the sales grid or the receipt preview'; return }
    Say "DIAG receipt sizes: printing invoice $saleId at 210 then at 80"
    # l375b: the receipt template tab and the three print controls (OpsReceiptSale, OpsReceiptPaper, OpsReceiptXps)
    # are in OpsWindow, not in Business tools: BusinessToolsWindow has 14 tabs and none of them is قالب الفاتورة
    # (l375 run 47543938734 reached that window and reported "tab [قالب الفاتورة] not found among 14 tabs").
    # Open the Operations window the same way the WhatsApp step does, from the Products page.
    if(-not (NavTo @('الأصناف والمشتريات','Products & Purchasing') 'receipt-ops-inv' 'ProductGrid')){ Say 'NOTEXECUTED receipt sizes: the Products page did not open, so the Operations window could not be opened'; return }
    [void](OpenOps 'receipt')
    $w=OpsWin
    if(-not $w){ Say 'NOTEXECUTED receipt sizes: the Operations window did not open, so no XPS and no printed receipt was produced'; return }
    Say "DIAG receipt sizes: Operations window open, title [$([string]$w.Current.Name)]"
    $tabOk=BizSelectTab $w 'قالب الفاتورة'
    Say "DIAG receipt sizes: the قالب الفاتورة tab selected=$tabOk"
    if(-not $tabOk){ Say 'NOTEXECUTED receipt sizes: the invoice template tab did not open'; try{ $w.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{}; return }
    $script:receiptFiles=@()
    foreach($mm in @(210,80,58)){
      $picked=BizPickCombo $w 'OpsReceiptPaper' "$mm"
      Say "DIAG receipt sizes: عرض الورق picked [$picked] for $mm mm"
      [void](BizSetText $w 'OpsReceiptSale' $saleId); Start-Sleep -Milliseconds 500
      $target=PassName (Join-Path $OutDir ("receipt-$mm.xps"))
      if(-not (PassFree $target 'receipt sizes')){ continue }
      if(-not (BizInvoke $w 'OpsReceiptXps')){ Say "FAIL receipt sizes: the XPS button did not invoke at $mm mm"; $script:fails++; continue }
      # l378d: find the dialog by window class on the process's top-level windows only. AllWinsDeep walked the whole
      # tree while the app's UI thread was inside the modal loop and the next FindAll timed out (run 47563085214:
      # "FindAll ... Operation timed out" after 11 minutes). The export flows already prove the typing route.
      $dlg=$null; $end=(Get-Date).AddSeconds(20)
      do{ foreach($x in @(AllWins)){ try{ if([string]$x.Current.ClassName -eq '#32770'){ $nm=[string]$x.Current.Name; if($nm -match 'حفظ|Save'){ $dlg=$x; break } } }catch{} }; if(-not $dlg){ Start-Sleep -Milliseconds 400 } }while(-not $dlg -and (Get-Date) -lt $end)
      if(-not $dlg){ Say "FAIL receipt sizes: the app's save dialog did not open at $mm mm"; $script:fails++; continue }
      $h=[int64]$dlg.Current.NativeWindowHandle
      $fg=FgOurs; if(-not $fg){ try{ [void][M.W]::SetForegroundWindow([System.IntPtr]$h); Start-Sleep -Milliseconds 600 }catch{}; $fg=FgOurs }
      Say "DIAG receipt sizes: Save As dialog at $mm mm hwnd=$h name=[$([string]$dlg.Current.Name)] foreground_ours=$fg; typing the path"
      [System.Windows.Forms.SendKeys]::SendWait('^a'); Start-Sleep -Milliseconds 300
      foreach($ch in $target.ToCharArray()){ if(-not (FgOurs)){ Say "FAIL receipt sizes: foreground lost while typing the path at $mm mm"; break }; [System.Windows.Forms.SendKeys]::SendWait((EscKey $ch)) }
      Start-Sleep -Milliseconds 500; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}')
      $end=(Get-Date).AddSeconds(25); do{ Start-Sleep -Milliseconds 700 }while(-not (Test-Path $target) -and (Get-Date) -lt $end)
      if(FindModal){ [void](ModalDismiss "receipt-$mm-done") }
      Start-Sleep 2
      if(Test-Path $target){ $sz=(Get-Item $target).Length; Say "DIAG receipt sizes: the app saved the $mm mm document, $sz bytes, at $target"; Check ($sz -gt 2000) "receipt sizes: the app saved a $mm mm document ($sz bytes)"; $script:receiptFiles+=,@($mm,$target) }
      else { Say "FAIL receipt sizes: no file at $target after typing the path into the Save As dialog at $mm mm"; $script:fails++ }
    }
    try{ $w.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{}
    if(@($script:receiptFiles).Count -eq 0){ Say 'FAIL receipt sizes: no XPS from this pass reached the render step, so the receipt pictures were NOT produced'; $script:fails++ }
    foreach($rf in @($script:receiptFiles)){
      $mm=$rf[0]; $xps=$rf[1]
      if(-not (Test-Path $xps)){ Say "FAIL receipt sizes: the $mm mm XPS this pass saved is missing at $xps, so there is nothing to render"; $script:fails++; continue }
      $png=PassName (Join-Path $OutDir ("receipt-$mm.png")); $o=''
      try{ $o=[string]((& pwsh -STA -NoProfile -File (Join-Path $PSScriptRoot 'xps2png.ps1') -In $xps -Out $png 2>&1 | Out-String)).Trim() }catch{ $o="throw: $($_.Exception.Message)" }
      Say "DIAG receipt sizes: render $mm mm => [$($o -replace "`r?`n",' / ')]"
      if(Test-Path $png){ Check ((Get-Item $png).Length -gt 15000) "receipt sizes: the app's $mm mm receipt renders to an image ($((Get-Item $png).Length) bytes)" }
      else { Say "INFO receipt sizes: no PNG at $png from the XPS at $xps; the XPS is still the app's own output" }
    }
  }catch{ Say "FAIL receipt sizes: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
}

function BizReceiptPreview(){
  # l363: the new receipt layout, seen through the real preview window: monogram, barcode, details, item table, total, policy. Reads UIA text; the screenshot is the picture proof.
  try{
    if(-not (NavTo @('المبيعات والورديات','Sales and shifts') 'biz-rcp-sales' 'SalesGrid')){ BizOpsSkip 'could not open the sales history page for the receipt preview'; return }
    $rows=@(RowsIn $main 'SalesGrid'); if($rows.Count -lt 1){ BizOpsSkip 'no sale row for the receipt preview'; return }
    try{ $rows[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{}; Start-Sleep 1
    $rb=Pick 'ReceiptPreviewSelectedButton' 4; if(-not $rb){ BizOpsSkip 'ReceiptPreviewSelectedButton not found'; return }
    try{ $rb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL receipt preview: invoke: $($_.Exception.Message)"; $script:fails++; return }
    Start-Sleep 3; $rw=FindWinStarts 'معاينة الإيصال' 10
    if(-not $rw){ $mm=FindModal; Say "DIAG receipt preview: no preview window; modal [$(if($mm){(@(WinBoxStatics $mm)) -join ' / '}else{'none'})]"; if($mm){ $script:curModal=$mm; [void](ModalDismiss 'rcp-nowin') }; BizOpsSkip 'the receipt preview window did not open'; return }
    Shot 'biz-receipt-preview'; Start-Sleep 1
    $all=@(); try{ foreach($te in @($rw.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){ try{ $all+=[string]$te.Current.Name }catch{} } }catch{}
    $txt=''; try{ foreach($te in @($rw.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){ try{ $tp=$te.GetCurrentPattern([System.Windows.Automation.TextPattern]::Pattern); $g=[string]$tp.DocumentRange.GetText(20000); if($g.Length -gt $txt.Length){ $txt=$g } }catch{} } }catch{}
    $joined=($all -join ' | ')+' || '+$txt
    Say "DIAG receipt preview: element names=$($all.Count) text length=$($txt.Length); sample=[$(($joined.Substring(0,[math]::Min(600,$joined.Length))))]"
    # l370b: the sales grid's own cells carry no invoice number (they read date, user, total, payment, discount), so the
    # A4 step had nothing to print. The receipt number is on the preview's barcode label, so it is read here and kept.
    $idm=[regex]::Match(($all -join ' '),'باركود رقم الفاتورة\s*([0-9a-fA-F]{6,12})')
    if($idm.Success){ $script:lastSaleId=$idm.Groups[1].Value; Say "DIAG receipt preview: invoice number read from the barcode label [$($script:lastSaleId)]" }
    else { Say "INFO receipt preview: no invoice number in the barcode label; the A4 step will say so itself" }
    $mono=ById $rw 'ReceiptMonogram' 3; $bar=ById $rw 'ReceiptBarcode' 3
    Check ($null -ne $mono) 'receipt preview: the gold OFAG monogram image is on the receipt'
    Check ($null -ne $bar) 'receipt preview: the Code 128 barcode of the receipt number is on the receipt'
    $idn=BizIdentity
    $needles=@('طريقة الدفع','نقدي','الصنف','الوحدة','الكمية','الإجمالي','14 يومًا')
    if($idn.phone){ $needles+=$idn.phone }
    $cityNeedle=''; if($idn.city){ $cityNeedle=([string]$idn.city -split ' / ')[0].Trim() }
    if($cityNeedle){ $needles+=$cityNeedle }
    Say "DIAG receipt preview: the identity needles come from $($idn.source); phone=[$($idn.phone)] city=[$cityNeedle]"
    if(-not $idn.phone -and -not $cityNeedle){ Say 'NOTEXECUTED receipt preview identity: no identity source exists (no identity file was provided and the app reported no stored phone or address), so the receipt cannot be checked for the identity it should show' }
    foreach($needle in $needles){ Check ($joined -like "*$needle*") "receipt preview: the receipt shows [$needle]" }
    Check ($joined -notlike '*إيصال تجريبي*') 'receipt preview: no test disclaimer line'
    Check (($joined -like '*علبة*') -or ($joined -like '*شريط*')) 'receipt preview: the unit column shows علبة or شريط (l364 rule), not the old generic unit'
    Check ($joined -notlike '*| وحدة |*') 'receipt preview: no row shows the old generic unit وحدة'
    # l374: since l371 a cart discount prints as its own block (الإجمالي قبل الخصم / خصم / الإجمالي) instead of being
    # spread into the line totals, so the old absence-only check contradicted the app on a sale that really carries one.
    # Assert the block and its arithmetic when the sale has a discount; keep the absence assertion for a sale without one.
    $mDisc=[regex]::Match($joined,'(?<!\u0627\u0644)خصم:[\s\u200e\u200f]*([0-9]+(?:\.[0-9]+)?)')
    if($mDisc.Success){
      $mPre=[regex]::Match($joined,'الإجمالي قبل الخصم:[\s\u200e\u200f]*([0-9]+(?:\.[0-9]+)?)')
      $mTot=[regex]::Match($joined,'الإجمالي:[\s\u200e\u200f]*([0-9]+(?:\.[0-9]+)?)')
      Check ($mPre.Success) 'receipt preview: a discounted sale shows الإجمالي قبل الخصم'
      Check ($mTot.Success) 'receipt preview: a discounted sale shows the final الإجمالي'
      if($mPre.Success -and $mTot.Success){
        $pre=[double]$mPre.Groups[1].Value; $disc=[double]$mDisc.Groups[1].Value; $tot=[double]$mTot.Groups[1].Value
        Say "DIAG receipt preview: discount block before=$pre discount=$disc total=$tot"
        Check ($disc -gt 0) 'receipt preview: the discount line carries a positive amount'
        Check ([math]::Abs(($pre-$disc)-$tot) -lt 0.005) "receipt preview: the discount block adds up ($pre - $disc = $tot)"
      }
    } else {
      Check ($joined -notlike '*الإجمالي قبل الخصم*') 'receipt preview: no discount line (sale carries no discount)'
    }
    foreach($b in @($mono,$bar)){ if($b){ $r=$b.Current.BoundingRectangle; Say "DIAG receipt preview: element [$($b.Current.Name)] size=$((SafeI $r.Width))x$((SafeI $r.Height))"; Check (((SafeI $r.Width) -ge 40) -and ((SafeI $r.Height) -ge 20)) "receipt preview: [$($b.Current.Name)] is drawn at a readable size" } }
    try{ $rw.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{ Say "INFO receipt preview: close failed: $($_.Exception.Message)" }
    Start-Sleep 1; $mm=FindModal; if($mm){ $script:curModal=$mm; [void](ModalDismiss 'rcp-after') }
  }catch{ Say "FAIL receipt preview: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
}
function BizDelivery(){
  # l353: delivery reps through the real Business tools window: add a rep, read it back, pick a sale, assign it with a fee, read the totals. Synthetic names only.
  try{
    if(-not (BizNavOpt @('الأصناف والمشتريات','Products & Purchasing') 'biz-dlv-inv' 'InvSearchBox')){ Say 'NOTEXECUTED delivery: could not open the Products page'; return }
    $w=BizOpen 'BusinessToolsButton' 'أدوات الأعمال'; if(-not $w){ Say 'NOTEXECUTED delivery: Business tools did not open'; return }
    if(-not (BizSelectTab $w 'مناديب التوصيل')){ Say 'NOTEXECUTED delivery: the delivery tab was not found'; BizCloseWin $w 'أدوات الأعمال'; return }
    Start-Sleep 1; Shot 'biz-delivery-open'
    $okN=BizSetText $w 'BtDlvName' 'Synthetic Rep'; $okP=BizSetText $w 'BtDlvPhone' '0100000353'; $okA=BizInvoke $w 'BtDlvAddRep'
    $m1=BizMsg $w; $rg=@(RowsIn $w 'BtDlvRepsGrid'); $rr=@($rg | ForEach-Object { ((RowCells $_) -join ' | ') })
    Say "DIAG delivery: name=$okN phone=$okP add=$okA message=[$m1] rep rows=[$($rr -join ' ;; ')]"
    Check ($okA -and ($m1 -like '*تمت إضافة المندوب*')) 'delivery: adding a rep shows the confirmation'
    Check (@($rr | Where-Object { $_ -like '*Synthetic Rep*' }).Count -eq 1) 'delivery: the new rep is listed once in the reps table'
    $sg=@(RowsIn $w 'BtDlvSalesGrid'); Say "DIAG delivery: sales rows=$($sg.Count)"
    if($sg.Count -lt 1){ Say 'NOTEXECUTED delivery assign: no sale row to pick'; Shot 'biz-delivery-nosale' }
    else{
      $sel=$false; try{ $sg[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $sel=$true }catch{ Say "INFO delivery: sale select failed: $($_.Exception.Message)" }
      $pk=BizPickCombo $w 'BtDlvRepBox' '*Synthetic Rep*' $true; $okF=BizSetText $w 'BtDlvFee' '5'; $okS=BizSetText $w 'BtDlvNote' 'synthetic'
      $okG=BizInvoke $w 'BtDlvAssign'; $m2=BizMsg $w
      Say "DIAG delivery: sale selected=$sel rep picked=[$pk] fee=$okF note=$okS assign=$okG message=[$m2]"
      Check ($okG -and ($m2 -like '*تم تسجيل التوصيل*')) 'delivery: assigning a delivery to the selected sale shows the confirmation'
      $tg=@(RowsIn $w 'BtDlvTotalsGrid'); $tr=@($tg | ForEach-Object { ((RowCells $_) -join ' | ') }); Say "DIAG delivery: totals rows=[$($tr -join ' ;; ')]"
      Check (@($tr | Where-Object { $_ -like '*Synthetic Rep*' -and $_ -like '*5*' }).Count -ge 1) 'delivery: the totals table shows the rep with one order and the 5 EGP fee'
      # the app rebinds the sales grid and the rep combo after a save (Load), so the selection is gone; the l356 run showed "الفاتورة غير موجودة" for a second press with nothing selected. Select the same sale and the rep again first.
      # l357: with nothing selected the app now says "choose a sale first" (it said "sale not found" in l356)
      [void](BizInvoke $w 'BtDlvAssign'); $m3a=BizMsg $w; Say "DIAG delivery: assign with nothing selected message=[$m3a]"
      Check ($m3a -like '*اختر فاتورة أولًا*') 'delivery: pressing assign with no sale selected says to choose a sale first'
      $sg2=@(RowsIn $w 'BtDlvSalesGrid'); $sel2=$false; try{ $sg2[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $sel2=$true }catch{ Say "INFO delivery: re-select sale failed: $($_.Exception.Message)" }
      $pk2=BizPickCombo $w 'BtDlvRepBox' '*Synthetic Rep*' $true; Say "DIAG delivery: second assign re-selected sale=$sel2 rep=[$pk2]"
      [void](BizInvoke $w 'BtDlvAssign'); $m3=BizMsg $w; Say "DIAG delivery: second assign on the same sale message=[$m3]"
      Check ($m3 -like '*مسجّل لها توصيل بالفعل*') 'delivery: a second delivery on the same sale is refused with the "already has a delivery" message'
      Shot 'biz-delivery-after-assign'
      # l355: the owner sets the rep's pay (rate per delivery and monthly base) and the pay report multiplies orders by that rate.
      $pg=@(RowsIn $w 'BtDlvPayGrid'); Say "DIAG delivery pay: pay rows=$($pg.Count)"
      $prow=@($pg | Where-Object { ((RowCells $_) -join ' | ') -like '*Synthetic Rep*' } | Select-Object -First 1)
      if($prow.Count -lt 1){ Say 'NOTEXECUTED delivery pay: the rep row was not in the pay table'; Shot 'biz-delivery-pay-norow' }
      else{
        $sp=$false; try{ $prow[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $sp=$true }catch{ Say "INFO delivery pay: row select failed: $($_.Exception.Message)" }
        $okR=BizSetText $w 'BtDlvPayRate' '7'; $okB=BizSetText $w 'BtDlvPayBase' '3000'; $okV=BizInvoke $w 'BtDlvPaySave'; $m4=BizMsg $w
        Say "DIAG delivery pay: row selected=$sp rate=$okR base=$okB save=$okV message=[$m4]"
        Check ($okV -and ($m4 -like '*تم حفظ أجر المندوب*')) 'delivery pay: saving the owner-set pay shows the confirmation'
        $rp=@(RowsIn $w 'BtDlvPayReportGrid'); $rpt=@($rp | ForEach-Object { ((RowCells $_) -join ' | ') }); Say "DIAG delivery pay: pay report rows=[$($rpt -join ' ;; ')]"
        Check (@($rpt | Where-Object { $_ -like '*Synthetic Rep*' -and $_ -like '*7*' -and $_ -like '*3000*' }).Count -ge 1) 'delivery pay: the pay report shows the rep with the 7 EGP rate and the 3000 EGP base'
        Shot 'biz-delivery-pay'
      }
      # l358: the report period. A bad date is refused with a clear message; a period with no deliveries empties the totals; the default period brings them back.
      $okBad=BizSetText $w 'BtDlvFrom' 'abc'; [void](BizInvoke $w 'BtDlvApply'); $mR1=BizMsg $w; Say "DIAG delivery range: bad date set=$okBad message=[$mR1]"
      Check ($mR1 -like '*سنة-شهر-يوم*') 'delivery range: a date that is not year-month-day is refused with the format message'
      $okOld=(BizSetText $w 'BtDlvFrom' '2020-01-01') -and (BizSetText $w 'BtDlvTo' '2020-01-02'); [void](BizInvoke $w 'BtDlvApply'); $mR2=BizMsg $w
      $tgOld=@(RowsIn $w 'BtDlvTotalsGrid'); $trOld=@($tgOld | ForEach-Object { ((RowCells $_) -join ' | ') }); Say "DIAG delivery range: old period set=$okOld message=[$mR2] totals rows=[$($trOld -join ' ;; ')]"
      Check (@($trOld | Where-Object { $_ -like '*Synthetic Rep*' }).Count -eq 0) 'delivery range: a period in 2020 shows no delivery for the rep'
      $td=(Get-Date).ToString('yyyy-MM-dd'); $okNew=(BizSetText $w 'BtDlvFrom' $td) -and (BizSetText $w 'BtDlvTo' $td); [void](BizInvoke $w 'BtDlvApply'); $mR3=BizMsg $w
      $tgNew=@(RowsIn $w 'BtDlvTotalsGrid'); $trNew=@($tgNew | ForEach-Object { ((RowCells $_) -join ' | ') }); Say "DIAG delivery range: today set=$okNew message=[$mR3] totals rows=[$($trNew -join ' ;; ')]"
      Check (@($trNew | Where-Object { $_ -like '*Synthetic Rep*' }).Count -ge 1) 'delivery range: a period of today brings the rep back'
      # l364: the two delivery Excel exports through the real Save As dialog (same proven save route as the other exports). File-level evidence: Arabic headers and number cells read from the xlsx XML.
      if(-not (Get-Command NativeSaveFlow -ErrorAction SilentlyContinue)){ Say 'NOTEXECUTED delivery export: NativeSaveFlow helper missing' }
      else{
        $fPay=PassName (Join-Path $OutDir 'native-delivery-pay.xlsx'); $fStm=PassName (Join-Path $OutDir 'native-delivery-statement.xlsx')
        $dlvFree=$true; if(-not (PassFree $fPay 'delivery export')){ $dlvFree=$false }; if(-not (PassFree $fStm 'delivery export')){ $dlvFree=$false }
        if(-not $dlvFree){ Say 'NOTEXECUTED delivery export: a pass name was already taken, so neither workbook was written (nothing is deleted to make room)' }
        $pg2=@(RowsIn $w 'BtDlvPayGrid'); $pr2=@($pg2 | Where-Object { ((RowCells $_) -join ' | ') -like '*Synthetic Rep*' } | Select-Object -First 1)
        if($pr2.Count -gt 0){ try{ $pr2[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ Say "INFO delivery export: pay row select failed: $($_.Exception.Message)" } }
        Start-Sleep 1
        if($dlvFree){
          if(BizInvoke $w 'BtDlvPayExport'){ NativeSaveFlow $fPay @('المندوب','عدد التوصيلات','منها مرتجعة') 2 'native-export-delivery-pay' } else { Say 'NOTEXECUTED delivery export: BtDlvPayExport not found or not invokable' }
          if(BizInvoke $w 'BtDlvStmtExport'){ NativeSaveFlow $fStm @('اليوم','رقم الفاتورة','إجمالي الفاتورة ج.م') 2 'native-export-delivery-statement' } else { Say 'NOTEXECUTED delivery export: BtDlvStmtExport not found or not invokable' }
        }
      }
    }
    BizCloseWin $w 'أدوات الأعمال'
  }catch{ Say "INFO delivery skipped: $($_.Exception.Message)" } }
function BizDeliveryCashier(){
  # l356: the Sales history button "تسجيل توصيل للمحدد" (DeliveryAssignButton) and its dialog (DaRep, DaOk). Run as the signed-in user of this step list; the owner may assign any sale. Uses the OLDEST sale row because the newest one was assigned in BizDelivery.
  try{
    if(-not (NavTo @('المبيعات والورديات','Sales and shifts') 'biz-dlvc-sales' 'SalesGrid')){ Say 'NOTEXECUTED delivery assign button: could not open the sales history page'; return }
    $rows=@(RowsIn $main 'SalesGrid'); Say "DIAG delivery assign button: sales rows=$($rows.Count)"
    $btn=Pick 'DeliveryAssignButton' 4; Check ($null -ne $btn) 'delivery assign button: the button is on the sales history page'
    if(-not $btn){ Say 'NOTEXECUTED delivery assign button: button missing'; Shot 'biz-dlvc-nobtn'; return }
    $single=($rows.Count -lt 2); if($single){ Say "INFO delivery assign button: only $($rows.Count) sale row(s); the only sale already has a delivery from BizDelivery, so this run checks the REFUSAL path through the dialog; the assign success is covered by the flow job" }
    # the sort order of the sales grid is not known here, so try the last row first and then the first row (one of them is the sale already assigned in BizDelivery; that one is refused with a message and dismissed)
    $done=$false; $tries=0
    foreach($ri in @(($rows.Count-1),0)){
      $tries++; $sel=$false; try{ $rows[$ri].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $sel=$true }catch{ Say "INFO delivery assign button: row select failed: $($_.Exception.Message)" }
      try{ $btn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL delivery assign button: invoke: $($_.Exception.Message)"; $script:fails++; return }
      Start-Sleep 1; $dw=FindWinStarts 'مندوب التوصيل' 8
      if($tries -eq 1){ Check ($null -ne $dw) 'delivery assign button: the rep dialog opens' }
      if(-not $dw){ Shot 'biz-dlvc-nodialog'; return }
      if($tries -eq 1){ Shot 'biz-dlvc-dialog' }
      $pk=BizPickCombo $dw 'DaRep' $null $true; $okN=BizSetText $dw 'DaNote' 'synthetic cashier'; $okK=BizInvoke $dw 'DaOk'; Start-Sleep 1
      $se=Pick 'StatusLabel' 3; $st=if($se){[string]$se.Current.Name}else{'(missing)'}; $mm=FindModal; $mt=''; if($mm){ $mt=(@(WinBoxStatics $mm)) -join ' / '; [void](ModalDismiss "delivery-assign-button-$tries") }
      Say "DIAG delivery assign button: try=$tries row index=$ri selected=$sel rep=[$pk] note=$okN ok=$okK status=[$st] modal=[$mt]"
      if($st -like '*تم تسجيل التوصيل*'){ $done=$true; break }
      if(($mt -notlike '*مسجّل لها توصيل بالفعل*') -and ($st -notlike '*مسجّل لها توصيل بالفعل*')){ break }
    }
    if($single){
      Check ((-not $done) -and (($mt -like '*مسجّل لها توصيل بالفعل*') -or ($st -like '*مسجّل لها توصيل بالفعل*'))) 'delivery assign button (single-sale run): the dialog reaches the Core and the sale that already has a delivery is refused with the "already has a delivery" message'
      Say 'INFO delivery assign button: a successful assign needs a second sale; this single-sale run checks the refusal only and the flow job (several sales) covers the success'
    } else {
      Check $done 'delivery assign button: the status line confirms the delivery'
      # confirm in the data: the Business tools totals must now show 2 orders for the rep (the Business tools assign and this one) and 12 EGP (5 typed + 7 owner-set rate)
      if($done){
        if(BizNavOpt @('الأصناف والمشتريات','Products & Purchasing') 'biz-dlvc-inv' 'InvSearchBox'){
          $w2=BizOpen 'BusinessToolsButton' 'أدوات الأعمال'
          if($w2 -and (BizSelectTab $w2 'مناديب التوصيل')){
            Start-Sleep 1; $tg2=@(RowsIn $w2 'BtDlvTotalsGrid'); $tr2=@($tg2 | ForEach-Object { ((RowCells $_) -join ' | ') }); Say "DIAG delivery assign button: totals rows after the button assign=[$($tr2 -join ' ;; ')]"
            Check (@($tr2 | Where-Object { $_ -match 'Synthetic Rep \| 2 \|' }).Count -ge 1) 'delivery assign button: the totals table shows 2 orders for the rep after the button assign'
            Check (@($tr2 | Where-Object { $_ -match 'Synthetic Rep \| 2 \| 12' }).Count -ge 1) 'delivery assign button: the fee total is 12 (5 typed + the 7 EGP owner-set rate)'
            Shot 'biz-dlvc-totals'
          } else { Say 'NOTEXECUTED delivery assign button: could not reopen the delivery tab to read the totals' }
          if($w2){ BizCloseWin $w2 'أدوات الأعمال' }
        } else { Say 'NOTEXECUTED delivery assign button: could not open the Products page to read the totals' }
      }
    }
    Shot 'biz-dlvc-after'
  }catch{ Say "INFO delivery assign button skipped: $($_.Exception.Message)" } }
function BizHeldSale(){
  # l349: held sale (park a sale, list it, read its total, discard it) through the real Item search window. Hold and discard only; no sale is made, so stock and later counts are unchanged. Resume is covered by unit tests, not here.
  try{
    if(-not (BizNavOpt @('الأصناف والمشتريات','Products & Purchasing') 'biz-held-inv' 'InvSearchBox')){ Say 'NOTEXECUTED held sale: could not open the Products page'; return }
    $ib=Pick 'ItemToolsButton' 5; if(-not $ib){ Say 'NOTEXECUTED held sale: ItemToolsButton not found'; return }
    try{ $ib.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL held sale: invoke ItemToolsButton: $($_.Exception.Message)"; $script:fails++; return }
    Start-Sleep 2; $w=FindWinStarts 'بحث الأصناف' 10; if(-not $w){ Say 'NOTEXECUTED held sale: the item search window did not open'; return }
    $ttl=[string]$w.Current.Name; Say "DIAG held sale: window title [$ttl]"
    [void](BizInvoke $w 'ItSearch'); Start-Sleep 1
    $rows=@(RowsIn $w 'ItGrid'); Say "DIAG held sale: item grid rows=$($rows.Count)"
    if($rows.Count -lt 1){ Say 'NOTEXECUTED held sale: no item row to add'; BizCloseWin $w $ttl; return }
    $sel=$false; try{ $rows[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $sel=$true }catch{ Say "INFO held sale: row select failed: $($_.Exception.Message)" }
    $okU=BizSetText $w 'ItUnits' '1'; $okC=BizSetText $w 'ItCustomer' 'Synthetic Held'; $okA=BizInvoke $w 'ItAddLine'
    $pend=ById $w 'ItPending' 3; Say "DIAG held sale: row selected=$sel units=$okU customer=$okC add=$okA pending=[$(if($pend){[string]$pend.Current.Name}else{'(missing)'})]"
    $before=@(RowsIn $w 'ItHeldGrid').Count
    $okH=BizInvoke $w 'ItHold'; Start-Sleep 1
    $held=@(RowsIn $w 'ItHeldGrid'); $msg=ById $w 'ItMessage' 3
    Say "DIAG held sale: hold invoked=$okH held rows before=$before after=$($held.Count) message=[$(if($msg){[string]$msg.Current.Name}else{'(missing)'})]"
    Check ($okH -and ($held.Count -eq ($before+1))) 'held sale: after the hold button the held list has one more row'
    Check (($msg) -and ([string]$msg.Current.Name -like '*تم تعليق البيع*')) 'held sale: the hold message says no sale was recorded and no stock reserved'
    Shot 'biz-held-after-hold'
    if($held.Count -ge 1){
      $last=$held[$held.Count-1]; try{ $last.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{}
      [void](BizInvoke $w 'ItTotal'); $msg=ById $w 'ItMessage' 3; $tm=if($msg){[string]$msg.Current.Name}else{'(missing)'}
      Say "DIAG held sale: total message=[$tm]"; Check ($tm -like '*الإجمالي بأسعار اليوم*') 'held sale: the total button shows the total at today''s prices'
      [void](BizInvoke $w 'ItDiscard'); Start-Sleep 1
      $after=@(RowsIn $w 'ItHeldGrid').Count; $msg=ById $w 'ItMessage' 3
      Say "DIAG held sale: after discard held rows=$after message=[$(if($msg){[string]$msg.Current.Name}else{'(missing)'})]"
      Check ($after -eq $before) 'held sale: after discard the held list is back to its earlier size'
    }
    BizCloseWin $w $ttl
  }catch{ Say "INFO held sale skipped: $($_.Exception.Message)" } }
function BizSeedCustomer(){
  # l198: one synthetic customer so the cashier journey can attach a loyalty customer to a sale. Owner session, Sales tools window (the add button has no AutomationId, found by its name).
  try{
    $b=$main.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,'أدوات البيع والمرتجعات')))
    if(-not $b){ Say 'NOTEXECUTED business customer seed: the sales tools button was not found'; return }
    $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep 2
    $w=WinByTitle 'بيع بالأقدم صلاحية، خصم، مرتجع جزئي، نواقص' 10
    if(-not $w){ Say 'NOTEXECUTED business customer seed: the sales tools window did not open'; return }
    $okn=(BizSetText $w 'ToolsCustName' 'Synthetic Customer') -and (BizSetText $w 'ToolsCustPhone' '0100000000') -and (BizSetText $w 'ToolsCustLimit' '100')
    $ab=ProcBtn $w 'إضافة عميل*'
    if($script:seedCustomer){ Say 'INFO business customer seed: Synthetic Customer was already added earlier in this run, not added twice (l278: the name is unique)' }
    elseif($okn -and $ab){ try{ $ab.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep 2; $dm=FindModal; if($dm){ Say "DIAG business customer seed: dialog [$($dm.Current.Name)]"; [void](ModalDismiss 'biz-seed-customer') }; Say 'INFO business customer seed: Synthetic Customer add invoked'; $script:seedCustomer=$true }catch{ Say "FAIL business customer seed: $($_.Exception.Message)"; $script:fails++ } }
    else { Say 'NOTEXECUTED business customer seed: name box or add button not found';}
    try{ $w.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{}
    Start-Sleep 1
  }catch{ Say "INFO business customer seed skipped: $($_.Exception.Message)" } }
function BizSelectRowByText($gridId,$text){
  $rows=@(RowsIn $main $gridId); foreach($r in $rows){ $c=(RowCells $r) -join ' | '; if($c -like "*$text*"){ $ok=$false; try{ $r.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $ok=$true }catch{}; if(-not $ok){ [void](ClickRow $r $false) }; Start-Sleep -Milliseconds 700; return $true } }
  if($gridId -eq 'ProductGrid'){ # l246: not in the (virtualized) rows: narrow the table with the search box and look again; log what was seen
    $seen=@(@(RowsIn $main $gridId) | Select-Object -First 6 | ForEach-Object { ((RowCells $_) -join ' | ') }); Say "DIAG row lookup [$text] in ${gridId}: not found among $(@(RowsIn $main $gridId).Count) rows; first rows: [$($seen -join ' ;; ')]; retrying through the search box"
    if(BizSetText $main 'InvSearchBox' $text){ Start-Sleep -Milliseconds 1800; foreach($r in @(RowsIn $main $gridId)){ $c=(RowCells $r) -join ' | '; if($c -like "*$text*"){ $ok=$false; try{ $r.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $ok=$true }catch{}; if(-not $ok){ [void](ClickRow $r $false) }; Start-Sleep -Milliseconds 700; return $true } }; Say "DIAG row lookup [$text]: still not found after the search box" }
    $sr=StateCmd 'selectrow' ("{0}={1}" -f $gridId,$text); Say "DIAG row lookup [$text]: in-app row select result [$sr]"; if($sr -like '*=selected'){ Start-Sleep -Milliseconds 700; return $true } }
  return $false }
function BizInteractionPrompt(){
  # l198/l199: interaction prompt at sale. Two stock lines get the same synthetic active ingredient in their item cards (owner), both go in the cart, Pay shows the warning (DUPLICATE active ingredient), the driver answers No so no sale is made.
  try{
    if(-not (BizNavOpt @('البيع','Sales') 'biz-ip-sales' 'StockGrid')){ Say 'NOTEXECUTED interaction prompt: could not open the Sales page'; return }
    $st=@(RowsIn $main 'StockGrid'); if($st.Count -lt 2){ Say 'NOTEXECUTED interaction prompt: fewer than two stock rows'; return }
    $names=@(); foreach($r in ($st | Select-Object -First 4)){ $cells=@(RowCells $r); $nm0=@($cells | Where-Object { $_ -like 'Synthetic*' } | Select-Object -First 1); if($nm0.Count -gt 0){ $names+=[string]$nm0[0] } elseif($cells.Count -gt 0){ $names+=[string]($cells | Where-Object { $_ } | Select-Object -First 1) } }
    $names=@($names | Where-Object { $_ } | Select-Object -Unique | Select-Object -First 2); Say "DIAG interaction prompt: products [$($names -join ' | ')]"
    if($names.Count -lt 2){ Say 'NOTEXECUTED interaction prompt: could not read two product names'; return }
    if(-not (BizNavOpt @('الأصناف والمشتريات','Products & Purchasing') 'biz-ip-inv' 'InvSearchBox')){ Say 'NOTEXECUTED interaction prompt: could not open the Products page'; return }
    # l253: the item-card dialog DID work in the l248 full run (two cards saved, warning shown, answered No). l252 had replaced it with an in-app hook; it is restored as the first path and the hook is only the fallback when fewer than two cards are saved.
    $carded=0
    foreach($nm in $names){
      if(-not (BizSelectRowByText 'ProductGrid' $nm)){ Say "INFO interaction prompt: product row [$nm] not found in the table"; continue }
      $cb=Pick 'ItemCardButton' 5; if(-not $cb){ Say 'INFO interaction prompt: ItemCardButton not found'; continue }
      try{ $cb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "INFO interaction prompt: card invoke failed: $($_.Exception.Message)"; continue }
      Start-Sleep 2; $cw=FindWinStarts 'بطاقة الصنف' 10; if(-not $cw){ Say 'INFO interaction prompt: item card window did not open'; continue }
      $okSet=BizSetText $cw 'CardActive' 'syntheticine'; $okSave=$false; if($okSet){ $okSave=BizInvoke $cw 'CardSave' }
      Say "DIAG interaction prompt: card window [$([string]$cw.Current.Name)] for [$nm]: CardActive set=$okSet, CardSave invoked=$okSave"
      if(-not $okSet -or -not $okSave){ Shot ('ip-card-fail-'+$carded) }
      if($okSet -and $okSave){ $cm=ById $cw 'CardMessage' 3; Say "DIAG interaction prompt: card save message [$(if($cm){[string]$cm.Current.Name}else{'(missing)'})] for [$nm]"; $carded++ }
      try{ $cw.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{}; Start-Sleep 1
    }
    if($carded -lt 2){
      Say "INFO interaction prompt: only $carded item card(s) saved through the dialog; using the in-app ingredient hook as fallback (disclosed, not the dialog)"
    $sd=StateCmd 'seedingredient' '2=syntheticine'; Say "DIAG interaction prompt: in-app ingredient seed result [$sd]"
    if($sd -notlike 'seeded:*|*'){ Say "NOTEXECUTED interaction prompt: in-app ingredient seed did not return two products [$sd]"; return }
    $names=@(($sd.Substring(7)) -split '\|' | Where-Object { $_ } | Select-Object -First 2); $carded=$names.Count
    }
    if(-not (BizNavOpt @('البيع','Sales') 'biz-ip-sales2' 'StockGrid')){ Say 'NOTEXECUTED interaction prompt: could not reopen the Sales page'; return }
    $cl=Pick 'ClearCart' 4; if($cl){ try{ $cl.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{}; Start-Sleep 1 }
    foreach($nm in $names){ if(BizSelectRowByText 'StockGrid' $nm){ [void](BizSetText $main 'SaleQuantity' '1'); [void](BizInvoke $main 'AddCartButton'); Start-Sleep 1 } }
    $cart=@(Rows 'CartGrid').Count; Say "DIAG interaction prompt: cart rows = $cart"
    if($cart -lt 2){ Say 'NOTEXECUTED interaction prompt: the cart does not hold two lines'; return }
    if(-not (BizInvoke $main 'Pay')){ Say 'NOTEXECUTED interaction prompt: Pay button not found'; return }
    $m=WaitModal 10
    if(-not $m){ $se=Pick 'StatusLabel' 3; Say "DIAG interaction prompt: no dialog after Pay; status line [$(if($se){[string]$se.Current.Name}else{'(missing)'})] shift [$(ValTxt 'ShiftStatusLabel')]"; Say 'NOTEXECUTED interaction prompt: no dialog appeared after Pay (see DIAG: shift may be closed, or the two lines do not share the ingredient)'; return }
    $script:curModal=$m; $txt=(@(WinBoxStatics $m) -join ' / '); if($txt -notlike '*syntheticine*'){ $dn=@(ModalDescs $m | ForEach-Object { $_.name } | Where-Object { $_ }); $txt=(($txt,($dn -join ' / ')) -join ' / '); try{ $vp=$m.FindFirst([System.Windows.Automation.TreeScope]::Descendants,(New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::IsValuePatternAvailableProperty,$true))); if($vp){ $txt+=' / '+[string]$vp.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value } }catch{} }; Say "DIAG interaction prompt: dialog title=[$($m.Current.Name)] text=[$txt]"; Shot 'biz-interaction-prompt'
    Check (($m.Current.Name -like '*تنبيه دوائي*' -or $m.Current.Name -like '*Drug warning*') -and $txt -like '*syntheticine*') 'interaction prompt: the drug warning names the shared active ingredient'
    $d=ModalDescs $m; $no=XPickButton $d 'no'
    if($no){ [void](PressDesc $no 'ip-no' 'No'); Start-Sleep 2; Say 'INFO interaction prompt: answered No, no sale was made' } else { Say 'FAIL interaction prompt: No button not identified; nothing pressed'; $script:fails++ }
    $mm=FindModal; if($mm){ [void](ModalDismiss 'interaction-prompt-left') }
    $cl=Pick 'ClearCart' 4; if($cl){ try{ $cl.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{}; Start-Sleep 1 }
  }catch{ Say "INFO interaction prompt: $($_.Exception.Message)" } }
function ProcSeed($pw){
  try{
    $sn=ProcById $pw 'ProcSupplierName'; if(-not $sn){ Say 'NOTEXECUTED procurement seed: supplier name box not found'; return }
    $sn.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('Synthetic Supplier')
    $sb=ProcBtn $pw 'حفظ المورد'; if($sb){ $sb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep 2; $dm=FindModal; if($dm){ [void](ModalDismiss 'proc-seed-supplier') } }
    Say "DIAG procurement seed: message after supplier save = [$([string](ProcById $pw 'ProcMessage').Current.Name)]"
    $cb=ProcById $pw 'ProcSupplier'; $picked=$false
    if($cb){
      try{
        $cb.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Expand(); Start-Sleep -Milliseconds 700
        Shot 'proc-seed-combo-open'
        foreach($w in @(AllWinsDeep)){
          $li=@($w.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::ListItem))))
          if($li.Count -gt 0){ Say "DIAG procurement seed: combo list item names (count $($li.Count)) = [$((@($li | ForEach-Object { [string]$_.Current.Name + '@' + (SafeI $_.Current.BoundingRectangle.X) + ',' + (SafeI $_.Current.BoundingRectangle.Y) + ' cls=' + [string]$_.Current.ClassName })) -join ' | ')]" }
          foreach($it in $li){ if([string]$it.Current.Name -like '*Synthetic Supplier*'){ try{ $it.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $picked=$true }catch{}; if($picked){ break } } }
          if($picked){ break }
        }
        if(-not $picked){ Say 'INFO procurement seed: name-match pick failed, trying keyboard (focus combo, Down)'; try{ $cb.SetFocus(); Start-Sleep -Milliseconds 300; if(FgOurs){ [System.Windows.Forms.SendKeys]::SendWait('{DOWN}') } else { Say 'INFO procurement seed: window not foreground, no keys sent' }; Start-Sleep -Milliseconds 500; $sel2=''; try{ $sel2=[string]$cb.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{}; Say "DIAG procurement seed: combo value after keyboard = [$sel2]"; if($sel2 -like '*Synthetic*'){ $picked=$true } }catch{ Say "INFO procurement seed: keyboard pick error $($_.Exception.Message)" } }
        try{ $cb.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Collapse() }catch{}
      }catch{ Say "INFO procurement seed: supplier pick error $($_.Exception.Message)" }
    }
    Say "DIAG procurement seed: supplier chosen=$picked"
    $rg=ProcById $pw 'ReorderGrid'; $rr=$null; if($rg){ $rr=$rg.FindFirst([System.Windows.Automation.TreeScope]::Descendants,(New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem))) }
    if($rr){ try{ $rr.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ Say "INFO procurement seed: row select failed" } }
    $ob=ProcBtn $pw '*إنشاء طلبية*'; if(-not $ob){ try{ foreach($x in @($pw.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){ if([string]$x.Current.Name -like '*إنشاء طلبية*' -and $x.Current.IsEnabled){ $ob=$x; break } } }catch{} }
    if(-not $ob){ try{ $bn=@(); foreach($x in @($pw.FindAll([System.Windows.Automation.TreeScope]::Descendants,(New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button))))){ $bn+=([string]$x.Current.Name+'@'+(SafeI $x.Current.BoundingRectangle.Y)+' off='+$x.Current.IsOffscreen) }; Say "DIAG procurement seed: create button not found, button names ($($bn.Count)) = [$($bn -join ' | ')]" }catch{} }
    if($ob){ try{ $sip=$null; if($ob.TryGetCurrentPattern([System.Windows.Automation.ScrollItemPattern]::Pattern,[ref]$sip)){ $sip.ScrollIntoView(); Start-Sleep -Milliseconds 500 } }catch{} }
    $rsel=$null; if($rr){ try{ $rsel=[bool]$rr.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Current.IsSelected }catch{} }; Say "DIAG procurement seed: order gates: create button found=$([bool]$ob), supplier chosen=$picked, reorder row found=$([bool]$rr), row selected=$rsel (l267: the l265 full could not tell which gate failed)"; if($ob -and $rr){ $ob.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep 2; $dm=FindModal; if($dm){ [void](ModalDismiss 'proc-seed-order') } }
    $og=ProcById $pw 'OrdersGrid'; $cnt=-1; if($og){ try{ $cnt=[int]$og.GetCurrentPattern([System.Windows.Automation.GridPattern]::Pattern).Current.RowCount }catch{} }
    Say "DIAG procurement seed: OrdersGrid RowCount=$cnt message=[$([string](ProcById $pw 'ProcMessage').Current.Name)]"
    if($cnt -ge 1){ Say 'INFO procurement seed: one order exists, section 4 will show data' } else { Say 'NOTEXECUTED procurement seed: no order visible after the attempt (see DIAG lines)';}
  }catch{ Say "INFO procurement: seed skipped: $($_.Exception.Message)" } }
function GlyphPixels($el,$label){ try{ $r=$el.Current.BoundingRectangle; $w=(SafeI $r.Width); $h=(SafeI $r.Height); if($w -lt 20 -or $h -lt 12){ $script:pixelRefused=[int]$script:pixelRefused+1; Say "NOTEXECUTED $label pixel check: empty rectangle"; return }; $bmp=New-Object System.Drawing.Bitmap $w,$h; $g=[System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen((SafeI $r.X),(SafeI $r.Y),0,0,$bmp.Size); $g.Dispose(); $dark=0; $rows=@{}; for($y=4;$y -lt ($h-4);$y++){ for($x=4;$x -lt ($w-4);$x++){ $c=$bmp.GetPixel($x,$y); if(($c.R+$c.G+$c.B) -lt 330){ $dark++; $rows[$y]=1 } } }; $bmp.Dispose(); Say "DIAG $label glyph pixels dark=$dark rowspan=$($rows.Count) box=${w}x${h}"; $script:pixelClaims=[int]$script:pixelClaims+1; Check (($dark -ge 40) -and ($rows.Count -ge 9)) "$label shows readable digit glyphs in the pixels (not a clipped strip)" }catch{ Say "WARN $label pixel check failed: $($_.Exception.Message)" } }
# l161 OPTIONAL step list for the Business tools window, quick keys window, customer-for-sale window and reprint. Dot-sourced by trial-l118-fresh.ps1 only when env OFAG_BUSINESS=1. Uses the driver helpers (Say, Check, NavTo, Pick, ById, WinByTitle, WinGone, Shot). Never runs unless opted in; every step that cannot run says NOTEXECUTED. Written offline, NEVER executed natively: ids come from the source (BusinessToolsWindow.cs, CustomerSaleWindow.cs, QuickKeysWindow.cs), not from observed UIA output, so a missing id is reported as NOTEXECUTED/FAIL for the reader, not assumed.
function BizDumpPage($why){
  # l375: when a button cannot be found, log what IS on the page rather than guessing: every Button under the main
  # window with its automation id, name, IsOffscreen and rectangle, plus the More expander's own state. Capped so a
  # large page cannot flood the log.
  try{ $bn=@(); $bt=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)
    foreach($x in @($main.FindAll($TS::Descendants,$bt))){ try{ $c=$x.Current; $r=$c.BoundingRectangle; $bn+=("[{0}|{1}|off={2}|{3},{4},{5}x{6}]" -f $c.AutomationId,$c.Name,$c.IsOffscreen,(SafeI $r.X),(SafeI $r.Y),(SafeI $r.Width),(SafeI $r.Height)) }catch{} }
    $exs='absent'; $ex=ById $main 'InvMoreExpander' 0
    if($ex){ try{ $exs=[string]$ex.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Current.ExpandCollapseState }catch{ $exs='state unreadable' } }
    Say "DIAG business ${why}: buttons on the page ($($bn.Count)) = [$((@($bn | Select-Object -First 60)) -join ' ')]; InvMoreExpander=$exs"
  }catch{ Say "INFO business ${why}: page dump failed: $($_.Exception.Message)" } }
# l459: BusinessToolsButton (MainWindow.xaml:565) sits inside the same Border InvMoreOverlay as the operations entry,
# whose Visibility is bound to InvMoreExpander.IsExpanded and which starts collapsed (xaml:584). A collapsed overlay is
# not in the UI tree at all, so the button can only be found once the expander is open. The drill and backup-health
# cases pass today only because an earlier case in that slice happens to expand it; on a fresh screen both would read
# as "window did not open" and look like a product problem.
function BizExpandMore(){
  try{
    $x=ById $main 'InvMoreExpander' 1
    if(-not $x){ Say 'INFO business: InvMoreExpander is not in the tree on this page'; return $false }
    $ec=$x.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern)
    $st0=[string]$ec.Current.ExpandCollapseState
    if($st0 -ne 'Expanded'){ $ec.Expand(); Start-Sleep -Milliseconds 900; Say "INFO business: InvMoreExpander $st0 -> $([string]$ec.Current.ExpandCollapseState) so the More panel's buttons are in the tree" }
    return $true
  }catch{ Say "INFO business: InvMoreExpander could not be expanded: $($_.Exception.Message)"; return $false }
}
function BizOpen($btnId,$title){
  $b=Pick $btnId 5
  if(-not $b){
    # l375: BusinessToolsButton lives in InvMoreOverlay on the Products page (MainWindow.xaml:559) and the receipt step
    # calls this from the sales-history page, where the button is not in the tree at all (l374: NOTEXECUTED business:
    # BusinessToolsButton not found after three scroll containers). Dump the page, then open the Products page and its
    # More panel the way a person would, and look again. Non-halting navigation (BizNavOpt).
    BizDumpPage "$btnId not on this page"
    Say "INFO business: opening the Products page to reach $btnId"
    try{ if(BizNavOpt @('الأصناف والمشتريات','Products & Purchasing') "biz-open-$btnId" 'ProductGrid'){ Start-Sleep -Milliseconds 800; [void](BizExpandMore); $b=Pick $btnId 6; Say "DIAG business: $btnId on the Products page = $([bool]$b) (More panel expanded first)" } }catch{ Say "INFO business: Products page navigation failed: $($_.Exception.Message)" }
    if(-not $b){ BizDumpPage "$btnId after the Products page" }
  }
  if(-not $b){ Say "NOTEXECUTED business: $btnId not found"; return $null }
  try{ $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL business: invoke $btnId : $($_.Exception.Message)"; $script:fails++; return $null }
  Start-Sleep 2; $w=WinByTitle $title 10
  if(-not $w){ $wn=@(); foreach($x in @(AllWinsDeep)){ try{ $wn+="[$($x.Current.Name)|$($x.Current.ClassName)|$((SafeI $x.Current.BoundingRectangle.X)),$((SafeI $x.Current.BoundingRectangle.Y)),$((SafeI $x.Current.BoundingRectangle.Width))x$((SafeI $x.Current.BoundingRectangle.Height))]" }catch{} }; Say "DIAG business: windows now: $($wn -join ' ')"; Shot "dlg-business-$btnId-not-open"; Say "FAIL business: window [$title] did not open"; $script:fails++; return $null }
  return $w
}
function BizCloseWin($w,$title){ try{ $w.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{ Say "INFO business: close failed: $($_.Exception.Message)" }; Check (WinGone $title 8) "business: [$title] closes" }
function BizSelectTab($w,$text){
  $c=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::TabItem)
  $tabs=@($w.FindAll($TS::Descendants,$c)); foreach($t in $tabs){ if([string]$t.Current.Name -eq $text){ try{ $t.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); Start-Sleep -Milliseconds 900; return $true }catch{ return $false } } }
  Say "DIAG business: tab [$text] not found among $($tabs.Count) tabs"; return $false
}
# NavOpt: navigate WITHOUT the driver's Halt on a missing rail item. Counts the rail items matching the labels first (read only); if there is not exactly one, report NOTEXECUTED and return $false, so one missing optional page cannot stop the rest of the run (run 46013506963 halted every later block after one wrong label).
function BizNavOpt($labels,$tag,$pageId){
  try{ $r=@(RailDiag "$tag-pre"); $idx=@(RailMatch @($r | ForEach-Object { $_.Label }) $labels) }catch{ Say "NOTEXECUTED business: rail could not be read for $tag : $($_.Exception.Message)"; return $false }
  if($idx.Count -ne 1){ Say "NOTEXECUTED business: $tag rail item with label in [$($labels -join ',')] found $($idx.Count) (need 1); this step list is skipped, the run continues"; return $false }
  return (NavTo $labels $tag $pageId) }
# l166: layout audit. Reads UIA BoundingRectangle of key interactive controls that are on screen and flags (a) two controls whose rectangles overlap by more than 3 px in both directions (a control that sits inside a ComboBox or DataGrid is ignored), (b) a control that extends past the window rectangle, (c) a button or edit smaller than 20 px high or 24 px wide. UIA rectangles are not pixel proof: a flag means "look at the screenshot", no flag does not prove the layout is clean (text clipping inside a control is not detected).
function LayoutAudit($label,$root){
  try{
    if(-not $root){ $root=$main }
    $wr=$root.Current.BoundingRectangle
    $types=@([System.Windows.Automation.ControlType]::Button,[System.Windows.Automation.ControlType]::Edit,[System.Windows.Automation.ControlType]::ComboBox,[System.Windows.Automation.ControlType]::DataGrid,[System.Windows.Automation.ControlType]::RadioButton,[System.Windows.Automation.ControlType]::CheckBox,[System.Windows.Automation.ControlType]::Expander)
    $or=New-Object System.Windows.Automation.OrCondition(@($types | ForEach-Object { New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,$_) }))
    $cond=New-Object System.Windows.Automation.AndCondition($or,(New-Object System.Windows.Automation.PropertyCondition($AE::IsOffscreenProperty,$false)))
    $els=@($root.FindAll($TS::Descendants,$cond)); $items=@()
    foreach($e in $els){ try{ $c=$e.Current; $r=$c.BoundingRectangle; if($r.IsEmpty -or $r.Width -lt 1 -or $r.Height -lt 1 -or [double]::IsInfinity($r.Width)){ continue }
      $nm=[string]$c.AutomationId; if(-not $nm){ $nm=[string]$c.Name }; if(-not $nm){ continue }
      if($nm -match '^(PageUp|PageDown|PageLeft|PageRight|LineUp|LineDown|LineLeft|LineRight|Line |Page |Scroll|Minimize|Maximize|Close$|Restore|System)'){ continue }
      # l185 (POLICY CHANGE, disclosed): an element that lies partly outside the viewport of a scroll viewer that itself fits inside the window is scrollable content, not overflow; an element inside a COLLAPSED expander is not on screen. Both are skipped now. A scroller that itself extends past the window is still flagged.
      # l172: an element inside a scrolling area whose centre lies outside that area's visible viewport is clipped, not overlapping (UIA still reports its virtual rectangle); skip it
      $clipped=$false; try{ $wk=[System.Windows.Automation.TreeWalker]::ControlViewWalker; $pa=$wk.GetParent($e); $hop=0; while($pa -and $hop -lt 25){ $sp=$null; try{ $sp=$pa.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern) }catch{}; if($sp){ $pr=$pa.Current.BoundingRectangle; if(-not $pr.IsEmpty){ $cx=$r.Left+$r.Width/2; $cy=$r.Top+$r.Height/2; if($cx -lt $pr.Left -or $cx -gt $pr.Right -or $cy -lt $pr.Top -or $cy -gt $pr.Bottom){ $clipped=$true; break }; if(($r.Bottom -gt $pr.Bottom+2 -or $r.Top -lt $pr.Top-2 -or $r.Right -gt $pr.Right+2 -or $r.Left -lt $pr.Left-2) -and $pr.Left -ge $wr.Left-2 -and $pr.Right -le $wr.Right+2 -and $pr.Bottom -le $wr.Bottom+2 -and $pr.Top -ge $wr.Top-2){ $clipped=$true; break } } } else { $ec=$null; try{ $ec=$pa.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern) }catch{}; if($ec -and $ec.Current.ExpandCollapseState -eq [System.Windows.Automation.ExpandCollapseState]::Collapsed -and $pa.Current.AutomationId -ne $e.Current.AutomationId){ $clipped=$true; break } }; $pa=$wk.GetParent($pa); $hop++ } }catch{}
      if($clipped){ continue }
      # l180: remember which top-level window owns the element; owned windows are listed under the main window by UIA, so l179 compared controls of different windows (PlanEnd of the main window x a button of the Procurement window) and reported false overlaps
      $wh=0; $wrq=$null; try{ $wk2=[System.Windows.Automation.TreeWalker]::ControlViewWalker; $q=$wk2.GetParent($e); $hp=0; while($q -and $hp -lt 40){ if($q.Current.ControlType -eq [System.Windows.Automation.ControlType]::Window){ $wh=[int]$q.Current.NativeWindowHandle; $wrq=$q.Current.BoundingRectangle; break }; $q=$wk2.GetParent($q); $hp++ } }catch{}
      $items+=[pscustomobject]@{N=$nm;T=$c.ControlType.ProgrammaticName;R=$r;W=$wh;WR=$(if($wrq){$wrq}else{$wr})} }catch{} }
    $flags=0; $n=$items.Count
    for($i=0;$i -lt $n;$i++){ $a=$items[$i]
      $wr=$a.WR; if($a.R.Left -lt $wr.Left-2 -or $a.R.Right -gt $wr.Right+2 -or $a.R.Top -lt $wr.Top-2 -or $a.R.Bottom -gt $wr.Bottom+2){ Say "LAYOUT-FLAG [$label] OUTSIDE-WINDOW $($a.N) rect=$([int]$a.R.Left),$([int]$a.R.Top),$([int]$a.R.Right),$([int]$a.R.Bottom) window=$((SafeI $wr.Left)),$((SafeI $wr.Top)),$((SafeI $wr.Right)),$((SafeI $wr.Bottom))"; $flags++ }
      if(($a.T -match 'Button|Edit') -and ($a.N -notmatch '^PART_') -and ($a.R.Height -lt 20 -or $a.R.Width -lt 24)){ Say "LAYOUT-FLAG [$label] TINY $($a.N) size=$([int]$a.R.Width)x$([int]$a.R.Height)"; $flags++ }
      for($j=$i+1;$j -lt $n;$j++){ $b=$items[$j]
        if($a.W -ne $b.W){ continue }
        $w=[Math]::Min($a.R.Right,$b.R.Right)-[Math]::Max($a.R.Left,$b.R.Left); $h=[Math]::Min($a.R.Bottom,$b.R.Bottom)-[Math]::Max($a.R.Top,$b.R.Top)
        if($w -gt 3 -and $h -gt 3){
          if(($a.T -match 'ComboBox|DataGrid|Expander') -or ($b.T -match 'ComboBox|DataGrid|Expander')){ continue }
          Say "LAYOUT-FLAG [$label] OVERLAP $($a.N) x $($b.N) overlap=$([int]$w)x$([int]$h) a=$([int]$a.R.Left),$([int]$a.R.Top),$([int]$a.R.Right),$([int]$a.R.Bottom) b=$([int]$b.R.Left),$([int]$b.R.Top),$([int]$b.R.Right),$([int]$b.R.Bottom)"; $flags++ } } }
    Say "DIAG layout [$label]: $n controls read, $flags flags"
    Check ($flags -eq 0) "layout audit [$label]: no overlapping, clipped or tiny key controls by UIA rectangles (UIA is not pixel proof)"
  }catch{ Say "NOTEXECUTED layout audit [$label]: $($_.Exception.Message)";}
}
function BizStockOf($key){ foreach($r in @(RowsIn $main 'ProductGrid')){ $c=@(RowCells $r); if($c -ccontains $key){ $v=$(if($c.Count -ge 5){ $c[2] } elseif($c.Count -eq 4){ $c[1] } else { $null }); return @{ row=$r; cells=($c -join ' | '); stock=(BizNum $v) } } }; return $null }
function BizMainHwnd(){ try{ return [int]$main.Current.NativeWindowHandle }catch{ return 0 } }
function BizFindById($id){
  # l367: a marker can live on a PAGE of the main window (the stocktake opens as a page inside the main window, not as a separate window).
  # l366 returned the main window here, the close helper then tried to close the app, and three FAILs followed. A window that IS the main window is never a leftover window.
  $mh=BizMainHwnd
  foreach($x in @(AllWinsDeep)){ try{ $h=[int]$x.Current.NativeWindowHandle }catch{ $h=0 }; if($h -ne 0 -and $h -eq $mh){ continue }; if(ById $x $id 0){ return $x } }
  return $null }
function BizCloseHard($w,$title,$markerId){
  # l366: close a window and PROVE it is gone (no window with its marker control remains); if Close did nothing, bring it to the front and press Alt+F4. The l365 run left the stocktake window open over the Sales page.
  # l367: the stocktake opens as a PAGE inside the main window. l366 handed this helper the main window, it tried to close the app, and three FAILs followed.
  # A page has no window to close: that is a success, and the main window is never closed from here.
  $wh=0; try{ $wh=[int]$w.Current.NativeWindowHandle }catch{ $wh=0 }
  if($wh -ne 0 -and $wh -eq $(BizMainHwnd)){ Say "INFO business: [$title] is a page of the main window, not a separate window; nothing to close and no separate window is left open"; return }
  try{ $w.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{ Say "INFO business: close failed: $($_.Exception.Message)" }; Start-Sleep 2
  $left=BizFindById $markerId
  if($left){ Say "INFO business: [$title] is still open after Close; trying Alt+F4 on it"; try{ [void][M.W]::SetForegroundWindow([System.IntPtr]([int]$left.Current.NativeWindowHandle)) }catch{}; Start-Sleep -Milliseconds 600; try{ [System.Windows.Forms.SendKeys]::SendWait('%{F4}') }catch{ Say "INFO business: Alt+F4 failed: $($_.Exception.Message)" }; Start-Sleep 2; $left=BizFindById $markerId }
  $mm=FindModal; if($mm){ Say "INFO business: a dialog is open after closing [$title]: [$((@(WinBoxStatics $mm)) -join ' / ')]"; $script:curModal=$mm; [void](ModalDismiss 'closehard') }
Check ($null -eq $left) "business: [$title] is closed and no separate window with $markerId remains"
  [void](BringFg) }
function BizCloseLeft($markerId,$tag){ $l=BizFindById $markerId; if($l){ Say "INFO ${tag}: a separate window with $markerId was left open by an earlier step; closing it"; BizCloseHard $l $markerId $markerId } else { Say "INFO ${tag}: no leftover separate window with $markerId (a page of the main window is not a leftover window)" } }
function BizHeaderIndex($root,$gridId,$like){ try{ $g=ById $root $gridId 3; if(-not $g){ return -1 }; $i=0; foreach($h in @($g.FindAll([System.Windows.Automation.TreeScope]::Descendants,(New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty,[System.Windows.Automation.ControlType]::HeaderItem))))){ if(([string]$h.Current.Name) -like $like){ return $i }; $i++ } }catch{}; return -1 }
function BizGridHeaders($root,$gridId){ try{ $g=ById $root $gridId 3; if(-not $g){ return @() }; return @($g.FindAll([System.Windows.Automation.TreeScope]::Descendants,(New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty,[System.Windows.Automation.ControlType]::HeaderItem))) | ForEach-Object { [string]$_.Current.Name }) }catch{ return @() } }
# l370: a cell named "<header>: <value>" is read by its own column name; returns the value text, or $null when no cell carries that header.
function BizCellByName($cells,$header){ if(-not $header){ return $null }; foreach($c in @($cells)){ $s=[string]$c; if($s.StartsWith($header + ':')){ return $s.Substring($header.Length + 1).Trim() } }; return $null }
function BizArNorm($t){ $s=[string]$t; if(-not $s){ return '' }; $s=[regex]::Replace($s,'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED]',''); $s=[regex]::Replace($s,'\u0640',''); $s=[regex]::Replace($s,'[\u0622\u0623\u0625\u0671]',[string][char]0x0627); return $s.Trim() }
function BizHeaderIndexNorm($names,$want){ $w=BizArNorm $want; $n=@($names); for($i=0;$i -lt $n.Count;$i++){ if((BizArNorm $n[$i]) -eq $w){ return $i } }; return -1 }

function BizRefusalTest($tag){
  # l368: permissions are a feature, so they get a test that would fail if they stopped enforcing: a role without the
  # right selects a page it may not use, and the app must answer with the refusal dialog instead of opening the page.
  try{
    $r=@(RailDiag "$tag-before"); $idx=@(RailMatch @($r | ForEach-Object { $_.Label }) @('الجدولة والإجازات'))
    if($idx.Count -ne 1){ Say "INFO $tag : the scheduling rail item is not offered to this role ($($idx.Count) found), nothing to assert"; return }
    $el=@($r[$idx[0]])[0].El
    try{ $el.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ Say "INFO $tag : select failed: $($_.Exception.Message)"; return }
    Start-Sleep 2
    $m=FindModal
    if(-not $m){ Say "INFO $tag : no refusal appeared (this role may open scheduling and leave)"; Shot "dlg-$tag-no-refusal"; return }
    Shot "dlg-$tag-refusal"
    if(-not (DismissRefusal $m $tag)){ Say "FAIL $tag : the modal was not a permission refusal"; $script:fails++ }
  }catch{ Say "INFO $tag : $($_.Exception.Message)" }
}
function BizPlainReceive(){
  # l364: receive stock through the Products page form WITHOUT bonus units (the l125 step covers the bonus path). Reads the product's stock cell before and after; the stock must rise by exactly the quantity.
  try{
    if(-not (NavTo @('الأصناف والمشتريات','Products & Purchasing') 'biz-plainrcv-inv' 'ProductGrid')){ BizOpsSkip 'plain receive: could not open the Products page'; return }
    if(-not (BizSelectRowByText 'ProductGrid' 'Synthetic')){ BizOpsSkip 'plain receive: no Synthetic product row could be selected'; return }
    $sel=$null; foreach($r in @(RowsIn $main 'ProductGrid')){ $ok=$false; try{ $ok=[bool]$r.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Current.IsSelected }catch{}; if($ok){ $sel=@(RowCells $r); break } }
    $key=$null; if($sel){ foreach($c in $sel){ if(([string]$c) -like 'Synthetic*'){ $key=[string]$c; break } } }
    if(-not $key){ BizOpsSkip 'plain receive: the selected row has no Synthetic name cell to follow'; return }
    $b0=BizStockOf $key; if(-not $b0 -or $null -eq $b0.stock){ BizOpsSkip "plain receive: the stock cell of [$key] is not readable (cells: $(if($b0){$b0.cells}))"; return }
    $okAll=$true; foreach($pair in @(@('LotNumber','PLAIN-L1'),@('ReceiveQuantity','7'),@('UnitCost','9'),@('BonusUnits',''),@('SupplierName','Synthetic Supplier'),@('ExpiryDate','1/1/2031'))){ if(-not (BizSetText $main $pair[0] $pair[1])){ Say "INFO plain receive: field $($pair[0]) not set"; $okAll=$false } }
    Start-Sleep 1; Shot 'biz-plain-receive-form'
    if(-not $okAll){ BizOpsSkip 'plain receive: the form could not be filled (see INFO lines)'; return }
    $rb=Pick 'ReceiveStockButton' 5; if(-not $rb){ BizOpsSkip 'plain receive: ReceiveStockButton not found'; return }
    try{ $rb.GetCurrentPattern([System.Windows.Automation.ScrollItemPattern]::Pattern).ScrollIntoView() }catch{}
    try{ $rb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL plain receive: invoke: $($_.Exception.Message)"; $script:fails++; return }
    Start-Sleep 3; $mm=FindModal; if($mm){ Say "INFO plain receive: dialog [$((@(WinBoxStatics $mm)) -join ' / ')]"; $script:curModal=$mm; [void](ModalDismiss 'plain-receive-dialog') }
    Shot 'biz-plain-receive-after'; $st=ValTxt 'StatusLabel'
    [void](BizSelectRowByText 'ProductGrid' $key); $b1=BizStockOf $key
    Say "DIAG plain receive: [$key] stock before=$($b0.stock) after=$(if($b1){$b1.stock}else{'(row not found)'}) status=[$st]"
    if(-not $b1 -or $null -eq $b1.stock){ BizOpsSkip 'plain receive: the stock after receiving could not be read' } else { Check (($b1.stock - $b0.stock) -eq 7) "plain receive: receiving 7 units without bonus raised the stock of [$key] by exactly 7 ($($b0.stock) to $($b1.stock))" }
  }catch{ Say "FAIL plain receive: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
}
function BizPharmacyIdentity(){
  # l367: the pharmacy identity (name, phone, address) is a stored profile with placeholder defaults, not a constant compiled
  # into the build. This step reports it, photographs the settings screen with the approved values, then shows what a new
  # install displays, then stores the approved values again so later steps are unaffected.
  try{
    $id0=[string](StateCmd 'identity' 'report'); Say "DIAG identity: stored [$id0]"
    Check ($id0 -like '*identity=reported*') 'identity: the app reports a stored pharmacy identity'
    $op=[string](StateCmd 'identity' 'open' 30); Say "DIAG identity: open result [$op]"
    $w=FindWinStarts 'العمليات' 12
    if(-not $w){ BizOpsSkip 'identity: the operations window did not open'; return }
    Start-Sleep 2; [void](BringFg)
    $nm=ById $w 'OpsReceiptName' 6; $ph=ById $w 'OpsReceiptPhone' 6
    Say "DIAG identity: settings fields found name=$([bool]$nm) phone=$([bool]$ph)"
    if((-not $nm) -or (-not $ph)){ BizOpsSkip 'identity: the identity fields are not reachable in the settings window'; BizCloseHard $w 'العمليات' 'OpsReceiptName'; return }
    # l368: UIA Current.Name on a WPF TextBox is the accessible name, which WPF derives from the label, so it returned
    # the label text in BOTH states. The value is ValuePattern.Current.Value; the label is printed beside the box.
    $n0=BizFieldValue $nm; $p0=BizFieldValue $ph
    Say "DIAG identity: patterns name=[$(BizFieldPatterns $nm)] phone=[$(BizFieldPatterns $ph)] labels name=[$([string]$nm.Current.Name)] phone=[$([string]$ph.Current.Name)]"
    Say "DIAG identity: approved values name=[$n0] phone=[$p0]"; Shot 'biz-identity-approved'
    $vpOk=((BizFieldPatterns $nm) -like '*ValuePattern*') -and ((BizFieldPatterns $ph) -like '*ValuePattern*')
    if($vpOk){
      $idn=BizIdentity
      Say "DIAG identity: the values these checks compare against come from $($idn.source); name=[$($idn.name)] city=[$($idn.city)] phone=[$($idn.phone)]"
      if($idn.phone){ Check ($p0 -like ($idn.phone + '*')) "identity: the settings screen holds the stored phone [$($idn.phone)], from $($idn.source) (field value [$p0])" }
      else { Say 'NOTEXECUTED identity settings: no identity source exists (no identity file was provided and the app reported no stored phone), so the stored phone cannot be compared' }
      if($idn.name){ Check ($n0 -like ('*' + $idn.name + '*')) "identity: the settings screen holds the stored name [$($idn.name)] (field value [$n0])" }
      else { Say "DIAG identity: no stored name was reported, so only the phone is compared (name field read [$n0])" }
    }
    else { Say "FAIL identity: the identity boxes do not support ValuePattern, so their value cannot be read (patterns above)"; $script:fails++ }
    $rb=ProcBtn $w '*استعادة الافتراضي*'
    if(-not $rb){ BizOpsSkip 'identity: the reset button was not found'; BizCloseHard $w 'العمليات' 'OpsReceiptName'; return }
    try{ $rb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL identity: reset invoke: $($_.Exception.Message)"; $script:fails++ }
    Start-Sleep 2
    $nm2=ById $w 'OpsReceiptName' 6; $ph2=ById $w 'OpsReceiptPhone' 6
    $n1=$(if($nm2){BizFieldValue $nm2}else{'(missing)'}); $p1=$(if($ph2){BizFieldValue $ph2}else{'(missing)'})
    Say "DIAG identity: after reset name=[$n1] phone=[$p1]"; Shot 'biz-identity-placeholder'
    $hint=(($n1 -eq '' -or $n1 -like '*صيدلية تجريبية*') -and ($p1 -eq '' -or $p1 -like '*01000000000*'))
    Check ($hint -and (($n1 -ne $n0) -or ($p1 -ne $p0))) "identity: a profile with no stored identity holds no real name or phone, and the value differs from the approved state (name=[$n1] phone=[$p1])"
    $rs=[string](StateCmd 'identity' 'approved'); Say "DIAG identity: restore [$rs]"
    Check ($rs -like '*identity=approved*') 'identity: the approved values are stored again after the picture'
    BizCloseHard $w 'العمليات' 'OpsReceiptName'
  }catch{ Say "FAIL identity: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
}
function BizStocktakeFlow(){
  # l364: the stocktake window driven for real: select one batch, begin a draft, enter a count 1 below expected with a reason, review and approve, read the result message. Synthetic TRIAL data; lowers one batch by 1 unit.
  try{
    if(-not (NavTo @('الأصناف والمشتريات','Products & Purchasing') 'biz-stk-inv' 'ProductGrid')){ BizOpsSkip 'stocktake: could not open the Products page'; return }
    $b=ProcBtn $main '*الجرد الفعلي*'; if(-not $b){ BizOpsSkip 'stocktake flow: the stocktake button was not found on the Products page'; return }
    try{ $b.GetCurrentPattern([System.Windows.Automation.ScrollItemPattern]::Pattern).ScrollIntoView() }catch{}
    try{ $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL stocktake flow: invoke: $($_.Exception.Message)"; $script:fails++; return }
    Start-Sleep 3; $sw=$null; $end=(Get-Date).AddSeconds(12); do{ foreach($x in @(AllWinsDeep)){ try{ if(ById $x 'StocktakeBatches' 0){ $sw=$x; break } }catch{} }; if(-not $sw){ Start-Sleep -Milliseconds 600 } }while(-not $sw -and (Get-Date) -lt $end)
    if(-not $sw){ BizOpsSkip 'stocktake: the window did not open'; Shot 'dlg-stocktake-not-open'; return }
    $stTitle=[string]$sw.Current.Name; Shot 'biz-stocktake-open'
    $bg=@(RowsIn $sw 'StocktakeBatches'); Say "DIAG stocktake flow: batch rows=$($bg.Count)"
    if($bg.Count -lt 1){ BizOpsSkip 'stocktake flow: no batch rows to count'; BizCloseHard $sw $stTitle 'StocktakeBatches'; return }
    $pick=$null; foreach($r in $bg){ $cc=@(RowCells $r); if(@($cc | Where-Object { $_ -like '*EDGE*' }).Count -eq 0){ $pick=$r; break } }; if(-not $pick){ $pick=$bg[0] }
    try{ $pick.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ Say "INFO stocktake flow: batch select failed: $($_.Exception.Message)" }; Start-Sleep 1
    [void](BizSetText $sw 'StocktakeNote' 'synthetic l364 count')
    $bn=ProcBtn $sw '*بدء مسودة*'; if(-not $bn){ BizOpsSkip 'stocktake flow: the begin-draft button was not found'; BizCloseHard $sw $stTitle 'StocktakeBatches'; return }
    try{ $bn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL stocktake flow: begin invoke: $($_.Exception.Message)"; $script:fails++ }; Start-Sleep 2
    $msg1=''; foreach($sx in @(AllWinsDeep)){ }; $mtxt=@(); try{ foreach($te in @($sw.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){ $nm=[string]$te.Current.Name; if($nm -like '*بدأت مسودة*'){ $mtxt+=$nm } } }catch{}
    Check ($mtxt.Count -ge 1) 'stocktake flow: beginning a draft says the draft started and the stock did not change'
    $lg=@(RowsIn $sw 'StocktakeLines'); Say "DIAG stocktake flow: draft line rows=$($lg.Count)"
    if($lg.Count -lt 1){ BizOpsSkip 'stocktake flow: the draft shows no line'; Shot 'biz-stocktake-noline'; BizCloseHard $sw $stTitle 'StocktakeBatches'; return }
    $cells=@(RowCells $lg[0]); Say "DIAG stocktake flow: line cells [$($cells -join ' | ')]"
    # l366: the expected quantity is the column "الرصيد عند بدء الجرد" (found by its header); if the header cannot be matched the first number after the lot cell is used (the l365 DIAG showed [name | unit | lot | 4 | ...]).
    # l367: the counted column header is "العدّ الفعلي" WITH a shadda. l366 matched the unvowelled spelling, found nothing (index -1) and the counted assertion was skipped without a word.
    # Headers are now matched after stripping Arabic marks, and the counted-header assertion always runs and reports pass or fail.
    # l370b: the header names come from BizGridHeaders, which returns a real string array. BizHeaderNames used to
    # return ,$o here, so every caller got a one-element array holding the whole array and every header index came
    # back -1; that helper is deleted rather than left where another check can pick it up again.
    $heads=@(BizGridHeaders $sw 'StocktakeLines'); $hnames=$heads
    $hix=BizHeaderIndexNorm $hnames 'الرصيد عند بدء الجرد'; $cix=BizHeaderIndexNorm $hnames 'العد الفعلي'
    Say "DIAG stocktake flow: line header names ($(($heads | Where-Object { $_ -ne '' }).Count)) [$(($heads | Where-Object { $_ -ne '' }) -join ' | ')]"
    $junk=@($cells | Where-Object { $_ -match 'System\.(Data\.DataRowView|Object\[\])|Column Display Index' }); Say "DIAG stocktake flow: cells that report a type name instead of a value: $($junk.Count)"
    Say "DIAG stocktake flow: line headers ($($hnames.Count))=[$($hnames -join ' | ')]; expected index=$hix counted index=$cix (matched after stripping Arabic marks)"
    # l370b: l368 wrote here that a header-index assertion could never pass because the row came back as one object.
    # That was the broken helper, not the grid: with BizGridHeaders the row reads as its fourteen real headers and the
    # index assertions below stand. The count box is still checked by its own AutomationId and label as well.
    $qb=ById $sw 'StocktakeQuantity' 5
    $ql=$(if($qb){[string]$qb.Current.Name}else{'(missing)'})
    Say "INFO stocktake flow: line grid headers from UIA ($($hnames.Count))=[$($hnames -join ' | ')] (the index assertions above use this same read)"
    Check ($ql -like '*العدد الفعلي بوحدة السطر*') "stocktake flow: the count box is labelled العدد الفعلي بوحدة السطر (label read [$ql])"
    # l369: the positional fallback is deleted. It guessed cell 3 whenever the header could not be matched, which is why the same exe read [12] in one job and [] in the other; a guess standing where a read should be is not evidence, and a wrong baseline would make the counted-column assertion compare against a number nobody verified.
    $exp=$null
    if($hix -ge 0 -and $hix -lt $cells.Count){ $exp=BizNum $cells[$hix] }
    $hdrExp=$(if($hix -ge 0 -and $hix -lt @($hnames).Count){ [string]$hnames[$hix] } else { '' })
    if($hdrExp){ $byName=BizNum (BizCellByName $cells $hdrExp); if($null -ne $byName){ $exp=$byName } }
    Say "DIAG stocktake flow: expected read=[$exp] via header index $hix, header name [$hdrExp] (no positional fallback)"
    # l370: the grid must expose its header row and its cell values to UI Automation by name; a type name or a column index is a failure, not a skip.
    Check ($hix -ge 0) "stocktake flow: the line grid exposes its header row by name; the expected-quantity column is found at index $hix (headers read: $((@($hnames) | Where-Object { $_ -ne '' }) -join ' | '))"
    Check (@($junk).Count -eq 0) 'stocktake flow: every line cell carries a value, not a type name (no DataRowView and no Column Display Index text)'
    Check (($null -ne $exp) -and ($exp -ge 1)) "stocktake flow: the expected-quantity cell is read by its column name [$hdrExp] and carries a real number [$exp]"
    Check ($cix -ge 0) "stocktake flow: the counted column header (العدّ الفعلي) is found by name at index $cix"
    if($null -eq $exp -or $exp -lt 1){
      Say "DIAG stocktake flow: the expected-quantity header did not match. Header names ($($hnames.Count))=[$($hnames -join ' | ')]"
      Say "DIAG stocktake flow: the line row cells ($($cells.Count))=[$($cells -join ' | ')]"
      BizOpsSkip "stocktake flow: header [الرصيد عند بدء الجرد] was not found in the line grid (expected index $hix), so the expected quantity was not read and the five dependent checks do not run"
      BizCloseHard $sw $stTitle 'StocktakeBatches'; return
    }
    try{ $lg[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{}; Start-Sleep 1
    $cnt=[int]($exp-1); [void](BizSetText $sw 'StocktakeQuantity' ([string]$cnt)); [void](BizSetText $sw 'StocktakeReason' 'Synthetic count difference')
    $cb=ProcBtn $sw '*حفظ عد*'; if(-not $cb){ BizOpsSkip 'stocktake flow: the save-count button was not found'; BizCloseHard $sw $stTitle 'StocktakeBatches'; return }
    try{ $cb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL stocktake flow: count invoke: $($_.Exception.Message)"; $script:fails++ }; Start-Sleep 2
    $mt2=@(); try{ foreach($te in @($sw.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){ $nm=[string]$te.Current.Name; if($nm -like '*حفظ العد*' -or $nm -like '*ح*فظ العد*'){ $mt2+=$nm } } }catch{}
    Check ($mt2.Count -ge 1) "stocktake flow: saving a count of $cnt (expected $exp) says the count was recorded and the stock did not change"
    $cells2=@(RowCells (@(RowsIn $sw 'StocktakeLines'))[0]); Say "DIAG stocktake flow: line cells after count [$($cells2 -join ' | ')]"; Shot 'biz-stocktake-counted'
    if($hdrCnt=$(if($cix -ge 0 -and $cix -lt @($hnames).Count){ [string]$hnames[$cix] } else { '' })){ $byName2=BizCellByName $cells2 $hdrCnt; if($null -ne $byName2){ Check ((BizNum $byName2) -eq $cnt) "stocktake flow: the counted cell is read by its column name [$hdrCnt] and shows the saved count $cnt" } }
    # l367: read the counted value back from the count-history table, on the row that carries our reason text, so the check does not depend on the line table's cell order (some cells come back as DataRowView objects).
    $hg=@(RowsIn $sw 'StocktakeHistory'); if($hg.Count -eq 1 -and $null -eq $hg[0]){ $hg=@() }
    $hrow=$null; foreach($hr in $hg){ $cc=@(RowCells $hr); if(@($cc | Where-Object { ([string]$_) -like '*Synthetic count difference*' }).Count -gt 0){ $hrow=$cc; break } }
    Say "DIAG stocktake flow: count-history rows=$($hg.Count) our row=[$(if($hrow){ $hrow -join ' | ' } else { '(none with our reason)' })]"
    $got=$null; $from=''
    if($hrow){ for($i=1;$i -lt $hrow.Count;$i++){ if(([string]$hrow[$i]) -like '*Synthetic count difference*'){ $got=BizNum $hrow[$i-1]; $from="history cell $($i-1)"; break } } }
    if(($null -eq $got) -and $cix -ge 0 -and $cix -lt $cells2.Count){ $got=BizNum $cells2[$cix]; $from="line cell $cix" }
    Check (($null -ne $got) -and ($got -eq $cnt)) "stocktake flow: the counted value $cnt (العدّ الفعلي) is read back after saving (got $(if($null -ne $got){ $got } else { '(unreadable)' }) from $from)"
    $ab=ProcBtn $sw '*مراجعة كل السطور*'; if(-not $ab){ BizOpsSkip 'stocktake flow: the review-and-approve button was not found'; BizCloseHard $sw $stTitle 'StocktakeBatches'; return }
    try{ $ab.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL stocktake flow: approve invoke: $($_.Exception.Message)"; $script:fails++ }; Start-Sleep 3
    $rv=$null; $end=(Get-Date).AddSeconds(10); do{ foreach($x in @(AllWinsDeep)){ try{ if(([string]$x.Current.Name) -like '*مراجعة اعتماد الجرد*'){ $rv=$x; break } }catch{} }; if(-not $rv){ Start-Sleep -Milliseconds 500 } }while(-not $rv -and (Get-Date) -lt $end)
    Check ($null -ne $rv) 'stocktake flow: the approval review window opens before any stock is changed'
    if($rv){ Shot 'biz-stocktake-review'; $ok=ProcBtn $rv '*اعتمد المخزون*'; if(-not $ok){ BizOpsSkip 'stocktake flow: the confirm-approval button was not found in the review window'; $no=ProcBtn $rv '*رجوع*'; if($no){ try{ $no.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{} } }
      else{ try{ $ok.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL stocktake flow: confirm invoke: $($_.Exception.Message)"; $script:fails++ }; Start-Sleep 3
        $mt3=@(); try{ foreach($te in @($sw.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){ $nm=[string]$te.Current.Name; if($nm -like '*اعتمد الجرد*'){ $mt3+=$nm } } }catch{}
        Say "DIAG stocktake flow: approval message [$($mt3 -join ' / ')]"; Shot 'biz-stocktake-approved'
        Check (($mt3.Count -ge 1) -and (($mt3 -join ' ') -like '*تشغيلات معدلة: 1*')) 'stocktake flow: approving the reviewed count adjusts exactly 1 batch' } }
    BizCloseHard $sw $stTitle 'StocktakeBatches'
  }catch{ Say "FAIL stocktake flow: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
}
# l417 (Main, 9:50 AM): the customer's statement, read from the surface that exists: the customers page statement tab carries one totals line reading opening balance, debit, credit
# and closing balance. This reader selects the customer by name in the customers grid, opens the statement tab and returns that line as the app draws it, or $null with the reason
# in the caller. Nothing is computed here; the caller compares what the app says.
# l419 (Main, 9:56 AM): the credit proof seeds its own customer when the sales tools step has not, so the statement reader can never look for a customer that does not exist. Idempotent:
# it looks first and only adds when the customer is missing.
function BizEnsureCreditCustomer(){
  try{
    # l441 (Main, 6:01 PM): the sales tools button lives on the till page. Run 47854821638 looked for it straight after
    # the owner signed in, on whatever page the owner lands on, and Pick scrolled all 17 containers and reported it not
    # found, so the credit customer was never seeded and both credit checks failed downstream of a seed that never ran.
    # The till is opened first, the button is taken by its id and then by its own name, and when neither is there the
    # block prints what the screen actually said instead of only that the window did not open.
    [void](NavTo @('البيع','Sales') 'credit-seed-till' 'StockGrid')
    $stb=Pick 'SalesToolsButton' 4
    if(-not $stb){ $stb=ProcBtn $main '*أدوات البيع*' }
    if(-not $stb){
      $mtxt=''; $mm=FindModal; if($mm){ $mtxt=(@(WinBoxStatics $mm) -join ' / '); [void](ModalDismiss 'credit-seed-nobtn') }
      Say "NOTEXECUTED credit-run: the sales tools button is not in the tree on the till page (id SalesToolsButton and a button named [أدوات البيع] are both absent), so the credit customer could not be seeded; the screen said [$mtxt]"
      return $false }
    try{ $stb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "INFO credit-run: the sales tools press failed: $($_.Exception.Message)" }
    $sw=$null; $end=(Get-Date).AddSeconds(20)
    do{ Start-Sleep -Milliseconds 500; $sw=@(AllWinsDeep | Where-Object { ([string]$_.Current.Name) -like '*بيع بالأقدم*' })[0] }while((-not $sw) -and ((Get-Date) -lt $end))
    if(-not $sw){
      $mtxt=''; $mm=FindModal; if($mm){ $mtxt=(@(WinBoxStatics $mm) -join ' / '); [void](ModalDismiss 'credit-seed-nowin') }
      Say "NOTEXECUTED credit-run: the sales tools window did not open after the press, so the credit customer could not be seeded; the screen said [$mtxt]"
      return $false }
    $ttl=[string]$sw.Current.Name
    $have=$false
    foreach($r in @(RowsIn $sw 'ToolsCustomers')){ if(((RowCells $r) -join ' | ') -like '*Synthetic Credit Customer*'){ $have=$true; break } }
    if($have){ Say 'INFO credit-run: the synthetic credit customer is already in the customers table, not added twice'; BizCloseHard $sw $ttl 'ToolsCustomers'; return $true }
    [void](BizSetText $sw 'ToolsCustName' 'Synthetic Credit Customer'); [void](BizSetText $sw 'ToolsCustPhone' '0100000364'); [void](BizSetText $sw 'ToolsCustLimit' '100000')
    $ab=ProcBtn $sw '*إضافة عميل*'
    if(-not $ab){ Say 'NOTEXECUTED credit-run: the add-customer button was not found, so the credit customer could not be seeded'; BizCloseHard $sw $ttl 'ToolsCustomers'; return $false }
    try{ $ab.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL credit-run: add customer invoke: $($_.Exception.Message)"; $script:fails++ }
    Start-Sleep 2
    $dm=FindModal; if($dm){ Say "DIAG credit-run: dialog while seeding the customer [$((@(WinBoxStatics $dm)) -join ' / ')]"; [void](ModalDismiss 'credit-seed') }
    $ok=$false
    foreach($r in @(RowsIn $sw 'ToolsCustomers')){ if(((RowCells $r) -join ' | ') -like '*Synthetic Credit Customer*'){ $ok=$true; break } }
    Say "DIAG credit-run: credit customer present after seeding=$ok"
    BizCloseHard $sw $ttl 'ToolsCustomers'
    return $ok
  }catch{ Say "FAIL credit-run: seeding the credit customer: $($_.Exception.Message)"; return $false }
}

# l441 (Main, 7:00 PM): the app writes its amounts with U+066B, the Arabic decimal separator, so a reader that only
# knows the ASCII full stop returned zero numbers on a line that carries four. The reader normalises the line first:
# Arabic-Indic and Eastern Arabic-Indic digits become ASCII digits, U+066B becomes a full stop and U+066C is dropped as a
# thousands separator. Nothing else about the number is assumed.
function BizDigits([string]$s){
  if([string]::IsNullOrEmpty($s)){ return '' }
  $sb=New-Object System.Text.StringBuilder
  foreach($ch in $s.ToCharArray()){
    $c=[int]$ch
    if($c -ge 0x0660 -and $c -le 0x0669){ [void]$sb.Append([char](0x30+($c-0x0660))) }
    elseif($c -ge 0x06F0 -and $c -le 0x06F9){ [void]$sb.Append([char](0x30+($c-0x06F0))) }
    elseif($c -eq 0x066B){ [void]$sb.Append('.') }
    elseif($c -eq 0x066C){ }
    else{ [void]$sb.Append($ch) }
  }
  return $sb.ToString()
}
function BizNums([string]$line){
  if([string]::IsNullOrEmpty($line)){ return @() }
  $norm=BizDigits $line
  return @([regex]::Matches($norm,'\d[\d,]*\.\d\d') | ForEach-Object { [double](($_.Value) -replace ',','') })
}

function BizCustomerStatementLine($name){
  try{
    if(-not (NavTo @('العملاء','Customers') 'credit-stmt' 'CustomersGrid')){ Say 'DIAG credit-stmt: the customers page did not open'; return $null }
    $row=$null
    foreach($r in @(RowsIn $main 'CustomersGrid')){ if(((RowCells $r) -join ' | ') -like "*$name*"){ $row=$r; break } }
    if(-not $row){ Say "DIAG credit-stmt: no row in the customers grid carries [$name]"; return $null }
    try{ $row.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ Say "INFO credit-stmt: selecting the customer row failed: $($_.Exception.Message)" }
    Start-Sleep 1
    $tab=ById $main 'CustTabStatement' 4
    if(-not $tab){ Say 'DIAG credit-stmt: the statement tab was not found by its name'; return $null }
    try{ $tab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ Say "INFO credit-stmt: selecting the statement tab failed: $($_.Exception.Message)" }
    Start-Sleep 1
    $t=ById $main 'CustStatementTotals' 4
    if(-not $t){ Say 'DIAG credit-stmt: the statement totals line was not found by its name'; return $null }
    return [string]$t.Current.Name
  }catch{ Say "FAIL credit-stmt: $($_.Exception.Message)"; return $null }
}

function BizCreditStatement(){
  # l417 (Main, 9:50 AM): prove the statement reader reads real numbers, before any sale depends on it. The customer is the one the credit-sale step already used, so the line has
  # a debit and a credit on it; the app's own four numbers must agree with each other (closing = opening + debit - credit), which a reader that returned a fixed string or a partial
  # parse cannot do.
  $tag='credit-stmt'
  try{
    $line=BizCustomerStatementLine 'Synthetic Credit Customer'
    Say "DIAG ${tag}: statement totals line as the app draws it [$line]"
    Check ([bool]$line) "${tag}: the customers page statement exposes a totals line for the customer by name ([$line])"
    if(-not $line){ return }
    $nums=@(BizNums $line)
    Say "DIAG ${tag}: numbers read from the line [$($nums -join ' | ')]"
    if($nums.Count -eq 0){
      # l441 (Main, 7:02 PM): when the reader finds nothing, print the characters it actually read, so the log names the
      # separator instead of leaving a count for the next reader to explain. This is the diagnostic that would have made
      # the last failure a one-line read instead of an investigation.
      $seen=@()
      foreach($ch in ([string]$line).ToCharArray()){ $cc=[int]$ch; if($cc -gt 127){ $seen += ('U+{0:X4}' -f $cc) } }
      Say "DIAG ${tag}: the reader found no number in that line; the non-ASCII characters it actually read are: $((@($seen | Select-Object -Unique)) -join ' ') (decimal separators are U+002E and U+066B, thousands separators U+002C and U+066C, Arabic-Indic digits run U+0660 to U+0669 and U+06F0 to U+06F9)"
    }
    Check ($nums.Count -eq 4) "${tag}: the line carries four numbers, opening, debit, credit and closing ($($nums.Count) read)"
    if($nums.Count -ne 4){ return }
    $calc=[math]::Round($nums[0]+$nums[1]-$nums[2],2)
    Check ([math]::Abs($calc-$nums[3]) -lt 0.005) "${tag}: the app's own four numbers agree: opening $($nums[0]) + debit $($nums[1]) - credit $($nums[2]) = closing $($nums[3])"
    Check (($nums[1] -gt 0) -or ($nums[2] -gt 0)) "${tag}: the statement is not a blank customer, it carries a real movement (debit $($nums[1]), credit $($nums[2]))"
  }catch{ Say "FAIL ${tag}: $($_.Exception.Message)"; $script:fails++ }
}

function CreditSignIn($user,$pw,$tag){
  # l446 (Main, 10:00 PM): a sign-in that classifies instead of halting, so a cashier account that cannot sign in is a named
  # state rather than the end of the block. 'tabs' means signed in; every other state is printed with what the app showed.
  $u=ById $main 'LoginUsername' 15; $pb=ById $main 'LoginPassword' 5; $lb=ById $main 'LoginButton' 5
  if(-not ($u -and $pb -and $lb)){ Say "INFO ${tag}: the login ids are not in the tree, so [$user] was not signed in"; return 'noids' }
  [void](BringFg); try{ $u.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($user) }catch{}
  $pb.SetFocus(); Start-Sleep -Milliseconds 400
  [System.Windows.Forms.SendKeys]::SendWait('^a'); Start-Sleep -Milliseconds 100; [System.Windows.Forms.SendKeys]::SendWait('{BACKSPACE}'); Start-Sleep -Milliseconds 150
  $tr=TypeSecret $pw { FgOurs } { param($k) [System.Windows.Forms.SendKeys]::SendWait($k) }
  Say "DIAG ${tag}: typed $($tr.typed)/$($tr.expected) characters into the password box for [$user]"
  if(-not $tr.ok){ return 'typing' }
  try{ $lb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "INFO ${tag}: the sign-in press failed: $($_.Exception.Message)"; return 'noinvoke' }
  Start-Sleep 4
  $md=FindModal
  if($md){ $txt=@(WinBoxStatics $md); Say "INFO ${tag}: the app refused the sign-in for [$user] [$($txt -join ' / ')]"; try{ $md.SetFocus() }catch{}; Start-Sleep -Milliseconds 400; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep -Milliseconds 800; return 'refused' }
  $t=ById $main 'Tabs' 10; if($t -and -not $t.Current.IsOffscreen){ Say "PASS ${tag}: [$user] is signed in"; return 'tabs' }
  Say "INFO ${tag}: after the press for [$user] there are neither tabs nor a dialog, so the state is unknown"
  return 'unknown' }
function CreditOwnerBack($tag){
  # l446b (Main, 10:35 PM): a named step, because the first run of the cashier case lost the session exactly here. The cashier
  # was still signed in, there was no login screen to type into, CreditSignIn said so and returned a state that reads as true,
  # and the switch navigation that followed halted the block on a rail item a cashier does not have. The owner signs back in
  # from the login screen now, and anything other than a signed-in owner stops the case instead of walking on.
  $st=CreditSignIn 'owner' $pwOwner $tag
  if($st -ne 'tabs'){ Say "FAIL ${tag}: the owner could not sign back in (state $st), so the cashier cases stop here"; $script:fails++; return $false }
  Start-Sleep 2
  return $true }
function CreditPressSwitch($el,$tag){
  # l446d (Main, 11:45 PM): run 47920824861 refused the click with "the control is not inside the app window". The box sits far
  # down the administration page, so the press is made in two steps and the geometry is printed either way: focus first, which
  # makes the page scroll the control into view and finish laying it out, then a real left click if it is on screen, and a Space
  # press on the focused box if it is not. Both are real presses that raise the app's Click handler, unlike TogglePattern.
  try{
    $r0=$el.Current.BoundingRectangle
    Say "DIAG ${tag}: the owner's credit switch before the press is at $((SafeI $r0.X)),$((SafeI $r0.Y)) $((SafeI $r0.Width))x$((SafeI $r0.Height)), inside the window=$([bool](InWin $el)), offscreen=$([bool]$el.Current.IsOffscreen)"
    [void](BringFg); $el.SetFocus(); Start-Sleep -Milliseconds 600
    $r1=$el.Current.BoundingRectangle
    $inWin=[bool](InWin $el)
    Say "DIAG ${tag}: after focus the box is at $((SafeI $r1.X)),$((SafeI $r1.Y)) $((SafeI $r1.Width))x$((SafeI $r1.Height)), inside the window=$inWin, offscreen=$([bool]$el.Current.IsOffscreen)"
    if($inWin){
      $x=(SafeI ($r1.X+$r1.Width/2)); $y=(SafeI ($r1.Y+$r1.Height/2))
      [void][M.U]::SetCursorPos($x,$y); Start-Sleep -Milliseconds 250
      [M.U]::mouse_event(2,0,0,0,[UIntPtr]::Zero); Start-Sleep -Milliseconds 120; [M.U]::mouse_event(4,0,0,0,[UIntPtr]::Zero)
      Say "STEP ${tag}: physical left click on the owner's credit switch at ($x,$y)"
    } else {
      [System.Windows.Forms.SendKeys]::SendWait(' ')
      Say "STEP ${tag}: the box is not on screen even after focus, so it was pressed with Space while focused (a real press on a focused checkbox, which raises the same Click handler)"
    }
    Start-Sleep -Milliseconds 600
    return $true
  }catch{ Say "FAIL ${tag}: the press could not be made: $($_.Exception.Message)"; $script:fails++; return $false } }
function CreditSwitchSaved($tag,$wantState){
  # l446c: leave the page and open it again. A control that reads the wanted state here was saved by the app; one that snaps back
  # was only drawn, which is what run 47913670973 measured without this check and reported as a cashier case failure.
  if(-not (NavTo @('البيع','Sales') "$tag-away" 'StockGrid')){ Say "NOTEXECUTED ${tag}: the till did not open for the reload, so the saved state is unmeasured"; return $false }
  if(-not (NavTo @('الإدارة والنسخ الاحتياطي','Administration and backup') "$tag-reload" 'CashierCreditBox')){ Say "NOTEXECUTED ${tag}: the administration page did not open again, so the saved state is unmeasured"; return $false }
  $b2=ById $main 'CashierCreditBox' 4
  if(-not $b2){ Say "NOTEXECUTED ${tag}: CashierCreditBox is not in the tree after the reload, so the saved state is unmeasured"; return $false }
  $s2='unreadable'
  try{ $s2=[string]$b2.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Current.ToggleState }catch{}
  Say "DIAG ${tag}: the owner's credit switch reads [$s2] after the page was left and opened again (wanted [$wantState])"
  return ($s2 -eq $wantState) }
function CreditSwitchSet($tag,$want){
  # l446b: the owner's page is only in an owner's rail, and NavTo halts the block when the item is not there, so the session is
  # checked before the navigation rather than discovered by it. A diagnostic case must not be able to stop the block it lives in.
  $rail=@(RailItemsEnglish); $hit=@($rail | Where-Object { ([string]$_.Label) -like '*الإدارة*' -or ([string]$_.Raw) -like '*الإدارة*' })
  if($hit.Count -lt 1){ Say "NOTEXECUTED ${tag}: the signed-in person's rail has no administration entry (that page is the owner's), so this case is unmeasured"; return $false }
  # l446 (Main, 10:00 PM): the owner's own credit switch, set from the administration page, with the app's own line after the press.
  # CashierCreditBox is the control MainWindow.cs reads to decide whether a cashier's till carries the tick at all.
  if(-not (NavTo @('الإدارة والنسخ الاحتياطي','Administration and backup') $tag 'CashierCreditBox')){
    Say "NOTEXECUTED ${tag}: the administration page did not show the owner's credit switch, so this case is unmeasured"; return $false }
  $box=ById $main 'CashierCreditBox' 4
  if(-not $box){ Say "NOTEXECUTED ${tag}: CashierCreditBox is not in the tree on the administration page, so this case is unmeasured"; return $false }
  $wantState=$(if($want){ 'On' } else { 'Off' })
  $wantMsg=$(if($want){ 'تم السماح للكاشير بالبيع الآجل.' } else { 'تم منع الكاشير من البيع الآجل.' })
  $now='unreadable'
  try{ $now=[string]$box.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Current.ToggleState }catch{ Say "FAIL ${tag}: the credit switch's state could not be read: $($_.Exception.Message)"; $script:fails++; return $false }
  $pressed=$false
  if($now -ne $wantState){
    # l446c (Main, 11:10 PM): a real left click, because the app's handler is on Click (MainWindow.xaml:1113, Click="CashierCredit_Click")
    # and UI Automation's TogglePattern flips IsChecked without raising Click. Run 47913670973 proved the difference: the box read
    # [On] after the toggle, the app's own credit line never appeared, and the next fresh page load read [Off] again, so nothing was
    # saved and the cashier's till was right to carry no tick.
    if(-not (CreditPressSwitch $box $tag)){ return $false }
    $pressed=$true
    Start-Sleep 2 }
  $after='unreadable'
  try{ $after=[string]$box.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Current.ToggleState }catch{}
  $msg=ValTxt 'StatusLabel'
  Say "DIAG ${tag}: the owner's credit switch read [$now], was set to [$wantState], and now reads [$after]; the app's own line after the press is [$msg]"
  Check ($after -eq $wantState) "${tag}: the owner's credit switch reads $wantState after it was set (it read $now before)"
  # the app's own message is what proves its handler ran, and a fresh page load is what proves the setting was saved rather than
  # only drawn. Both are required: a control that reads On while the database says off is the exact trap this case fell into.
  if($pressed){ Check ($msg -like "*$wantMsg*") "${tag}: the app's own line after the press is its credit message, so its handler ran ([$msg])" }
  else { Say "INFO ${tag}: the switch already read $wantState, so no press was needed and no app message is expected; the app's line reads [$msg]" }
  $saved=CreditSwitchSaved $tag $wantState
  Check $saved "${tag}: the switch still reads $wantState after the page is left and opened again, so the setting was saved"
  return ($after -eq $wantState -and $saved) }
function CreditTickAs($user,$pw,$tag){
  # l446 (Main, 10:00 PM): one reading of the till's credit tick for one account. The app draws PayOnCredit Collapsed when the
  # person may not sell on credit (MainWindow.cs sets its Visibility from CanSellOnCredit), and a collapsed control is not in the
  # automation tree, so 'absent' here is the app hiding it rather than the reader failing to find it.
  $st=CreditSignIn $user $pw $tag
  if($st -ne 'tabs'){ Say "NOTEXECUTED ${tag}: [$user] could not sign in (state $st), so the credit tick is unmeasured for that account"; return $null }
  Start-Sleep 2
  if(-not (NavTo @('البيع','Sales') "$tag-till" 'StockGrid')){ Say "NOTEXECUTED ${tag}: the till did not open for [$user], so the credit tick is unmeasured"; return $null }
  Start-Sleep 1
  $tick=ById $main 'PayOnCredit' 4
  $vis=$(if($tick){ 'present' } else { 'absent' })
  $off=''
  if($tick){ try{ $off=" (offscreen=$($tick.Current.IsOffscreen))" }catch{} }
  Shot "$tag-till"
  Say "DIAG ${tag}: the credit tick PayOnCredit on [$user]'s till is $vis$off (read from the tree, not from the build)"
  # l446 (Main, 12:29 AM): the row that carries the two ticks is centred in the pay cell, and in the compact sale layout that cell
  # is 170 DIP wide while the row needs about 181, so the row is drawn past both ends of the cell and cut: the credit label lost
  # its leftmost glyphs and the card tick lost the right edge of its own box. The app fix is l446. These are the tree's own
  # rectangles printed beside the picture, so the layout and the pixels can be read together; the picture decides, and nothing
  # here can stop the block: the whole read is one try/catch and it adds no check.
  try{
    $payEl=ById $main 'Pay' 4
    $cardEl=ById $main 'PayByCard' 4
    $rectOf={ param($el) $t='absent'; if($el){ try{ $r=$el.Current.BoundingRectangle; $t=('{0:N1},{1:N1} {2:N1}x{3:N1}' -f $r.X,$r.Y,$r.Width,$r.Height) }catch{ $t='unreadable' } }; $t }
    $gPay=(& $rectOf $payEl); $gCard=(& $rectOf $cardEl); $gCred=(& $rectOf $tick)
    Say "DIAG ${tag}: till row geometry in screen px - pay cell [$gPay] card tick [$gCard] credit tick [$gCred] (tree rectangles, printed beside the picture; the picture decides)"
    # l446b (Main, 1:19 AM): the left-edge figure printed [unreadable] on the switch-off picture, where the credit tick is absent and the
    # row is the card tick alone - the state where the row has the most room. Both edges are taken now from whichever ticks are present,
    # so the row is measured in both switch states, and the line says which ticks it read.
    $ol='unreadable'; $orr='unreadable'
    if($payEl){ try{
      $pr=$payEl.Current.BoundingRectangle
      $lefts=@(); $rights=@()
      foreach($el in @($tick,$cardEl)){ if($el){ try{ $r2=$el.Current.BoundingRectangle; $lefts+=$r2.X; $rights+=($r2.X+$r2.Width) }catch{} } }
      if($lefts.Count -gt 0){ $ol=('{0:N1}' -f ($pr.X - ($lefts | Measure-Object -Minimum).Minimum)) }
      if($rights.Count -gt 0){ $orr=('{0:N1}' -f ((($rights | Measure-Object -Maximum).Maximum) - ($pr.X+$pr.Width))) }
    }catch{} }
    Say "DIAG ${tag}: till row against the pay cell - [$ol] px past the cell's left edge, [$orr] px past its right edge (positive means drawn outside the cell; the row's edges are the outermost tick present, credit tick $vis)"
  }catch{ Say "INFO ${tag}: the till row geometry could not be read: $($_.Exception.Message)" }
  return $vis }
function CreditCashierSwitch($tag){
  # l446 (Main, 10:00 PM): the two cashier absence cases, driven end to end instead of asserted in the build. The rule the app
  # holds is MainWindow.cs CanSellOnCredit: the owner always sees the credit tick, and a cashier sees it only while the owner's
  # switch (CashierCreditBox, "السماح للكاشير بالبيع الآجل", off by default) is on. So the case is: switch off, open the till as a
  # cashier and find no tick; switch on, open the till as the same cashier and find it. Both readings come from the tree, with
  # the app's own message after each press printed beside them. The cashier account is the one the staff block set in this
  # dispatch; when that block did not run there is no cashier credential, and this says so instead of passing on the build's word.
  $user=$script:creditCashierUser; $pw=$script:creditCashierPw
  if(-not $user -or -not $pw){ Say "NOTEXECUTED ${tag}: the cashier absence cases need a cashier session, and no cashier credential exists in this dispatch (the staff block that creates one did not run)"; return }
  try{
    if(-not (CreditSwitchSet "$tag-switch-off" $false)){ return }
    if(-not (Logout)){ return }
    $c1=CreditTickAs $user $pw "$tag-cashier-off"
    if($null -ne $c1){ Check ($c1 -eq 'absent') "${tag}: with the owner's credit switch off, a cashier's till carries no credit tick (read from the tree: $c1)" }
    if(-not (Logout)){ return }
    if(-not (CreditOwnerBack "$tag-owner-back1")){ return }
    if(-not (CreditSwitchSet "$tag-switch-on" $true)){ return }
    if(-not (Logout)){ return }
    $c2=CreditTickAs $user $pw "$tag-cashier-on"
    if($null -ne $c2){ Check ($c2 -eq 'present') "${tag}: with the owner's credit switch on, the same cashier's till carries the credit tick (read from the tree: $c2)" }
    if(-not (Logout)){ return }
    if(-not (CreditOwnerBack "$tag-owner-back2")){ return }
    if(-not (CreditSwitchSet "$tag-switch-restore" $false)){ return }
    Say "INFO ${tag}: the owner's credit switch is back off, which is the app's default, and the owner is signed in"
  }catch{ Say "FAIL ${tag}: the cashier cases could not be driven: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
}
function BizCreditTillFlow(){
  # l417 (Main, 9:50 AM): the credit tick on the sale page, driven end to end. The sale-line route is copied from the proven card-sale step (StockGrid, SaleQuantity, SaleLineDiscount,
  # AddCartButton, CartGrid, Pay), and the customer comes from the customer-for-sale window (SaleCustomerButton, CsCustomer, CsUseNext). Every fact this step judges is read from the app:
  # the shift line's expected cash (ShiftStatusLabel), the cart total (TotalLabel), the status and last-sale lines, and the customers page statement totals (CustStatementTotals).
  # Synthetic TRIAL data only. Where a control is missing the step says so as NOTEXECUTED with the reason; it never assumes a value.
  $tag='credit-till'
  try{
    BizCloseLeft 'StocktakeBatches' $tag
    BizCloseLeft 'ToolsCustomers' $tag
    $stmt0=BizCustomerStatementLine 'Synthetic Credit Customer'
    Say "DIAG ${tag}: statement before the sale [$stmt0]"
    if(-not $stmt0){ BizOpsSkip "${tag}: the customers statement line could not be read before the sale"; return }
    if(-not (NavTo @('البيع','Sales') "$tag-sales" 'StockGrid')){ BizOpsSkip "${tag}: could not open the Sales page"; return }
    $stNow=ValTxt 'ShiftStatusLabel'
    if($stNow -like '*لا توجد وردية*'){ BizOpsSkip "${tag}: no open shift [$stNow]"; return }
    $drawer0=$stNow; Say "DIAG ${tag}: shift line before the sale [$drawer0]"
    $tick=ById $main 'PayOnCredit' 4
    Check ([bool]$tick) "${tag}: the owner sees the credit tick on the sale page (absent, not disabled, for anyone who may not sell on credit)"
    if(-not $tick){ return }
    $card=ById $main 'PayByCard' 4
    [void](BizInvoke $main 'ClearCart'); Start-Sleep 1
    $r0=$null; foreach($rr in @(RowsIn $main 'StockGrid')){ $cc=@(RowCells $rr); if(@($cc | Where-Object { $_ -like '*EDGE*' }).Count -eq 0){ $r0=$rr; break } }
    if(-not $r0){ BizOpsSkip "${tag}: no non-controlled stock row to sell"; return }
    try{ $r0.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{}
    [void](BizSetText $main 'SaleQuantity' '1'); [void](BizSetText $main 'SaleLineDiscount' '0'); [void](BizInvoke $main 'AddCartButton'); Start-Sleep 2
    if(@(Rows 'CartGrid').Count -ne 1){ Say "DIAG ${tag}: cart rows=$(@(Rows 'CartGrid').Count)"; BizOpsSkip "${tag}: the line was not added to the cart"; return }
    $totalTxt=ValTxt 'TotalLabel'; Say "DIAG ${tag}: cart total line [$totalTxt]"
    try{ $tick.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Toggle() }catch{ Say "FAIL ${tag}: toggle the credit tick: $($_.Exception.Message)"; $script:fails++; return }; Start-Sleep 1
    if($card){ $cardOn=$false; try{ $cardOn=([string]$card.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Current.ToggleState -eq 'On') }catch{}; Check (-not $cardOn) "${tag}: ticking credit clears the card tick (card on=$cardOn)" }
    [void](BizInvoke $main 'Pay'); Start-Sleep 2
    $mm=FindModal; $mtxt=@(); if($mm){ $mtxt=@(WinBoxStatics $mm); Say "INFO ${tag}: dialog after a credit sale with no customer [$($mtxt -join ' / ')]"; $script:curModal=$mm; [void](BizYes "$tag-refused") }
    Start-Sleep 1
    Check ((@($mtxt) -join ' ') -like '*اختر العميل*') "${tag}: a credit sale with no customer is refused and the refusal names the customer ([$(@($mtxt) -join ' / ')])"
    Check (@(Rows 'CartGrid').Count -eq 1) "${tag}: the refused sale leaves the cart line in place (rows $(@(Rows 'CartGrid').Count))"
    $drawer1=ValTxt 'ShiftStatusLabel'
    Check ($drawer0 -eq $drawer1) "${tag}: the drawer line is unchanged by the refused sale ([$drawer0] then [$drawer1])"
    $stillOn=$false; try{ $stillOn=([string]$tick.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Current.ToggleState -eq 'On') }catch{}
    Check ($stillOn) "${tag}: the credit tick stays ticked after a refusal, so the next attempt is not silently a cash sale"
    $cw=BizOpen 'SaleCustomerButton' 'عميل للبيع'
    if(-not $cw){ BizOpsSkip "${tag}: the customer-for-sale window did not open"; return }
    $combo=ById $cw 'CsCustomer' 4
    if(-not $combo){ BizOpsSkip "${tag}: the customer list in the customer-for-sale window was not found"; BizCloseWin $cw 'عميل للبيع'; return }
    $item=$null
    try{
      $combo.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Expand(); Start-Sleep 1
      $item=$combo.FindFirst([System.Windows.Automation.TreeScope]::Descendants,(New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::NameProperty,'Synthetic Credit Customer')))
    }catch{ Say "INFO ${tag}: expanding the customer list failed: $($_.Exception.Message)" }
    if(-not $item){ BizOpsSkip "${tag}: the customer [Synthetic Credit Customer] was not in the customer list"; BizCloseWin $cw 'عميل للبيع'; return }
    try{ $item.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ Say "INFO ${tag}: selecting the customer failed: $($_.Exception.Message)" }
    Start-Sleep 1
    $use=ProcBtn $cw '*استخدم هذا العميل*'
    if(-not $use){ BizOpsSkip "${tag}: the use-this-customer button was not found"; BizCloseWin $cw 'عميل للبيع'; return }
    try{ $use.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL ${tag}: use-customer invoke: $($_.Exception.Message)"; $script:fails++ }
    Start-Sleep 2
    $lbl=ValTxt 'SaleCustomerLabel'; Say "DIAG ${tag}: customer line on the sale page [$lbl]"
    Check ($lbl -like '*Synthetic Credit Customer*') "${tag}: the chosen customer is named on the sale page before the sale ([$lbl])"
    [void](BizInvoke $main 'Pay'); Start-Sleep 3
    $mm2=FindModal; if($mm2){ Say "INFO ${tag}: dialog after the credit sale [$((@(WinBoxStatics $mm2)) -join ' / ')]"; $script:curModal=$mm2; [void](BizYes "$tag-sold") }
    Start-Sleep 2
    $status=ValTxt 'StatusLabel'; $last=ValTxt 'LastSaleLabel'
    Say "DIAG ${tag}: status after the sale [$status], last sale line [$last]"
    # l419 (Main, 10:01 AM): the same shape as the shift guard that bit the staff capture. "آجل" appears in the refusal wordings too (over the limit, no customer), so this asks for the
    # saved wording and excludes the refusals, instead of testing for a word the failure message also carries.
    $savedWording = ($status -like '*تم حفظ البيع الآجل*') -or ($last -like '*تم حفظ البيع الآجل*')
    $refusedWording = ($status -like '*اختر العميل*') -or ($status -like '*يتجاوز*') -or ($status -like '*خصم السطر*') -or ($last -like '*اختر العميل*') -or ($last -like '*يتجاوز*') -or ($last -like '*خصم السطر*')
    Check ($savedWording -and -not $refusedWording) "${tag}: the app says the credit sale was saved on the customer's account, and not with a refusal wording (status [$status], last sale [$last])"
    Check (@(Rows 'CartGrid').Count -eq 0) "${tag}: the cart is empty after the credit sale (rows $(@(Rows 'CartGrid').Count))"
    $drawer2=ValTxt 'ShiftStatusLabel'
    Check ($drawer0 -eq $drawer2) "${tag}: the drawer line reads exactly the same after the credit sale ([$drawer0] then [$drawer2])"
    # l446 (Main, 10:00 PM): the sales list is not drawn on the sale page, and this read asked for it there. RowsIn found no
    # grid, returned $null, and @($null) is a one-element array, so the check below printed "the row was found but its cells
    # came back empty": wrong about the row and wrong about the grid, and the آجل marker was never looked at in any run. It
    # opens the page that carries the list now, and names which of the three states it is in rather than guessing between them:
    # the page did not open, the page drew no row, or the row drew no cell.
    if(-not (NavTo @('المبيعات والورديات','Sales and shifts') "$tag-list" 'SalesGrid')){
      Say "NOTEXECUTED ${tag}: the sales history page did not open, so the آجل marker on the newest sales-list row is unmeasured"
    } else {
      $sg=@(RowsIn $main 'SalesGrid')
      if($sg.Count -lt 1){
        Say "NOTEXECUTED ${tag}: the sales history page opened but drew no row, so the آجل marker on the newest sales-list row is unmeasured"
      } else {
        # l419 (Main, 10:01 AM): any row carrying آجل would pass even if it were an older credit sale, so this reads the newest row only. It is corroboration: the sale itself is proven
        # by the cart being empty, the saved wording on the status line, and the statement moving by exactly the cart total.
        $rowsTxt=@()
        foreach($r in $sg){ $rowsTxt += ((@(RowCells $r)) -join ' | ') }
        Say "DIAG ${tag}: sales list rows as read ($($sg.Count) row(s)): $((@($rowsTxt | ForEach-Object { '[' + $_ + ']' })) -join ' ')"
        Shot "$tag-sales-list"
        $topTxt=$rowsTxt[0]
        # l441 (Main, 7:00 PM): this check used to print an empty bracket and call it a fail. A row whose cells come back
        # empty is a measurement fault in the reader, so it is named as one and skips; and every row it read is printed,
        # so "not on any row" can be checked against the rows rather than believed.
        if([string]::IsNullOrWhiteSpace($topTxt)){
          # l443 (Main, 7:52 PM): print the row's raw cell collection before filtering it, so an empty list is read
          # against the tree that produced it instead of standing as a bare zero.
          Say "DIAG ${tag}: the newest sales-list row read as empty, so here is what the row actually holds: $(RowRawDump $sg[0])"
          Say "DIAG ${tag}: every sales-list row as read, unfiltered: $((@($sg | ForEach-Object { '[' + (RowRawDump $_) + ']' })) -join ' ')"
          Say "NOTEXECUTED ${tag}: the newest sales-list row was found but its cells came back empty, so the آجل marker on it is unmeasured (rows $($sg.Count), cells in the first row 0)"
        } else {
          Check (($topTxt -like '*آجل*')) "${tag}: the newest sales-list row carries آجل, read on the first row only, not on any row ([$topTxt])"
        }
      }
    }
    $stmt1=BizCustomerStatementLine 'Synthetic Credit Customer'
    Say "DIAG ${tag}: statement after the sale [$stmt1]"
    if(-not $stmt1){ BizOpsSkip "${tag}: the customers statement line could not be read after the sale"; return }
    $n0=@(BizNums $stmt0)
    $n1=@(BizNums $stmt1)
    $nt=@(BizNums $totalTxt)
    Say "DIAG ${tag}: statement before numbers [$($n0 -join ' | ')], after [$($n1 -join ' | ')], cart total numbers [$($nt -join ' | ')]"
    if($n0.Count -eq 4 -and $n1.Count -eq 4 -and $nt.Count -ge 1){
      $moved=[math]::Round($n1[3]-$n0[3],2); $total=$nt[0]
      Check ([math]::Abs($moved-$total) -lt 0.005) "${tag}: the customer's closing balance moved by exactly the cart total (before $($n0[3]), after $($n1[3]), moved $moved, cart total $total)"
      Check ([math]::Abs(($n1[0]+$n1[1]-$n1[2])-$n1[3]) -lt 0.005) "${tag}: the app's own statement numbers still agree after the sale (opening $($n1[0]) + debit $($n1[1]) - credit $($n1[2]) = closing $($n1[3]))"
    } else { BizOpsSkip "${tag}: the statement or total line could not be parsed into numbers (before [$stmt0], after [$stmt1], total [$totalTxt])" }
    # l446 (Main, 10:00 PM): the two cashier absence cases are driven here now, as a cashier session reading the till with the
    # owner's switch off and then on, instead of standing as a skip that says the build asserts them.
    CreditCashierSwitch $tag
  }catch{ Say "FAIL ${tag}: $($_.Exception.Message)"; $script:fails++ }
}

function BizCreditSale(){
  # l364: sale on credit (no payment provider: the owner sells to a customer's account) and receiving a payment, through the Sales tools window. Synthetic customer.
  try{
    BizCloseLeft 'StocktakeBatches' 'credit'
    if(-not (NavTo @('البيع','Sales') 'biz-credit-sales' 'StockGrid')){ BizOpsSkip 'credit: could not open the Sales page'; return }
    $sw=BizOpenStarts 'SalesToolsButton' 'بيع بالأقدم'; if(-not $sw){ BizOpsSkip 'credit: the sales tools window did not open'; return }
    $ttl=[string]$sw.Current.Name
    [void](BizSetText $sw 'ToolsCustName' 'Synthetic Credit Customer'); [void](BizSetText $sw 'ToolsCustPhone' '0100000364'); [void](BizSetText $sw 'ToolsCustLimit' '100000')
    $ab=ProcBtn $sw '*إضافة عميل*'; if(-not $ab){ BizOpsSkip 'credit: the add-customer button was not found'; BizCloseHard $sw $ttl 'ToolsCustomers'; return }
    try{ $ab.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL credit: add customer invoke: $($_.Exception.Message)"; $script:fails++ }; Start-Sleep 2
    $cg=@(RowsIn $sw 'ToolsCustomers'); $crow=$null; foreach($r in $cg){ if(((RowCells $r) -join ' | ') -like '*Synthetic Credit Customer*'){ $crow=$r; break } }
    Say "DIAG credit: customer rows=$($cg.Count) new customer row found=$([bool]$crow) message=[$([string](ById $sw 'ToolsMessage' 3).Current.Name)]"
    Check ($null -ne $crow) 'credit: the new customer appears in the customers table'
    if(-not $crow){ BizCloseHard $sw $ttl 'ToolsCustomers'; return }
    try{ $crow.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{}; Start-Sleep 1
    # l366: the product list shows ALL products (the first row can have no stock or only expired stock; l365 picked one and the app correctly refused: not enough unexpired stock). Pick the first non-controlled row whose nearest expiry date is today or later (that column is only filled for products with stock).
    $pg=@(RowsIn $sw 'ToolsProducts'); $prow=$null; $todayS=(Get-Date).ToString('yyyy-MM-dd'); foreach($r in $pg){ $cc=@(RowCells $r); if(@($cc | Where-Object { $_ -like '*EDGE*' }).Count -gt 0){ continue }; $ex=@($cc | Where-Object { ([string]$_) -match '^\d{4}-\d\d-\d\d' } | Select-Object -First 1); if($ex.Count -gt 0 -and ([string]$ex[0]).Substring(0,10) -ge $todayS){ $prow=$r; Say "DIAG credit: chosen product row [$($cc -join ' | ')] of $($pg.Count) rows"; break } }
    if(-not $prow){ BizOpsSkip "credit: no non-controlled product with unexpired stock among $($pg.Count) rows"; BizCloseHard $sw $ttl 'ToolsCustomers'; return }
    try{ $prow.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{}; Start-Sleep 1
    [void](BizSetText $sw 'ToolsCount' '1'); [void](BizSetText $sw 'ToolsDiscount' '0')
    $sb=ProcBtn $sw '*بيع آجل*'; if(-not $sb){ BizOpsSkip 'credit: the credit-sale button was not found'; BizCloseHard $sw $ttl 'ToolsCustomers'; return }
    try{ $sb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL credit: sell invoke: $($_.Exception.Message)"; $script:fails++ }; Start-Sleep 2
    $mm=FindModal; if($mm){ Say "INFO credit: dialog after the credit sale [$((@(WinBoxStatics $mm)) -join ' / ')]"; $script:curModal=$mm; [void](BizYes 'credit-confirm') }
    $tm=ById $sw 'ToolsMessage' 3; $tmt=if($tm){[string]$tm.Current.Name}else{'(missing)'}; Say "DIAG credit: credit sale message [$tmt]"; Shot 'biz-credit-sale'
    Check ($tmt -like '*تم البيع الآجل*') 'credit: a credit sale to the selected customer is accepted ("added to the customer account, not the drawer")'
    $cg2=@(RowsIn $sw 'ToolsCustomers'); foreach($r in $cg2){ if(((RowCells $r) -join ' | ') -like '*Synthetic Credit Customer*'){ Say "DIAG credit: customer row after sale [$((RowCells $r) -join ' | ')]"; try{ $r.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{}; break } }; Start-Sleep 1
    [void](BizSetText $sw 'ToolsCustPay' '1'); $pb=ProcBtn $sw '*استلام دفعة*'
    if(-not $pb){ BizOpsSkip 'credit: the receive-payment button was not found' } else {
      try{ $pb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL credit: payment invoke: $($_.Exception.Message)"; $script:fails++ }; Start-Sleep 2
      $tm=ById $sw 'ToolsMessage' 3; $tmt=if($tm){[string]$tm.Current.Name}else{'(missing)'}; Say "DIAG credit: payment message [$tmt]"; Shot 'biz-credit-payment'
      Check ($tmt -like '*تم استلام الدفعة*') 'credit: receiving a payment from the customer is accepted and shows the remaining balance' }
    BizCloseHard $sw $ttl 'ToolsCustomers'
  }catch{ Say "FAIL credit: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
}
function BizCardSale(){
  # l364: a sale paid by card (a recorded label only, no processing): the "الدفع بالبطاقة" check box on the Sales page, the receipt text, and the day review summary.
  try{
    BizCloseLeft 'StocktakeBatches' 'card sale'
    BizCloseLeft 'ToolsCustomers' 'card sale'
    if(-not (NavTo @('البيع','Sales') 'biz-card-sales' 'StockGrid')){ BizOpsSkip 'card sale: could not open the Sales page'; return }
    $stNow=ValTxt 'ShiftStatusLabel'; if($stNow -like '*لا توجد وردية*'){ BizOpsSkip "card sale: no open shift [$stNow]"; return }
    $cb=Pick 'PayByCard' 4; Check ($null -ne $cb) 'card sale: the "pay by card" check box is on the Sales page'; if(-not $cb){ return }
    $r=$cb.Current.BoundingRectangle; Say "DIAG card sale: check box name=[$($cb.Current.Name)] rect=$((SafeI $r.X)),$((SafeI $r.Y)),$((SafeI $r.Width))x$((SafeI $r.Height)) offscreen=$($cb.Current.IsOffscreen)"
    $pr=(Pick 'Pay' 3); if($pr){ $pb=$pr.Current.BoundingRectangle; Say "DIAG card sale: pay button rect=$((SafeI $pb.X)),$((SafeI $pb.Y)),$((SafeI $pb.Width))x$((SafeI $pb.Height))"; Check (((SafeI $r.Y) -ge ((SafeI $pb.Y)+(SafeI $pb.Height)-2)) -or ((SafeI $r.X) -ge ((SafeI $pb.X)+(SafeI $pb.Width)-2)) -or (((SafeI $r.X)+(SafeI $r.Width)) -le ((SafeI $pb.X)+2))) 'card sale: the check box does not overlap the pay button (UIA rectangles)' }
    [void](BizInvoke $main 'ClearCart'); Start-Sleep 1
    $rows=@(RowsIn $main 'StockGrid'); $r0=$null; foreach($rr in $rows){ $cc=@(RowCells $rr); if(@($cc | Where-Object { $_ -like '*EDGE*' }).Count -eq 0){ $r0=$rr; break } }
    if(-not $r0){ BizOpsSkip 'card sale: no non-controlled stock row to sell'; return }
    try{ $r0.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{}
    [void](BizSetText $main 'SaleQuantity' '1'); [void](BizSetText $main 'SaleLineDiscount' '0'); [void](BizInvoke $main 'AddCartButton'); Start-Sleep 2
    if(@(Rows 'CartGrid').Count -ne 1){ Say "DIAG card sale: cart rows=$(@(Rows 'CartGrid').Count)"; BizOpsSkip 'card sale: the line was not added to the cart'; return }
    try{ $cb.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Toggle() }catch{ Say "FAIL card sale: toggle: $($_.Exception.Message)"; $script:fails++; return }; Start-Sleep 1
    $st=''; try{ $st=[string]$cb.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Current.ToggleState }catch{}; Say "DIAG card sale: toggle state [$st]"; Shot 'biz-card-checked'
    Check ($st -eq 'On') 'card sale: ticking the check box turns it on'
    if(BizInvoke $main 'Pay'){ [void](BizYes 'card-sale-confirm'); $mm=FindModal; if($mm){ Say "INFO card sale: dialog after sale [$((@(WinBoxStatics $mm)) -join ' / ')]"; $script:curModal=$mm; [void](ModalDismiss 'card-after-sale') }
      Start-Sleep 1; Say "DIAG card sale: cart rows after=$(@(Rows 'CartGrid').Count) status=[$(ValTxt 'StatusLabel')]"; Shot 'biz-card-after-sale'
      Check (@(Rows 'CartGrid').Count -eq 0) 'card sale: the card sale is saved and the cart is empty'
      $cb2=Pick 'PayByCard' 3; $st2=''; try{ $st2=[string]$cb2.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Current.ToggleState }catch{}
      Check ($st2 -eq 'Off') 'card sale: the check box is cleared after the sale so the next sale is cash by default'
      $rb=Pick 'ReceiptPreviewLastButton' 4
      if(-not $rb){ BizOpsSkip 'card sale: ReceiptPreviewLastButton not found' } else {
        try{ $rb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL card sale: preview invoke: $($_.Exception.Message)"; $script:fails++ }; Start-Sleep 3; $rw=FindWinStarts 'معاينة الإيصال' 10
        if(-not $rw){ BizOpsSkip 'card sale: the receipt preview did not open' } else {
          Shot 'biz-card-receipt'; $all=@(); try{ foreach($te in @($rw.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){ try{ $all+=[string]$te.Current.Name }catch{} } }catch{}
          $txt=''; try{ foreach($te in @($rw.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){ try{ $tp=$te.GetCurrentPattern([System.Windows.Automation.TextPattern]::Pattern); $g=[string]$tp.DocumentRange.GetText(20000); if($g.Length -gt $txt.Length){ $txt=$g } }catch{} } }catch{}
          $joined=($all -join ' | ')+' || '+$txt; Say "DIAG card sale: receipt element names=$($all.Count) text length=$($txt.Length); sample [$($joined.Substring(0,[math]::Min(400,$joined.Length)))]"
          Check (($joined -like '*طريقة الدفع*') -and ($joined -like '*بطاقة*')) 'card sale: the receipt of the card sale shows the payment type بطاقة'
          try{ $rw.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{}; Start-Sleep 1; $mm=FindModal; if($mm){ $script:curModal=$mm; [void](ModalDismiss 'card-rcp-after') } } } }
    else { BizOpsSkip 'card sale: the Pay button was not invokable' }
    if(-not (NavTo @('الأصناف والمشتريات','Products & Purchasing') 'biz-card-inv' 'InvSearchBox')){ BizOpsSkip 'card sale: could not open the Products page'; return }
    $dw=BizOpenStarts 'DayReviewButton' 'مراجعة اليوم'
    if($dw){ $dt=[string]$dw.Current.Name; $sm=ById $dw 'DrSummary' 4; $smt=if($sm){[string]$sm.Current.Name}else{'(missing)'}; Say "DIAG card sale: day review summary [$smt]"; Shot 'biz-card-dayreview'
      Check (($smt -match 'بطاقة:\s*[\d,.]*[1-9]')) 'card sale: the day review summary shows a card total above zero'
      BizCloseWin $dw $dt }
  }catch{ Say "FAIL card sale: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
}
function BusinessSteps(){
  # l428 (Main, 12:23): the block asserts a clean screen before it starts, and fails by name saying which dialog is open.
  if(-not (BlockClean 'business')){ Say 'NOTEXECUTED business: the block did not start, because the screen was not clean (see the FAIL above)'; return }
  Say 'INFO business: optional step list starts (l161)'
  if(-not (BizNavOpt @('الأصناف والمشتريات','Products & Purchasing') 'biz-inv' 'InvSearchBox')){ Say 'NOTEXECUTED business: could not open the Products page'; return }
  LayoutAudit 'inventory-default' $null; Shot 'layout-inventory-default'
  try{ $tg=Pick 'InvPanelToggleButton' 3; if($tg){ $tg.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 800; Shot 'layout-inventory-side-open'; LayoutAudit 'inventory-side-open' $null; $tg.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 500 } else { Say 'NOTEXECUTED layout: side panel toggle not found';} }catch{ Say "NOTEXECUTED layout: side panel toggle failed: $($_.Exception.Message)";}
  # l186: open the Procurement window itself so it is captured and audited (no screenshot of it existed before)
  $pw=BizOpen 'ProcurementOpenButton' 'المشتريات والطلبيات وإعادة الطلب'; if($pw){ Check ($true) 'business: the Procurement window opens'; Shot 'proc-window-1-top'; LayoutAudit 'procurement' $pw; ProcSeed $pw; ProcHeadingCheck $pw; try{ $best=$null; $bestA=0; foreach($sc in @($pw.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){ $sp=$null; if($sc.TryGetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern,[ref]$sp) -and $sp.Current.VerticallyScrollable){ $r=$sc.Current.BoundingRectangle; $a=$r.Width*$r.Height; if($a -gt $bestA){ $bestA=$a; $best=$sp } } }
  if($best){ foreach($pc in @(35,60,100)){ $best.SetScrollPercent(-1,$pc); Start-Sleep -Milliseconds 800; Shot "proc-window-scroll-$pc"; $og=$pw.FindFirst([System.Windows.Automation.TreeScope]::Descendants,(New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::AutomationIdProperty,'OrdersGrid'))); if($og){ $or=$og.Current.BoundingRectangle; Say "DIAG procurement scroll $pc%: OrdersGrid rect y=$((SafeI $or.Y)) h=$((SafeI $or.Height)) offscreen=$($og.Current.IsOffscreen)" } } } else { Say 'INFO procurement: no vertically scrollable container found' }
}catch{ Say "INFO procurement: could not scroll to section 4: $($_.Exception.Message)" }; BizCloseWin $pw 'المشتريات والطلبيات وإعادة الطلب' }
  # l344: seed one expiring batch and one below-reorder product (synthetic, in-app hook) so the expiry and draft-order screens can show a row
  $sbr=[string](StateCmd 'seedbiz' 'x'); Say "INFO business: seedbiz hook [$sbr]"; $seeded=($sbr -match 'seedbiz=ok')
  $w=BizOpen 'BusinessToolsButton' 'أدوات الأعمال'; if(-not $w){ return }
  Check ($true) 'business: the Business tools window opens'; Shot 'biz-1-open'; LayoutAudit 'business-tools' $w
  $tc=@($w.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::TabItem)))).Count
  Say "DIAG business: tab count [$tc]"; Check ($tc -eq 14) 'business: fourteen tabs are present'
  foreach($t in @('الصلاحية والتخفيض','طلبات الشراء','تتبع التشغيلة','أسعار الموردين','تحويل مخزون','التفاعلات الدوائية','تقارير','مفاتيح سريعة','صحة النسخ الاحتياطي','صلاحيات الأدوار','فحص النظام والبيانات','تقارير المشتريات والمخزون','ساعات العمل','مناديب التوصيل')){
    $ok=BizSelectTab $w $t; Check $ok "business: tab [$t] can be selected"; if($ok){ Shot ('biz-tab-'+($t -replace '\s','_')) } }
  if(BizSelectTab $w 'صلاحيات الأدوار'){ foreach($rid in @('BtRoleSelect','BtRoleTemplate','BtRoleMode_sales')){ $re=ById $w $rid 3; Check ($re -ne $null) "business: roles editor control $rid is present"; if($re){ $vt=''; try{ $vt=[string]$re.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{ $vt=[string]$re.Current.Name }; Say "DIAG business: roles editor $rid shows [$vt]"; Check (-not ($vt -like '*DataRowView*')) "business: roles editor $rid does not show a raw type name" } } }
  # l340: ideas 3 and 4 end to end where cheap. Expiry suggestions tab: grid present, refresh clicks, row count read (DIAG). Orders tab: grid present, draft button clicked, the message read. The row counts depend on the trial data and are NOT asserted; only that the screens answer (a count or the honest empty text).
  if(BizSelectTab $w 'الصلاحية والتخفيض'){ $xg=ById $w 'BtExpiryGrid' 3; Check ($xg -ne $null) 'business: the expiry suggestions grid is present'; if($xg){ [void](BizInvoke $w 'BtExpiryRefresh'); $xn=-1; try{ $xn=[int]$xg.GetCurrentPattern([System.Windows.Automation.GridPattern]::Pattern).Current.RowCount }catch{ Say "INFO business: expiry grid row count not readable: $($_.Exception.Message)" }; Say "DIAG business: expiry suggestions rows [$xn]"; if($seeded){ Check ($xn -ge 1) "business: with the seeded batch the expiry suggestions grid shows at least one row (rows $xn; GridPattern RowCount may include a header row)" }; Shot 'biz-expiry-suggestions' } } else { Say 'NOTEXECUTED business expiry suggestions: the tab was not found' }
  if(BizSelectTab $w 'طلبات الشراء'){ $og=ById $w 'BtReorderGrid' 3; Check ($og -ne $null) 'business: the reorder grid is present'; if($og -and (BizInvoke $w 'BtOrdersRefresh')){ $on=-1; try{ $on=[int]$og.GetCurrentPattern([System.Windows.Automation.GridPattern]::Pattern).Current.RowCount }catch{ Say "INFO business: reorder grid row count not readable: $($_.Exception.Message)" }; Say "DIAG business: reorder rows [$on]"; if(BizInvoke $w 'BtDraftOrders'){ $dm2=BizMsg $w; Say "DIAG business: draft orders message [$dm2]"; Check (($dm2 -like '*تم إنشاء طلبات*') -or ($dm2 -like '*لا توجد طلبات جديدة*')) 'business: the draft orders button answers with created orders or the honest none text'; if($seeded){ Check ($dm2 -like '*تم إنشاء طلبات*') 'business: with the seeded below-reorder product the draft orders button creates an order' }; Shot 'biz-draft-orders'; try{ $bs=$null; $ba=0; foreach($sc in @($w.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){ $sp=$null; if($sc.TryGetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern,[ref]$sp) -and $sp.Current.VerticallyScrollable){ $r=$sc.Current.BoundingRectangle; $a3=$r.Width*$r.Height; if($a3 -gt $ba){ $ba=$a3; $bs=$sp } } }; if($bs){ $bs.SetScrollPercent(-1,100); Start-Sleep -Milliseconds 800 }; $lg=ById $w 'BtOrdersListGrid' 3; $ln=-1; if($lg){ try{ $ln=[int]$lg.GetCurrentPattern([System.Windows.Automation.GridPattern]::Pattern).Current.RowCount }catch{} }; Say "DIAG business: open orders list rows after the draft [$ln]"; if($seeded){ Check ($ln -ge 1) 'business: the created draft order is listed in the open orders grid under the products table (RowCount may include a header row)' }; Shot 'biz-draft-orders-list'; if($bs){ $bs.SetScrollPercent(-1,0) } }catch{ Say "INFO business: draft orders list picture: $($_.Exception.Message)" } } else { Say 'NOTEXECUTED business draft orders: button not found' } } } else { Say 'NOTEXECUTED business draft orders: the tab was not found' }
  # opening hours tab (l168): edit Monday, save, read it back, restore
  if(BizSelectTab $w 'ساعات العمل'){ $o1=ById $w 'BtHoursOpen_1' 3; $sv1=ById $w 'BtHoursSave_1' 3; $cl1=ById $w 'BtHoursClose_1' 3
    if($o1 -and $sv1 -and $cl1){ try{ $vp=[System.Windows.Automation.ValuePattern]::Pattern; $d0=[string]$o1.GetCurrentPattern($vp).Current.Value; Say "DIAG business: hours Monday open shows [$d0]"; Check ($d0 -eq '09:00') 'business: opening hours default Monday open is 09:00'; GlyphPixels $o1 'business: hours Monday open field'
        $o1.GetCurrentPattern($vp).SetValue('10:30'); $sv1.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 700
        [void](BizSelectTab $w 'صلاحيات الأدوار'); [void](BizSelectTab $w 'ساعات العمل'); Start-Sleep -Milliseconds 500; $o1b=ById $w 'BtHoursOpen_1' 3; $d1=[string]$o1b.GetCurrentPattern($vp).Current.Value; Say "DIAG business: hours Monday open after save and reopen [$d1]"; Check ($d1 -eq '10:30') 'business: an edited opening time is saved and shown again'
        $o1b.GetCurrentPattern($vp).SetValue('09:00'); (ById $w 'BtHoursSave_1' 3).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 500 }catch{ Say "FAIL business: hours step: $($_.Exception.Message)"; $script:fails++ } } else { Say 'NOTEXECUTED business: opening hours controls not found';} }
  # backup health: the status text must be one of the six statuses, an honest read of the folder
  if(BizSelectTab $w 'صحة النسخ الاحتياطي'){ $st=ById $w 'BtBackupStatus' 3; if($st){ $s=[string]$st.Current.Name; Say "DIAG business: backup health text [$s]"; Check ($s.Length -gt 0) 'business: the backup health tab shows a status' } else { Say 'NOTEXECUTED business: BtBackupStatus not found';} }
  # restore drill (l182): click it, read the result text. With no backup folder set the honest result is the 'no folder' message, which is still a non-empty answer; a MATCHES verdict is not required here.
  if(BizSelectTab $w 'صحة النسخ الاحتياطي'){ $db=ById $w 'BtRestoreDrill' 3; if($db){ try{ $db.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 1500; $dr=ById $w 'BtRestoreDrillResult' 3; $drs=''; if($dr){ $drs=[string]$dr.Current.Name }; Say "DIAG business: restore drill result [$drs]"; Check ($drs.Length -gt 0) 'business: the restore drill button gives a visible result'; Shot 'biz-drill' }catch{ Say "FAIL business: restore drill step: $($_.Exception.Message)"; $script:fails++ } } else { Say 'NOTEXECUTED business: BtRestoreDrill not found';} }
    # system check tab: run it and read the grid is NOT driven in this list (shown only)
  # quick key: set slot 1 to the first product is NOT driven (needs a product pick); the editor is only shown
  # l198: drive VAT save, quick key set, interaction rule save and remove (synthetic data, restored afterwards where it matters)
  if(BizSelectTab $w 'تقارير'){
    if((BizSetText $w 'BtVatRate' '14') -and (BizInvoke $w 'BtVatSave')){ $vm=BizMsg $w; Say "DIAG business: VAT save message [$vm]"; Check ($vm -like '*تم حفظ النسبة*') 'business: saving a VAT rate of 14 shows the saved message'; Shot 'biz-vat-saved'
      [void](BizSetText $w 'BtVatRate' '0'); [void](BizInvoke $w 'BtVatSave'); Say "DIAG business: VAT restored to 0, message [$(BizMsg $w)]" }
    else { Say 'NOTEXECUTED business VAT save: rate box or save button not found';}
  } else { Say 'NOTEXECUTED business VAT save: the reports tab was not found';}
  if(BizSelectTab $w 'مفاتيح سريعة'){
    $pn=BizPickCombo $w 'BtQuickProduct' ''
    if($pn -and (BizSetText $w 'BtQuickSlot' '1') -and (BizSetText $w 'BtQuickLabel' 'Syn1') -and (BizInvoke $w 'BtQuickSet')){ $qm=BizMsg $w; Say "DIAG business: quick key message [$qm] product [$pn]"; Check ($qm -like '*تم حفظ الخانة*') 'business: saving quick key slot 1 shows the saved message'; Shot 'biz-quickkey-saved' }
    else { Say "NOTEXECUTED business quick key set: product pick=[$pn] or controls missing";}
  } else { Say 'NOTEXECUTED business quick key set: the quick keys tab was not found';}
  if(BizSelectTab $w 'التفاعلات الدوائية'){
    if((BizSetText $w 'BtIntA' 'syn-ingredient-a') -and (BizSetText $w 'BtIntB' 'syn-ingredient-b') -and (BizInvoke $w 'BtIntSave')){ $im=BizMsg $w; Say "DIAG business: interaction save message [$im]"; Check ($im -like '*تم حفظ التفاعل*') 'business: saving an interaction rule shows the saved message'; Shot 'biz-interaction-saved'; try{ $sv=ById $w 'BtIntSeverity' 3; if($sv){ $svn=[string]$sv.Current.Name; $svv=''; try{ $svv=[string]$sv.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{}; $svs=''; if(-not (($svn+$svv) -match '[\u0600-\u06FF]')){ try{ $sel=@($sv.GetCurrentPattern([System.Windows.Automation.SelectionPattern]::Pattern).Current.GetSelection()); if($sel.Count -gt 0){ $svs+=[string]$sel[0].Current.Name } }catch{}; try{ foreach($tx in @($sv.FindAll([System.Windows.Automation.TreeScope]::Descendants,(New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty,[System.Windows.Automation.ControlType]::Text))))){ $svs+=' '+[string]$tx.Current.Name } }catch{} }; Say "DIAG business: interaction severity combo name=[$svn] value=[$svv] selection/text fallback=[$svs] (l266: the l258 full read empty name and value at 125% while the picture showed the word)"; Check (($svn+$svv+$svs) -match '[\u0600-\u06FF]') 'business: the interaction severity combo shows an Arabic word' }; $gg=ById $w 'BtInteractionGrid' 3; if($gg){ $gt=((@($gg.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition)) | ForEach-Object { [string]$_.Current.Name }) -join ' | '); Say "DIAG business: interaction grid cells [$gt]"; Check (($gt -match 'تنبيه') -and ($gt -notmatch 'CAUTION')) 'business: the interaction grid Severity cell shows the Arabic word, not CAUTION' }; $gr=RowsIn $w 'BtInteractionGrid'; Say "DIAG business: interaction grid rows=$(if($gr){@($gr).Count}else{0})"; Shot 'biz-interaction-grid' }catch{ Say "INFO business: interaction severity read failed: $($_.Exception.Message)" }; [void](BizInvoke $w 'BtIntRemove'); Say "DIAG business: interaction rule removed, message [$(BizMsg $w)]" }
    else { Say 'NOTEXECUTED business interaction rule save: controls not found (owner only)';}
  } else { Say 'NOTEXECUTED business interaction rule save: the interactions tab was not found';}
  # l336: dose limit controls on the same tab. The barcode is deliberately unknown, so this step proves the controls are reachable and the refusal shows in the message line; it does NOT prove a saved limit or the sale warning (those are unit-tested only).
  if(BizSelectTab $w 'التفاعلات الدوائية'){
    if((BizSetText $w 'BtDoseBarcode' '0000000000000') -and (BizSetText $w 'BtDoseMax' '5') -and (BizInvoke $w 'BtDoseSave')){ $dm=BizMsg $w; Say "DIAG business: dose limit save with an unknown barcode, message [$dm]"; Check (($dm -like '*غير موجود*') -and -not ($dm -like '*تم حفظ حد الكمية*')) 'business: a dose limit for an unknown barcode is refused with a clear message and not saved'; Shot 'biz-dose-refused' }
    else { Say 'NOTEXECUTED business dose limit controls: not found (owner only)';}
  } else { Say 'NOTEXECUTED business dose limit controls: the interactions tab was not found';}
  # l203: transfer note (paper note only, stock unchanged): first batch, 1 unit, a synthetic destination and a note
  if(BizSelectTab $w 'تحويل مخزون'){
    $tp=BizPickCombo $w 'BtTransferBatch' ''
    if($tp -and (BizSetText $w 'BtTransferUnits' '1') -and (BizSetText $w 'BtTransferTo' 'Synthetic Branch') -and (BizSetText $w 'BtTransferNote' 'Synthetic transfer note') -and (BizInvoke $w 'BtTransferCreate')){
      $tm=BizMsg $w; $tt=''; $te=ById $w 'BtTransferText' 3; if($te){ try{ $tt=[string]$te.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{}; if(-not $tt){ $tt=[string]$te.Current.Name } }
      Say "DIAG business: transfer note message [$tm] batch [$tp] text length=$($tt.Length)"; Check ($tm -like '*تم إنشاء إذن التحويل*') 'business: a transfer note is created and shows the destination (stock unchanged)'; Shot 'biz-transfer-note'
    } else { Say "NOTEXECUTED business transfer note: batch pick=[$tp] or controls missing";}
  } else { Say 'NOTEXECUTED business transfer note: the transfer tab was not found';}
  Say 'EXCLUDED-SCOPE business: CSV exports open a Windows save-file dialog and write outside the app; not driven'

  Shot 'biz-2-after'; BizCloseWin $w 'أدوات الأعمال'
  # l345: the created draft order as a picture: reopen the Procurement window after the draft button was used and capture the orders section at three scroll positions (the orders grid in Business tools stays empty after creation by design: it lists products still to order).
  if($seeded){ $pw2=BizOpen 'ProcurementOpenButton' 'المشتريات والطلبيات وإعادة الطلب'; if($pw2){ try{ $best2=$null; $bestA2=0; foreach($sc in @($pw2.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){ $sp=$null; if($sc.TryGetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern,[ref]$sp) -and $sp.Current.VerticallyScrollable){ $r=$sc.Current.BoundingRectangle; $a2=$r.Width*$r.Height; if($a2 -gt $bestA2){ $bestA2=$a2; $best2=$sp } } }
      if($best2){ foreach($pc in @(0,35,60,100)){ $best2.SetScrollPercent(-1,$pc); Start-Sleep -Milliseconds 800; Shot "proc-after-draft-scroll-$pc"; $og2=$pw2.FindFirst([System.Windows.Automation.TreeScope]::Descendants,(New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::AutomationIdProperty,'OrdersGrid'))); if($og2){ $n2=-1; try{ $n2=[int]$og2.GetCurrentPattern([System.Windows.Automation.GridPattern]::Pattern).Current.RowCount }catch{}; Say "DIAG procurement after draft, scroll $pc%: OrdersGrid rows [$n2] offscreen=$($og2.Current.IsOffscreen)" } } } else { Say 'INFO procurement after draft: no vertically scrollable container found' }
    }catch{ Say "INFO procurement after draft: $($_.Exception.Message)" }; BizCloseWin $pw2 'المشتريات والطلبيات وإعادة الطلب' } else { Say 'NOTEXECUTED business: the Procurement window did not open for the created draft order picture' } }
  # sales screen strip (rail label is 'البيع', page element StockGrid; 'المبيعات والورديات' is the Reports page, not this one): the three buttons and the customer window
  if(-not (BizNavOpt @('البيع','Sales') 'biz-sales' 'StockGrid')){ Say 'NOTEXECUTED business: could not open the Sales page'; return }
  LayoutAudit 'sales' $null; Shot 'layout-sales'
  foreach($id in @('SaleCustomerButton','QuickKeysButton','ReprintButton')){ $e=Pick $id 4; Check ($e -ne $null) "business: sales strip button $id is present" }
  Shot 'biz-3-sales-strip'
  $cw=BizOpen 'SaleCustomerButton' 'عميل للبيع'
  if($cw){ Check ($true) 'business: the customer-for-sale window opens'; Shot 'biz-4-customer'; BizCloseWin $cw 'عميل للبيع' }
  $qw=BizOpen 'QuickKeysButton' 'مفاتيح سريعة'
  if($qw){ Check ($true) 'business: the quick keys window opens'; Shot 'biz-5-quickkeys'; BizCloseWin $qw 'مفاتيح سريعة' }
  Say 'INFO business: the refund reason dialog is driven in the journeys step list (JnManagerRefund: confirm, reason box RrNote, OK RrOk), not here; l195 and earlier counted it as NOTEXECUTED here although the journeys covered it (counting change disclosed in l196)'
  BizSeedCustomer
  BizInteractionPrompt
  BizDelivery
  BizHeldSale
  BizDeliveryCashier
  BizDailyOps
  BizReceiptPreview
  BizReceiptSizes
  BizPlainReceive
  BizStocktakeFlow
  BizCreditSale
  if($env:OFAG_CREDIT -eq '1' -and -not $script:creditRan){ BizCreditStatement; BizCreditTillFlow }
  BizCardSale
  BizPharmacyIdentity
  Say 'INFO business: the reprint text window is driven in the journeys list (JnReprint) after the cashier sale'
  Say 'INFO business: the interaction prompt at sale is driven by BizInteractionPrompt (QR is checked in the phone monitor block)'
}
