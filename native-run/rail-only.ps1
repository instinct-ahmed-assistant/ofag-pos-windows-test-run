# l378f rail-only: the l377 accessibility assertions, with no layout sweep before them. Every rail item is driven by
# SelectionItemPattern.Select() first, and only the ones that do not navigate are retried with TogglePattern.Toggle().
# Success is the app's own state file reporting a different tab, not a picture and not a bounding box.
function RO_StatePath(){ return $env:POS_UI_STATE }
function RO_State(){ try{ $p=RO_StatePath(); if(-not $p -or -not (Test-Path $p)){ return $null }; return (Get-Content $p -Raw | ConvertFrom-Json) }catch{ return $null } }
function RO_Tab(){ $js=RO_State; if(-not $js){ return '' }; try{ return [string]$js.tab }catch{ return '' } }
function RO_WaitTab($before,$ms){ $end=(Get-Date).AddMilliseconds($ms); do{ Start-Sleep -Milliseconds 100; $t=RO_Tab; if($t -and $t -ne $before){ return $t } }while((Get-Date) -lt $end); return $null }
function RO_HasGlyph($s){ foreach($ch in $s.ToCharArray()){ $c=[int][char]$ch; if($c -ge 0xE000 -and $c -le 0xF8FF){ return $true } }; return $false }
function RailOnlyRun(){
  Say 'DIAG rail-only: starting; no layout sweep runs before these assertions (main, 5 Dec)'
  $t0=Get-Date
  $js=RO_State
  if(-not $js){ Say "FAIL rail-only: the app wrote no state file at $(RO_StatePath), so navigation cannot be judged"; $script:fails++ }
  foreach($f in @('sel_tab','rail_sync_blocked','rail_names')){ if($js -and $js.PSObject.Properties[$f]){ Say "DIAG rail-only: state field $f = $($js.$f)" } else { Say "INFO rail-only: the state file has no field $f (this build does not publish it)" } }
  $items=@(RailItems)
  Say "DIAG rail-only: the app reports $($items.Count) rail items"
  $selOk=0; $togOk=0; $neither=@(); $glyph=@(); $msList=@()
  foreach($it in $items){
    $label=[string]$it.Label
    if(RO_HasGlyph $label){ $glyph+=$label }
    $el=$it.El
    $el=EnsureRailVisible $el ("ro-$label") @($label)
    if(-not $el){ Say "FAIL rail-only: [$label] is not visible inside the rail viewport, so it cannot be driven"; $script:fails++; $neither+=$label; continue }
    $before=RO_Tab; $t=Get-Date; $sel=$false
    try{ $el.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $sel=$true }catch{ Say "INFO rail-only: [$label] Select() threw: $($_.Exception.Message)" }
    $after=$null; if($sel){ $after=RO_WaitTab $before 3000 }
    if($after){ $selOk++; $ms=[int]((Get-Date)-$t).TotalMilliseconds; $msList+=("$label=$ms"); Say "DIAG rail-only: [$label] navigated by Select() to [$after] in $ms ms"; continue }
    $tog=$false
    try{ $el.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Toggle(); $tog=$true }catch{ }
    if(-not $tog){ try{ $tp=$null; if($el.TryGetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern,[ref]$tp)){ $tp.Toggle(); $tog=$true } }catch{} }
    if($tog){ $after=RO_WaitTab $before 3000; if($after){ $togOk++; $ms=[int]((Get-Date)-$t).TotalMilliseconds; Say "DIAG rail-only: [$label] navigated by Toggle() to [$after] in $ms ms"; continue } }
    Say "FAIL rail-only: [$label] did not navigate by Select() and did not navigate by Toggle()"
    $script:fails++; $neither+=$label }
  $total=$items.Count
  Say ("RAILSUM items={0} select_ok={1} toggle_ok={2} neither={3} ms=[{4}]" -f $total,$selOk,$togOk,$neither.Count,($msList -join ', '))
  Check ($selOk -eq $total) "rail-only: every rail item navigates by SelectionItemPattern.Select() alone ($selOk of $total)"
  Check (($selOk+$togOk) -eq $total) "rail-only: every rail item navigates by Select() or by Toggle() ($($selOk+$togOk) of $total)"
  if($glyph.Count){ Say "DIAG rail-only: labels containing a private-use glyph: [$($glyph -join ' | ')]" }
  Check ($glyph.Count -eq 0) "rail-only: no rail label carries a private-use glyph (l377; found $($glyph.Count))"
  # l377's own claim: the selected tab survives a refresh with the sync counter above zero. The refresh is the app's
  # own layout command, which runs here and nowhere earlier in this job.
  $tabBefore=RO_Tab
  $r=StateCmd 'layout' 'sweep'
  Say "INFO rail-only: the app's layout refresh answered [$r]"
  Start-Sleep 3
  $tabAfter=RO_Tab; $js2=RO_State; $blk=$null
  if($js2 -and $js2.PSObject.Properties['rail_sync_blocked']){ $blk=$js2.rail_sync_blocked }
  Say "DIAG rail-only: sel_tab before=[$tabBefore] after=[$tabAfter] rail_sync_blocked=[$blk]"
  if($null -eq $blk){ Say 'NOTEXECUTED rail-only: the refresh assertions need rail_sync_blocked in the state file, and this build does not publish it' }
  else { Check ($tabAfter -eq $tabBefore) "rail-only: the selected tab is unchanged by a refresh (before [$tabBefore], after [$tabAfter])"; Check ([double]$blk -gt 0) "rail-only: rail_sync_blocked is above zero after the refresh ($blk)" }
  Say ("RAILTIME total_ms={0}" -f [int]((Get-Date)-$t0).TotalMilliseconds)
  if((Verdict) -ne 0){ Say "RESULT FAILED rail-only fails=$($script:fails) notexecuted=$($script:notexec)"; return 1 }
  Say 'RESULT PASSED rail-only'
  return 0 }
