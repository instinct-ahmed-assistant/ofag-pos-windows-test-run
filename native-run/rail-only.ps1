# l378f rail-only: the l377 accessibility assertions, with no layout sweep before them. Every rail item is driven by
# SelectionItemPattern.Select() first, and only the ones that do not navigate are retried with TogglePattern.Toggle().
# Success is the app's own state file reporting a different tab, not a picture and not a bounding box.
# v2 (after the 22:55 run): the rail is re-enumerated from the live tree before EVERY item, because the app rebuilds the
# rail when it navigates and every cached element handle goes stale (18 of 19 items read an empty rect for that reason,
# not because they were off screen). An item that is already the active page is exercised and asserted in place.
function RO_StatePath(){ return $env:POS_UI_STATE }
function RO_State(){ try{ $p=(RO_StatePath); if(-not $p -or -not (Test-Path $p)){ return $null }; return (Get-Content $p -Raw | ConvertFrom-Json) }catch{ return $null } }
function RO_Tab(){ $js=RO_State; if(-not $js){ return '' }; try{ return [string]$js.tab }catch{ return '' } }
function RO_WaitTab($before,$ms){ $end=(Get-Date).AddMilliseconds($ms); do{ Start-Sleep -Milliseconds 100; $t=RO_Tab; if($t -and $t -ne $before){ return $t } }while((Get-Date) -lt $end); return $null }
function RO_HasArabic($s){ return ([regex]::IsMatch([string]$s,'[\u0600-\u06FF]')) }
function RO_IsSelected($el){ try{ return [bool]$el.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Current.IsSelected }catch{ return $false } }
function RO_UiState(){
  # l377 publishes the proof fields through the app's own command channel, not in the JSON state file: the uistate
  # verb writes one line to <state>.cmdresult holding sel_tab, rail_names, rail_nav_checked, rail_sync_blocked and
  # rail_nav_total (MainWindow.Narrow.cs:1479-1480 of the l377 source of record). Reading the JSON for those keys is
  # what produced a false NOTEXECUTED at 22:55.
  $r=StateCmd 'uistate' ''
  if(-not $r){ return $null }
  $o=[ordered]@{ Raw=$r }
  foreach($k in @('sel_tab','rail_sync_blocked','rail_nav_checked','rail_nav_total')){
    $m=[regex]::Match($r,[regex]::Escape($k)+'=([^ ]*)')
    $o[$k]=if($m.Success){ $m.Groups[1].Value } else { $null } }
  return [pscustomobject]$o }
function RO_Fresh($label){
  $rr=@(RailItems)
  $ii=@(RailMatch @($rr | ForEach-Object { $_.Label }) @($label))
  if($ii.Count -ne 1){ return [pscustomobject]@{ El=$null; N=$rr.Count; Hit=$ii.Count } }
  return [pscustomobject]@{ El=$rr[$ii[0]].El; N=$rr.Count; Hit=1 } }
function RO_SyncCase($label){
  # Main, 5 Dec: keep the store-link page as its own named check. Visiting it took the rail from 19 items to 3 and then
  # to 0 in the 22:58 run, and a colleague who opens it must not be left with a short menu. Three outcomes are
  # distinguished, and the counters say which one it is: the rail comes back after leaving the page (PASS), the rail
  # stays short (a product defect, FAIL with the counts), or Select() was held off and rail_sync_blocked rose (the guard,
  # a FINDING rather than a defect).
  Say "SYNCPAGE rail-only: the store-link case begins on [$label]"
  $before=@(RailItems).Count
  $u0=RO_UiState
  Say ("SYNCPAGE rail-only: before, rail items={0} tab=[{1}] rail_nav_checked={2} rail_sync_blocked={3}" -f $before,$(if($u0){$u0.sel_tab}else{RO_Tab}),$(if($u0){$u0.rail_nav_checked}else{'n/a'}),$(if($u0){$u0.rail_sync_blocked}else{'n/a'}))
  $item=RO_Fresh $label
  if(-not $item.El){ Say "SYNCPAGE FAIL rail-only: [$label] is not in the live rail ($($item.Hit) match of $($item.N) items), so the case cannot run"; $script:fails++; return }
  $tabBefore=RO_Tab
  $el=EnsureRailVisible $item.El ("sync-$label") @($label)
  if(-not $el){ Say "SYNCPAGE FAIL rail-only: [$label] is not visible inside the rail viewport"; $script:fails++; return }
  $sel=$false; try{ $el.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $sel=$true }catch{ Say "SYNCPAGE INFO rail-only: Select() on [$label] threw: $($_.Exception.Message)" }
  $after=if($sel){ RO_WaitTab $tabBefore 4000 } else { $null }
  Start-Sleep -Milliseconds 900
  $during=@(RailItems).Count
  $u1=RO_UiState
  Say ("SYNCPAGE rail-only: after opening it, rail items={0} tab=[{1}] rail_nav_checked={2} rail_sync_blocked={3}" -f $during,$(if($u1){$u1.sel_tab}else{RO_Tab}),$(if($u1){$u1.rail_nav_checked}else{'n/a'}),$(if($u1){$u1.rail_sync_blocked}else{'n/a'}))
  if(-not $after -and $u0 -and $u1 -and ([double]$u1.rail_sync_blocked -gt [double]$u0.rail_sync_blocked)){
    Say ("FINDING rail-only: Select() on [$label] did not move the page and rail_sync_blocked rose from {0} to {1}, so the guard held a programmatic check off rather than the rail failing" -f $u0.rail_sync_blocked,$u1.rail_sync_blocked) }
  elseif(-not $after){ Say "SYNCPAGE FAIL rail-only: Select() on [$label] did not move the page and the guard counters did not move either"; $script:fails++ }
  # leave the page again by selecting the first rail item, then count what a colleague would be left with
  $first=@(RailItems)
  if($first.Count -eq 0){ Say "SYNCPAGE FAIL rail-only: the rail reports no items at all after opening [$label]"; $script:fails++; return }
  $firstLabel=$first[0].Label
  $tabNow=RO_Tab
  try{ $first[0].El.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ Say "SYNCPAGE INFO rail-only: leaving by [$firstLabel] threw: $($_.Exception.Message)" }
  $back=RO_WaitTab $tabNow 4000
  Start-Sleep -Milliseconds 900
  $end=@(RailItems).Count
  $u2=RO_UiState
  Say ("SYNCPAGE rail-only: after leaving it by [$firstLabel], rail items={0} tab=[{1}] rail_nav_checked={2} rail_sync_blocked={3}" -f $end,$(if($u2){$u2.sel_tab}else{RO_Tab}),$(if($u2){$u2.rail_nav_checked}else{'n/a'}),$(if($u2){$u2.rail_sync_blocked}else{'n/a'}))
  if($during -lt $before){ Say ("SYNCPAGE DIAG rail-only: the rail was {0} items before, {1} while the store-link page was open, {2} after leaving it" -f $before,$during,$end) }
  Check ($end -eq $before) "rail-only: the rail returns to $before items after leaving the store-link page (was $before, $during while it was open, $end after leaving)"
  if($back){ Say "SYNCPAGE PASS rail-only: leaving the store-link page navigated to [$back]" } }
function RailOnlyRun(){
  Say 'DIAG rail-only: starting; no layout sweep runs before these assertions (main, 5 Dec)'
  $t0=Get-Date
  $js=RO_State
  if(-not $js){ Say "FAIL rail-only: the app wrote no state file at $(RO_StatePath), so navigation cannot be judged"; $script:fails++ }
  $u0=RO_UiState
  if($u0){ Say ("DIAG rail-only: uistate at start: sel_tab=[{0}] rail_nav_checked={1} rail_sync_blocked={2} rail_nav_total={3}" -f $u0.sel_tab,$u0.rail_nav_checked,$u0.rail_sync_blocked,$u0.rail_nav_total) }
  else { Say 'INFO rail-only: the uistate command produced no answer, so the proof fields are unavailable in this run' }
  # the rail renders a moment after the sign-in. The 23:12 run enumerated an empty tree and reported 0 items, which made
  # every later line meaningless, so the rail is waited for as a real app fact rather than assumed ready.
  $labels=@(); $rw=Get-Date
  while(((Get-Date)-$rw).TotalSeconds -lt 30){
    $labels=@(@(RailItems) | ForEach-Object { $_.Label } | Where-Object { $_ -ne '' })
    if($labels.Count -gt 0){ break }
    Say "DIAG rail-only: the rail reports no items yet at $([int]((Get-Date)-$rw).TotalSeconds)s; waiting for it to render"
    Start-Sleep -Milliseconds 700 }
  if($labels.Count -eq 0){ Say 'FAIL rail-only: the rail never reported an item within 30 s of the sign-in'; $script:fails++ }
  Say "DIAG rail-only: the app reports $($labels.Count) rail items; the rail is re-enumerated before each one"
  $selOk=0; $togOk=0; $already=0; $neither=@(); $glyph=@(); $msList=@()
  foreach($label in $labels){
    $item=RO_Fresh $label
    if(-not $item.El){ Say "FAIL rail-only: [$label] is not in the live rail ($($item.Hit) match of $($item.N) items)"; $script:fails++; $neither+=$label; continue }
    $el=$item.El
    if(-not (RO_HasArabic $label)){ $glyph+=$label; Say "FAIL rail-only: [$label] carries no readable Arabic text"; $script:fails++; $neither+=$label; continue }
    $before=RO_Tab
    if(RO_IsSelected $el){
      $t=Get-Date; $threw=$null
      try{ $el.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ $threw=$_.Exception.Message }
      $ms=[int]((Get-Date)-$t).TotalMilliseconds
      $after=RO_Tab
      if($threw){ Say "FAIL rail-only: [$label] is the active page and Select() threw: $threw"; $script:fails++; $neither+=$label; continue }
      if($after -ne $before){ Say "DIAG rail-only: [$label] was already the active page and Select() moved the tab from [$before] to [$after] in $ms ms"; $msList+=("$label=already->$after,$ms ms"); $selOk++ }
      else { $already++; Say "DIAG rail-only: [$label] is already the active page [$before]; Select() was accepted and left it in place in $ms ms"; $msList+=("$label=already,$ms ms") }
      continue }
    $el=EnsureRailVisible $el ("ro-$label") @($label)
    if(-not $el){ Say "FAIL rail-only: [$label] is not visible inside the rail viewport, so it cannot be driven"; $script:fails++; $neither+=$label; continue }
    $t=Get-Date; $sel=$false
    try{ $el.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $sel=$true }catch{ Say "INFO rail-only: [$label] Select() threw: $($_.Exception.Message)" }
    $after=$null; if($sel){ $after=RO_WaitTab $before 3000 }
    if($after){
      $selOk++; $ms=[int]((Get-Date)-$t).TotalMilliseconds; $msList+=("$label=$ms"); Say "DIAG rail-only: [$label] navigated by Select() to [$after] in $ms ms"
      # a page that shortens the rail would strand every later item, so the count is checked and recovered from, logged
      $rc=@(RailItems).Count
      if($rc -lt $total -and $labels.Count -gt 0){
        Say "RAILDROP rail-only: after [$label] the rail reports $rc items where it reported $total at the start; returning to [$($labels[0])] before the next item"
        $rb=RO_Fresh $labels[0]
        if($rb.El){ $tb=RO_Tab; try{ $rb.El.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{}; $bk=RO_WaitTab $tb 4000; Start-Sleep -Milliseconds 700; Say "RAILDROP rail-only: after returning to [$($labels[0])] the rail reports $(@(RailItems).Count) items, tab=[$(RO_Tab)] back=[$bk]" }
        else { Say "RAILDROP FAIL rail-only: [$($labels[0])] is not in the live rail either, so the run cannot recover" } }
      continue }
    $tog=$false
    try{ $el.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Toggle(); $tog=$true }catch{ }
    if(-not $tog){ try{ $tp=$null; if($el.TryGetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern,[ref]$tp)){ $tp.Toggle(); $tog=$true } }catch{} }
    if($tog){ $after=RO_WaitTab $before 3000; if($after){ $togOk++; $ms=[int]((Get-Date)-$t).TotalMilliseconds; $msList+=("$label=toggle,$ms ms"); Say "DIAG rail-only: [$label] navigated by Toggle() to [$after] in $ms ms"; continue } }
    $item2=RO_Fresh $label
    $rect=if($item2.El){ RectText $item2.El.Current.BoundingRectangle } else { 'not found' }
    Say "FINDING rail-only: [$label] did not navigate by Select() and did not navigate by Toggle(); after the attempts it is selected=$(if($item2.El){RO_IsSelected $item2.El}else{'n/a'}) rect=$rect tab=[$(RO_Tab)]"
    Say "FAIL rail-only: [$label] did not navigate by Select() and did not navigate by Toggle()"
    $script:fails++; $neither+=$label }
  $total=$labels.Count
  Say ("RAILSUM items={0} select_ok={1} toggle_ok={2} already_active={3} neither={4} ms=[{5}]" -f $total,$selOk,$togOk,$already,$neither.Count,($msList -join ', '))
  Check ((($selOk+$already) -eq $total)) "rail-only: every rail item is either the active page or navigates by SelectionItemPattern.Select() alone (select_ok=$selOk already=$already of $total)"
  Check ((($selOk+$togOk+$already) -eq $total)) "rail-only: every rail item is the active page or navigates by Select() or by Toggle() ($($selOk+$togOk+$already) of $total)"
  if($glyph.Count){ Say "DIAG rail-only: items with no readable Arabic label: [$($glyph -join ' | ')]" }
  $syncLabel=@($labels | Where-Object { $_ -like '*ربط المتجر*' })
  if($syncLabel.Count -eq 1){ RO_SyncCase $syncLabel[0] } else { Say "SYNCPAGE INFO rail-only: the store-link item was not found among the labels, so its case did not run" }
  Check ($glyph.Count -eq 0) "rail-only: every rail item has readable Arabic text (l377; unreadable $($glyph.Count))"
  # l377's own claim: the open page survives a refresh, the guard holds the programmatic checks off, and the counters
  # prove both. The refresh is the app's own layout command; it answers "layout=started" and then walks every enabled
  # page in the background, restoring the original selection when it ends, so nothing is read until the app's own
  # summary file says done:true. A refresh that opens no other page proves nothing and is reported as such.
  $uBefore=RO_UiState
  $tabBefore=if($uBefore){ $uBefore.sel_tab } else { RO_Tab }
  $sum=(RO_StatePath) + '.layout.json'
  try{ if(Test-Path $sum){ Remove-Item $sum -Force } }catch{}
  $r=StateCmd 'layout' 'sweep'
  Say "INFO rail-only: the app's layout refresh answered [$r]; waiting for $sum with done:true"
  $done=$false; $pages=0; $cut=0; $wait0=Get-Date
  while(((Get-Date)-$wait0).TotalSeconds -lt 300){
    Start-Sleep -Milliseconds 500
    try{ if(Test-Path $sum){ $sj=Get-Content $sum -Raw | ConvertFrom-Json; if($sj.done -eq $true){ $done=$true; $pages=[int]$sj.pages_checked; $cut=[int]$sj.pages_with_cut_text; break } } }catch{}
  }
  $elapsed=[math]::Round(((Get-Date)-$wait0).TotalSeconds,1)
  if($done){ Say "DIAG rail-only: the refresh finished in $elapsed s, pages_checked=$pages pages_with_cut_text=$cut" }
  else { Say "INFO rail-only: the refresh wrote no complete summary within 300 s (elapsed $elapsed s); nothing is asserted about the page" }
  Start-Sleep -Milliseconds 800
  $uAfter=RO_UiState
  $tabAfter=if($uAfter){ $uAfter.sel_tab } else { RO_Tab }
  Say ("DIAG rail-only: sel_tab before=[{0}] after=[{1}] refresh_finished={2} pages_checked={3} elapsed_s={4}" -f $tabBefore,$tabAfter,$done,$pages,$elapsed)
  if(-not $done){ Say 'NOTEXECUTED rail-only: the page-after-a-refresh assertion needs the app to report a finished refresh (the summary file with done:true)' }
  elseif($pages -lt 2){ Say "NOTEXECUTED rail-only: the refresh opened $pages page(s), so a page that came back unchanged proves nothing"; }
  else { Check ($tabAfter -eq $tabBefore) "rail-only: the open page is unchanged by the app's own layout refresh (before [$tabBefore], after [$tabAfter], $pages pages opened, $elapsed s)" }
  if(-not $uAfter){ Say 'NOTEXECUTED rail-only: the guard counters need the uistate command, which did not answer in this run' }
  else {
    Check ([double]$uAfter.rail_nav_checked -gt 0) "rail-only: rail_nav_checked is above zero, so the Checked path a screen reader uses was exercised ($($uAfter.rail_nav_checked) of $($uAfter.rail_nav_total))"
    Check ([double]$uAfter.rail_sync_blocked -gt 0) "rail-only: rail_sync_blocked is above zero after the refresh, so the guard held at least one programmatic check off ($($uAfter.rail_sync_blocked))" }
  Say ("RAILTIME total_ms={0}" -f [int]((Get-Date)-$t0).TotalMilliseconds)
  if((Verdict) -ne 0){ Say "RESULT FAILED rail-only fails=$($script:fails) notexecuted=$($script:notexec)"; return 1 }
  Say 'RESULT PASSED rail-only'
  return 0 }
