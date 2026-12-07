# l378 cart-probe (Main, 5 Dec): two independent steps in the flow run left the cart at 0 rows right after items were
# added, and an unexpected dialog was standing open. This probe answers one question cheaply: is the sale committed to
# the cart and the grid stale, or is the add refused. One scan, the cart read at 0 s, 1 s and 3 s, the dialog named and
# dismissed; then the same scan again after a batch row (التشغيلة) is selected in the stock grid.
function CP_Rows(){ $r=@(Rows 'CartGrid'); if($null -eq $r){ return -1 }; return $r.Count }
function CP_Scan($code){
  $sc=Pick 'ScanCode' 6
  if(-not $sc){ Say 'FAIL cart-probe: the ScanCode box was not found on the sale page'; $script:fails++; return $false }
  [void](BringFg); try{ $sc.SetFocus() }catch{}; Start-Sleep -Milliseconds 400
  [System.Windows.Forms.SendKeys]::SendWait($code); Start-Sleep -Milliseconds 300
  [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep -Milliseconds 200
  return $true }
function CP_Ui(){
  # the app's own state, read through its command channel. uistate publishes cart_draft_saved and cart_restore but no
  # live cart row count, so the grid remains the only live cart read; the timing is what separates a stale grid from an
  # empty cart, and that is why it is read three times.
  $r=StateCmd 'uistate' ''
  if(-not $r){ return $null }
  $o=[ordered]@{}
  foreach($k in @('cart_draft_saved','cart_restore','sel_tab')){
    $m=[regex]::Match($r,[regex]::Escape($k)+'=([^ ]*)'); $o[$k]=if($m.Success){ $m.Groups[1].Value } else { $null } }
  return [pscustomobject]$o }
function CP_SelectBatch(){
  $sr=@(Rows 'StockGrid'); Say "CARTPROBE B stock_rows=$($sr.Count)"
  if($sr.Count -eq 0){ return $false }
  $row=$sr[0]
  try{ $row.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ Say "INFO cart-probe: stock row Select() threw: $($_.Exception.Message)" }
  Start-Sleep -Milliseconds 800
  if(IsSel $row){ Say 'CARTPROBE B the stock row is selected after SelectionItemPattern.Select()'; return $true }
  [void](ClickRow $row $false); Start-Sleep -Milliseconds 800
  if(IsSel $row){ Say 'CARTPROBE B the stock row is selected after a physical click'; return $true }
  try{ $row.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 800 }catch{}
  if(IsSel $row){ Say 'CARTPROBE B the stock row is selected after Invoke()'; return $true }
  Say 'CARTPROBE B the stock row could not be selected by Select(), a physical click, or Invoke()'
  return $false }
function CartProbeRun(){
  Say 'DIAG cart-probe: starting; one scan, the cart read at 0 s, 1 s and 3 s, then the same with a batch row selected'
  $t0=Get-Date
  $u0=CP_Ui
  if($u0){ Say "CARTPROBE uistate_start cart_draft_saved=$($u0.cart_draft_saved) cart_restore=$($u0.cart_restore) sel_tab=$($u0.sel_tab)" }
  else { Say 'INFO cart-probe: the uistate command did not answer at the start' }
  Say "CARTPROBE A rows_before=$(CP_Rows)"
  [void](CP_Scan 'SR-FAST')
  $a0=CP_Rows; Start-Sleep -Milliseconds 1000; $a1=CP_Rows; Start-Sleep -Milliseconds 2000; $a3=CP_Rows
  $ma=ModalDismiss 'cartprobe-a'
  Say "CARTPROBE A rows_immediate=$a0 rows_1s=$a1 rows_3s=$a3 dialog=[$ma]"
  $u1=CP_Ui
  if($u1){ Say "CARTPROBE uistate_after_A cart_draft_saved=$($u1.cart_draft_saved) cart_restore=$($u1.cart_restore) sel_tab=$($u1.sel_tab)" }
  if(($a0 -eq 0) -and ($a3 -ge 1)){ Say 'CARTPROBE VERDICT A: the cart was empty at once and had the line by 3 s, so the grid lags the sale rather than the sale being lost' }
  elseif($a3 -eq 0){ Say 'CARTPROBE VERDICT A: nothing reached the cart within 3 s and the dialog above says why the add was refused' }
  else { Say 'CARTPROBE VERDICT A: the line was in the cart immediately' }
  $sel=CP_SelectBatch
  Say "CARTPROBE B batch_row_selected=$sel"
  [void](CP_Scan 'SR-FAST')
  $b0=CP_Rows; Start-Sleep -Milliseconds 1000; $b1=CP_Rows; Start-Sleep -Milliseconds 2000; $b3=CP_Rows
  $mb=ModalDismiss 'cartprobe-b'
  Say "CARTPROBE B rows_immediate=$b0 rows_1s=$b1 rows_3s=$b3 dialog=[$mb]"
  $u2=CP_Ui
  if($u2){ Say "CARTPROBE uistate_after_B cart_draft_saved=$($u2.cart_draft_saved) cart_restore=$($u2.cart_restore) sel_tab=$($u2.sel_tab)" }
  if($sel){ Check ($b3 -ge 1) "cart-probe: with a batch row selected, one scan puts a line in the cart within 3 s (rows at once=$b0, 1 s=$b1, 3 s=$b3)" }
  else { Say 'NOTEXECUTED cart-probe: the batch row could not be selected, so the second scan could not test the commit path' }
  Say ("CARTPROBE TIME total_ms={0}" -f [int]((Get-Date)-$t0).TotalMilliseconds)
  Say "RESULT $(BlockResult $script:fails $script:notexec) cart-probe fails=$($script:fails) notexecuted=$($script:notexec) gates_closed=[$((@($script:closedGates) | Select-Object -Unique) -join ', ')]"; return (Verdict)
  Say 'RESULT PASSED cart-probe'
  return 0 }
