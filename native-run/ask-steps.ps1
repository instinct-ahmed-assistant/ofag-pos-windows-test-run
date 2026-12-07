function CropGridShot($gridId,$name){ try{ $ge=Pick $gridId 4; if(-not $ge){ Say "INFO crop ${name}: grid $gridId not found"; return }; $r=$ge.Current.BoundingRectangle; $vs=[System.Windows.Forms.SystemInformation]::VirtualScreen; $x=[int][math]::Max($vs.Left,$r.X-6); $y=[int][math]::Max($vs.Top,$r.Y-6); $w=[int][math]::Min($vs.Right-$x,$r.Width+12); $h=[int][math]::Min($vs.Bottom-$y,$r.Height+12); if($w -lt 20 -or $h -lt 20){ Say "INFO crop ${name}: grid rect too small ($w x $h)"; return }; $bmp=New-Object System.Drawing.Bitmap $w,$h; $g=[System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($x,$y,0,0,$bmp.Size); $bmp.Save((Join-Path $OutDir ($name+'.png')),[System.Drawing.Imaging.ImageFormat]::Png); Say "SCREENSHOT $name.png (crop of $gridId UIA rect $w x $h; UIA bounds locate the crop, the picture decides)" }catch{ Say "WARN crop $name failed: $($_.Exception.Message)" } }
# l208: the "Ask the program" screen (fixed questions, no model). Owner pass. Optional: nothing here Halts the run.
function AskText($w,$id){ $e=ById $w $id 3; if($e){ return [string]$e.Current.Name } else { return '' } }
function AskHeaders($w){ $g=ById $w 'AskGrid' 3; if(-not $g){ return @() }; try{ return @($g.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::HeaderItem))) | ForEach-Object { [string]$_.Current.Name } | Where-Object { $_ }) }catch{ return @() } }
function AskOne($w,$q,$expect,$shot){
  $in=ById $w 'AskInput' 4; if(-not $in){ Say "NOTEXECUTED ask: input not found for [$q]"; return }
  try{ $in.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($q) }catch{ Say "NOTEXECUTED ask: could not type [$q]: $($_.Exception.Message)"; return }
  $go=ById $w 'AskGo' 4; if(-not $go){ Say 'NOTEXECUTED ask: AskGo not found'; return }
  try{ $go.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "NOTEXECUTED ask: AskGo invoke failed: $($_.Exception.Message)"; return }
  Start-Sleep -Milliseconds 1200
  try{ [void][M.U]::SetCursorPos(5,5); Start-Sleep -Milliseconds 700 }catch{}  # l211: move the mouse off every control so no tooltip is open in the screenshot
  $n=AskText $w 'AskNote'; $hd=@(AskHeaders $w); $rows=@(RowsIn $w 'AskGrid'); $rc=$(if($rows){ @($rows).Count }else{ 0 })
  Say "DIAG ask: q=[$q] note=[$($n -replace '\s+',' ')] headers=[$($hd -join ' | ')] rows=$rc"
  $script:askRole=$(if($script:askRole){$script:askRole}else{"owner"}); Check ($n -like "*$expect*") "ask: [$q] shows [$expect]"
  $latin=@($hd | Where-Object { $_ -match '^[A-Za-z][A-Za-z ]*$' })
  Check ($latin.Count -eq 0) "ask: [$q] has no English-only column header ([$($latin -join ',')])"
  Shot $shot
}
function AskOpen($role='owner'){
  # l212: the cashier has no Products page; the Ask button is also on the Sales page (AskSalesButton). Owner/manager/inventory use the Products page overlay (AskButton).
  if($role -eq 'cashier'){ if(-not (NavTo @('البيع','Sales') 'ask-nav-sales' 'StockGrid')){ Say 'NOTEXECUTED ask: cashier could not open the Sales page'; return $null }; $bid='AskSalesButton' }
  else { if(-not (NavTo @('الأصناف والمشتريات','Products & Purchasing') 'ask-nav' 'InvSearchBox')){ Say 'NOTEXECUTED ask: could not open the Products page'; return $null }; $bid='AskSalesButton'; Say 'INFO ask: l239+ the Ask button AskSalesButton sits in the always-visible top strip; it is used for every role. The in-page AskButton inside the More expander is NOT exercised here.' }
  if($role -eq 'cashier'){ AskSalesView 'cashier' $false }
  $b=Pick $bid 5; if(-not $b){ Say "NOTEXECUTED ask: $bid not found"; return $null }
  try{ $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL ask: invoke AskButton: $($_.Exception.Message)"; $script:fails++; return $null }
  Start-Sleep 2; $w=WinByTitle 'اسأل البرنامج (أسئلة جاهزة، للقراءة فقط)' 10
  if(-not $w){ Say 'FAIL ask: the Ask window did not open'; $script:fails++; return $null }
  return $w
}
# l215: the Sales page Ask button must be inside the window and screen WITHOUT scrolling (UIA bounds are a check only; the screenshot is the proof). Role-visible for owner/manager/inventory/cashier.
function AskSalesView($role,$nav=$true,$tag=''){
  try{
    [void](BringFg)
    if($nav){ if(-not (NavTo @('البيع','Sales') "ask-view-$role" 'StockGrid')){ Say "NOTEXECUTED ask: $role could not open the Sales page for the button view"; return } }
    [void][M.U]::SetCursorPos(5,5); Start-Sleep -Milliseconds 500
    # l233b: the l228 cashier measure was taken with the sell page scrolled down (button 150 px above the window top). Scroll every vertically scrolled container in the window back to the top before measuring.
    try{ $ssv=ById $main 'SalesScroll' 2; if($ssv){ $o2=$null; if($ssv.TryGetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern,[ref]$o2)){ $o2=[System.Windows.Automation.ScrollPattern]$o2; Say "INFO ask: SalesScroll vertical percent before=$([math]::Round($o2.Current.VerticalScrollPercent,1))"; $o2.SetScrollPercent([System.Windows.Automation.ScrollPattern]::NoScroll,0); Start-Sleep -Milliseconds 500; Say "INFO ask: SalesScroll vertical percent after=$([math]::Round($o2.Current.VerticalScrollPercent,1))" } else { Say 'INFO ask: SalesScroll has no ScrollPattern' } } else { Say 'INFO ask: SalesScroll not found by id' } }catch{ Say "INFO ask: SalesScroll scroll failed: $($_.Exception.Message)" }
    try{ $sp=[System.Windows.Automation.ScrollPattern]::Pattern; $nsc=0; foreach($el in @($main.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){ try{ $o=$null; if($el.TryGetCurrentPattern($sp,[ref]$o)){ $o=[System.Windows.Automation.ScrollPattern]$o; if($o.Current.VerticallyScrollable -and $o.Current.VerticalScrollPercent -gt 0){ $o.SetScrollPercent([System.Windows.Automation.ScrollPattern]::NoScroll,0); $nsc++ } } }catch{} }; Say "INFO ask: scrolled $nsc container(s) to the top before measuring the Ask button"; Start-Sleep -Milliseconds 600 }catch{ Say "INFO ask: scroll-to-top failed: $($_.Exception.Message)" }
    $ab=ById $main 'AskSalesButton' 4
    if(-not $ab){
      # l238: UI Automation stale: measure from the in-app state (scroll to the top with the real mouse wheel first). Logged as in-app state, not UIA.
      $s0=StateCtl 'AskSalesButton'; if($s0 -and $s0.C.visible){ for($w=0;$w -lt 6;$w++){ $s1=StateCtl 'AskSalesButton'; if($s1.C.screen[1] -ge ($s1.O[1]+2) -and $s1.C.screen[1] -le ($s1.O[1]+$s1.O[3]-40)){ break }; StateWheel @($s1.O) 400 }
        $s2=StateCtl 'AskSalesButton'; $rr=@($s2.C.screen); $oo=@($s2.O); $in2=($rr[2] -gt 0) -and ($rr[0] -ge $oo[0]) -and (($rr[0]+$rr[2]) -le ($oo[0]+$oo[2])) -and ($rr[1] -ge $oo[1]) -and (($rr[1]+$rr[3]) -le ($oo[1]+$oo[3]))
        Say "BOUNDS ask-sales-button (in-app state, UIA stale) $role$tag x=$($rr[0]) y=$($rr[1]) w=$($rr[2]) h=$($rr[3]) window=$($oo -join ',')"
        Check $in2 "ask: $role AskSalesButton is inside the window without scrolling$tag (in-app state rectangle, not UIA; the screenshot decides)"; Shot "ask-$role-0-sales-button$tag"; return }
      Say "FAIL ask: AskSalesButton not found on the Sales page for $role$tag"; $script:fails++; Shot "ask-$role-0-sales-button$tag"; return }
    $r=$ab.Current.BoundingRectangle; $mw=$main.Current.BoundingRectangle; $sc=[System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $inside=($r.Width -gt 0) -and ($r.Height -gt 0) -and ($r.Left -ge $mw.Left) -and ($r.Right -le $mw.Right) -and ($r.Top -ge $mw.Top) -and ($r.Bottom -le $mw.Bottom) -and ($r.Left -ge $sc.Left) -and ($r.Right -le $sc.Right) -and ($r.Top -ge $sc.Top) -and ($r.Bottom -le $sc.Bottom)
    Say "BOUNDS ask-sales-button $role$tag x=$((SafeI $r.X)) y=$((SafeI $r.Y)) w=$((SafeI $r.Width)) h=$((SafeI $r.Height)) window=$((SafeI $mw.X)),$((SafeI $mw.Y)),$((SafeI $mw.Width)),$((SafeI $mw.Height)) offscreen=$($ab.Current.IsOffscreen)"
    Check ($inside -and -not $ab.Current.IsOffscreen) "ask: $role AskSalesButton is inside the window and screen without scrolling$tag (UIA bounds; the screenshot decides)"
    Shot "ask-$role-0-sales-button$tag"
  }catch{ Say "INFO ask: sales-button view failed for ${role}: $($_.Exception.Message)" }
}
# l215: small window pass (owner). Resizes with TransformPattern, checks the button and takes screenshots, restores the size. DPI scaling is NOT changed by this driver (needs a Windows display setting + sign-out).
function AskSmallWindow(){
  try{
    $tp=$main.GetCurrentPattern([System.Windows.Automation.TransformPattern]::Pattern); $wp=$main.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern)
    $r0=$main.Current.BoundingRectangle; Say "INFO small: window before x=$((SafeI $r0.X)) y=$((SafeI $r0.Y)) w=$((SafeI $r0.Width)) h=$((SafeI $r0.Height))"
    try{ $wp.SetWindowVisualState([System.Windows.Automation.WindowVisualState]::Normal); Start-Sleep -Milliseconds 600 }catch{}
    foreach($sz in @(@(1100,680),@(900,600))){
      if(-not $tp.Current.CanResize){ Say 'NOTEXECUTED small: the window cannot be resized by UIA'; return }
      $tp.Resize($sz[0],$sz[1]); Start-Sleep -Milliseconds 900
      $r=$main.Current.BoundingRectangle; Say "INFO small: window now w=$((SafeI $r.Width)) h=$((SafeI $r.Height)) (asked $($sz[0])x$($sz[1]))"
      AskSalesView 'owner' $true "-small-$($sz[0])"
      Shot "small-$($sz[0])-landing-check"
    }
    try{ $tp.Resize($r0.Width,$r0.Height); Start-Sleep -Milliseconds 600; $wp.SetWindowVisualState([System.Windows.Automation.WindowVisualState]::Maximized) }catch{}
  }catch{ Say "NOTEXECUTED small: small-window pass failed: $($_.Exception.Message)" }
  Say 'EXCLUDED-SCOPE small: this driver does not change the display scale; scaled runs are the dpi job in the workflow (dpi-set.ps1), where the log shows the DPI readback'
}
function AskClose($w){
  try{ $w.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{ Say "INFO ask: window close failed: $($_.Exception.Message)" }
  Check (WinGone 'اسأل البرنامج (أسئلة جاهزة، للقراءة فقط)' 8) 'ask: the window closes'
}
# l211: grid hidden when there are no rows (did-you-mean, needs-period): the grid element must not be listed with rows or be visible
function AskGridHidden($w,$tag){ $g=ById $w 'AskGrid' 2; $off=$true; if($g){ try{ $off=[bool]$g.Current.IsOffscreen }catch{} }; Say "DIAG ask: [$tag] AskGrid present=$([bool]$g) offscreen=$off"; Check ((-not $g) -or $off) "ask: [$tag] shows no empty table frame" }
function AskSteps(){
  # l428 (Main, 12:23): the block asserts a clean screen before it starts, and fails by name saying which dialog is open.
  if(-not (BlockClean 'ask')){ Say 'NOTEXECUTED ask: the block did not start, because the screen was not clean (see the FAIL above)'; return }
  Say 'INFO ask: optional step list starts (l211)'
  $script:askRole='owner'
  $w=AskOpen; if(-not $w){ return }
  Check ($true) 'ask: the window opens'; Shot 'ask-0-open'
  AskOne $w 'مبيعات اليوم' 'ملخص المبيعات' 'ask-1-sales-today'
  AskOne $w 'النواقص' 'النواقص' 'ask-2-low-stock'
  AskOne $w 'محتاج اطلب ايه' 'اقتراح إعادة الطلب' 'ask-3-reorder'
  AskOne $w 'ينتهي خلال 30 يوم' 'ينتهي خلال عدد أيام' 'ask-4-expiring'
  AskOne $w 'مبيعات الكاشير اليوم' 'مبيعات كل كاشير' 'ask-5-cashier'
  AskOne $w 'نقدي ولا اجل النهارده' 'نقدي وآجل' 'ask-6-payment'
  AskOne $w 'ربح كل صنف هذا الشهر' 'الربح لكل صنف' 'ask-7-profit'
  AskOne $w 'مبيعت اليوم' 'هل تقصد' 'ask-8-did-you-mean'; AskGridHidden $w 'did-you-mean'
  AskOne $w 'مبيعات الكاشير' 'أي فترة' 'ask-9-needs-period'; AskGridHidden $w 'needs-period'
  # record-request form
  $nm=ById $w 'AskLdName' 3; $un=ById $w 'AskLdUnits' 3; $rb=ById $w 'AskLdRecord' 3
  if($nm -and $un -and $rb){
    try{ $nm.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('Synthetic Unmet Item'); $un.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('2'); $rb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "INFO ask: record form failed: $($_.Exception.Message)" }
    Start-Sleep -Milliseconds 1200; try{ [void][M.U]::SetCursorPos(5,5); Start-Sleep -Milliseconds 500 }catch{}
    $rm=AskText $w 'AskMessage'; Say "DIAG ask: record message [$rm]"; Check ($rm -like '*تم تسجيل الطلب*') 'ask: recording an unmet request shows the saved message'; Shot 'ask-10-recorded'
  } else { Say 'NOTEXECUTED ask: record form controls not found';}
  AskClose $w
}
# l211: a non-owner role. Cashier may ask stock/expiry questions; owner-only reports must say "not allowed", never show numbers.
function AskRole($role){
  $h0=$script:halt
  try{ AskRoleInner $role }catch{ Say "FAIL ask: $role pass threw: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
  # l212: a halt raised inside this optional pass must not skip the later journeys (l211 run: 10 NOTEXECUTED). Cleared only when the process is alive and no dialog is open, as for the business list.
  if(-not $h0 -and $script:halt){ $w2=WinByTitle 'اسأل البرنامج (أسئلة جاهزة، للقراءة فقط)' 0; if($w2){ try{ $w2.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{} }; if((-not $p.HasExited) -and -not (FindModal)){ Say 'INFO ask: a halt raised inside the optional Ask pass was cleared (process alive, no modal); later journeys continue'; $script:halt=$false } }
}
function AskRoleInner($role){
  Say "INFO ask: $role pass"; $script:askRole=$role
  $w=AskOpen $role; if(-not $w){ return }
  AskOne $w 'ينتهي خلال 30 يوم' 'ينتهي خلال عدد أيام' "ask-$role-1-expiring"
  $in=ById $w 'AskInput' 3; $go=ById $w 'AskGo' 3
  if($in -and $go){
    try{ $in.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('ربح كل صنف اليوم'); $go.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{}
    Start-Sleep -Milliseconds 1200; try{ [void][M.U]::SetCursorPos(5,5); Start-Sleep -Milliseconds 500 }catch{}
    $n=AskText $w 'AskNote'; Say "DIAG ask: $role profit note [$($n -replace '\s+',' ')]"
    Check ($n -like '*غير مصرح*') "ask: $role asking profit by item is refused with the not-allowed message"; Check (($n -like '*لدورك*') -and ($n -notlike '*انتهت الجلسة*')) "ask: $role denial names the role and does not say the session ended"; AskGridHidden $w "$role-denied"; Shot "ask-$role-2-denied"
    # l218: Core refuses low stock and reorder for a cashier (FeatureTests prove it offline); check the screen says so too
    foreach($qq in @(@('النواقص','low'),@('محتاج اطلب ايه','reorder'))){
      try{ $in.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($qq[0]); $go.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{}
      Start-Sleep -Milliseconds 1200; try{ [void][M.U]::SetCursorPos(5,5); Start-Sleep -Milliseconds 500 }catch{}
      $n2=AskText $w 'AskNote'; Say "DIAG ask: $role $($qq[1]) note [$($n2 -replace '\s+',' ')]"
      if($role -eq 'inventory'){ Check (($n2 -notlike '*غير مصرح*')) "ask: inventory asking $($qq[1]) is NOT refused (Core allows Owner, Manager, Inventory)"; Shot "ask-$role-3-$($qq[1])" }
      if($role -eq 'cashier'){ Check (($n2 -like '*غير مصرح*') -and ($n2 -like '*لدورك*')) "ask: cashier asking $($qq[1]) is refused with the role message"; AskGridHidden $w "$role-$($qq[1])-denied"; Shot "ask-$role-3-$($qq[1])-denied" }
    }
  }
  AskClose $w
}
# l217: product picture. Picks a synthetic PNG for the first stock item through the item card (real file dialog), saves, then screenshots the Sales stock grid (thumbnail column), the card's first tab (picture) and the inventory grid.
# l243: close stray dialogs (l242: a file dialog stayed open after a failed SetValue and blocked every later step). Escape up to 4 times while a #32770 dialog of the process exists, then verify. Used on every early exit of the image step.
function CloseStrayDialogs($tag){ Win32CloseDialogs $tag }  # l244: Win32 only, no UIA
function ImageSteps(){
  Say 'INFO image: optional picture steps start (l217)'
  try{
    Add-Type -AssemblyName System.Drawing
    $png=Join-Path $OutDir 'synthetic-item.png'
    $bmp=New-Object System.Drawing.Bitmap 240,240; $g=[System.Drawing.Graphics]::FromImage($bmp); $g.Clear([System.Drawing.Color]::FromArgb(255,34,139,94)); $br=New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::White); $g.FillEllipse($br,50,50,140,140); $br2=New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255,200,40,40)); $g.FillRectangle($br2,100,80,40,80); $g.FillRectangle($br2,80,100,80,40); $g.Dispose(); $bmp.Save($png,[System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    Say "INFO image: synthetic picture written ($((Get-Item $png).Length) bytes)"
    if(-not (NavTo @('البيع','Sales') 'img-nav-sales' 'StockGrid')){ Say 'NOTEXECUTED image: could not open the Sales page'; return }
    [void](BringFg); $rows=@(Rows 'StockGrid'); Say "DIAG image: StockGrid rows=$($rows.Count)"
    Shot 'img-0-sales-before'
    if($rows.Count -eq 0){ Say 'NOTEXECUTED image: no stock row to select'; return }
    try{ $rows[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); Start-Sleep -Milliseconds 800 }catch{ Say "NOTEXECUTED image: could not select the first stock row: $($_.Exception.Message)"; return }
    $cb=@(ByName 'بطاقة الصنف المحدد' ([System.Windows.Automation.ControlType]::Button)); if($cb.Count -lt 1){ Say 'NOTEXECUTED image: the selected-item card button was not found'; return }
    try{ $cb[0].GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL image: card button invoke: $($_.Exception.Message)"; $script:fails++; return }
    Start-Sleep -Milliseconds 800; $cw=FindWinStarts 'بطاقة الصنف |' 12
    if(-not $cw){ $wn=@(TopWins $p.Id | ForEach-Object { [string]$_.Current.Name }); Say "DIAG image: top-level window names after the card button was invoked: [$($wn -join ' | ')]"; Shot 'img-0-card-not-open'; Say 'NOTEXECUTED image: the product card window did not open'; return }
    Shot 'img-1-card-before'
    $tab=$null; foreach($t in @($cw.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::TabItem))))){ if([string]$t.Current.Name -like '*تحرير*'){ $tab=$t } }
    if(-not $tab){ Say 'NOTEXECUTED image: edit tab not found'; try{ $cw.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{}; return }
    try{ $tab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); Start-Sleep -Milliseconds 800 }catch{ Say "INFO image: edit tab select: $($_.Exception.Message)" }
    $pick=@(ByNameIn $cw 'اختيار صورة محلية PNG أو JPEG'); if($pick.Count -lt 1){ Say 'NOTEXECUTED image: the pick-picture button was not found'; try{ $cw.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{}; return }
    try{ $pick[0].GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL image: pick button invoke: $($_.Exception.Message)"; $script:fails++; return }
    # l244: the app skips the native file dialog when POS_TEST_PICK_IMAGE names the synthetic file (set at launch). No typing into a native dialog. If a dialog still appears (hook not active) it is closed with Win32 and the step is NOTEXECUTED.
    Start-Sleep 2
    if(@(Win32Dialogs).Count -gt 0){ Say "NOTEXECUTED image: a native file dialog appeared although the test hook was set; closing it with Win32 (no UIA)"; Win32CloseDialogs 'image-dialog'; try{ $cw.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{}; return }
    Shot 'img-2-after-pick'
    $sv=@(ByNameIn $cw 'حفظ البطاقة محليًا'); if($sv.Count -lt 1){ $sv=@(ByNameIn $cw 'حفظ البطاقة محلي') }
    if($sv.Count -lt 1){ foreach($bt in @($cw.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button))))){ if([string]$bt.Current.Name -like 'حفظ البطاقة*'){ $sv=@($bt) } } }
    if($sv.Count -lt 1){ Say 'NOTEXECUTED image: save-card button not found'; return }
    try{ $sv[0].GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL image: save invoke: $($_.Exception.Message)"; $script:fails++; return }
    Start-Sleep 2
    $mm=FindModal; if($mm){ Shot 'img-3-saved-message'; $ok=$null; foreach($bt in @($mm.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button))))){ if(-not $ok){ $ok=$bt } }; if($ok){ try{ $ok.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{} }; Start-Sleep 2 }
    $still=$null; foreach($w in (TopWins $p.Id)){ if(([string]$w.Current.Name).StartsWith('بطاقة الصنف |')){ $still=$w } }
    Check (-not $still) 'image: the product card closed after saving the picture'
    if($still){ try{ $still.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{}; Start-Sleep 1 }
    [void](BringFg); [void][M.U]::SetCursorPos(5,5); Start-Sleep -Milliseconds 800
    $hdr=@($main.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,'صورة')))).Count
    Say "DIAG image: elements named 'صورة' in the main window=$hdr"
    $sp0=StateCmd 'seedpic' 'x'; Say "DIAG image: in-app synthetic picture seed result [$sp0] (normal profile save; the screenshots decide)"
    try{ $sg=Pick 'StockGrid' 4; if($sg){ [void](EnsureGridVisible $sg 'img-sales-stock') } }catch{}
    Start-Sleep -Milliseconds 1500; $thm=StateRead; for($tk=0;$tk -lt 6;$tk++){ if($thm -and $thm.PSObject.Properties['thumbs'] -and $thm.thumbs.PSObject.Properties['StockGrid_drawn'] -and [int]$thm.thumbs.StockGrid_drawn -ge 1){ break }; [void](StateCmd 'gridtop' 'StockGrid'); Start-Sleep -Milliseconds 1200; $thm=StateRead }; if($thm -and $thm.PSObject.Properties['thumbs']){ Say "DIAG image: in-app picture state after saving: $($thm.thumbs | ConvertTo-Json -Compress)"; Check ([int]$thm.thumbs.mapped -ge 1) 'image: the app has at least one saved product picture mapped (in-app state, not pixels)'; if($thm.thumbs.PSObject.Properties['StockGrid_drawn']){ $gpx=-9; if($thm.thumbs.PSObject.Properties['StockGrid_green_px']){ $gpx=[int]$thm.thumbs.StockGrid_green_px }; Say "DIAG image: sale-page stock table drawn Image elements=$($thm.thumbs.StockGrid_drawn), picture-colour pixels in an in-app render of the table=$gpx (-1 no size, -2 render error, -9 not reported)"; Check (([int]$thm.thumbs.StockGrid_drawn -ge 1) -or ($gpx -ge 100)) 'image: the sale-page stock table draws a picture (in-app: drawn Image elements or picture-colour pixels in a render of the table; the screenshot img-4 decides)' } }
    Shot 'img-4-sales-after'
    if(NavTo @('الأصناف والمشتريات','Products & Purchasing') 'img-nav-inv' 'InvSearchBox'){ [void][M.U]::SetCursorPos(5,5); Start-Sleep -Milliseconds 600; [void](StateCmd 'gridtop' 'ProductGrid'); [void](StateCmd 'gridtop' 'StockGrid'); Start-Sleep -Milliseconds 800; try{ $pg=Pick 'ProductGrid' 4; if($pg){ [void](EnsureGridVisible $pg 'img-products') } }catch{}; try{ [void](StateCmd 'selectrow' 'ProductGrid=Synthetic Edge G'); [void](StateCmd 'gridtop' 'ProductGrid'); [void](StateCmd 'gridtop' 'StockGrid'); Start-Sleep -Milliseconds 800; for($k=0;$k -lt 6;$k++){ $pg=Pick 'ProductGrid' 3; if($pg){ $gv=GridVis $pg; if($gv.ok){ break } }; [void](EnsureGridVisible $pg 'img-products-retry') } }catch{}; Start-Sleep -Milliseconds 1500; $ts2=StateRead; if($ts2 -and $ts2.PSObject.Properties['thumbs'] -and $ts2.thumbs.PSObject.Properties['ProductGrid_drawn']){ Say "DIAG image: product table pictures drawn=$($ts2.thumbs.ProductGrid_drawn)"; Check ([int]$ts2.thumbs.ProductGrid_drawn -ge 1) 'image: the products table draws a picture (in-app count; the screenshot img-5 decides)' }; Shot 'img-5-inventory-after'; CropGridShot 'ProductGrid' 'img-5b-products-table-crop' } else { Say 'NOTEXECUTED image: could not open the Products page for the inventory screenshot' }
    Say 'INFO image: screenshots img-1 (card before), img-2 (file dialog), img-4 (Sales grid with thumbnail column), img-5 (inventory grid) must be read by a person; nothing here proves the picture is drawn'
  }catch{ Say "FAIL image: pass threw: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
}
