# l208: the "Ask the program" screen (fixed questions, no model). Owner pass. Optional: nothing here Halts the run.
function AskText($w,$id){ $e=ById $w $id 3; if($e){ return [string]$e.Current.Name } else { return '' } }
function AskHeaders($w){ $g=ById $w 'AskGrid' 3; if(-not $g){ return @() }; try{ return @($g.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::HeaderItem))) | ForEach-Object { [string]$_.Current.Name } | Where-Object { $_ }) }catch{ return @() } }
function AskOne($w,$q,$expect,$shot){
  $in=ById $w 'AskInput' 4; if(-not $in){ Say "NOTEXECUTED ask: input not found for [$q]"; $script:notexec++; return }
  try{ $in.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($q) }catch{ Say "NOTEXECUTED ask: could not type [$q]: $($_.Exception.Message)"; $script:notexec++; return }
  $go=ById $w 'AskGo' 4; if(-not $go){ Say 'NOTEXECUTED ask: AskGo not found'; $script:notexec++; return }
  try{ $go.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "NOTEXECUTED ask: AskGo invoke failed: $($_.Exception.Message)"; $script:notexec++; return }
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
  if($role -eq 'cashier'){ if(-not (NavTo @('البيع','Sales') 'ask-nav-sales' 'StockGrid')){ Say 'NOTEXECUTED ask: cashier could not open the Sales page'; $script:notexec++; return $null }; $bid='AskSalesButton' }
  else { if(-not (NavTo @('الأصناف والمشتريات','Products & Purchasing') 'ask-nav' 'InvSearchBox')){ Say 'NOTEXECUTED ask: could not open the Products page (the Ask button is in its more-actions overlay; Pick expands it)'; $script:notexec++; return $null }; $bid='AskButton' }
  if($role -eq 'cashier'){ try{ [void](BringFg); [void][M.U]::SetCursorPos(5,5); Start-Sleep -Milliseconds 500; $ab=ById $main 'AskSalesButton' 4; if($ab){ $r=$ab.Current.BoundingRectangle; $mw=$main.Current.BoundingRectangle; $sc=[System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea; $inside=($r.Width -gt 0) -and ($r.Height -gt 0) -and ($r.Left -ge $mw.Left) -and ($r.Right -le $mw.Right) -and ($r.Top -ge $mw.Top) -and ($r.Bottom -le $mw.Bottom) -and ($r.Left -ge $sc.Left) -and ($r.Right -le $sc.Right) -and ($r.Top -ge $sc.Top) -and ($r.Bottom -le $sc.Bottom); Say "BOUNDS ask-sales-button x=$([int]$r.X) y=$([int]$r.Y) w=$([int]$r.Width) h=$([int]$r.Height) window=$([int]$mw.X),$([int]$mw.Y),$([int]$mw.Width),$([int]$mw.Height)"; Check $inside 'ask: cashier AskSalesButton is inside the window and screen at top scroll without scrolling (UIA bounds; the screenshot decides)' } else { Say 'FAIL ask: AskSalesButton not found for bounds check'; $script:fails++ }; Shot 'ask-cashier-0-sales-button' }catch{ Say "INFO ask: sales-button check failed: $($_.Exception.Message)" } }
  $b=Pick $bid 5; if(-not $b){ Say "NOTEXECUTED ask: $bid not found"; $script:notexec++; return $null }
  try{ $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL ask: invoke AskButton: $($_.Exception.Message)"; $script:fails++; return $null }
  Start-Sleep 2; $w=WinByTitle 'اسأل البرنامج (أسئلة جاهزة، للقراءة فقط)' 10
  if(-not $w){ Say 'FAIL ask: the Ask window did not open'; $script:fails++; return $null }
  return $w
}
function AskClose($w){
  try{ $w.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{ Say "INFO ask: window close failed: $($_.Exception.Message)" }
  Check (WinGone 'اسأل البرنامج (أسئلة جاهزة، للقراءة فقط)' 8) 'ask: the window closes'
}
# l211: grid hidden when there are no rows (did-you-mean, needs-period): the grid element must not be listed with rows or be visible
function AskGridHidden($w,$tag){ $g=ById $w 'AskGrid' 2; $off=$true; if($g){ try{ $off=[bool]$g.Current.IsOffscreen }catch{} }; Say "DIAG ask: [$tag] AskGrid present=$([bool]$g) offscreen=$off"; Check ((-not $g) -or $off) "ask: [$tag] shows no empty table frame" }
function AskSteps(){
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
  } else { Say 'NOTEXECUTED ask: record form controls not found'; $script:notexec++ }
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
  }
  AskClose $w
}
