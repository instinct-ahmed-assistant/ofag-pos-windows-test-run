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
function RO_Fresh($label){
  $rr=@(RailItems)
  $ii=@(RailMatch @($rr | ForEach-Object { $_.Label }) @($label))
  if($ii.Count -ne 1){ return [pscustomobject]@{ El=$null; N=$rr.Count; Hit=$ii.Count } }
  return [pscustomobject]@{ El=$rr[$ii[0]].El; N=$rr.Count; Hit=1 } }
function RailOnlyRun(){
  Say 'DIAG rail-only: starting; no layout sweep runs before these assertions (main, 5 Dec)'
  $t0=Get-Date
  $js=RO_State
  if(-not $js){ Say "FAIL rail-only: the app wrote no state file at $(RO_StatePath), so navigation cannot be judged"; $script:fails++ }
  foreach($f in @('sel_tab','rail_sync_blocked','rail_names')){ if($js -and $js.PSObject.Properties[$f]){ Say "DIAG rail-only: state field $f = $($js.$f)" } else { Say "INFO rail-only: the state file has no field $f (this build does not publish it)" } }
  $labels=@(@(RailItems) | ForEach-Object { $_.Label } | Where-Object { $_ -ne '' })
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
    if($after){ $selOk++; $ms=[int]((Get-Date)-$t).TotalMilliseconds; $msList+=("$label=$ms"); Say "DIAG rail-only: [$label] navigated by Select() to [$after] in $ms ms"; continue }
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
  Check ($glyph.Count -eq 0) "rail-only: every rail item has readable Arabic text (l377; unreadable $($glyph.Count))"
  # l377's own claim: the selected tab survives a refresh with the sync counter above zero. The refresh is the app's
  # own layout command, which runs here and nowhere earlier in this job. It answers "layout=started" and then walks
  # every page in the background, restoring the original selection when it finishes, so the after-read has to wait for
  # the app's own summary file with done:true (a started answer is not a finished refresh).
  $tabBefore=RO_Tab
  $sum=(RO_StatePath) + '.layout.json'
  try{ if(Test-Path $sum){ Remove-Item $sum -Force } }catch{}
  $r=StateCmd 'layout' 'sweep'
  Say "INFO rail-only: the app's layout refresh answered [$r]; waiting for $sum with done:true"
  $done=$false; $wait0=Get-Date
  while(((Get-Date)-$wait0).TotalSeconds -lt 240){
    Start-Sleep -Milliseconds 500
    try{ if(Test-Path $sum){ $sj=Get-Content $sum -Raw | ConvertFrom-Json; if($sj.done -eq $true){ $done=$true; Say ("DIAG rail-only: the refresh summary is complete after {0:N1} s: pages_checked={1} pages_with_cut_text={2}" -f ((Get-Date)-$wait0).TotalSeconds,$sj.pages_checked,$sj.pages_with_cut_text); break } } }catch{}
  }
  if(-not $done){ Say "INFO rail-only: the refresh wrote no complete summary within 240 s; the after-read is taken anyway and is not a finished-refresh reading" }
  Start-Sleep -Milliseconds 800
  $tabAfter=RO_Tab; $js2=RO_State; $blk=$null
  if($js2 -and $js2.PSObject.Properties['rail_sync_blocked']){ $blk=$js2.rail_sync_blocked }
  Say "DIAG rail-only: tab before=[$tabBefore] after=[$tabAfter] refresh_finished=$done rail_sync_blocked=[$blk]"
  if(-not $done){ Say 'NOTEXECUTED rail-only: the tab-after-a-refresh assertion needs the app to report a finished refresh (the summary file with done:true)'; }
  else { Check ($tabAfter -eq $tabBefore) "rail-only: the selected page is unchanged by the app's own layout refresh (before [$tabBefore], after [$tabAfter])" }
  if($null -eq $blk){ Say 'NOTEXECUTED rail-only: the rail_sync_blocked assertion needs that field in the state file, and this build does not publish it' }
  else { Check ([double]$blk -gt 0) "rail-only: rail_sync_blocked is above zero after the refresh ($blk)" }
  Say ("RAILTIME total_ms={0}" -f [int]((Get-Date)-$t0).TotalMilliseconds)
  if((Verdict) -ne 0){ Say "RESULT FAILED rail-only fails=$($script:fails) notexecuted=$($script:notexec)"; return 1 }
  Say 'RESULT PASSED rail-only'
  return 0 }
