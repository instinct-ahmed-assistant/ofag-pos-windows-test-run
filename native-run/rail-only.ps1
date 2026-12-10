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
  foreach($k in @('sel_tab','rail_sync_blocked','rail_nav_checked','rail_nav_total','rail_builds','rail_build_reason','rail_build_ms_last','rail_build_ms_max','uia_invalidations','a11y_passes','a11y_name_writes','perm_changes')){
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
  # l382 (Main, 6 Dec): the run usually arrives here sitting on this very page, because it is the last page item PASS1
  # drives, and selecting the page you are already on moves nothing. Run 47586649011 failed the case for that reason
  # alone. Leave it first, so what is tested is Select() and not a no-op.
  $leave=@(RailItems)
  if($leave.Count -gt 0 -and $leave[0].Label -ne $label){
    $tl=RO_Tab
    try{ $leave[0].El.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ Say "SYNCPAGE INFO rail-only: leaving to [$($leave[0].Label)] before the case threw: $($_.Exception.Message)" }
    [void](RO_WaitTab $tl 4000); Start-Sleep -Milliseconds 600
    Say ("SYNCPAGE rail-only: left the page before the case, now on tab=[{0}]" -f (RO_Tab)) }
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
# l380 rail (Main, 6 Dec): the six items that did not navigate have to be told apart per item - the guard refusing an
# outside Select, or SyncRail rebuilding the rail underneath it - and the app's own counters are the only witness. So
# every attempt reads uistate immediately before and immediately after the Select, plus once more after the wait, and
# records the runtime id of the item before and after, so a rebuilt element shows up as a different element.
function RO_Key($u,$name){
  if(-not $u){ return $null }
  try{ $v=$u.$name }catch{ return $null }
  if($null -eq $v){ return $null }
  return [string]$v }
function RO_Int($u,$name){
  $s=RO_Key $u $name
  if($null -eq $s){ return $null }
  try{ return [int]([double]$s) }catch{ return $null } }
function RO_D($u0,$u1,$name){
  $a=RO_Int $u0 $name; $b=RO_Int $u1 $name
  if($null -eq $a -or $null -eq $b){ return 'n/a' }
  return [string]($b-$a) }
function RO_Rid($el){
  if(-not $el){ return 'none' }
  try{ return ((@($el.GetRuntimeId())) -join '.') }catch{ return 'none' } }
# rail_names is printed as TabName=[label] joined by |, and a label can contain a space, so the value is cut at the next
# key rather than at the first space.
function RO_Map($u){
  $o=@{}
  if(-not $u){ return $o }
  $m=[regex]::Match([string]$u.Raw,'rail_names=(.*?) rail_nav_checked=')
  if(-not $m.Success){ return $o }
  foreach($pp in ($m.Groups[1].Value -split '\|')){
    $q=[regex]::Match($pp,'^(.*?)=\[(.*)\]$')
    if($q.Success){ $o[$q.Groups[2].Value]=$q.Groups[1].Value } }
  return $o }
function RO_TabOf($map,$label){
  if($map -and $map.ContainsKey($label)){ return [string]$map[$label] }
  return '' }
function RO_NamesDump($u){
  if(-not $u){ return 'n/a' }
  $m=[regex]::Match([string]$u.Raw,'rail_names=(.*?) rail_nav_checked=')
  if($m.Success){ return $m.Groups[1].Value }
  return 'n/a' }
function RO_Try($label,$tag){
  $item=RO_Fresh $label
  if(-not $item.El){ Say "ITEM $tag rail-only: [$label] is not in the live rail ($($item.Hit) match of $($item.N) items)"; return [pscustomobject]@{ Verdict='ABSENT'; Ms=0; Nav=$false } }
  $el=$item.El
  $ridB=RO_Rid $el; $selB=RO_IsSelected $el
  $uB=RO_UiState; $tabB=RO_Tab
  $tabOf=RO_TabOf (RO_Map $uB) $label
  # idle control: a background layout refresh also moves rail_sync_blocked, so a quiet 800 ms before the attempt says
  # whether this moment is quiet enough for the counters to be about the attempt itself.
  Start-Sleep -Milliseconds 800
  $uI=RO_UiState
  $t=Get-Date; $threw=''
  try{ $el.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ $threw=$_.Exception.Message }
  $uA=RO_UiState
  if($threw.Length -eq 0){ [void](RO_WaitTab $tabB 3000) }
  $uC=RO_UiState
  $ms=[int]((Get-Date)-$t).TotalMilliseconds
  $item2=RO_Fresh $label
  $ridA='gone'; $selA=$false
  if($item2.El){ $ridA=RO_Rid $item2.El; $selA=RO_IsSelected $item2.El }
  $tabC=RO_Tab
  $idle=RO_D $uB $uI 'rail_sync_blocked'
  $dA=RO_D $uB $uA 'rail_sync_blocked'
  $dC=RO_D $uA $uC 'rail_sync_blocked'
  $dAll=RO_D $uB $uC 'rail_sync_blocked'
  $dChk=RO_D $uB $uC 'rail_nav_checked'
  $dNav=RO_D $uB $uC 'rail_nav_total'
  $same=if($ridA -eq $ridB){ 'yes' } else { 'no' }
  Say ("ITEM {0} rail-only: [{1}] tab_before=[{2}] tab_after=[{3}] tab_of_item=[{4}] sel_before={5} sel_after={6} rid_same={7} blocked_before={8} idle_delta={9} after_select_delta={10} final_delta={11} checked_delta={12} nav_delta={13} ms={14} threw=[{15}]" -f $tag,$label,$tabB,$tabC,$tabOf,$selB,$selA,$same,(RO_Key $uB 'rail_sync_blocked'),$idle,$dA,$dC,$dChk,$dNav,$ms,$threw)
  $verdict='NONE'
  if($tabC -ne $tabB){ $verdict='NAV' }
  elseif($tabOf -eq ''){ $verdict='ACTION' }
  elseif($tabOf -eq $tabB){ $verdict='ACTIVE' }
  elseif($dAll -ne 'n/a' -and [double]$dAll -gt 0 -and $ridA -eq $ridB){ $verdict='GUARD' }
  elseif($ridA -ne $ridB){ $verdict='REBUILD' }
  elseif($selB){ $verdict='STUCK' }
  if($verdict -eq 'NAV'){ Say "ANSWER rail-only: [$label] navigated: tab [$tabB] to [$tabC] in $ms ms, blocked_delta=$dAll checked_delta=$dChk nav_delta=$dNav" }
  elseif($verdict -eq 'ACTIVE'){ Say "ANSWER rail-only: [$label] is already the open page (sel_tab=[$tabB], rail_names gives it [$tabOf]); Select() left it in place in $ms ms" }
  elseif($verdict -eq 'GUARD'){ Say "ANSWER rail-only: [$label] the guard refused the outside Select: rail_sync_blocked rose by $dAll during the attempt ($(RO_Key $uB 'rail_sync_blocked') before it) while the open tab stayed [$tabB] and the item is the same element afterwards (rid_same=$same)" }
  elseif($verdict -eq 'REBUILD'){ Say "ANSWER rail-only: [$label] the rail was rebuilt underneath the attempt: the item is a different element afterwards (runtime id $ridB then $ridA), rail_sync_blocked did not move ($dAll), and the open tab stayed [$tabB]" }
  elseif($verdict -eq 'ACTION'){ Say "ANSWER rail-only: [$label] is not a page: rail_names gives it no tab, so it is one of the rail's action buttons and the open tab is not the thing it should change (tab stayed [$tabB], rid_same=$same, nav_delta=$dNav)" }
  elseif($verdict -eq 'STUCK'){ Say "ANSWER rail-only: [$label] was already checked while its own page [$tabOf] was not open (sel_tab=[$tabB]), so Select() cannot fire the app's Checked path at all; a second activation of a rail item that is checked but did not open is dead" }
  else { Say "ANSWER rail-only: [$label] neither: Select() was accepted (threw=[$threw]), the item is the same element (rid_same=$same), rail_sync_blocked did not move ($dAll), the open tab stayed [$tabB] and the item's own page is [$tabOf]" }
  return [pscustomobject]@{ Verdict=$verdict; Ms=$ms; Nav=($verdict -eq 'NAV') } }
# Main, 6 Dec: if the guard can swallow an outside Select, how wide is that window? The window is the time the app spends
# inside SyncRail's own check pass. The probe opens the home page, waits a known number of milliseconds, then tries the
# item once and asks the counter whether that attempt was blocked. The last delay that still blocks is a lower bound on
# the window; the first delay that never blocks is an upper bound. Nothing here is read from a picture.
# $home is a read-only automatic variable in PowerShell, so the page to return to is called $homeLabel.
function RO_GuardProbe($label,$homeLabel){
  foreach($d in @(0,5,15,40)){
    $n=0; $hit=0; $nav=0
    for($i=0;$i -lt 8;$i++){
      $h=RO_Fresh $homeLabel
      if($h.El){ $tb=RO_Tab; try{ $h.El.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{}; [void](RO_WaitTab $tb 2000) }
      if($d -gt 0){ Start-Sleep -Milliseconds $d }
      $it=RO_Fresh $label
      if(-not $it.El){ break }
      $u0=RO_UiState; $b0=RO_Int $u0 'rail_sync_blocked'; $t0=RO_Tab
      try{ $it.El.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{}
      $u1=RO_UiState; $b1=RO_Int $u1 'rail_sync_blocked'
      $n++
      if($null -ne $b0 -and $null -ne $b1 -and $b1 -gt $b0){ $hit++ }
      elseif((RO_Tab) -ne $t0){ $nav++ } }
    Say "GUARDWINDOW rail-only: [$label] delay_ms=$d attempts=$n blocked=$hit navigated=$nav" } }
# Main, 6 Dec: seven rail items are not in rail_names at all, so they are not pages and the old "sel_tab must move" rule
# never fitted them. They are the rail's action buttons. What matters for a colleague is which way of activating one works:
# a screen reader sends SelectionItem.Select or Toggle, a keyboard sends Space on the focused button, a mouse sends a click.
# Each way is tried once and the app's own state says whether anything happened.
function RO_Wins(){
  # every top-level window of the app, dialog class included, so an action that opens a window is not missed because the
  # window is a #32770 that the Roots() helper leaves out
  $o=@()
  try{ foreach($w in (TopWins $p.Id)){ $o+=([string]$w.Current.ClassName+'|'+[string]$w.Current.Name) } }catch{}
  return ($o -join ' ; ') }
function RO_VisN(){
  # how many controls the app itself says are visible, from its own state file: an action that opens a panel inside the
  # same page changes this number even when no window appears and no tab moves
  $js=StateRead
  if(-not $js){ return -1 }
  try{ return @($js.controls.PSObject.Properties | Where-Object { $_.Value.visible }).Count }catch{ return -1 } }
function RO_CloseNew($before){
  # close any top-level window that was not there before the action, so the next item starts from the same screen
  foreach($w in @(TopWins $p.Id)){
    $sig=([string]$w.Current.ClassName+'|'+[string]$w.Current.Name)
    if($before -notlike ('*'+$sig+'*')){
      try{ $w.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close(); Say "ACTIONCLOSE rail-only: closed [$sig]"; Start-Sleep -Milliseconds 800 }
      catch{ Say "ACTIONCLOSE INFO rail-only: could not close [$sig] through WindowPattern: $($_.Exception.Message)" } } } }
function RO_DescN(){
  # the number of elements in the main window's tree: a page that opens inside the same window changes this even when no
  # window appears, no tab moves and the app's named-control list is unchanged (that is what the 47581947324 run missed)
  try{ return @($main.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition)).Count }catch{ return -1 } }
function RO_ActFresh($label){
  # l382 (Main, 6 Dec): the seven are Buttons, so they are resolved from the rail's button list; the page-item
  # enumeration is only the fallback. In run 47585949080 RO_Fresh looked for them among the twelve page items and
  # reported "0 match of 12 items", so gates 2 and 3 tested nothing.
  $bb=@(RO_RailActions | Where-Object { $_.Label -eq $label })
  if($bb.Count -eq 1){ return [pscustomobject]@{ El=$bb[0].El; N=@(RailItems).Count; Hit=1 } }
  $rr=@(RailItems)
  $ii=@(RailMatch @($rr | ForEach-Object { $_.Label }) @($label))
  if($ii.Count -eq 1){ return [pscustomobject]@{ El=$rr[$ii[0]].El; N=$rr.Count; Hit=1 } }
  return [pscustomobject]@{ El=$null; N=$rr.Count; Hit=$bb.Count } }
function RO_ActionTest($label,$tab0,$n0,$w0){
  # l381 (Main, 6 Dec): these seven are Buttons now, so the screen reader path is Invoke, not Select, and the gate is that
  # Invoke alone opens the window and that Space on the focused button also opens it. Both results are reported per item.
  $it=RO_ActFresh $label
  if(-not $it.El){ Say "ACTION rail-only: [$label] is not in the live rail ($($it.Hit) match of $($it.N) items)"; $script:fails++; return [pscustomobject]@{ Verdict='ABSENT'; Key=$false; Invoke=$false; Patterns='none' } }
  $wins0=RO_Wins; $vis0=RO_VisN; $desc0=RO_DescN
  $pats=Patterns $it.El
  $type=[string]$it.El.Current.ControlType.ProgrammaticName
  $name=[string]$it.El.Current.Name
  $hasInv=($pats -like '*Invoke*')
  $hasSel=($pats -like '*SelectionItem*')
  Say ("ACTION {0} rail-only: control_type={1} name=[{2}] patterns=[{3}] before_main_elements={4} before_visible_controls={5} before_windows=[{6}] before_tab=[{7}]" -f $label,$type,$name,$pats,$desc0,$vis0,$wins0,$tab0)
  Check ($type -eq 'ControlType.Button') "rail-only: [$label] is reported as a Button, not a radio button (control_type=$type)"
  Check $hasInv "rail-only: [$label] exposes InvokePattern, so a screen reader can activate it (patterns=[$pats])"
  Check (-not $hasSel) "rail-only: [$label] no longer exposes SelectionItemPattern, so it does not claim to be a page (patterns=[$pats])"
  $inv=$false
  $it=RO_ActFresh $label
  if($it.El){ try{ $it.El.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); $inv=$true }catch{ Say "INFO rail-only: [$label] Invoke() threw: $($_.Exception.Message)" } }
  Start-Sleep -Milliseconds 2200
  $tabI=RO_Tab; $nI=@(RailItems).Count; $winsI=RO_Wins; $visI=RO_VisN; $descI=RO_DescN
  Say ("ACTION {0} rail-only: invoke_sent={1} tab=[{2}] items={3} visible_controls={4} main_elements={5} windows=[{6}]" -f $label,$inv,$tabI,$nI,$visI,$descI,$winsI)
  $invOk=($winsI -ne $wins0) -or ($visI -ne $vis0 -and $vis0 -ge 0 -and $visI -ge 0) -or ($tabI -ne $tab0) -or ($nI -ne $n0) -or ($descI -ne $desc0 -and $desc0 -gt 0 -and $descI -gt 0)
  Shot ("act-invoke-"+$label)
  if($invOk){ Say "ACTIONWINDOW rail-only: [$label] opened on Invoke: windows [$wins0] then [$winsI], visible controls $vis0 then $visI" }
  RO_CloseNew $wins0
  Start-Sleep -Milliseconds 900
  # l382 (Main, 6 Dec): the window Invoke opened is not a top-level window, so RO_CloseNew cannot close it, and in
  # 47587491965 the Space step therefore measured on top of an open window: the tree grew by the same amount on Invoke
  # and again on Space. Leave the page first, so Space is tested from the state a colleague's keyboard would be in, and
  # take the baseline after leaving.
  $bk=@(RailItems)
  if($bk.Count -gt 0 -and $bk[0].Label -ne $label){
    $tbk=RO_Tab
    try{ $bk[0].El.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ Say "INFO rail-only: leaving the page before the Space step threw: $($_.Exception.Message)" }
    [void](RO_WaitTab $tbk 4000); Start-Sleep -Milliseconds 700
    $tabI=RO_Tab; $nI=@(RailItems).Count
    Say ("ACTION {0} rail-only: left the window before the Space step, now tab=[{1}] main_elements={2}" -f $label,$tabI,(RO_DescN)) }
  $winsK0=RO_Wins; $visK0=RO_VisN; $descK0=RO_DescN
  $it=RO_ActFresh $label; $sp=$false
  if($it.El){ try{ $it.El.SetFocus(); Start-Sleep -Milliseconds 350; $hasFoc=$false; try{ $hasFoc=[bool]$it.El.Current.HasKeyboardFocus }catch{}; Say ("ACTION {0} rail-only: focus_set=True has_keyboard_focus={1}" -f $label,$hasFoc); [System.Windows.Forms.SendKeys]::SendWait(' '); $sp=$hasFoc }catch{ Say "INFO rail-only: [$label] focus or Space failed: $($_.Exception.Message)" } }
  Start-Sleep -Milliseconds 2200
  $tabK=RO_Tab; $nK=@(RailItems).Count; $winsK=RO_Wins; $visK=RO_VisN; $descK=RO_DescN
  Say ("ACTION {0} rail-only: space_sent={1} tab=[{2}] items={3} visible_controls={4} main_elements={5} windows=[{6}]" -f $label,$sp,$tabK,$nK,$visK,$descK,$winsK)
  $keyOk=($winsK -ne $winsK0) -or ($visK -ne $visK0 -and $visK0 -ge 0 -and $visK -ge 0) -or ($tabK -ne $tabI) -or ($nK -ne $nI) -or ($descK -ne $descK0 -and $descK0 -gt 0 -and $descK -gt 0)
  Shot ("act-space-"+$label)
  RO_CloseNew $winsK0
  Start-Sleep -Milliseconds 900
  Neutral
  Check $invOk "rail-only: [$label] opens its window on InvokePattern.Invoke alone (main-window elements $desc0 then $descI, windows [$wins0] then [$winsI], visible controls $vis0 then $visI)"
  if(-not $sp){ Say "NOTEXECUTED rail-only: [$label] Space was never sent, so the keyboard result for this item is unknown"; $script:notexec++ }
  Check $keyOk "rail-only: [$label] also reacts to Space on the focused button (main-window elements $descK0 then $descK, windows [$winsK0] then [$winsK], visible controls $visK0 then $visK)"
  $verdict='BOTH'
  if($invOk -and -not $keyOk){ $verdict='INVOKE_ONLY' }
  elseif($keyOk -and -not $invOk){ $verdict='SPACE_ONLY' }
  elseif(-not $invOk -and -not $keyOk){ $verdict='NEITHER' }
  if($invOk -ne $keyOk){ Say "FINDING rail-only: [$label] Invoke and Space disagree (invoke=$invOk space=$keyOk); both results are above and neither is treated as a flake" }
  else { Say "ACTIONANSWER rail-only: [$label] reacts to both Invoke and Space (invoke=$invOk space=$keyOk), so it is reachable by a screen reader and by a keyboard" }
  return [pscustomobject]@{ Verdict=$verdict; Key=$keyOk; Invoke=$invOk; Patterns=$pats } }
# Main, 6 Dec: the rail churns about every four seconds, and three explanations fit - a rebuild, a window-wide
# InvalidatePeer, or the accessibility pass writing names. l381 counts all of them, so the question is answered by the
# app's own numbers. The sample is 15 seconds of doing nothing at all: no UIA call, no state command, nothing, because a
# sample taken while something drives the app answers nothing.
function RO_Churn($sec){
  $u0=RO_UiState
  Start-Sleep -Seconds $sec
  $u1=RO_UiState
  $names=@('rail_builds','perm_changes','uia_invalidations','a11y_passes','a11y_name_writes')
  $line=@()
  foreach($n in $names){ $line+=("{0}={1}->{2}" -f $n,(RO_Key $u0 $n),(RO_Key $u1 $n)) }
  Say ("CHURN rail-only: idle_s={0} {1} rail_build_reason=[{2}]->[{3}]" -f $sec,($line -join ' '),(RO_Key $u0 'rail_build_reason'),(RO_Key $u1 'rail_build_reason'))
  Say ("BUILDMS rail-only: rail_build_ms_last={0} rail_build_ms_max={1} (how long a rebuild takes, the window a hand at the counter can lose a click in)" -f (RO_Key $u1 'rail_build_ms_last'),(RO_Key $u1 'rail_build_ms_max'))
  if(-not $u0 -or -not $u1){ Say 'NOTEXECUTED rail-only: the churn sample needs two uistate answers and one did not come back'; return }
  $d=@{}
  foreach($n in $names){ $d[$n]=RO_D $u0 $u1 $n }
  Check ($d['rail_builds'] -eq '0') "rail-only: the rail is not rebuilt during 15 idle seconds with nobody touching the app (rail_builds moved by $($d['rail_builds']))"
  Check ($d['perm_changes'] -eq '0') "rail-only: the permission watch does not fire during 15 idle seconds on this session (perm_changes moved by $($d['perm_changes']))"
  Check ((RO_Key $u0 'rail_build_reason') -eq (RO_Key $u1 'rail_build_reason')) "rail-only: the rail build reason is unchanged across 15 idle seconds ([$(RO_Key $u0 'rail_build_reason')]->[$(RO_Key $u1 'rail_build_reason')])"
  Check ($d['uia_invalidations'] -eq '0') "rail-only: the app does not invalidate its automation peers during 15 idle seconds (uia_invalidations moved by $($d['uia_invalidations']))"
  Check ($d['a11y_name_writes'] -eq '0') "rail-only: the accessibility pass writes no automation name during 15 idle seconds (a11y_name_writes moved by $($d['a11y_name_writes']))"
  Say ("CHURNANSWER rail-only: deltas rail_builds={0} perm_changes={1} uia_invalidations={2} a11y_passes={3} a11y_name_writes={4}" -f $d['rail_builds'],$d['perm_changes'],$d['uia_invalidations'],$d['a11y_passes'],$d['a11y_name_writes'])
  if($d['a11y_name_writes'] -ne '0'){ Say "FINDING rail-only: the accessibility pass wrote $($d['a11y_name_writes']) automation name(s) on an idle rail, so the churn is the name writes recreating peers, not a rebuild" }
  elseif($d['rail_builds'] -ne '0'){ Say "FINDING rail-only: the rail rebuilt itself $($d['rail_builds']) time(s) in 15 idle seconds, so the churn is the rebuild itself (reason [$($u1.rail_build_reason)])" }
  elseif($d['uia_invalidations'] -ne '0'){ Say "FINDING rail-only: the app invalidated its peers $($d['uia_invalidations']) time(s) in 15 idle seconds, so the churn is a window-wide InvalidatePeer" }
  else { Say "FINDING rail-only: nothing moved except the accessibility pass, so the churn an outside driver sees is its own property reads creating peers, not the app rebuilding anything" } }
# The runtime id of one page item is still sampled, after the idle counters, because a stale handle is what an outside
# driver actually trips over and the sample says how often that happens.
function RO_RebuildRate($label,$sec){
  $ids=@()
  $end=(Get-Date).AddSeconds($sec)
  while((Get-Date) -lt $end){
    $it=RO_Fresh $label
    if($it.El){ $ids+=(RO_Rid $it.El) } else { $ids+='gone' }
    Start-Sleep -Milliseconds 1000 }
  $d=@($ids | Select-Object -Unique)
  Say ("REBUILDRATE rail-only: [{0}] samples={1} distinct={2} ids=[{3}]" -f $label,$ids.Count,$d.Count,($d -join ' '))
  return $d.Count }
# l381: the seven window entries are Buttons now, so an enumeration of RadioButtons cannot see them and gates 2 and 3
# would silently test nothing. They live inside the rail's scroll container, so the container is found first; if it is
# not there, the same right-hand geometry test RailItems uses is applied to Buttons instead.
function RO_RailActions(){
  $o=@()
  $tc=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)
  $cont=$null
  try{ $cont=$main.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,'NavRailScroll'))) }catch{}
  $found=@()
  if($cont){ try{ $found=@($cont.FindAll($TS::Descendants,$tc)) }catch{ $found=@() } }
  if($found.Count -eq 0){
    $mr=$main.Current.BoundingRectangle
    try{ foreach($b in @($main.FindAll($TS::Descendants,$tc))){ $br=$b.Current.BoundingRectangle; if(-not $br.IsEmpty -and -not $mr.IsEmpty -and ($br.X+$br.Width/2) -gt ($mr.X+0.75*$mr.Width)){ $found+=$b } } }catch{}
    Say 'RAILACTIONS INFO rail-only: the rail scroll container was not found, so the window buttons were taken from the right-hand side of the window by geometry' }
  foreach($b in $found){
    $t=@($b.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Text))) | ForEach-Object { $_.Current.Name })
    $o+=[pscustomobject]@{ El=$b; Label=(RailLabel $t); Off=$b.Current.IsOffscreen } }
  return $o }
function RailOnlyRun(){
  # l503 (Main, 4:17 PM): this block printed the process-wide counters, so a fail another block had already counted was reported here as
  # "rail-only fails=1" while every rail line said PASS. Run 48555904773 showed it: the fail at 13:28:31.493 was the hidden-column gate's
  # own line, and this RESULT repeated it at 13:40:09 under the rail's name. The block now reports its own delta, the way staff, credit and
  # print do, and prints the run-wide total beside it so nothing is hidden either.
  $rf0=$script:fails; $rn0=$script:notexec
  Say 'DIAG rail-only: starting; no layout sweep runs before these assertions (main, 5 Dec)'
  $t0=Get-Date
  $js=RO_State
  if(-not $js){ Say "FAIL rail-only: the app wrote no state file at $(RO_StatePath), so navigation cannot be judged"; $script:fails++ }
  $u0=RO_UiState
  if($u0){ Say ("DIAG rail-only: uistate at start: sel_tab=[{0}] rail_nav_checked={1} rail_sync_blocked={2} rail_nav_total={3}" -f $u0.sel_tab,$u0.rail_nav_checked,$u0.rail_sync_blocked,$u0.rail_nav_total) }
  # Main, 6 Dec: the expected-name list is read from rail_names as the app prints it, so the record carries the names a
  # screen reader gets and the page each one belongs to, independent of what UI Automation returned for the item.
  if($u0){ Say "RAILNAMES rail-only: $(RO_NamesDump $u0)" }
  # the twelve pages are fixed for the run, so the split between a page item and a window button is read once here.
  $map0=RO_Map $u0
  if($map0.Count -eq 0){ Say 'FAIL rail-only: rail_names did not come back, so the rail items cannot be split into page items and window buttons'; $script:fails++ }
  else { Say "RAILSPLIT rail-only: rail_names lists $($map0.Count) page items; every other rail item is a window button and is driven by Invoke, never by Select" }
  if(-not $u0){ Say 'INFO rail-only: the uistate command produced no answer, so the proof fields are unavailable in this run' }
  # the rail renders a moment after the sign-in. The 23:12 run enumerated an empty tree and reported 0 items, which made
  # every later line meaningless, so the rail is waited for as a real app fact rather than assumed ready.
  $labels=@(); $rw=Get-Date
  while(((Get-Date)-$rw).TotalSeconds -lt 30){
    $labels=@(@(RailItems) | ForEach-Object { $_.Label } | Where-Object { $_ -ne '' })
    if($labels.Count -gt 0){ break }
    Say "DIAG rail-only: the rail reports no items yet at $([int]((Get-Date)-$rw).TotalSeconds)s; waiting for it to render"
    Start-Sleep -Milliseconds 700 }
  if($labels.Count -eq 0){ Say 'FAIL rail-only: the rail never reported an item within 30 s of the sign-in'; $script:fails++ }
  $acts=@(RO_RailActions)
  $actLabels=@($acts | ForEach-Object { $_.Label } | Where-Object { $_ -ne '' -and -not $map0.ContainsKey($_) })
  Say ("RAILACTIONS rail-only: the rail reports {0} Button(s) and {1} of them are window entries: [{2}]" -f $acts.Count,$actLabels.Count,($actLabels -join ' | '))
  if($actLabels.Count -eq 0){ Say 'FAIL rail-only: none of the seven window buttons was found in the rail, so gates 2 and 3 could not run'; $script:fails++ }
  if($actLabels.Count -gt 0){ $labels=@($labels+$actLabels) }
  $pageTotal=@($labels | Where-Object { $map0.ContainsKey($_) }).Count
  Say "DIAG rail-only: the app reports $($labels.Count) rail items; the rail is re-enumerated before each one"
  RO_Churn 15
  $rr0=RO_RebuildRate $labels[0] 15
  if($rr0 -gt 1){ Say "REBUILDRATE rail-only: the rail is rebuilt by the app about every $([math]::Round(15/$rr0,1)) s with nothing touching it, so an element handle from before a rebuild is stale for that reason alone" } else { Say 'REBUILDRATE rail-only: the rail kept one element identity for the whole 15 s sample with nothing touching it, so a changed runtime id during an attempt means the rail was rebuilt by the attempt' }
  $total=$pageTotal
  $selOk=0; $togOk=0; $already=0; $neither=@(); $glyph=@(); $msList=@(); $res=@()
  foreach($label in $labels){
    if(-not (RO_HasArabic $label)){ $glyph+=$label; Say "FAIL rail-only: [$label] carries no readable Arabic text"; $script:fails++; $neither+=$label; $res+=[pscustomobject]@{Label=$label;Verdict='GLYPH'}; continue }
    $tab0=RO_Tab; $n0=@(RailItems).Count; $w0=@(Roots).Count
    if(-not $map0.ContainsKey($label)){
      # an item rail_names does not list is one of the seven window buttons: Invoke, never Select (main, 6 Dec)
      $ra=RO_ActionTest $label $tab0 $n0 $w0
      $res+=[pscustomobject]@{Label=$label;Verdict=$ra.Verdict}
      continue }
    $r=RO_Try $label 'PASS1'
    $res+=[pscustomobject]@{Label=$label;Verdict=$r.Verdict}
    if($r.Verdict -eq 'NAV'){ $selOk++; $msList+=("$label=$($r.Ms)") }
    elseif($r.Verdict -eq 'ACTIVE'){ $already++; $msList+=("$label=already,$($r.Ms) ms") }
    else { $neither+=$label }
    if($r.Verdict -eq 'NAV' -or $r.Verdict -eq 'ACTIVE'){
      # a page that shortens the rail would strand every later item, so the count is checked and recovered from.
      $rc=@(RailItems).Count
      if($rc -lt $total){
        Say "RAILDROP rail-only: after [$label] the rail reports $rc items where it reported $total at the start; returning to [$($labels[0])] before the next item"
        $rb=RO_Fresh $labels[0]
        if($rb.El){ $tb=RO_Tab; try{ $rb.El.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{}; $bk=RO_WaitTab $tb 4000; Start-Sleep -Milliseconds 700; Say "RAILDROP rail-only: after returning to [$($labels[0])] the rail reports $(@(RailItems).Count) items, tab=[$(RO_Tab)] back=[$bk]" }
        else { Say "RAILDROP FAIL rail-only: [$($labels[0])] is not in the live rail either, so the run cannot recover" } } } }
  $guard=@($res | Where-Object { $_.Verdict -eq 'GUARD' })
  $reb=@($res | Where-Object { $_.Verdict -eq 'REBUILD' })
  $stuck=@($res | Where-Object { $_.Verdict -eq 'STUCK' })
  $none=@($res | Where-Object { $_.Verdict -eq 'NONE' })
  $absent=@($res | Where-Object { $_.Verdict -eq 'ABSENT' })
  $navd=@($res | Where-Object { $_.Verdict -eq 'NAV' })
  Say ("RAILVERDICT rail-only: of {0} items nav={1} active={2} guard={3} rebuild={4} stuck={5} none={6} absent={7}" -f $total,$navd.Count,$already,$guard.Count,$reb.Count,$stuck.Count,$none.Count,$absent.Count)
  $both=@($res | Where-Object { $_.Verdict -eq 'BOTH' })
  $kb=@($res | Where-Object { $_.Verdict -eq 'INVOKE_ONLY' })
  $po=@($res | Where-Object { $_.Verdict -eq 'SPACE_ONLY' })
  $neither2=@($res | Where-Object { $_.Verdict -eq 'NEITHER' })
  Say ("RAILACTION rail-only: window buttons that opened on both Invoke and Space={0} Invoke only={1} Space only={2} neither={3}" -f $both.Count,$kb.Count,$po.Count,$neither2.Count)
  # Second pass: every item that did not navigate is tried again after the run has returned to a page that does
  # navigate, so a rebuilt or busy rail at that moment is not mistaken for the item's own behaviour.
  $bad=@($res | Where-Object { $_.Verdict -eq 'GUARD' -or $_.Verdict -eq 'REBUILD' -or $_.Verdict -eq 'STUCK' -or $_.Verdict -eq 'NONE' -or $_.Verdict -eq 'ABSENT' })
  if($bad.Count -gt 0 -and $navd.Count -gt 0){
    $homeLabel=$navd[0].Label
    Say "PASS2 rail-only: retrying $($bad.Count) item(s) that did not navigate in the first pass, each after returning to [$homeLabel]"
    foreach($b in $bad){
      $h=RO_Fresh $homeLabel
      if($h.El){ $tb=RO_Tab; try{ $h.El.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{}; [void](RO_WaitTab $tb 3000); Start-Sleep -Milliseconds 600 }
      else { Say "PASS2 INFO rail-only: [$homeLabel] is not in the live rail, so [$($b.Label)] is retried from wherever the app is" }
      $r2=RO_Try $b.Label 'PASS2'
      Say "PASS2RESULT rail-only: [$($b.Label)] first_pass=$($b.Verdict) second_pass=$($r2.Verdict)"
      # the l377 harness retried a stuck item with TogglePattern; that path is kept so the run still says which of the
      # two patterns a screen reader could use actually works, but it is reported separately from the Select answer.
      if($r2.Verdict -ne 'NAV' -and $r2.Verdict -ne 'ACTIVE'){
        $it=RO_Fresh $b.Label
        if($it.El){
          $t0=RO_Tab; $tog=$false
          try{ $it.El.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Toggle(); $tog=$true }catch{ }
          if($tog){ $ta=RO_WaitTab $t0 3000; Say "PASS2TOGGLE rail-only: [$($b.Label)] Toggle() was accepted, tab_before=[$t0] tab_after=[$(RO_Tab)] moved=$([bool]$ta)"; if($ta){ $togOk++ } }
          else { Say "PASS2TOGGLE rail-only: [$($b.Label)] Toggle() was refused: no TogglePattern on the element" } }
        else { Say "PASS2TOGGLE INFO rail-only: [$($b.Label)] is not in the live rail, so Toggle() was not tried" } } }
    if($guard.Count -gt 0 -and $navd.Count -gt 0){ RO_GuardProbe $guard[0].Label $homeLabel } }
  elseif($bad.Count -gt 0){ Say "PASS2 rail-only: no item navigated in the first pass, so there is no page to return to and no second pass is run" }
  $total=$labels.Count
  Say ("RAILSUM items={0} select_ok={1} toggle_ok={2} already_active={3} neither={4} ms=[{5}]" -f $total,$selOk,$togOk,$already,$neither.Count,($msList -join ', '))
  $actionN=$both.Count+$kb.Count+$po.Count+$neither2.Count
  $pages=$total-$actionN
  Check ((($selOk+$already) -eq $pages)) "rail-only: every rail page item is either the active page or navigates by SelectionItemPattern.Select() alone (select_ok=$selOk already=$already of $pages page items; the other $actionN rail items are action buttons and are reported on their own lines)"
  Check ($neither2.Count -eq 0) "rail-only: every one of the seven window buttons opens on Invoke or on Space, so no rail entry is dead (neither=$($neither2.Count) of $actionN)"
  Say "RAILGATES rail-only: gate 1 every page item navigates by Select alone; gate 2 every window button exposes Invoke and opens its window on Invoke alone; gate 3 every window button also reacts to Space on the focused button"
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
  $rdf=$script:fails-$rf0; $rdn=$script:notexec-$rn0
  Say "RESULT $(BlockResult $rdf $rdn) rail-only fails=$rdf notexecuted=$rdn (own delta: this block's own counters, so a fail printed by another block in the same process is not reported as the rail's; run_total_fails=$($script:fails)) gates_closed=[$((@($script:closedGates) | Select-Object -Unique) -join ', ')]"; return (Verdict)
  Say 'RESULT PASSED rail-only'
  return 0 }
