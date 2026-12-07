# l321 step list for per-person permissions, the staff accounts window and the forced first password. Dot-sourced by trial-l118-fresh.ps1 after the roles block (default on; env OFAG_STAFF=0 turns it off). Uses the driver's helpers. Synthetic accounts and passwords only; passwords are never logged.
function StVal($w,$id,$text){ $e=ById $w $id 5; if(-not $e){ return $false }; try{ $e.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($text); return $true }catch{ Say "INFO staff: set $id failed: $($_.Exception.Message)"; return $false } }
function StClick($w,$id){ $e=ById $w $id 5; if(-not $e){ Say "INFO staff: $id not found"; return $false }; try{ $e.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 1200; return $true }catch{ Say "INFO staff: invoke $id failed: $($_.Exception.Message)"; return $false } }
function StText($w,$id){ $e=ById $w $id 3; if($e){ return [string]$e.Current.Name } else { return '(missing)' } }
function StFg($w){ try{ [void][M.W]::SetForegroundWindow([System.IntPtr]([int]$w.Current.NativeWindowHandle)) }catch{}; Start-Sleep -Milliseconds 500; return (FgOurs) }
function StTypePw($w,$id,$text){ $e=ById $w $id 5; if(-not $e){ return $false }; [void](StFg $w); try{ $e.SetFocus() }catch{}; Start-Sleep -Milliseconds 400
  [System.Windows.Forms.SendKeys]::SendWait('^a'); Start-Sleep -Milliseconds 100; [System.Windows.Forms.SendKeys]::SendWait('{BACKSPACE}'); Start-Sleep -Milliseconds 150
  $tr=TypeSecret $text { FgOurs } { param($k) [System.Windows.Forms.SendKeys]::SendWait($k) }; return [bool]$tr.ok }
function StCombo($w,$id,$idx){ $c=ById $w $id 5; if(-not $c){ return $false }
  try{ $c.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Expand(); Start-Sleep -Milliseconds 600
    $items=@($c.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::ListItem))))
    if($items.Count -le $idx){ Say "INFO staff: combo $id has $($items.Count) items, wanted index $idx"; try{ $c.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Collapse() }catch{}; return $false }
    $items[$idx].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); Start-Sleep -Milliseconds 500
    try{ $c.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Collapse() }catch{}; Start-Sleep -Milliseconds 300; return $true
  }catch{ Say "INFO staff: combo $id failed: $($_.Exception.Message)"; return $false } }
function StRow($w,$user){ $g=ById $w 'StaffGrid' 5; if(-not $g){ return @() }
  foreach($r in @($g.FindAll($TS::Children,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem))))){ $cells=@(CellNames $r); if($cells -contains $user){ return @{ row=$r; cells=$cells } } }
  return @() }
function StPick($w,$user){ $r=StRow $w $user; if(-not $r.row){ return $false }; try{ $r.row.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); Start-Sleep -Milliseconds 1200; return $true }catch{ Say "INFO staff: pick $user failed: $($_.Exception.Message)"; return $false } }
function StForced(){ return (WinByTitle 'كلمة المرور المؤقتة' 6) }
function StLoginTry($user,$pw,$tag){
  $u=ById $main 'LoginUsername' 15; $pb=ById $main 'LoginPassword' 5; $lb=ById $main 'LoginButton' 5
  if(-not ($u -and $pb -and $lb)){ Say "INFO staff: $tag login ids not found"; return 'noids' }
  [void](BringFg); try{ $u.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($user) }catch{}
  $pb.SetFocus(); Start-Sleep -Milliseconds 400; [System.Windows.Forms.SendKeys]::SendWait('^a'); Start-Sleep -Milliseconds 100; [System.Windows.Forms.SendKeys]::SendWait('{BACKSPACE}'); Start-Sleep -Milliseconds 150
  $tr=TypeSecret $pw { FgOurs } { param($k) [System.Windows.Forms.SendKeys]::SendWait($k) }
  if(-not $tr.ok){ Say "INFO staff: $tag typing incomplete $($tr.typed)/$($tr.expected)"; return 'typing' }
  try{ $lb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ return 'noinvoke' }
  Start-Sleep 3
  $fw=StForced; if($fw){ return 'forced' }
  $md=FindModal; if($md){ Shot "dlg-staff-$tag-rejected"; try{ $md.SetFocus() }catch{}; Start-Sleep -Milliseconds 400; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep -Milliseconds 800; return 'rejected' }
  $t=ById $main 'Tabs' 8; if($t -and -not $t.Current.IsOffscreen){ return 'tabs' }
  Shot "dlg-staff-$tag-unknown"; try{ $names=@(TopWins $p.Id | ForEach-Object { "[$($_.Current.Name)|$($_.Current.ClassName)]" }); Say "DIAG staff: $tag state unknown; top-level windows of the app: $($names -join ' ')" }catch{ Say "INFO staff: window dump failed: $($_.Exception.Message)" }
  try{ DumpLockLog "staff-$tag-unknown" }catch{}
  return 'unknown' }
function StChangeForced($newPw,$tag){
  $fw=StForced; if(-not $fw){ return $false }
  if(-not (StTypePw $fw 'PwNew' $newPw)){ return $false }
  if(-not (StTypePw $fw 'PwConfirm' $newPw)){ return $false }
  Shot "staff-$tag-forced-filled"
  if(-not (StClick $fw 'PwSave')){ return $false }
  Start-Sleep 3
  $t=ById $main 'Tabs' 10; return [bool]($t -and -not $t.Current.IsOffscreen) }
function StProbe($tag){ $r=StateCmd 'permprobe' 'x'; Say "INFO staff: $tag in-app probe [$r]"; return [string]$r }
function StScreens($tag,$wantProcurement){
  $rail=@(RailItemsEnglish); $labels=@($rail | ForEach-Object { if($_.Label){ $_.Label } else { $_.Raw } }); Say "INFO staff: $tag rail has $($labels.Count) items: $($labels -join ' | ')"
  $hasPage=(@($labels | Where-Object { $_ -match 'Products|الأصناف والمشتريات' }).Count -ge 1)
  $ui=[string](StateCmd 'uistate' 'x'); Say "INFO staff: $tag in-app screen state [$ui]"
  $nav=NavTo @('الأصناف والمشتريات','Products & Purchasing') "staff-$tag-inv" 'InvSearchBox'
  $btn=ById $main 'ProcurementOpenButton' 2; if(-not $btn){ $btn=ExpandMoreQuiet 'ProcurementOpenButton' }
  Shot "staff-$tag-inventory-page"
  Check ($hasPage -and $nav) "staff: $tag has the Products and Purchasing page in the rail and can open it (rail $hasPage, opened $nav)"
  if($wantProcurement){
    Check ($btn -ne $null) "staff: $tag (personal purchasing GRANT) sees the Procurement button on that page (UI Automation)"
    Check ($ui -match 'procurement_button=Visible') "staff: $tag in-app state agrees: Procurement button Visible" }
  else {
    Check ($btn -eq $null) "staff: $tag (personal purchasing DENY) does not see the Procurement button on that page (UI Automation; absent from the tree)"
    Check ($ui -match 'procurement_button=Collapsed' -and $ui -match 'receive_button=Collapsed') "staff: $tag in-app state agrees: Procurement and Receive buttons Collapsed" } }
function StAreas($tag,$wantRefund,$wantPricing,$wantRep,$wantAlt=$true){
  $ui=[string](StateCmd 'uistate' 'x'); Say "INFO staff: $tag in-app screen state [$ui]"
  $rv=$(if($wantRefund){ 'Visible' } else { 'Collapsed' }); $pv=$(if($wantPricing){ 'Visible' } else { 'Collapsed' })
  Check ($ui -match "refund_button=$rv" -and $ui -match "area_refunds=$(if($wantRefund){'True'}else{'False'})") "staff: $tag in-app state: refund button $rv, refunds area $(if($wantRefund){'allowed'}else{'denied'})"
  Check ($ui -match "price_tiers_button=$pv" -and $ui -match "area_pricing=$(if($wantPricing){'True'}else{'False'})") "staff: $tag in-app state: price tiers button $pv, pricing area $(if($wantPricing){'allowed'}else{'denied'})"
  # l326: report, stock-report and controlled-register buttons follow the personal rules (in-app state; not UI Automation)
  $bv=$(if($wantRep){ 'Visible' } else { 'Collapsed' }); $bt=$(if($wantRep){'True'}else{'False'})
  Check ($ui -match "report_center_button=$bv" -and $ui -match "reports_window_button=$bv" -and $ui -match "area_reports=$bt") "staff: $tag in-app state: report center and reports buttons $bv, reports area $bt"
  Check ($ui -match "controlled_register_button=$bv" -and $ui -match "controlled_toggle_button=$bv" -and $ui -match "area_controlled=$bt") "staff: $tag in-app state: controlled register buttons $bv, controlled area $bt"
  Check ($ui -match "stock_rate_button=$bv" -and $ui -match "area_stock_reports=$bt") "staff: $tag in-app state: stock-rate button $bv, stock reports area $bt"
  $sx=$(if($wantRep){ 'Visible' } else { 'Collapsed' }); Check ($ui -match "sales_export_button=$sx") "staff: $tag in-app state: sales and shifts export button $sx (needs sales and cash)"
  $av=$(if($wantAlt){ 'Visible' } else { 'Collapsed' }); Check ($ui -match "alternatives_button=$av" -and $ui -match "area_alternatives=$(if($wantAlt){'True'}else{'False'})") "staff: $tag in-app state: alternatives button $av, alternatives area $(if($wantAlt){'allowed'}else{'denied'})"
  Check ($ui -match 'item_card_button=Visible') "staff: $tag in-app state: the item card button stays visible (items not denied)"
  [void](NavTo @('البيع','Sales') "staff-$tag-sales" 'StockGrid')
  $b=ById $main 'RefundButton' 2; Shot "staff-$tag-sales-page"
  if($wantRefund){ Say "INFO staff: $tag RefundButton found by UI Automation: $($b -ne $null) (in-app state is the check; the button can sit below the fold)" }
  else { Check ($b -eq $null) "staff: $tag (personal refunds DENY) does not see the full-refund button on the Sales page (UI Automation; absent from the tree)" }
  # l332: the Inventory page as a picture, and the denied buttons absent from the UI Automation tree (collapsed controls are not in the tree)
  if(NavTo @('الأصناف والمشتريات','Products & Purchasing') "staff-$tag-inv" 'InvSearchBox'){ Shot "staff-$tag-inventory-page"; StInvPictures "staff-$tag"; StMore $true  # l334: the action buttons are collapsed (absent from UIA) until InvMoreExpander is expanded, so the absence checks below only mean something while it is open
    foreach($bn in @('ReportCenterButton','ReportsWindowButton','StockRateButton','ControlledRegisterButton','ControlledToggleButton')){ $be=ById $main $bn 2
      if($wantRep){ Say "INFO staff: $tag $bn found by UI Automation: $($be -ne $null) (in-app state is the check; it can sit below the fold)" } else { Check ($be -eq $null) "staff: $tag (personal reports/controlled/stock-report denials) does not see $bn on the Inventory page (UI Automation; absent from the tree)" } }; StMore $false; StSidePanel $tag $wantAlt }
  else { Say "INFO staff: $tag could not open the Inventory page for the picture" } }
# l344: open the Inventory side panel (it starts collapsed and is absent from UIA), take a picture, and check the alternatives button against the item card button, which proves the panel is open. UIA presence only; the in-app state check in StAreas is the other evidence.
function StSidePanel($tag,$wantAlt){ try{ $tg=ById $main 'InvPanelToggleButton' 2; if(-not $tg){ Say "INFO staff: $tag InvPanelToggleButton not found for the side panel picture"; return }
    $ic=ById $main 'ItemCardButton' 2; $opened=$false; if(-not $ic){ $tg.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 1200; $opened=$true; $ic=ById $main 'ItemCardButton' 2 }
    if($ic){ $is=[string](StateCmd 'invside' 'x'); Say "INFO staff: $tag in-app invside [$is]"; Start-Sleep -Milliseconds 700; $ab=ById $main 'AlternativesButton' 2; Shot "staff-$tag-inventory-sidepanel"; if($wantAlt){ Check ($ab -ne $null) "staff: $tag sees the alternatives button in the open Inventory side panel (UI Automation; the item card button is present, so the panel is open)" } else { Check ($ab -eq $null) "staff: $tag (personal alternatives DENY) does not see the alternatives button in the open Inventory side panel while the item card button is present (UI Automation)" } }
    else { Say "NOTEXECUTED staff: $tag side panel did not open, so the alternatives button check was not made" }
    if($opened){ $tg.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 600 }
  }catch{ Say "INFO staff: $tag side panel step: $($_.Exception.Message)" } }
# l332: open a window from the Inventory page by its button, take a picture, close it with the Window pattern. Pictures only; failures are INFO, not FAIL.
function StWinShot($btnId,$tag){ try{ $b=ById $main $btnId 3; if(-not $b){ Say "INFO staff: $btnId not found for the $tag picture"; return }
    try{ $b.GetCurrentPattern([System.Windows.Automation.ScrollItemPattern]::Pattern).ScrollIntoView(); Start-Sleep -Milliseconds 400 }catch{}
    $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep 3; Shot $tag
    foreach($w in @(AllWinsDeep)){ try{ if($w.Current.ClassName -eq '#32770'){ continue }; if([object]::ReferenceEquals($w,$main)){ continue }; if([string]$w.Current.NativeWindowHandle -eq [string]$main.Current.NativeWindowHandle){ continue }; $w.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close(); Start-Sleep -Milliseconds 800 }catch{} }
  }catch{ Say "INFO staff: $tag picture step error $($_.Exception.Message)" } }
# l332b: scroll the Inventory page so the report/controlled button group is on screen, then take pictures (top of the scroller, then the group). Denied buttons are collapsed, so an always-shown neighbour is the anchor.
function StInvPictures($tag){ $ec=$null; try{
    # l334: the action buttons live in InvMoreOverlay/InvMoreScroll (200 px high, own scroll bar), which is Collapsed until the InvMoreExpander (header: كل الإجراءات) is expanded, so they are absent from UIA until then. l333 looked for them without expanding it.
    $x=ById $main 'InvMoreExpander' 3
    if(-not $x){ Say "INFO staff: $tag InvMoreExpander not found for the Inventory picture"; Shot "$tag-inventory-noexpander"; return }
    $ec=$x.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern)
    if([string]$ec.Current.ExpandCollapseState -ne 'Expanded'){ $ec.Expand(); Start-Sleep -Milliseconds 1200 }
    $sc=ById $main 'InvMoreScroll' 3; $sp=$null
    if($sc){ try{ $sp=$sc.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern) }catch{} }
    Say "INFO staff: $tag InvMoreScroll found=$([bool]$sc) scrollable=$(if($sp){ $sp.Current.VerticallyScrollable } else { 'n/a' })"
    foreach($pct in @(0,50,100)){ $im=StateCmd 'invmore' "$pct"; Start-Sleep -Milliseconds 900; Say "INFO staff: $tag in-app invmore $pct%: [$im]"; Shot "$tag-inventory-inapp-$pct" }  # l337: the same scroller driven from inside the app (measured), because the UI Automation scroll of l334 showed only the add-item form
    foreach($pct in @(0,50,100)){ if($sp -and $sp.Current.VerticallyScrollable){ try{ $sp.SetScrollPercent([System.Windows.Automation.ScrollPattern]::NoScroll,[double]$pct); Start-Sleep -Milliseconds 700 }catch{ Say "INFO staff: $tag scroll $pct failed $($_.Exception.Message)" } }
      Shot "$tag-inventory-more-$pct"; if(-not ($sp -and $sp.Current.VerticallyScrollable)){ break } }
    $seen=@(); foreach($bn in @('DayReviewButton','ReportCenterButton','AskButton','ReportsWindowButton','ItemToolsButton','BusinessToolsButton','LoyaltyButton')){ if(ById $main $bn 1){ $seen+=$bn } }
    Say "INFO staff: $tag buttons found by UI Automation after expanding: $($seen -join ',')"
  }catch{ Say "INFO staff: $tag inventory picture error $($_.Exception.Message)" }
  }
function StMore($open){ try{ $x=ById $main 'InvMoreExpander' 2; if($x){ $e=$x.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern); $st=[string]$e.Current.ExpandCollapseState; if($open -and $st -ne 'Expanded'){ $e.Expand(); Start-Sleep -Milliseconds 1000 } elseif((-not $open) -and $st -eq 'Expanded'){ $e.Collapse(); Start-Sleep -Milliseconds 700 } } }catch{ Say "INFO staff: StMore error $($_.Exception.Message)" } }
function StRecover(){
  try{ if(StForced){ [void](StCancelForced 'recover') } }catch{}
  try{ $md=FindModal; if($md){ [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep -Milliseconds 800 } }catch{}
  try{ $lo=ById $main 'LogoutButton' 3; if($lo -and -not $lo.Current.IsOffscreen){ [void](Logout) } }catch{}
  [void](Login 'owner' $pwOwner 'owner-after-staff') }
function StCancelForced($tag){ $fw=StForced; if(-not $fw){ Say "INFO staff: $tag forced window already gone before Cancel"; try{ DumpLockLog "staff-$tag-gone" }catch{}; return $false }
  $c=ById $fw 'PwCancel' 3
  if($c){ try{ $c.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 1200; return $true }catch{ Say "INFO staff: PwCancel invoke failed: $($_.Exception.Message)" } }
  try{ $fw.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close(); Start-Sleep -Milliseconds 1200; Say "INFO staff: $tag forced window closed with the window Close pattern (PwCancel not found)"; return $true }catch{ Say "INFO staff: window Close failed: $($_.Exception.Message)" }
  return $false }
function StOpenStaff(){ if(-not (NavTo @('الإدارة والنسخ الاحتياطي','Administration and backup') 'staff-admin-page' 'NewUsername')){ Say 'INFO staff: the Administration page did not open'; return $false }
  $e=ById $main 'StaffAccountsButton' 3
  if($e){ try{ try{ $e.GetCurrentPattern([System.Windows.Automation.ScrollItemPattern]::Pattern).ScrollIntoView(); Start-Sleep -Milliseconds 500 }catch{}; $e.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 1200; return $true }catch{ Say "INFO staff: UIA invoke of StaffAccountsButton failed: $($_.Exception.Message)" } }
  $r=StateCmd 'invoke' 'StaffAccountsButton'; Say "INFO staff: StaffAccountsButton opened by the in-app invoke (not out-of-process UI Automation): [$r]"; return ($r -like '*=invoked') }
function StTierList($tag, $user, $pw){
  # l421 (Main, 10:20 AM): self-contained, order-independent, and it compares against a name it read back rather than a constant. The l417 log settles what
  # the l417 check actually did: the picker DID populate (attempt 2 read two items, the blank entry and "Synthetic Tier", which this file itself saves at
  # l370b in the manager block), and the check failed only because it looked for the constant "Insurance", which is saved at trial-l118-fresh.ps1:1454 inside
  # a block the layout-detail flow never reaches. So the picker was never the fault and the retry was never the problem: the assertion compared a hardcoded
  # name against a database that held a different one. This version saves its own tier first (the owner signs in, saves through the price tiers window under a
  # name this run invents), reads that name back from the grid row the save wrote, then signs the colleague in and requires the picker to offer that exact
  # string. No hardcoded name anywhere, and no dependence on which block of the run ran first.
  try{
    $md=$null; try{ $md=FindModal }catch{}
    Check ($null -eq $md) "staff: $tag signing in opens no error dialog"
    if($md){ $script:curModal=$md; [void](ModalDismiss "tier-$tag"); return }

    # ---- 1. the owner saves a tier, and the stored name is read back from the row the save wrote
    $tierWanted='Tier-'+([guid]::NewGuid().ToString('N').Substring(0,6))
    $saved=''; $saveReason=''
    if(-not (Logout)){ Say "NOTEXECUTED staff: $tag the tier picker was not read, because the colleague could not be signed out to sign the owner in"; return }
    if(-not (Login 'owner' $pwOwner "tier-owner-$tag")){ Say "NOTEXECUTED staff: $tag the tier picker was not read, because the owner could not sign in to save a tier"; return }
    Start-Sleep 1
    if(-not (NavTo @('الأصناف والمشتريات','Products & Purchasing') "staff-$tag-tier-save" 'ProductGrid')){ $saveReason='the Products page did not open for the owner' }
    else{
      $rows=@(RowsIn $main 'ProductGrid'); Say "DIAG staff: $tag owner product rows=$($rows.Count)"
      if($rows.Count -lt 1){ $saveReason='there is no product row to save a tier on' }
      else{
        try{ $rows[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); Start-Sleep -Milliseconds 800 }catch{}
        StMore $true
        $b=ById $main 'PriceTiersButton' 3
        if(-not $b){ $saveReason='the price tiers button is not reachable for the owner' }
        else{
          try{ try{ $b.GetCurrentPattern([System.Windows.Automation.ScrollItemPattern]::Pattern).ScrollIntoView(); Start-Sleep -Milliseconds 400 }catch{}; $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ $saveReason="the price tiers button could not be invoked: $($_.Exception.Message)" }
          Start-Sleep 3
          $w=$null; if(-not $saveReason){ $w=WinByTitle 'شرائح الأسعار' 10 }
          if((-not $saveReason) -and (-not $w)){ $saveReason='the price tiers window did not open' }
          if($w){
            # SetPriceTier refuses a tier price above the product's normal price, so the normal price is read off the window's own header line
            # (the same read l370b uses) and the tier is entered below it, instead of a constant that a cheap product would reject.
            $base=$null
            try{ foreach($t in @($w.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Text))))){ $nm=[string]$t.Current.Name; if($nm -match 'السعر العادي\s*([0-9][0-9\.]*)'){ $base=[decimal]($matches[1] -replace ',',''); break } } }catch{}
            $tierPrice='1'; if(($null -ne $base) -and ($base -gt 1)){ $tierPrice=[string]([math]::Floor($base) - 1) }
            Say "DIAG staff: $tag owner tier save: name [$tierWanted], product normal price read from the window [$base], tier price entered [$tierPrice]"
            [void](StVal $w 'TierName' $tierWanted); [void](StVal $w 'TierPrice' $tierPrice); [void](StClick $w 'TierSave'); Start-Sleep 2
            $rowsNow=@(RowsIn $w 'TierGrid')
            foreach($r in $rowsNow){ foreach($c in @(RowCells $r)){ if($c -and ($c.Trim() -eq $tierWanted)){ $saved=$c.Trim(); break } } if($saved){ break } }
            $tierMsg=[string](StText $w 'TierMessage')
            Say "DIAG staff: $tag owner tier save: grid rows now $($rowsNow.Count), name read back from the grid [$saved], window message [$tierMsg]"
            Shot "staff-$tag-tier-saved"
            $mm2=$null; try{ $mm2=FindModal }catch{}
            if($mm2){ Say "INFO staff: $tag a dialog appeared over the price tiers window [$((@(WinBoxStatics $mm2)) -join ' / ')]"; $script:curModal=$mm2; [void](ModalDismiss 'price-tiers-save') }
            try{ $w.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{}
            Start-Sleep 1; StMore $false; [void](BringFg)
          }
        }
      }
    }
    if($saveReason){ Say "NOTEXECUTED staff: $tag the tier picker was not read, because no tier could be saved first: $saveReason"; return }
    if($saved -eq ''){ Fail "staff: $tag the owner saved a tier named [$tierWanted] and the grid does not carry it back, so the save did not land (window message [$tierMsg])"; return }
    Say "DIAG staff: $tag the owner saved the price tier and the grid reads it back as [$saved] before the picker is asked about it"

    # ---- 2. the colleague signs in and the picker is compared against the stored name, not against a name from memory
    if(-not (Logout)){ Say "NOTEXECUTED staff: $tag the owner could not be signed out to sign the colleague back in"; return }
    if(-not (Login $user $pw "tier-$tag")){ Say "NOTEXECUTED staff: $tag the colleague could not sign back in, so the picker was not read"; return }
    Start-Sleep 1
    $md=$null; try{ $md=FindModal }catch{}
    Check ($null -eq $md) "staff: $tag signing back in as the colleague opens no error dialog"
    if($md){ $script:curModal=$md; [void](ModalDismiss "tier-$tag"); return }
    if(-not (NavTo @('البيع','Sales') "tier-$tag-sales" 'StockGrid')){ Say "NOTEXECUTED staff: $tag the Sales page did not open"; return }
    $cb=Pick 'SaleTier' 5
    Check ($null -ne $cb) "staff: $tag sees the tier picker on the Sales page"
    if(-not $cb){ return }
    $all=@()
    # l375 (main's decision after l374): the picker is filled by the app asynchronously, so read it with a retry loop
    # and print the item count of every attempt, instead of reading once after a fixed sleep. l374: dpi read 0 items
    # three seconds after the picker appeared and failed twice; flow read 3 items thirteen seconds after the same
    # picker on the same build and passed. The count per attempt makes that visible in the log.
    for($att=1;$att -le 6;$att++){
      $names=@()
      try{
        $cbr=$cb.Current.BoundingRectangle
        $cb.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Expand(); Start-Sleep -Milliseconds 1000
        $allLi=@()
        foreach($w in @(AllWinsDeep)){
          $li=@($w.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::ListItem))))
          foreach($it in $li){ try{ $r=$it.Current.BoundingRectangle; $allLi+=[pscustomobject]@{N=[string]$it.Current.Name;X=$r.X;Y=$r.Y;W=$r.Width;H=$r.Height} }catch{} }
        }
        # l376: near box first, then a wide box. l375 run 47543938734: dpi read 0 items on six attempts while
        # flow read 3 on its first, same build and same user, so at 125% the popup is not where the near box looks.
        foreach($i in $allLi){ if(($i.X -ge ($cbr.X - 40)) -and ($i.X -le ($cbr.X + $cbr.Width + 40)) -and ($i.Y -ge ($cbr.Y - 20)) -and ($i.Y -le ($cbr.Y + 420))){ $names+=$i.N } }
        $nearN=@($names | Where-Object { $_ -and $_.Trim() -ne '' }).Count
        if($nearN -eq 0){
          foreach($i in $allLi){ if(($i.X -ge ($cbr.X - 260)) -and ($i.X -le ($cbr.X + $cbr.Width + 260)) -and ($i.Y -ge ($cbr.Y - 80)) -and ($i.Y -le ($cbr.Y + 900))){ $names+=$i.N } }
          Say "DIAG staff: $tag tier picker near box empty; wide box found $(@($names | Where-Object { $_ -and $_.Trim() -ne '' }).Count) named item(s) among $($allLi.Count) list items in the tree"
        }
        if($nearN -eq 0 -and @($names | Where-Object { $_ -and $_.Trim() -ne '' }).Count -eq 0 -and $allLi.Count -gt 0){ Say "DIAG staff: $tag tier picker list items in the tree ($($allLi.Count)): $((@($allLi | Select-Object -First 12 | ForEach-Object { '['+$_.N+'@'+[int]$_.X+','+[int]$_.Y+' '+[int]$_.W+'x'+[int]$_.H+']' })) -join ' ')" }
        try{ $cb.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Collapse() }catch{}
      }catch{ Say "INFO staff: $tag tier picker expand failed: $($_.Exception.Message)" }
      $all=@($names | Select-Object -Unique)
      Say "DIAG staff: $tag tier picker read attempt $att items ($($all.Count)) = [$($all -join ' | ')]"
      if(@($all | Where-Object { $_ -and ($_.ToString().Trim() -ne '') }).Count -ge 1){ break }
      Start-Sleep -Milliseconds 1500
    }
    $real=@($all | Where-Object { $_ -and ($_.ToString().Trim() -ne '') })
    Say "DIAG staff: $tag tier picker items ($($all.Count)) = [$($all -join ' | ')]"
    Check ($real.Count -ge 1) "staff: $tag the tier picker is populated for an Inventory colleague granted sales ($($real.Count) named entry/entries: $($real -join ', '))"
    # l421 (Main, 10:20 AM): compared against the name read back from the row the save wrote, never against a name from memory, so this tests the round trip
    # from the owner's save to the colleague's picker and not a constant that could be satisfied by some other tier.
    $hit=@($real | Where-Object { $_ -eq $saved })
    Say "DIAG staff: $tag the picker is compared against the name read back from the save [$saved]"
    Check ($hit.Count -ge 1) "staff: $tag the tier the owner saved [$saved] is offered in that picker ($($real.Count) named entry/entries: $($real -join ', '))"
    Shot "staff-$tag-tier-picker"
  }catch{ Say "FAIL staff: tier picker $tag : $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
}

# l370: open the price tiers window on a product and read its grid. That window needs the pricing area, which
# RoleRules marks not grantable, so only an Owner or a Manager can reach it. The grid must show at least one row
# (a synthetic tier is added when the product has none) and no dialog may appear.
function StPriceTiers($tag){
  try{
    if(-not (NavTo @('الأصناف والمشتريات','Products & Purchasing') "staff-$tag-tiers" 'ProductGrid')){ Say "NOTEXECUTED staff: $tag could not open the Products page for the price tiers window"; return }
    $rows=@(RowsIn $main 'ProductGrid'); Say "DIAG staff: $tag product rows=$($rows.Count)"
    if($rows.Count -lt 1){ Say "NOTEXECUTED staff: $tag there is no product row to open the price tiers window on"; return }
    try{ $rows[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); Start-Sleep -Milliseconds 800 }catch{ Say "INFO staff: $tag product select failed: $($_.Exception.Message)" }
    StMore $true
    $b=ById $main 'PriceTiersButton' 3
    if(-not $b){ Say "NOTEXECUTED staff: $tag PriceTiersButton is not reachable"; Shot "staff-$tag-no-tiers-button"; StMore $false; return }
    try{ try{ $b.GetCurrentPattern([System.Windows.Automation.ScrollItemPattern]::Pattern).ScrollIntoView(); Start-Sleep -Milliseconds 400 }catch{}; $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL staff: $tag price tiers invoke: $($_.Exception.Message)"; $script:fails++; return }
    Start-Sleep 3
    $w=WinByTitle 'شرائح الأسعار' 10
    Check ($null -ne $w) "staff: $tag opens the price tiers window on a product"
    if(-not $w){ Shot "staff-$tag-tiers-missing"; StMore $false; return }
    $t0=@(RowsIn $w 'TierGrid'); Say "DIAG staff: $tag tier rows before=$($t0.Count)"
    if($t0.Count -lt 1){
      # l370b: SetPriceTier refuses any tier price above the product's normal price, so a fixed 90 was rejected on any
      # product cheaper than 90 and the grid stayed empty with the reason only in TierMessage. Read the normal price off
      # the window's own header line, enter one below it, and print the message whenever the grid is still empty.
      $base=$null
      try{ foreach($t in @($w.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Text))))){ $nm=[string]$t.Current.Name; if($nm -match 'السعر العادي\s*([0-9][0-9\.]*)'){ $base=[decimal]($matches[1] -replace ',',''); break } } }catch{}
      $tierPrice='1'; if(($null -ne $base) -and ($base -gt 1)){ $tierPrice=[string]([math]::Floor($base) - 1) }
      Say "DIAG staff: $tag product normal price read from the window [$base], tier price entered [$tierPrice]"
      [void](StVal $w 'TierName' 'Synthetic Tier'); [void](StVal $w 'TierPrice' $tierPrice); [void](StClick $w 'TierSave')
      Start-Sleep 2; $t0=@(RowsIn $w 'TierGrid'); Say "DIAG staff: $tag tier rows after adding one at [$tierPrice]=$($t0.Count)"
      if($t0.Count -lt 1){ Say "DIAG staff: $tag tier message after the save attempt [$(StText $w 'TierMessage')]" } }
    $mm=$null; try{ $mm=FindModal }catch{}
    if($mm){ Say "INFO staff: $tag a dialog appeared over the price tiers window [$((@(WinBoxStatics $mm)) -join ' / ')]"; $script:curModal=$mm; [void](ModalDismiss 'price-tiers') }
    Shot "staff-$tag-price-tiers"
    Check ($t0.Count -ge 1) "staff: $tag the price tiers grid shows at least one row"
    Check ($null -eq $mm) "staff: $tag opening the price tiers window raised no dialog"
    try{ $w.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{}; Start-Sleep 1
    StMore $false; [void](BringFg) }
  catch{ Say "FAIL staff: $tag price tiers step: $($_.Exception.Message)"; $script:fails++ } }

function StaffSteps(){
  Say 'INFO staff: step list starts (l321): create accounts with personal permissions, sign in as them, forced first password, owner reset and disable'
  $tmpI='Iy5-Native-Temp-I1'; $ownI='Jz6-Native-Own-I2'
  $tmpC='Aq7-Native-Temp-C1'; $ownC='Bw8-Native-Own-C2'; $tmpD2='Kt4-Native-Temp-C5'; $ownD2='Lw5-Native-Own-C6'; $tmpD3='Mv6-Native-Temp-C7'; $ownD3='Nx7-Native-Own-C8'; $tmpM='Cz9-Native-Temp-M1'; $ownM='Dy6-Native-Own-M2'; $rstC='Ex5-Native-Reset-C3'; $tmpM2='Gx3-Native-Temp-M3'; $ownM2='Hw2-Native-Own-M4'; $ownC2='Fv4-Native-Own-C4'
  $lo=ById $main 'LogoutButton' 5; if(-not ($lo -and -not $lo.Current.IsOffscreen)){ Say 'NOTEXECUTED staff: the owner is not signed in at this point'; return }
  if(-not (StOpenStaff)){ Say 'NOTEXECUTED staff: StaffAccountsButton not reachable'; return }
  $sw=WinByTitle 'حسابات الموظفين' 12
  if(-not $sw){ Say 'FAIL staff: the staff accounts window did not open'; $script:fails++; StRecover; return }
  Check ($true) 'staff: the staff accounts window opens from the Administration page'; Shot 'staff-1-open'
  # account 1: a cashier with one personal permission (purchasing: allowed)
  $okA=(StVal $sw 'StaffUser' 'natcash1') -and (StTypePw $sw 'StaffTempPassword' $tmpC) -and (StCombo $sw 'StaffArea_purchasing' 2)
  if(-not $okA){ Say 'NOTEXECUTED staff: could not fill the cashier form'; Shot 'staff-fill-cashier-failed'; StRecover; return }
  Shot 'staff-2-cashier-form'
  [void](StClick $sw 'StaffCreate'); $m1=StText $sw 'StaffMessage'; Say "INFO staff: message after create cashier [$m1]"
  Check (($m1 -like '*تم إنشاء الحساب*natcash1*' -and $m1 -notlike '*لم يتم*')) 'staff: creating the cashier shows the success message'
  $r1=StRow $sw 'natcash1'; Check (($r1.row) -and (@($r1.cells) -contains '1 بند') -and (@($r1.cells) -contains 'نشط')) "staff: the list shows natcash1 active with 1 personal item (cells: $((@($r1.cells)) -join ' | '))"
  # account 2: a manager with one personal denial (purchasing: denied)
  $okB=(StVal $sw 'StaffUser' 'natmgr1') -and (StTypePw $sw 'StaffTempPassword' $tmpM) -and (StCombo $sw 'StaffRole' 2) -and (StCombo $sw 'StaffArea_purchasing' 1)
  if(-not $okB){ Say 'NOTEXECUTED staff: could not fill the manager form'; Shot 'staff-fill-manager-failed'; StRecover; return }
  Shot 'staff-3-manager-form'
  [void](StClick $sw 'StaffCreate'); $m2=StText $sw 'StaffMessage'; Say "INFO staff: message after create manager [$m2]"
  Check (($m2 -like '*تم إنشاء الحساب*natmgr1*' -and $m2 -notlike '*لم يتم*')) 'staff: creating the manager shows the success message'
  $r2=StRow $sw 'natmgr1'; Check (($r2.row) -and (@($r2.cells) -contains '1 بند')) "staff: the list shows natmgr1 with 1 personal item (cells: $((@($r2.cells)) -join ' | '))"
  $okB2=(StVal $sw 'StaffUser' 'natmgr2') -and (StTypePw $sw 'StaffTempPassword' $tmpM2) -and (StCombo $sw 'StaffRole' 2) -and (StCombo $sw 'StaffArea_refunds' 1) -and (StCombo $sw 'StaffArea_pricing' 1) -and (StCombo $sw 'StaffArea_reports' 1) -and (StCombo $sw 'StaffArea_controlled' 1) -and (StCombo $sw 'StaffArea_stock_reports' 1) -and (StCombo $sw 'StaffArea_cash' 1) -and (StCombo $sw 'StaffArea_stock_control' 1) -and (StCombo $sw 'StaffArea_alternatives' 1)
  if(-not $okB2){ Say 'NOTEXECUTED staff: could not fill the second manager form'; Shot 'staff-fill-manager2-failed'; StRecover; return }
  Shot 'staff-3b-manager2-form'
  [void](StClick $sw 'StaffCreate'); $m5=StText $sw 'StaffMessage'; Say "INFO staff: message after create manager 2 [$m5]"
  $r5=StRow $sw 'natmgr2'; Check ((($m5 -like '*تم إنشاء الحساب*natmgr2*' -and $m5 -notlike '*لم يتم*')) -and ($r5.row) -and (@($r5.cells) -contains '8 بند')) "staff: the second manager (refunds, pricing, reports, controlled register, stock reports, cash drawer, stocktake and alternatives denied) is created and the list shows 8 personal items (cells: $((@($r5.cells)) -join ' | '))"
  # l370: an inventory colleague granted the sales area, the case the l369 guard fixed. The app must sign in with no
  # refusal dialog, the Sales page must show the sellable stock list, and the tier picker must be present.
  $okI=(StVal $sw 'StaffUser' 'natinv1') -and (StTypePw $sw 'StaffTempPassword' $tmpI) -and (StCombo $sw 'StaffRole' 1) -and (StCombo $sw 'StaffArea_sales' 2)
  if(-not $okI){ Say 'NOTEXECUTED staff: could not fill the inventory colleague form'; Shot 'staff-fill-inventory-failed' }
  else { [void](StClick $sw 'StaffCreate'); $m6=StText $sw 'StaffMessage'; Say "INFO staff: message after create inventory [$m6]"
    $r6=StRow $sw 'natinv1'; Check ((($m6 -like '*تم إنشاء الحساب*natinv1*' -and $m6 -notlike '*لم يتم*')) -and ($r6.row) -and (@($r6.cells) -contains '1 بند')) "staff: the inventory colleague with the sales grant is created and the list shows 1 personal item (cells: $((@($r6.cells)) -join ' | '))"
    Shot 'staff-4b-inventory-created' }
  # l413: the items switch read off the till. A cashier holds neither purchasing nor stock reports, so the Inventory tab can
  # only be there through the items area. Two accounts differ by that one rule, items DENY and items GRANT, and the same
  # checks run on both, so an absence cannot be blamed on the role.
  $okJ=(StVal $sw 'StaffUser' 'natcash2') -and (StTypePw $sw 'StaffTempPassword' $tmpD2) -and (StCombo $sw 'StaffRole' 0) -and (StCombo $sw 'StaffArea_items' 1)
  if(-not $okJ){ Say 'NOTEXECUTED staff: could not fill the items-DENY cashier form'; Shot 'staff-fill-itemsdeny-failed' }
  else { [void](StClick $sw 'StaffCreate'); $m7=StText $sw 'StaffMessage'; Say "INFO staff: message after create items-DENY cashier [$m7]"
    $r7=StRow $sw 'natcash2'; Check ((($m7 -like '*تم إنشاء الحساب*natcash2*' -and $m7 -notlike '*لم يتم*')) -and ($r7.row) -and (@($r7.cells) -contains '1 بند')) "staff: the cashier with items denied is created and the list shows 1 personal item (cells: $((@($r7.cells)) -join ' | '))"; Shot 'staff-4c-itemsdeny-created' }
  $okK=(StVal $sw 'StaffUser' 'natcash3') -and (StTypePw $sw 'StaffTempPassword' $tmpD3) -and (StCombo $sw 'StaffRole' 0) -and (StCombo $sw 'StaffArea_items' 2)
  if(-not $okK){ Say 'NOTEXECUTED staff: could not fill the items-GRANT cashier form'; Shot 'staff-fill-itemsgrant-failed' }
  else { [void](StClick $sw 'StaffCreate'); $m8=StText $sw 'StaffMessage'; Say "INFO staff: message after create items-GRANT cashier [$m8]"
    $r8=StRow $sw 'natcash3'; Check ((($m8 -like '*تم إنشاء الحساب*natcash3*' -and $m8 -notlike '*لم يتم*')) -and ($r8.row) -and (@($r8.cells) -contains '1 بند')) "staff: the control cashier with items granted is created and the list shows 1 personal item (cells: $((@($r8.cells)) -join ' | '))"; Shot 'staff-4d-itemsgrant-created' }
  Shot 'staff-4-both-created'
  if(-not (Logout)){ return }
  # cashier: temporary password forces a change
  $s1=StLoginTry 'natcash1' $tmpC 'cashier-temp'; Check ($s1 -eq 'forced') "staff: the cashier's temporary password opens the forced change window instead of the app (state $s1)"
  if($s1 -ne 'forced'){ StRecover; return }
  Shot 'staff-5-forced-window'
  $cx=StCancelForced 'cashier'; Check $cx 'staff: the forced window was still open after sign-in and closed with Cancel'; Start-Sleep 2
  $lb=ById $main 'LoginUsername' 5; $t0=ById $main 'Tabs' 2; Check (($lb -ne $null) -and -not ($t0 -and -not $t0.Current.IsOffscreen)) 'staff: leaving the forced window keeps the person signed out'
  $s1b=StLoginTry 'natcash1' $tmpC 'cashier-temp2'; if($s1b -ne 'forced'){ Say "FAIL staff: second sign-in with the temporary password (state $s1b)"; $script:fails++; StRecover; return }
  $fw=StForced; $shortOk=(StTypePw $fw 'PwNew' 'short1') -and (StTypePw $fw 'PwConfirm' 'short1'); [void](StClick $fw 'PwSave'); $pm=StText $fw 'PwMessage'; Say "INFO staff: message after a too-short new password [$pm]"
  Check ($shortOk -and $pm -ne '' -and $pm -ne '(missing)' -and (StForced)) 'staff: a too-short new password is refused and the window stays open'
  Shot 'staff-6-short-refused'
  $chg=StChangeForced $ownC 'cashier'; Check $chg 'staff: choosing a proper new password signs the cashier in'
  if(-not $chg){ StRecover; return }
  Start-Sleep 2; Shot 'staff-7-cashier-in'
  StScreens 'cashier' $true
  $pc=StProbe 'cashier'
  Check ($pc -match 'natcash1/Cashier' -and $pc -match 'purchasing=allowed' -and $pc -match 'items=allowed') 'staff: Core allows the cashier the purchasing area through the personal permission'
  Check ($pc -match 'reports=refused') 'staff: Core still refuses the cashier the financial reports (not granted)'
  if(-not (Logout)){ return }
  # manager: a personal denial
  $s2=StLoginTry 'natmgr1' $tmpM 'manager-temp'; Check ($s2 -eq 'forced') "staff: the manager's temporary password opens the forced change window (state $s2)"
  if($s2 -ne 'forced'){ StRecover; return }
  $chg2=StChangeForced $ownM 'manager'; Check $chg2 'staff: choosing a proper new password signs the manager in'
  if(-not $chg2){ StRecover; return }
  Start-Sleep 2; Shot 'staff-8-manager-in'
  $pm2=StProbe 'manager'
  Check ($pm2 -match 'natmgr1/Manager' -and $pm2 -match 'purchasing=refused' -and $pm2 -match 'items=allowed') 'staff: Core refuses the manager the purchasing area through the personal denial and keeps the rest'
  StScreens 'manager' $false
  StAreas 'manager-control' $true $true $true
  StPriceTiers 'manager-control'
  if(-not (Logout)){ return }
  # manager 2: personal refunds and pricing denials (already signed out above)
  $s6=StLoginTry 'natmgr2' $tmpM2 'manager2-temp'; Check ($s6 -eq 'forced') "staff: the second manager's temporary password opens the forced change window (state $s6)"
  if($s6 -ne 'forced'){ StRecover; return }
  $chg6=StChangeForced $ownM2 'manager2'; Check $chg6 'staff: choosing a proper new password signs the second manager in'
  if(-not $chg6){ StRecover; return }
  Start-Sleep 2; Shot 'staff-8b-manager2-in'
  $md2=$null; try{ $md2=FindModal }catch{}; Check (-not $md2) 'staff: signing in as the second manager (personal reports, controlled, stock-report, cash and stocktake denials) opens no error dialog'
  if($md2){ try{ [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep -Milliseconds 800 }catch{} }
  StAreas 'manager2' $false $false $false $false
  if(-not (Logout)){ return }
  # l370: the inventory colleague granted sales signs in, and the two l369 paths are read on screen.
  if($okI){
  $s7=StLoginTry 'natinv1' $tmpI 'inventory-temp'; Check ($s7 -eq 'forced') "staff: the inventory colleague's temporary password opens the forced change window (state $s7)"
  if($s7 -eq 'forced'){
    $chg7=StChangeForced $ownI 'inventory'; Check $chg7 'staff: choosing a proper new password signs the inventory colleague in'
    if($chg7){ Start-Sleep 2; Shot 'staff-11-inventory-in'
      $mi=$null; try{ $mi=FindModal }catch{}
      Check ($null -eq $mi) 'staff: signing in as an inventory colleague granted sales raises no refusal dialog'
      if($mi){ Say "INFO staff: dialog after the inventory sign-in [$((@(WinBoxStatics $mi)) -join ' / ')]"; try{ [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep -Milliseconds 800 }catch{} }
      $ui=[string](StateCmd 'uistate' 'x'); Say "INFO staff: inventory+sales in-app screen state [$ui]"
      Check ($ui -match 'price_tiers_button=Collapsed') 'staff: the price tiers button stays collapsed for an inventory colleague, because the pricing area is not grantable for that role'
      if(NavTo @('البيع','Sales') 'staff-inventory-sales' 'StockGrid'){ Start-Sleep 1
        $sg=@(RowsIn $main 'StockGrid'); Say "DIAG staff: inventory+sales sales stock rows=$($sg.Count)"; Shot 'staff-11b-inventory-sales-page'
        Check ($sg.Count -ge 1) 'staff: an inventory colleague granted sales sees the sellable stock list on the Sales page (the l369 guard)'
        $tr=ById $main 'SaleTier' 3; $ti=0; if($tr){ try{ $ti=@($tr.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::ListItem)))).Count }catch{} }
        Say "INFO staff: inventory+sales tier picker found=$([bool]$tr) items=$ti"
        Check ($tr -ne $null) 'staff: the tier picker is present for an inventory colleague granted sales (the l369 guard on the tier list)'
        StTierList 'inventory' 'natinv1' $ownI }
      else { Say 'NOTEXECUTED staff: the Sales page did not open for the inventory colleague' }
      [void](Logout) } else { StRecover; return } }
  else { StRecover; return }
  }
  # the temporary password no longer works after the change
  $s3=StLoginTry 'natcash1' $tmpC 'cashier-old-temp'; Check ($s3 -eq 'rejected') "staff: the old temporary password is rejected after the cashier changed it (state $s3)"
  if($s3 -eq 'tabs' -or $s3 -eq 'forced'){ StRecover; return }
  if(-not (Login 'owner' $pwOwner 'owner-staff2')){ return }
  # owner: reset the cashier, disable the manager
  [void](StOpenStaff); $sw=WinByTitle 'حسابات الموظفين' 12
  if(-not $sw){ Say 'FAIL staff: the staff accounts window did not reopen'; $script:fails++; StRecover; return }
  $pk=StPick $sw 'natcash1'; Check $pk 'staff: the owner can pick natcash1 in the list'
  if($pk){ Shot 'staff-9-cashier-picked'; try{ $ssp=$null; foreach($sc in @($sw.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Pane))))){ try{ $q=$sc.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern); if($q.Current.VerticallyScrollable){ $ssp=$q; break } }catch{} }; if($ssp){ $ssp.SetScrollPercent(-1,100); Start-Sleep -Milliseconds 800; $ac=ById $sw 'StaffArea_alternatives' 5; Check ($ac -ne $null) 'staff: the permissions editor lists the 15th area (alternatives) after scrolling to the bottom'; Shot 'staff-9b-areas-bottom'; $ssp.SetScrollPercent(-1,0); Start-Sleep -Milliseconds 400 } else { Say 'NOTEXECUTED staff: no vertically scrollable element found for the areas picture' } }catch{ Say "INFO staff: areas scroll step: $($_.Exception.Message)" }
    $okR=StTypePw $sw 'StaffTempPassword' $rstC; [void](StClick $sw 'StaffReset'); $m3=StText $sw 'StaffMessage'; Say "INFO staff: message after reset [$m3]"
    Check ($okR -and ($m3 -like '*تم تعيين كلمة مرور مؤقتة*natcash1*' -and $m3 -notlike '*لم يتم*')) 'staff: the owner sets a new temporary password for the cashier' }
  $pk2=StPick $sw 'natmgr1'; Check $pk2 'staff: the owner can pick natmgr1 in the list'
  if($pk2){ [void](StClick $sw 'StaffToggleActive'); $m4=StText $sw 'StaffMessage'; Say "INFO staff: message after disable [$m4]"
    $r4=StRow $sw 'natmgr1'; Check ((($m4 -like '*تم تعطيل*natmgr1*' -and $m4 -notlike '*لم يتم*')) -and ($r4.row) -and (@($r4.cells) -contains 'معطّل')) "staff: the owner disables the manager and the list shows it (cells: $((@($r4.cells)) -join ' | '))"; Shot 'staff-10-manager-disabled' }
  if(-not (Logout)){ return }
  $s4=StLoginTry 'natcash1' $rstC 'cashier-reset'; Check ($s4 -eq 'forced') "staff: after the owner's reset the cashier is forced to choose a new password again (state $s4)"
  if($s4 -eq 'forced'){ $chg3=StChangeForced $ownC2 'cashier2'; Check $chg3 'staff: the cashier signs in after choosing the new password'
    if($chg3){ $pc2=StProbe 'cashier-after-reset'; Check ($pc2 -match 'purchasing=allowed') 'staff: the cashier keeps the personal permission after the reset'
      # l446 (Main, 10:00 PM): natcash1's current password is set here and nowhere else in the run, so it is handed to the credit
      # block, which signs in as this cashier to read the credit tick with the owner's switch off and then on. Handed over rather
      # than guessed: the credit block prints this account's name and says when no credential was handed to it.
      $script:creditCashierUser='natcash1'; $script:creditCashierPw=$ownC2
      Say "INFO staff: natcash1 signs in with the password this block set; that account is handed to the credit block, which reads the credit tick as a cashier"
      [void](Logout) } else { StRecover; return } }
  elseif($s4 -eq 'tabs'){ StRecover; return }
  $s5=StLoginTry 'natmgr1' $ownM 'manager-disabled'; Check ($s5 -eq 'rejected') "staff: the disabled manager cannot sign in (state $s5)"
  if($s5 -eq 'tabs' -or $s5 -eq 'forced'){ StRecover; return }
  # l413: the items switch, read off the till on the two accounts that differ by that one rule
  StItemsSwitch 'items-deny' 'natcash2' $tmpD2 $ownD2 $false
  StItemsSwitch 'items-grant' 'natcash3' $tmpD3 $ownD3 $true
  [void](Login 'owner' $pwOwner 'owner-after-staff')
  # l332: owner pictures of three windows that had none (day review, report center, stock rate)
  if(NavTo @('الأصناف والمشتريات','Products & Purchasing') 'staff-owner-inv' 'InvSearchBox'){ Shot 'staff-owner-inventory-page'; StInvPictures 'staff-owner'; StWinShot 'DayReviewButton' 'staff-owner-dayreview'; StWinShot 'ReportCenterButton' 'staff-owner-reportcenter'; StWinShot 'StockRateButton' 'staff-owner-stockrate' }
  Say 'INFO staff: step list ends; the owner is signed in again' }

# l413 (Main, 9:06): the items switch read off the till itself, not off a field the build prints about itself.
# A cashier holds neither purchasing nor stock reports, so the Inventory tab can only come from the items area. Two synthetic
# accounts differ by that one rule (items DENY and items GRANT) and the same checks run on both, so an absence cannot be
# blamed on the role. The tab, the item card and the sale are read from the accessible tree and from pictures; the build's
# own uistate fields are printed beside them as a second reading and the report says which one was relied on.
function ItemCardButtons(){ try{ $bs=@($main.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)))); return @($bs | Where-Object { try{ ([string]$_.Current.Name) -like 'بطاقة الصنف*' }catch{ $false } }) }catch{ return @() } }
# l438 (Main, 5:10 PM): the permission sale must run with a shift open for that account, so the only thing the till can refuse it for is
# the permission. Opening the shift on the till page itself keeps the cart: OpeningCash and OpenShiftButton sit on the sales panel.
function StShiftOpen($tag){
  $before=ValTxt 'ShiftStatusLabel'; Say "DIAG staff: $tag shift before the permission sale [$before]"
  if(($before -like '*وردية مفتوحة*') -and ($before -notlike '*لا توجد وردية*')){ Say "INFO staff: $tag a shift is already open, so nothing is opened [$before]"; return $true }
  $cash=ById $main 'OpeningCash' 4
  if($cash){ try{ $cash.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('50') }catch{ Say "INFO staff: $tag could not set the opening cash: $($_.Exception.Message)" } }
  else { Say "FAIL staff: $tag OpeningCash is not in the tree, so a shift cannot be opened for the permission sale"; $script:fails++; return $false }
  $ob=ById $main 'OpenShiftButton' 4
  if(-not $ob){ Say "FAIL staff: $tag OpenShiftButton is not in the tree, so a shift cannot be opened for the permission sale"; $script:fails++; return $false }
  try{ $ob.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "INFO staff: $tag open shift press failed: $($_.Exception.Message)" }
  Start-Sleep 2
  $m=FindModal
  if($m){ $mt=''; $mb=''
    try{ $mt=[string]$m.Current.Name; $mb=(@(WinBoxStatics $m) -join ' / ') }catch{}
    Say "MODAL staff: $tag open shift title=[$mt] text=[$mb]"; Shot "items-$tag-openshift"
    $script:curModal=$m; [void](ModalDismiss "items-$tag-openshift"); Start-Sleep 1 }
  $after=ValTxt 'ShiftStatusLabel'; Say "DIAG staff: $tag shift after the open press [$after]"
  $ok=(($after -like '*وردية مفتوحة*') -and ($after -notlike '*لا توجد وردية*'))
  Check $ok "staff: $tag the shift is open for this account before the permission sale, so the only refusal left is the permission (label [$after])"
  return $ok
}

function StItemsSwitch($tag,$user,$tmpPw,$newPw,$want){
  try{
    $s=StLoginTry $user $tmpPw "$tag-temp"; Say "INFO staff: $tag first sign-in state [$s]"
    if($s -ne 'forced'){ Say "FAIL staff: $tag the temporary password did not open the forced change window (state $s)"; $script:fails++; StRecover; return }
    $chg=StChangeForced $newPw $tag; if(-not $chg){ Say "FAIL staff: $tag the forced password change did not sign in"; $script:fails++; StRecover; return }
    Start-Sleep 2; Shot "items-$tag-in"
    $ui=[string](StateCmd 'uistate' 'x'); Say "INFO staff: $tag in-app screen state [$ui]"
    $wantVis=$(if($want){ 'Visible' } else { 'Collapsed' })
    Check ($ui -match ("inventory_tab="+$wantVis)) "staff: $tag second reading, the build's own field: inventory_tab=$wantVis"
    Check ($ui -match ("item_card_button="+$wantVis)) "staff: $tag second reading: item_card_button=$wantVis"
    Check ($ui -match ("InventoryTab:"+$wantVis)) "staff: $tag second reading: tab_vis lists InventoryTab:$wantVis"
    Check ($ui -match 'PosTab:Visible') "staff: $tag second reading: tab_vis lists PosTab:Visible, the till is this person's"
    # the tab strip as the accessible tree carries it
    $rail=@(RailItemsEnglish); $labels=@($rail | ForEach-Object { if($_.Label){ $_.Label } else { $_.Raw } })
    Say "INFO staff: $tag rail entries ($($labels.Count)): $($labels -join ' | ')"
    $hitItems=@($labels | Where-Object { $_ -like '*الأصناف والمشتريات*' })
    if($want){ Check ($hitItems.Count -ge 1) "staff: $tag the rail shows an entry matching '*الأصناف والمشتريات*' (found $($hitItems.Count)); the tree is the reading" }
    else { Check ($hitItems.Count -eq 0) "staff: $tag the rail shows no entry matching '*الأصناف والمشتريات*' with items denied (found $($hitItems.Count)); the tree is the reading" }
    Shot "items-$tag-rail"
    # the item card: the visible name starts with بطاقة الصنف. It sits inside the inventory tab, so on the control account the
    # harness opens that page and expands the action group before it looks, and says so if the tree never surfaces it.
    $card=@(); $cardHow='the inventory tab is not in the tree, so the card cannot be either'
    if($want){
      if(NavTo @('الأصناف والمشتريات','Products & Purchasing') "items-$tag-inv" 'InvSearchBox'){ Start-Sleep 1; StMore $true; Start-Sleep 1; Shot "items-$tag-inventory-page" }
      foreach($pct in @(0,50,100)){
        $card=@(ItemCardButtons); if($card.Count -ge 1){ $cardHow="found with the action group open, at scroll $pct%"; break }
        $sc=ById $main 'InvMoreScroll' 3; if($sc){ try{ $sc.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern).SetScrollPercent([System.Windows.Automation.ScrollPattern]::NoScroll,[double]$pct); Start-Sleep -Milliseconds 700 }catch{} }
        $card=@(ItemCardButtons); if($card.Count -ge 1){ $cardHow="found with the action group open, at scroll $pct%"; break }
      }
      if($card.Count -eq 0){ $cardHow='the tree did not surface the card on the control account either, so the card check is inconclusive there' }
      StMore $false
    } else { $card=@(ItemCardButtons) }
    Say "INFO staff: $tag buttons whose name starts with 'بطاقة الصنف' found in the tree: $($card.Count) ($cardHow)"
    if($want){ if($card.Count -ge 1){ Check $true "staff: $tag the item card button (name starting 'بطاقة الصنف') is in the tree on the account that holds items, so its absence on the other account is the switch and not the role" } else { Say 'NOTEXECUTED staff: the item card was not surfaced by the tree on the control account, so the card check on the denied account stands on the tab and on the second reading, not on this control' } }
    else { Check ($card.Count -eq 0) "staff: $tag no button whose name starts with 'بطاقة الصنف' is in the tree with items denied (found $($card.Count))" }
    # the till: open it, search for a product, add the line, complete the sale
    $tillOk=NavTo @('البيع','Sales') "items-$tag-till" 'StockGrid'
    # l424 (Main, 11:29): the till is governed by the cash area, not by items (RoleAreas.cs:160), so the check names the area that governs it and records what
    # the other switch was doing at the same time, instead of implying items is what let the till open.
    Check $tillOk "staff: $tag the till (البيع) opens for this person because the cash area is at its cashier default, while items is $tag and does not govern the till"
    Shot "items-$tag-till-open"
    if(-not $tillOk){ Say "NOTEXECUTED staff: $tag the till did not open, so no sale was made"; StRecover; return }
    $sb=ById $main 'StockSearch' 6
    if($sb){ try{ $sb.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('Synthetic') }catch{ Say "INFO staff: $tag could not type in the product search: $($_.Exception.Message)" }; Start-Sleep 2 }
    else { Say "FAIL staff: $tag the product search box StockSearch is not in the tree on the till"; $script:fails++ }
    $rows=@(Rows 'StockGrid'); Shot "items-$tag-search"
    $names=@(); foreach($r in $rows){ $cn=@(CellNames $r); if($cn.Count -ge 1){ $names+=(($cn | Select-Object -First 3) -join '|') } }
    Say "DIAG staff: $tag product search 'Synthetic' returned $($rows.Count) row(s): $(($names | Select-Object -First 5) -join ' // ')"
    Check ($rows.Count -ge 1) "staff: $tag the product search on the till returns a product (rows $($rows.Count))"
    if($rows.Count -ge 1){
      try{ $rows[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ try{ [void](ClickRow $rows[0] $false) }catch{} }
      Start-Sleep 1
      if($want){
        # l424 (Main, 11:29): the granted half, and the harder half. It presses the button on the till with a stock row selected and requires a window titled
        # «بطاقة الصنف | <name>» carrying the product's name, so it cannot pass while the button is missing, drawn-but-dead, or opening something else.
        $pcb=@(ItemCardButtons) | Select-Object -First 1
        if($pcb){
          try{ $pcb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "INFO staff: $tag pressing the item card failed: $($_.Exception.Message)" }
          Start-Sleep 2
          $cw=$null; foreach($w in @(AllWinsDeep)){ try{ if(([string]$w.Current.Name) -like 'بطاقة الصنف*'){ $cw=$w; break } }catch{} }
          if($cw){
            $ct=[string]$cw.Current.Name; $cb=(@(WinBoxStatics $cw) -join ' / ')
            Say "INFO staff: $tag item card window title [$ct] text [$cb]"; Shot "items-$tag-card-open"
            Check (($ct -like 'بطاقة الصنف*') -and ($ct -like '*Synthetic*') -and ($cb.Length -gt 0)) "staff: $tag the granted cashier presses the item card and gets a card titled for the product, carrying its name and drawn text (title [$ct])"
            try{ $cw.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{}
            Start-Sleep 1
          } else { Say "FAIL staff: $tag pressing the item card opened no window titled بطاقة الصنف"; $script:fails++ }
        } else { Say "FAIL staff: $tag the item card button is missing on the account that holds items, so the granted half is not proven"; $script:fails++ }
      }
      $q=ById $main 'SaleQuantity' 4; if($q){ try{ $q.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('1') }catch{} }
      $ab=ById $main 'AddCartButton' 4
      if($ab){ try{ $ab.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "INFO staff: $tag add to cart failed: $($_.Exception.Message)" } }
      else { Say "FAIL staff: $tag AddCartButton is not in the tree on the till"; $script:fails++ }
      Start-Sleep 2; $cr=@(Rows 'CartGrid'); Shot "items-$tag-cart"
      Check ($cr.Count -ge 1) "staff: $tag the searched product goes into the cart (rows $($cr.Count))"
      # l424 (Main, 11:29): the refusal is a feature and gets its own check, and it runs HERE, with a line already in the cart, because with an empty cart the till may
      # refuse for the empty cart instead and the check would pass on the wrong message. The body text is recorded, not only the title, so the log says which refusal it was.
      $shiftTxt=[string](ValTxt 'ShiftStatusLabel'); Say "INFO staff: $tag shift label with the line in the cart [$shiftTxt]"
      if(($shiftTxt -match 'لا توجد وردية مفتوحة') -or ($shiftTxt -notmatch 'وردية مفتوحة')){
        $pay0=ById $main 'Pay' 4
        if($pay0){
          # l434 (Main, 3:06 PM): the step must prove that no save confirmation appeared at all in this press, not only that the first box it read was the refusal. A
          # confirmation that opened and closed before the read would pass a first-box check, so every dialog is watched from the press until the refusal is up, and any
          # save confirmation anywhere in that window fails the step by name.
          $seen=@(); $refusal=$null; $end=(Get-Date).AddSeconds(12)
          try{ $pay0.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "INFO staff: $tag the no-shift pay attempt failed: $($_.Exception.Message)" }
          do{
            $mm=FindModal
            if($mm){ $st=''; $sb=''
              try{ $st=[string]$mm.Current.Name; $sb=(@(WinBoxStatics $mm) -join ' / ') }catch{}
              $key="$st|$sb"
              if($seen -notcontains $key){ $seen+=$key; Say "MODAL-WATCH items-$tag-noshift saw a dialog: title=[$st] text=[$sb]" }
              if(($st -like '*لم يتم الإجراء*') -and ($sb -like '*افتح ورديتك قبل البيع*')){ $refusal=$mm; break }
              if(($st -like '*تأكيد البيع*') -or ($sb -like '*حفظ بيع*')){ break } }
            Start-Sleep -Milliseconds 120
          } while((Get-Date) -lt $end)
          $confSeen=@($seen | Where-Object { ($_ -like '*تأكيد البيع*') -or ($_ -like '*حفظ بيع*') })
          Check ($confSeen.Count -eq 0) "staff: $tag no save confirmation appears at all while the sale is refused ($($seen.Count) dialog(s) seen in the press: [$($seen -join ' | ')])"
          if($refusal){
            $t0=[string]$refusal.Current.Name; $b0=(@(WinBoxStatics $refusal) -join ' / ')
            Say "MODAL items-$tag-noshift title=[$t0] text=[$b0]"; Shot "items-$tag-noshift"; Dump $refusal "items-$tag-noshift"
            Check (($t0 -like '*لم يتم الإجراء*') -and ($b0 -like '*افتح ورديتك قبل البيع*')) "staff: $tag a sale with no shift open is refused first, before any confirmation, and the refusal says why (title [$t0] text [$b0])"
            $script:curModal=$refusal; [void](ModalDismiss "items-$tag-noshift"); Start-Sleep 1
            $left0=@(Rows 'CartGrid').Count
            Check ($left0 -ge 1) "staff: $tag the refused sale left the cart alone (cart rows $left0)"
          } else { Say "FAIL staff: $tag the till did not refuse a sale with no shift open, and no refusal dialog appeared (dialogs seen: [$($seen -join ' | ')])"; $script:fails++ }
        } else { Say "FAIL staff: $tag the Pay button is not in the tree, so the no-shift refusal could not be exercised"; $script:fails++ }
      } else { Say "GUARD staff: $tag conclusion: a shift is open on this till (label read [$shiftTxt]), so the no-shift refusal cannot be exercised here and nothing was attempted" }
      # l438 (Main, 5:10 PM): a shift is opened for this account first, so the permission sale cannot be refused for having no shift, and the
      # dialog is read by name before anything is pressed, so a refusal can never be counted as a sale.
      $shiftOpen=StShiftOpen $tag
      if($shiftOpen){
        $cartBefore=@(Rows 'CartGrid').Count
        if($cartBefore -lt 1){
          Say "INFO staff: $tag the cart is empty after the shift press; putting the line back before the permission sale"
          $sb2=ById $main 'StockSearch' 4; if($sb2){ try{ $sb2.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('Synthetic') }catch{} }
          Start-Sleep 1; $r2=@(Rows 'StockGrid')
          if($r2.Count -ge 1){
            try{ $r2[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ try{ [void](ClickRow $r2[0] $false) }catch{} }
            Start-Sleep 1
            $q2=ById $main 'SaleQuantity' 4; if($q2){ try{ $q2.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('1') }catch{} }
            $ab2=ById $main 'AddCartButton' 4; if($ab2){ try{ $ab2.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{} }
            Start-Sleep 2 }
          $cartBefore=@(Rows 'CartGrid').Count; Shot "items-$tag-cart-again" }
        Check ($cartBefore -ge 1) "staff: $tag the cart holds the line the permission sale is attempted on (rows $cartBefore)"
        $sold=$false; $refused=$false; $refusalText=''
        $pay=ById $main 'Pay' 4
        if($pay){
          try{ $pay.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "INFO staff: $tag pay failed: $($_.Exception.Message)" }
          $m=WaitModal 10
          if($m){ $script:curModal=$m; $mt=''; $mb=''
            try{ $mt=[string]$m.Current.Name; $mb=(@(WinBoxStatics $m) -join ' / ') }catch{}
            Say "MODAL items-$tag-sale title=[$mt] text=[$mb]"
            if($mb -like '*افتح ورديتك قبل البيع*'){
              Say "FAIL staff: $tag the permission sale was refused for having no open shift, which is not a permission refusal, so this step proves nothing about the permission (title [$mt] text [$mb])"; $script:fails++
              Shot "items-$tag-sale-noshift"; [void](ModalDismiss "items-$tag-sale-noshift") }
            elseif(($mt -like '*تأكيد البيع*') -or ($mb -like '*حفظ بيع*')){
              $d=ModalDescs $m; $y=$null
              if(Get-Command XPickButton -ErrorAction SilentlyContinue){ $y=XPickButton $d 'yes'; if(-not $y){ $y=XPickButton $d 'ok' } }
              if(-not $y){ $y=@($d | Where-Object { $t=[string]$_.type; ($t -like '*Button*') -and ((([string]$_.name) -match '^&?(Yes|نعم)$') -or (([string]$_.id) -match '^(6|CommandButton_6)$')) }) | Select-Object -First 1 }
              if($y){ [void](PressDesc $y "items-$tag-sale" 'Yes'); Start-Sleep 3; $sold=$true }
              else { Say "FAIL staff: $tag the sale confirmation has no Yes/OK button identified; nothing pressed; text [$mb]"; $script:fails++; [void](ModalDismiss "items-$tag-sale") } }
            else {
              $refused=$true; $refusalText="$mt / $mb"
              Say "MODAL staff: $tag the sale was refused, and the refusal by name is [$refusalText]"; Shot "items-$tag-sale-refused"
              $script:curModal=$m; [void](ModalDismiss "items-$tag-sale-refused") } }
          else { Say "FAIL staff: $tag the sale confirmation did not open and no refusal appeared"; $script:fails++ }
        } else { Say "FAIL staff: $tag the Pay button is not in the tree"; $script:fails++ }
        Start-Sleep 1; $left=@(Rows 'CartGrid').Count; Shot "items-$tag-sold"
        Say "INFO staff: $tag status after the sale [$(ValTxt 'StatusLabel')], cart rows $left, sold=$sold, refused=$refused"
        if($refused){ Check ($left -eq $cartBefore) "staff: $tag the refused sale left the cart exactly as it was (rows $left of $cartBefore); the refusal by name is [$refusalText]" }
        Check ($sold -and $left -eq 0) "staff: $tag the sale completed and the cart is empty (rows $left; sold=$sold; refused=$refused; refusal=[$refusalText])"
      } else { Say "NOTEXECUTED staff: $tag no shift could be opened for this account, so the permission sale was not attempted and its refusal was not read" }
    }
    [void](Logout)
  } catch { Say "FAIL staff: $tag items step: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++; StRecover }
}
