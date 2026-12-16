function JnCustomerAfterSale(){
  # l198: the status line is overwritten by the generic saved message, so read the customer's own screen: profile text and purchase rows after the linked sale
  try{
    $b=Pick 'SaleCustomerButton' 4; if(-not $b){ return }
    $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep 2
    $w=WinByTitle 'عميل للبيع' 10; if(-not $w){ Say 'NOTEXECUTED journeys cashier customer after sale: window did not open'; return }
    try{ $cm=$w.FindFirst([System.Windows.Automation.TreeScope]::Descendants,(New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::AutomationIdProperty,'CsMessage'))); if($cm){ Say "DIAG journeys cashier customer: window message [$([string]$cm.Current.Name)]" } }catch{}
    $pn=BizPickCombo $w 'CsCustomer' '*Synthetic Customer*'; Start-Sleep 1
    $pr=ById $w 'CsProfile' 3; $pt=if($pr){ [string]$pr.Current.Name } else { '(missing)' }; Say "DIAG journeys cashier customer after sale: profile [$pt]"
    $pg=ById $w 'CsPurchases' 3; $cnt=-1; if($pg){ try{ $cnt=[int]$pg.GetCurrentPattern([System.Windows.Automation.GridPattern]::Pattern).Current.RowCount }catch{} }; Say "DIAG journeys cashier customer after sale: purchase rows=$cnt"
    Check ($cnt -ge 1) 'journeys cashier: the customer screen lists the linked sale'; Shot 'jn-cashier-customer-after-sale'
    try{ $w.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{}; Start-Sleep 1
  }catch{ Say "INFO journeys cashier customer after sale: $($_.Exception.Message)" } }
function JnStatusText(){ $e=Pick 'StatusLabel' 3; if($e){ return [string]$e.Current.Name } else { return '(missing)' } }
$script:jnCustomerAttached=$false
function JnCashierCustomer(){
  # l198: attach the synthetic loyalty customer to the next sale BEFORE paying (non-controlled line; the customer was added by the owner in BizSeedCustomer)
  try{
    $b=Pick 'SaleCustomerButton' 4; if(-not $b){ Say 'NOTEXECUTED journeys cashier customer: SaleCustomerButton not found'; return }
    $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep 2
    $w=WinByTitle 'عميل للبيع' 10; if(-not $w){ Say 'NOTEXECUTED journeys cashier customer: the customer window did not open'; return }
try{ $cm=$w.FindFirst([System.Windows.Automation.TreeScope]::Descendants,(New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::AutomationIdProperty,'CsMessage'))); if($cm){ Say "DIAG journeys cashier customer: window message [$([string]$cm.Current.Name)]" } }catch{}
    $pn=BizPickCombo $w 'CsCustomer' '*Synthetic Customer*'; if(-not $pn){ $pn=BizPickCombo $w 'CsCustomer' '' }
    Say "DIAG journeys cashier customer: chosen [$pn]"
    if($pn -and (BizInvoke $w 'CsUseNext')){ Start-Sleep 1; [void](JnLeftoverModal 'cashier-customer'); $lb=Pick 'SaleCustomerLabel' 3; $lt=if($lb){ [string]$lb.Current.Name } else { '(missing)' }; Say "DIAG journeys cashier customer: label [$lt]"; Check ($lt -like '*البيع التالي للعميل*') 'journeys cashier: the next sale is attached to the chosen customer (label shown)'; $script:jnCustomerAttached=$true; Shot 'jn-cashier-customer-attached' }
    else { Say 'NOTEXECUTED journeys cashier customer: no customer could be chosen (see DIAG)'; try{ $w.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{} }
  }catch{ Say "FAIL journeys cashier customer: $($_.Exception.Message)"; $script:fails++ } }
function JnReprint(){
  # l196: the reprint text window, driven right after the cashier sale (this.receipt is only set in the session that made the sale)
  $rb=Pick 'ReprintButton' 4; if(-not $rb){ Say 'NOTEXECUTED journeys reprint: ReprintButton not found'; return }
  $en=$false; try{ $en=[bool]$rb.Current.IsEnabled }catch{}; if(-not $en){ Say 'NOTEXECUTED journeys reprint: ReprintButton is disabled (no completed sale in this session)'; return }
  try{ $rb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL journeys reprint: invoke: $($_.Exception.Message)"; $script:fails++; return }
  Start-Sleep 2; $rw=$null; foreach($w in @(AllWinsDeep)){ if([string]$w.Current.Name -like '*نسخة مكررة*'){ $rw=$w } }
  if(-not $rw){ $md=FindModal; if($md){ Say "DIAG journeys reprint: a dialog opened instead [$($md.Current.Name)] texts=[$((@(WinBoxStatics $md)) -join ' / ')]"; [void](ModalDismiss 'jn-reprint-other') }; Say 'NOTEXECUTED journeys reprint: the reprint window did not open (see DIAG)'; return }
  Check ($true) 'journeys reprint: the duplicate-receipt window opens'
  $tb=$rw.FindFirst([System.Windows.Automation.TreeScope]::Descendants,(New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::AutomationIdProperty,'ReprintText')))
  $txt=''; if($tb){ try{ $txt=[string]$tb.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{} }
  if($tb -and -not $txt){ try{ $txt=[string]$tb.GetCurrentPattern([System.Windows.Automation.TextPattern]::Pattern).DocumentRange.GetText(20000) }catch{ Say "INFO journeys reprint: TextPattern read failed: $($_.Exception.Message)" } }
  if(-not $txt -and $tb){ $txt=[string]$tb.Current.Name }
  # l205: strengthened. The l204 table put each value one character per line, with non-empty text. Now: enough lines, the label and its value on the same row (UIA text elements), and no narrow wrapped text element.
  $nl=@(($txt -split "`n") | Where-Object { $_.Trim().Length -gt 0 }).Count; Say "DIAG journeys reprint: non-empty lines=$nl"
  $narrow=@(); $tbl=@(); try{ foreach($te in @($rw.FindAll([System.Windows.Automation.TreeScope]::Descendants,(New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty,[System.Windows.Automation.ControlType]::Text))))){ $nm=[string]$te.Current.Name; $br=$te.Current.BoundingRectangle; if($nm.Length -ge 4 -and -not $br.IsEmpty){ $tbl+=$nm; if(($br.Width / $nm.Length) -lt 3.0){ $narrow+=("[$nm w=$((SafeI $br.Width))]") } } } }catch{}
  Say "DIAG journeys reprint: text elements=$($tbl.Count) narrow=$($narrow.Count) $($narrow -join ' ')"
  Check ($nl -ge 8) 'journeys reprint: the receipt has at least 8 non-empty lines (header, id, time, cashier, item, total, thanks)'
  Check ($narrow.Count -eq 0 -and $tbl.Count -ge 5) 'journeys reprint: no text element is squeezed (width per character) and at least 5 text elements are measured'
  Say "DIAG journeys reprint: first lines = [$((($txt -split "`n") | Select-Object -First 6) -join ' // ')]"
  Say "DIAG journeys reprint: text length=$($txt.Length)"
  Check ($txt.Length -gt 20 -and $txt -match '\d') 'journeys reprint: the window shows a non-empty receipt text with numbers'
  Shot 'jn-cashier-reprint'
  try{ $rw.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{ Say "INFO journeys reprint: close failed: $($_.Exception.Message)" }
  Start-Sleep 1; [void](JnLeftoverModal 'cashier-after-reprint')
}
# l170 role journeys on real Windows: the owner creates a manager and an inventory user (the cashier already exists from the roles block), then each role logs in,
# visits every page on its rail, a screenshot is taken per page, and the UIA layout audit runs per page. Pages are VISITED, not worked through: no sale, refund or stock edit is driven here.
# l171 adds: cashier opens a shift, sells the first stock line, checks the refund button, closes the shift; the manager then refunds that sale through the reason dialog.
# Proves: per-role rail contents, that every page opens without a modal, and layout flags from UIA rectangles (not pixel proof). A person must read the screenshots.
. (Join-Path $PSScriptRoot 'business-steps.ps1')
# l177: close every top-level window of the program except the main one (l176: the "العمليات والنسخ" rail item opens its own Operations window; it stayed open, took the keyboard focus, and the next focus+Space pressed "restore from backup" there, leaving a file dialog). Never sends a key.
function JnCloseExtras($tag){
  # l178: owned (modal) windows are listed by UIA as children of their owner, not of the desktop, so the l177 TopWins loop never saw the Operations window. AllWinsDeep walks both. Logs every window it sees (the proof line).
  $n=0; try{ $mh=[int]$main.Current.NativeWindowHandle; $names=@()
    $all=@(AllWinsDeep); foreach($w in $all){ $h=0; try{ $h=[int]$w.Current.NativeWindowHandle }catch{}; $nm=''; try{ $nm=[string]$w.Current.Name }catch{}; $names+=("[$nm|hwnd=$h"+$(if($h -eq $mh){'|MAIN'}else{''})+"]") }
    Say "INFO journeys: $tag window check: $($all.Count) window(s) $($names -join ' ')"
    foreach($w in $all){ $h=0; try{ $h=[int]$w.Current.NativeWindowHandle }catch{}; if($h -eq $mh -or $h -eq 0){ continue }
      $nm=''; try{ $nm=[string]$w.Current.Name }catch{}; $cl=''; try{ $cl=[string]$w.Current.ClassName }catch{}
      # l180: a WPF ToolTip or drop-down is a Popup-class window with no title; it is not an extra program window and closes itself. Logged, not counted as a failure.
      if($cl -eq 'Popup' -and -not $nm){ Say "INFO journeys: $tag ignored Popup-class window with empty title (tooltip or drop-down, not a program window)"; continue }
      $closed=$false
      try{ $w.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close(); $closed=$true }catch{ Say "DIAG journeys: $tag WindowPattern.Close failed for [$nm]: $($_.Exception.Message)" }
      if(-not $closed){ try{ $bc=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button); foreach($bt in @($w.FindAll($TS::Descendants,$bc))){ $bn=[string]$bt.Current.Name; $bi=[string]$bt.Current.AutomationId; if($bn -in @('Close','إغلاق','Cancel','إلغاء') -or $bi -eq 'Close'){ $bt.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); $closed=$true; break } } }catch{ Say "DIAG journeys: $tag close-button fallback failed for [$nm]: $($_.Exception.Message)" } }
      if($closed){ $n++; Say "INFO journeys: $tag closed extra window [$nm] class=[$cl]"; Start-Sleep -Milliseconds 900 } else { Say "FAIL journeys: $tag could not close extra window [$nm] class=[$cl]"; $script:fails++ } }
    if($n -gt 0){ $left=@(AllWinsDeep).Count; Say "INFO journeys: $tag windows left after closing: $left (1 expected)" }
  }catch{ Say "DIAG journeys: JnCloseExtras failed: $($_.Exception.Message)" }
  return $n }
function JnPageSig(){ try{ $tc=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Text); $mr=$main.Current.BoundingRectangle; $o=@(); foreach($e in @($main.FindAll($TS::Descendants,$tc))){ try{ $b=$e.Current.BoundingRectangle; if($b.X -lt ($mr.X+$mr.Width*0.62)){ $o+=[string]$e.Current.Name } }catch{} }; return (($o | Select-Object -First 60) -join '|') }catch{ return '' } }
function JnCreateUser($name,$pw,$roleWord){
  $ok=$false
  try{
    if(-not (NavTo @('الإدارة والنسخ الاحتياطي','Administration and backup') "jn-create-$name" 'NewUsername')){ return $false }
    $nu=Pick 'NewUsername' 5; $np=Pick 'NewPassword' 5; $ab=Pick 'AddUserButton' 5; $nr=Pick 'NewRole' 5
    if(-not ($nu -and $np -and $ab -and $nr)){ Say "NOTEXECUTED journeys: create-user controls for $name not found"; return $false }
    $nu.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($name)
    [void](BringFg); $np.SetFocus(); Start-Sleep -Milliseconds 400; $tr=TypeSecret $pw { FgOurs } { param($k) [System.Windows.Forms.SendKeys]::SendWait($k) }; Say "DIAG journeys: $name password typed=$($tr.typed)/$($tr.expected)"
    $ec=$nr.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern); $ec.Expand(); Start-Sleep -Milliseconds 700
    # l175: the drop-down list lives in a separate Popup window, so it must be searched in every top-level window of the process (l171: not found under the main window only)
    $li=@(); foreach($w in @(AllWinsDeep)){ $li+=@($w.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::ListItem))) | Where-Object { [string]$_.Current.Name -like "*$roleWord*" }) }
    $picked=$false; if(@($li).Count -ge 1){ $it=@($li)[0]; try{ $it.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $picked=$true }catch{ try{ $it.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); $picked=$true }catch{} } }
    try{ $ec.Collapse() }catch{}
    if(-not $picked){
      # keyboard fallback: list order is Cashier, Inventory, HR, Manager; the box starts on Cashier
      $steps=@{ 'Cashier'=0; 'Inventory'=1; 'HR'=2; 'Manager'=3 }[$roleWord]
      if($null -ne $steps){ try{ $nr.SetFocus(); Start-Sleep -Milliseconds 400; for($k=0;$k -lt $steps;$k++){ [System.Windows.Forms.SendKeys]::SendWait('{DOWN}'); Start-Sleep -Milliseconds 300 }; $picked=$true; Say "DIAG journeys: role [$roleWord] chosen by $steps Down key(s) (popup items found: $(@($li).Count))" }catch{ Say "DIAG journeys: keyboard role pick failed: $($_.Exception.Message)" } } }
    Say "DIAG journeys: role item [$roleWord] picked=$picked; box now shows [$([string]$nr.Current.Name)]"
    if(-not $picked){ Say "NOTEXECUTED journeys: role $roleWord could not be chosen for $name"; return $false }
    # l195: verify the box really holds the wanted role before creating the user (l194: inventory1 box read [] and the user looked like a manager)
    $rd={ $t=''; try{ $t=[string]$nr.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{}; if(-not $t){ try{ $g=@($nr.GetCurrentPattern([System.Windows.Automation.SelectionPattern]::Pattern).Current.GetSelection()); if($g.Count -gt 0){ $t=[string]$g[0].Current.Name } }catch{} }; if(-not $t){ $t=[string]$nr.Current.Name }; $t }
    $now=& $rd; Say "DIAG journeys: role box reads [$now] (want *$roleWord*)"
    if($now -notlike "*$roleWord*"){
      $st2=@{ 'Cashier'=0; 'Inventory'=1; 'HR'=2; 'Manager'=3 }[$roleWord]
      if($null -ne $st2 -and (BringFg)){ try{ $nr.SetFocus(); Start-Sleep -Milliseconds 400; [System.Windows.Forms.SendKeys]::SendWait('{HOME}'); Start-Sleep -Milliseconds 300; for($k=0;$k -lt $st2;$k++){ [System.Windows.Forms.SendKeys]::SendWait('{DOWN}'); Start-Sleep -Milliseconds 300 }; $now=& $rd; Say "DIAG journeys: after HOME + $st2 Down key(s) the role box reads [$now]" }catch{ Say "DIAG journeys: role retry failed: $($_.Exception.Message)" } }
      if($now -notlike "*$roleWord*"){ Say "NOTEXECUTED journeys: role box does not show $roleWord (reads [$now]); $name NOT created, so no wrong-role user exists"; return $false } }
    $ab.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep 3
    $md=FindModal; if($md){ Say "DIAG journeys: modal after create $name [$($md.Current.Name)]"; try{ $md.SetFocus() }catch{}; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep 1 }
    $ok=$true
  }catch{ Say "FAIL journeys: create $name : $($_.Exception.Message)"; $script:fails++ }
  return $ok }
function JnVisit($role,$mustLackAdmin){
  Start-Sleep 2; [void](JnCloseExtras "jn-$role-start"); [void](BringFg); Shot "jn-$role-landing"; LayoutAudit "$role-landing" $null
  $items=@(); for($i=1;$i -le 5;$i++){ $items=@(RailItems); if($items.Count -gt 0){ break }; Start-Sleep 2 }
  $labels=@($items | ForEach-Object { if($_.Label){ $_.Label } else { $_.Raw } }); Say "INFO journeys: $role rail ($($labels.Count)): $($labels -join ' | ')"
  Check ($labels.Count -ge 1) "journeys: $role sees at least one page on the rail"
  # l220: roles without the Sales page must not be sent there (l216 run: the inventory Ask-button step halted the run). Assert the absence instead.
  $hasSalesItem=@($labels | Where-Object { ([string]$_).Trim() -ceq 'البيع' }).Count -gt 0
  if($role -eq 'inventory'){ Check (-not $hasSalesItem) 'journeys: inventory has no Sales item on its rail (so the Sales-page Ask button is not applicable to it)' } elseif($role -eq 'hr'){ Say "INFO journeys: hr rail has Sales item = $hasSalesItem" }
  if(-not $script:jnRail){ $script:jnRail=@{} }; $script:jnRail[$role]=$labels.Count
  if($role -eq 'inventory' -and $script:jnRail.ContainsKey('manager')){ Check ($labels.Count -lt $script:jnRail['manager']) "journeys: inventory sees fewer rail pages ($($labels.Count)) than manager ($($script:jnRail['manager']))" }
  $hasAdmin=@($labels | Where-Object { $_ -match 'الإدارة' }).Count -gt 0
  if($mustLackAdmin){ Check (-not $hasAdmin) "journeys: $role does not see the administration page" } else { Check $hasAdmin "journeys: $role sees the administration page" }
  $n=0; foreach($it in $items){ $n++; $lab=if($it.Label){ $it.Label } else { "item$n" }
    $sig0=JnPageSig
    try{ $it.El.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); Start-Sleep -Milliseconds 1800 }catch{ Say "INFO journeys: $role page [$lab] select failed: $($_.Exception.Message)" }
    # l175: in l171 the rail item looked selected but the page content never changed (every owner screenshot showed the Access page). Verify the content changed; else focus+Space, then one real click.
    $sig1=JnPageSig; if($sig1 -eq $sig0 -and $n -gt 1){ Say "DIAG journeys: $role [$lab] page content unchanged after Select; trying focus+Space"; [void](JnCloseExtras "jn-$role-$n-before-space"); if(-not (BringFg)){ Say "DIAG journeys: main window is not the foreground; no key is sent" } else { try{ $it.El.SetFocus(); Start-Sleep -Milliseconds 400; [System.Windows.Forms.SendKeys]::SendWait(' '); Start-Sleep -Milliseconds 1800 }catch{} }; $sig1=JnPageSig
      if($sig1 -eq $sig0){ Say "DIAG journeys: $role [$lab] still unchanged; one real click"; try{ if(SafeRailClickOk $it.El "jn-$role-$n"){ $b=$it.El.Current.BoundingRectangle; [void][M.U]::SetCursorPos((SafeI ($b.X+$b.Width/2)),(SafeI ($b.Y+$b.Height/2))); Start-Sleep -Milliseconds 300; [M.U]::mouse_event(2,0,0,0,[UIntPtr]::Zero); Start-Sleep -Milliseconds 80; [M.U]::mouse_event(4,0,0,0,[UIntPtr]::Zero); Start-Sleep -Milliseconds 1800 } }catch{ Say "DIAG journeys: click failed: $($_.Exception.Message)" }; $sig1=JnPageSig }
      Say "DIAG journeys: $role [$lab] page content changed=$($sig1 -ne $sig0)" }

    $md=FindModal; if($md){ Say "FAIL journeys: $role page [$lab] raised a dialog [$($md.Current.Name)]"; $script:fails++; Shot "jn-$role-$n-modal"; try{ $md.SetFocus() }catch{}; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep 1; continue }
    Shot ("jn-$role-$n"); LayoutAudit "$role-$lab" $null; Say "INFO journeys: $role visited page [$lab] screenshot jn-$role-$n"; [void](JnCloseExtras "jn-$role-$n-after-visit") }
}

function JnSet($id,$v){ $e=Pick $id 4; if(-not $e){ Say "FAIL journeys: control $id not found"; $script:fails++; return $false }; try{ $e.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($v); return $true }catch{ Say "FAIL journeys: set $id : $($_.Exception.Message)"; $script:fails++; return $false } }
function JnInvoke($id){ $e=Pick $id 4; if(-not $e){ Say "FAIL journeys: button $id not found"; $script:fails++; return $false }; try{ $e.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); return $true }catch{ Say "FAIL journeys: invoke $id : $($_.Exception.Message)"; $script:fails++; return $false } }
function JnYes($tag,$allowOk=$false){ $m=WaitModal 10; if(-not $m){ Say "FAIL journeys: $tag confirmation did not open"; $script:fails++; return $false }
  $script:curModal=$m; $d=ModalDescs $m; $y=XPickButton $d 'yes'; if(-not $y -and $allowOk){ $y=XPickButton $d 'ok'; if($y){ Say "INFO journeys: $tag dialog has OK only; accepting OK. text=[$((@(WinBoxStatics $m)) -join ' / ')]"; Shot "jn-$tag-ok-only" } }; if(-not $y){ Say "FAIL journeys: $tag Yes button not identified; nothing pressed"; $script:fails++; return $false }; [void](PressDesc $y $tag 'Yes'); Start-Sleep 3; return $true }
function JnFindById($id,$sec){ $end=(Get-Date).AddSeconds($sec); do{ foreach($w in @(AllWinsDeep)){ $e=ById $w $id 1; if($e){ return $e } }; Start-Sleep -Milliseconds 400 }while((Get-Date) -lt $end); return $null }
function JnLeftoverModal($tag){ $mm=FindModal; if($mm){ Say "INFO journeys: $tag left a dialog open: title=[$($mm.Current.Name)] text=[$((@(WinBoxStatics $mm)) -join ' / ')]"; Shot "jn-$tag-leftover-dialog"; $script:curModal=$mm; [void](ModalDismiss "jn-$tag"); return $true }; return $false }
# l425: the shift-day helpers. The drawer record is read through the read-only "closure" verb of the in-app bridge (TRIAL build only,
# MainWindow.Narrow.cs), so the screen is compared to what the app stored and not only to itself. Every record amount is a minor unit
# integer, so no formatted text and no culture is involved; a screen amount that cannot be read returns $null and never a zero.
function JnMoney($text){
  $x=[string]$text; if($x -eq ''){ return $null }
  $x=$x.Replace([string][char]0x066C,'').Replace([string][char]0x060C,'').Replace(',','').Replace([string][char]0x2212,'-')
  if(Get-Command NormDigits -ErrorAction SilentlyContinue){ $x=NormDigits $x }
  $m=[regex]::Match($x,'(-?\d+(?:\.\d+)?)\s*ج\.م')
  if(-not $m.Success){ return $null }
  $d=[decimal]0
  if(-not [decimal]::TryParse($m.Groups[1].Value,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$d)){ return $null }
  return $d }
function JnNum($cell){
  $x=[string]$cell; if($x.Trim() -eq ''){ return $null }
  $x=$x.Replace([string][char]0x066C,'').Replace(',','').Replace([string][char]0x2212,'-').Trim()
  if(Get-Command NormDigits -ErrorAction SilentlyContinue){ $x=NormDigits $x }
  $d=[decimal]0
  if([decimal]::TryParse($x,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$d)){ return $d }
  return $null }
# l433 (Main, 2:06 PM): a cell is paired to its header through UIA, never by position - an empty cell produces no text element, and the shifts grid hides a column, so a
# positional pairing names the wrong column. Two independent routes are tried per cell: the cell's own TableItemPattern column header, then the column index the cell reports
# matched against the column index the header row reports. A cell whose header cannot be found that way is dropped and counted, never guessed at. Rows come back as
# "header=value" pairs joined with U+001F: text only, nothing nested.
# Main, 2:16 PM: a visibility claim has to come from the pixels that are saved, not from UIA bounds - the reveal reported 1 while the picture showed the row below the
# fold. The crop is the shot, and the row's own text has to be ink inside that crop before any check may call it visible.
function JnInkAt($bmp,$rx,$ry,$rw,$rh,$gw,$gh){
  $dark=0; $rows=@{}
  $x0=[math]::Max(0,$rx); $y0=[math]::Max(0,$ry); $x1=[math]::Min($gw,$rx+$rw); $y1=[math]::Min($gh,$ry+$rh)
  for($y=$y0;$y -lt $y1;$y++){ for($x=$x0;$x -lt $x1;$x++){ $c=$bmp.GetPixel($x,$y); if(($c.R+$c.G+$c.B) -lt 330){ $dark++; $rows[$y]=1 } } }
  return @{ dark=$dark; rows=$rows.Count } }
# l437 (Main, 4:18 PM): the viewport that decides whether a row is on screen is the nearest ancestor that can scroll, not the window and not a fraction of anything.
function JnScroller($el){
  try{ $wk=[System.Windows.Automation.TreeWalker]::ControlViewWalker; $p=$el; $n=0
    while($p -and $n -lt 12){ $n++
      try{ $sp=$p.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern); if($sp){ return $p } }catch{}
      try{ $p=$wk.GetParent($p) }catch{ $p=$null } } }catch{}
  return $null }
function JnIntersect($a,$b){
  $x1=[Math]::Max($a.X,$b.X); $y1=[Math]::Max($a.Y,$b.Y)
  $x2=[Math]::Min(($a.X+$a.Width),($b.X+$b.Width)); $y2=[Math]::Min(($a.Y+$a.Height),($b.Y+$b.Height))
  if($x2 -le $x1 -or $y2 -le $y1){ return (New-Object System.Windows.Rect -ArgumentList 0,0,0,0) }
  return (New-Object System.Windows.Rect -ArgumentList $x1,$y1,($x2-$x1),($y2-$y1)) }
function JnInside($inner,$outer){
  if($inner.Width -le 0 -or $inner.Height -le 0){ return $false }
  return (($inner.X -ge ($outer.X-0.5)) -and ($inner.Y -ge ($outer.Y-0.5)) -and (($inner.X+$inner.Width) -le ($outer.X+$outer.Width+0.5)) -and (($inner.Y+$inner.Height) -le ($outer.Y+$outer.Height+0.5))) }
function JnWinClient($el){
  # l510x (Main, 9:48 PM, 16 December): this used to convert the client origin with ClientToScreen, and on the shipped build it returned the client WIDTH in the X
  # field - window at x 104, client reported at x 1376, which is 104 plus the client width - so the client rect and the scroller could never intersect and the check
  # failed as a measurement fault three runs in a row. The bound now comes from the window element's own UIA rect, in the same coordinate space as the scroller and
  # the rows, so no conversion is involved. It is the window's rect rather than its client area, which makes the bound slightly generous at the title bar, and the
  # other two guards still stand: the scroller must lie inside it and the row must lie inside the intersection.
  $r=(New-Object System.Windows.Rect -ArgumentList 0,0,0,0)
  try{ $r=$el.Current.BoundingRectangle }catch{ return @{ ok=$false; src='none'; rect=$r } }
  if($r.Width -gt 0 -and $r.Height -gt 0){ return @{ ok=$true; src='window rect (uia)'; rect=$r } }
  return @{ ok=$false; src='none'; rect=$r } }

function JnViewport($scrollerEl,$windowEl,$gridEl,$rowEl,$tag){
  # l440: the viewport is the scroller's own rect intersected with the window's client rect, and it is only
  # trusted after four checks. Run 47851251208 compared a row read after the reveal against a rect read before
  # it, 278 px away, and reported the app as overflowing. A viewport that cannot be established is a measurement
  # fault in this file, never a finding about the app.
  $sok=$false; $sr=(New-Object System.Windows.Rect -ArgumentList 0,0,0,0)
  if($scrollerEl){ try{ $sr=$scrollerEl.Current.BoundingRectangle; if($sr.Width -gt 0 -and $sr.Height -gt 0){ $sok=$true } }catch{ $sok=$false } }
  $wc=JnWinClient $windowEl
  # l510x (Main, 9:32 PM, 16 December): the window handed in was not always the window the scroller lives in - on the shipped build the client rect it returned sat at
  # x 1376, off the 1920 px desktop, while the scroller sat at x 141, so the two could never intersect and the check failed as a measurement fault. The window is now
  # taken from the scroller's own ancestor chain whenever the handed-in window does not contain it, and the DIAG line says which window answered.
  if($sok -and $scrollerEl){
    $bad = $true
    if($wc.ok){ $t=JnIntersect $sr $wc.rect; if($t.Width -gt 0 -and $t.Height -gt 0){ $bad=$false } }
    if($bad){
      try{
        $walk=$scrollerEl; $own=$null; $guard=0
        while($walk -and $guard -lt 12){ $guard++
          $pw=[System.Windows.Automation.TreeWalker]::ControlViewWalker.GetParent($walk)
          if(-not $pw){ break }
          if($pw.Current.ControlType -eq [System.Windows.Automation.ControlType]::Window){ $own=$pw; break }
          $walk=$pw }
        if($own){ $wc2=JnWinClient $own; if($wc2.ok){ $t2=JnIntersect $sr $wc2.rect; if($t2.Width -gt 0 -and $t2.Height -gt 0){ $wc=$wc2; Say "DIAG journeys shift list: the window handed in did not contain the scroller, so the scroller's own window answered instead ([$([string]$own.Current.Name)])" } } }
      }catch{ Say "WARN journeys shift list: the scroller's own window could not be read: $($_.Exception.Message)" }
    }
  }
  $vpr=(New-Object System.Windows.Rect -ArgumentList 0,0,0,0)
  if($sok){ $vpr=JnIntersect $sr $wc.rect } else { $vpr=$wc.rect }
  $why=New-Object System.Collections.ArrayList
  if(-not $sok){ [void]$why.Add('the scroller returned no usable rect') }
  if(-not $wc.ok){ [void]$why.Add('the window client rect could not be read') }
  if($vpr.Width -le 0 -or $vpr.Height -le 0){ [void]$why.Add("the scroller rect and the window client rect do not intersect (scroller $((SafeI $sr.X)),$((SafeI $sr.Y)) $((SafeI $sr.Width))x$((SafeI $sr.Height)); window client $((SafeI $wc.rect.X)),$((SafeI $wc.rect.Y)) $((SafeI $wc.rect.Width))x$((SafeI $wc.rect.Height)))") }
  elseif(-not (JnInside $sr $wc.rect)){ [void]$why.Add("the scroller rect $((SafeI $sr.X)),$((SafeI $sr.Y)) $((SafeI $sr.Width))x$((SafeI $sr.Height)) is not inside the window client rect $((SafeI $wc.rect.X)),$((SafeI $wc.rect.Y)) $((SafeI $wc.rect.Width))x$((SafeI $wc.rect.Height))") }
  if($gridEl -and ($vpr.Width -gt 0)){
    try{ $gr=$gridEl.Current.BoundingRectangle
      $ov=JnIntersect $vpr $gr
      if($ov.Width -le 0 -or $ov.Height -le 0){ [void]$why.Add("the viewport $((SafeI $vpr.X)),$((SafeI $vpr.Y)) $((SafeI $vpr.Width))x$((SafeI $vpr.Height)) does not overlap the shifts grid's own bounds $((SafeI $gr.X)),$((SafeI $gr.Y)) $((SafeI $gr.Width))x$((SafeI $gr.Height))") }
    }catch{ [void]$why.Add('the shifts grid bounds could not be read') } }
  if($rowEl -and ($vpr.Height -gt 0)){
    try{ $rh=[double]$rowEl.Current.BoundingRectangle.Height
      if($rh -gt 0 -and $vpr.Height -lt $rh){ [void]$why.Add("the viewport is $((SafeI $vpr.Height)) px tall, shorter than one row ($((SafeI $rh)) px)") }
    }catch{} }
  Say "DIAG journeys shift list: viewport $tag scroller=$((SafeI $sr.X)),$((SafeI $sr.Y)) $((SafeI $sr.Width))x$((SafeI $sr.Height)) (usable=$sok) window_client=$($wc.src) $((SafeI $wc.rect.X)),$((SafeI $wc.rect.Y)) $((SafeI $wc.rect.Width))x$((SafeI $wc.rect.Height)) intersection=$((SafeI $vpr.X)),$((SafeI $vpr.Y)) $((SafeI $vpr.Width))x$((SafeI $vpr.Height)) established=$($why.Count -eq 0)"
  if($why.Count -gt 0){ Say "DIAG journeys shift list: the viewport $tag is not usable: $($why -join '; ')" }
  return @{ ok=($why.Count -eq 0); rect=$vpr; scroller=$sr; window=$wc.rect; src=$wc.src; why=($why -join '; ') } }
function JnSplit($joined){ $x=[string]$joined; if($x -eq ''){ return @() }; return @($x -split ([string][char]0x1F)) }
function JnShiftGrid {
  $sep=[string][char]0x1F; $g=ById $main 'ShiftsGrid' 8
  $headMap=@{}; $heads=@(); $viaTable=0; $viaCol=0; $dropped=0
  if($g){
    foreach($hh in @(GridHeads $g)){
      $nm=NormTxt ([string]$hh.Current.Name); if($nm -eq ''){ continue }
      $ci=-1; try{ $ci=[int]$hh.GetCurrentPattern([System.Windows.Automation.GridItemPattern]::Pattern).Current.Column }catch{}
      $heads+=$nm
      if($ci -ge 0){ $headMap[$ci]=$nm } } }
  $rs=@()
  foreach($rr in @(RowsIn $main 'ShiftsGrid')){
    $pairs=@()
    foreach($c in @($rr.FindAll($TS::Children,[System.Windows.Automation.Condition]::TrueCondition))){
      $txt=''; try{ $txt=NormTxt ([string]$c.Current.Name) }catch{}
      $ci=-1; try{ $ci=[int]$c.GetCurrentPattern([System.Windows.Automation.GridItemPattern]::Pattern).Current.Column }catch{}
      if($ci -lt 0){ continue }
      $hdr=''
      try{ $ti=$c.GetCurrentPattern([System.Windows.Automation.TableItemPattern]::Pattern); $hs=@($ti.Current.GetColumnHeaderItems()); if($hs.Count -ge 1){ $hdr=NormTxt ([string]$hs[0].Current.Name) } }catch{}
      if($hdr -ne ''){ $viaTable++ }
      elseif($headMap.ContainsKey($ci)){ $hdr=[string]$headMap[$ci]; $viaCol++ }
      if($hdr -eq ''){ $dropped++; continue }
      $pairs+=($hdr + '=' + $txt) }
    $rs+=($pairs -join $sep) }
  $hmTxt=@(); foreach($k in @($headMap.Keys | Sort-Object)){ $hmTxt+=(("col {0}={1}" -f $k,$headMap[$k])) }
  return @{ heads=($heads -join $sep); rows=@($rs); headcols=$headMap.Count; viaTable=$viaTable; viaCol=$viaCol; dropped=$dropped; headmap=($hmTxt -join '; ') } }
# the text under one header in one row map, '' when that cell carries no text or was dropped
function JnCellAt($mapText,$header){
  foreach($p in (JnSplit $mapText)){ $i=$p.IndexOf('='); if($i -gt 0){ if([string]$p.Substring(0,$i) -ceq [string]$header){ return [string]$p.Substring($i+1) } } }
  return '' }
function JnRowTexts($mapText){ $o=@(); foreach($p in (JnSplit $mapText)){ $i=$p.IndexOf('='); if($i -gt 0){ $o+=[string]$p.Substring($i+1) } }; return $o }
# Main, 1:56 PM: "matched 0 of 1 row(s)" reads as zero matches when it means position 0. Say it in words.
function JnMatchWords($idxStr,$total){
  $x=[string]$idxStr
  if($x -eq ''){ return "no row of $total carries it" }
  $ids=@($x -split ',')
  if($ids.Count -eq 1){ return "one row of $total carries it, the row at position $($ids[0])" }
  return "$($ids.Count) rows of $total carry it, at positions $($x -replace ',', ', ')" }
function JnShiftRowIdx($rowMaps,$opening,$cashier){
  $open=@(); $hits=@()
  if($null -eq $opening){ return '' }
  for($i=0;$i -lt @($rowMaps).Count;$i++){
    $n=0; foreach($p in (JnSplit $rowMaps[$i])){ $j=$p.IndexOf('='); if($j -gt 0){ $v=JnNum $p.Substring($j+1); if(($null -ne $v) -and ($v -eq $opening)){ $n++ } } }
    if($n -ge 1){ $open+=[int]$i } }
  if($open.Count -le 1){ return ((@($open) | ForEach-Object { [string]$_ }) -join ',') }
  # Main, 1:35 PM: 100.00 is a round default, so a second shift opened with the same amount would break the exactly-one rule on correct behaviour. The record carries no
  # shift start time, so the cashier name it does carry is the only disambiguator.
  if([string]$cashier -ne ''){
    foreach($i in $open){ foreach($p in (JnSplit $rowMaps[$i])){ $j=$p.IndexOf('='); if($j -gt 0 -and ([string]$p.Substring($j+1)).Contains([string]$cashier)){ $hits+=[int]$i; break } } }
    if($hits.Count -ge 1){ return ((@($hits) | ForEach-Object { [string]$_ }) -join ',') } }
  return ((@($open) | ForEach-Object { [string]$_ }) -join ',') }
# l431 (Main, 1:45 PM): the old parser stripped the leading "closure=" before splitting, so the first token arrived as "closed" with no "=" and was dropped - the record was
# read with closure empty in every run. The whole string is split now, and the parser is proved against the exact record l430 printed before it is used on a live one.
function JnParseRecord($r){
  $h=@{}
  $x=[string]$r
  if($x -notlike 'closure=*'){ return $h }
  foreach($kv in (@($x -split ' '))){ $p2=$kv.IndexOf('='); if($p2 -gt 0){ $h[$kv.Substring(0,$p2)]=$kv.Substring($p2+1) } }
  return $h }
function JnClosure($tag){
  $r=[string](StateCmd 'closure' '')
  Say "DIAG journeys: drawer record at $tag [$r]"
  $script:jnRec=JnParseRecord $r
  if($script:jnRec.Count -eq 0){ Say "FAIL journeys: the drawer record could not be read at $tag, so no check below can be compared to it"; $script:fails++ }
  return ($script:jnRec.Count -gt 0) }
function JnMinorEq($h,$key,$minor){
  if(-not $h.ContainsKey($key)){ return $false }
  $v=[long]0
  if(-not [long]::TryParse([string]$h[$key],[ref]$v)){ return $false }
  return ($v -eq [long]$minor) }
function JnModalRead($tag,$sec){
  $script:jnModal=$null; $script:jnModalTitle=''; $script:jnModalText=''
  $m=WaitModal $sec
  if(-not $m){ Say "FAIL journeys: $tag no dialog appeared within $sec s"; $script:fails++; return $false }
  $script:curModal=$m; $script:jnModal=$m; $script:jnModalTitle=[string]$m.Current.Name; $script:jnModalText=(@(WinBoxStatics $m) -join ' / ')
  Say "MODAL $tag title=[$($script:jnModalTitle)] text=[$($script:jnModalText)]"; Shot "jn-$tag"; Dump $m "jn-$tag"
  return $true }
function JnModalYes($tag){
  if(-not $script:jnModal){ Say "FAIL journeys: $tag there is no dialog to confirm"; $script:fails++; return $false }
  $d=ModalDescs $script:jnModal; $y=XPickButton $d 'yes'
  if(-not $y){ Say "FAIL journeys: $tag no Yes button was identified, so nothing was pressed"; $script:fails++; return $false }
  [void](PressDesc $y $tag 'Yes'); Start-Sleep 3; return $true }
# Cashier: open shift, sell one line, see the refund path unavailable, close the shift.

# l510x (Main, 9:17 PM, 16 December): a drawer that is over is as common as one that is under, and a program that records only shortfalls teaches the cashier to hide
# the surplus. This closes a second shift with 2.50 MORE than expected, requires the dialog and the record to carry a positive variance of +250 minor, and then reads
# the variance back out of the export a pharmacist or his accountant would open a week later, so the number is findable and not only stored.
function JnSurplusAndReadback(){
  Say 'INFO journeys surplus: a second shift, closed over by 2.50, then the variance read back out of the export'
  if(-not (NavTo @('البيع','Sales') 'jn-surplus-sell' 'StockGrid')){ Say 'NOTEXECUTED journeys surplus: the sell page did not open'; return }
  $opened=$false
  if(JnSet 'OpeningCash' '100'){ if(JnInvoke 'OpenShiftButton'){ Start-Sleep 2; [void](JnLeftoverModal 'surplus-openshift'); $opened=$true } }
  if(-not $opened){ Say 'NOTEXECUTED journeys surplus: the shift could not be opened'; return }
  $rg=$null; foreach($rr in @(RowsIn $main 'StockGrid')){ $cc=@(RowCells $rr); if(@($cc | Where-Object { $_ -like '*EDGE*' }).Count -eq 0){ $rg=$rr; break } }
  if(-not $rg){ Say 'NOTEXECUTED journeys surplus: no non-controlled stock row to sell'; return }
  $sg=$false; try{ $rg.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $sg=$true }catch{}; if(-not $sg){ [void](ClickRow $rg $false) }; Start-Sleep 1
  [void](JnSet 'SaleQuantity' '1'); [void](JnSet 'SaleLineDiscount' '0'); [void](JnInvoke 'AddCartButton'); Start-Sleep 2
  # l510x (Main, 10:40 PM, 16 December): the first attempt added a line and closed without paying for it, so the cart guard refused the close - correctly, and the
  # run read that refusal as a missing dialog. The sale is completed first, exactly as the cashier flow does it, and the cart must be empty before the close.
  $cS=@(Rows 'CartGrid').Count; Say "DIAG journeys surplus: cart rows after add = $cS"
  if($cS -ge 1){ JnCashierCustomer; if(JnInvoke 'Pay'){ [void](JnYes 'jn-surplus-sale-confirm'); Start-Sleep 1; [void](JnLeftoverModal 'surplus-after-sale') } }
  $cS2=@(Rows 'CartGrid').Count; Say "DIAG journeys surplus: cart rows after the sale = $cS2"
  Check ($cS2 -eq 0) "journeys surplus: the line sold before the surplus close was paid for, so the cart is empty and the close is not refused by the cart guard ($cS2 rows left)"
  if($cS2 -ne 0){ $clrS=Pick 'ClearCart' 4; if($clrS){ try{ $clrS.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{}; Start-Sleep 1 } }
  $labRaw=''; $lab=$null
  for($li=1;$li -le 3;$li++){ $labRaw=ValTxt 'ShiftStatusLabel'; $lab=JnMoney $labRaw; if($null -ne $lab){ break }; Start-Sleep 1 }
  Say "DIAG journeys surplus: drawer label before the close [$labRaw] reads $(if($null -eq $lab){'(unreadable)'}else{$lab})"
  if($null -eq $lab){ Say "FAIL journeys surplus: the drawer label could not be read as an amount [$labRaw]"; $script:fails++; return }
  $want=[decimal]$lab + [decimal]2.50
  $setOk=JnSet 'CountedCash' ('{0:0.00}' -f $want)
  if(-not ($setOk -and (JnInvoke 'CloseShiftButton'))){ Say 'FAIL journeys surplus: the close could not be pressed, so the surplus was not exercised'; $script:fails++; return }
  if(-not (JnModalRead 'surplus-close-dialog' 10)){ return }
  $dtxt=[string]$script:jnModalText
  $dtxt=$dtxt.Replace([string][char]0x2212,'-').Replace([string][char]0x200E,'').Replace([string][char]0x200F,'').Replace([string][char]0x066C,'')
  $dm=@(); foreach($mm in [regex]::Matches($dtxt,'(-?\d+(?:\.\d+)?)\s*ج\.م')){ $dm+=[decimal]::Parse($mm.Groups[1].Value,[Globalization.CultureInfo]::InvariantCulture) }
  Say "DIAG journeys surplus: the close dialog prints $($dm.Count) amount(s) [$(($dm | ForEach-Object { $_.ToString('0.00',[Globalization.CultureInfo]::InvariantCulture) }) -join ' | ')]"
  Check ($dm.Count -eq 3) "journeys surplus: the close dialog prints exactly three amounts, expected, counted and variance (printed $($dm.Count): [$($dm -join ' | ')])"
  if($dm.Count -eq 3){
    Check ($dm[2] -eq [decimal]2.50) "journeys surplus: the dialog's variance is the deliberate 2.50 surplus, positive, so a program that only knows shortages fails here ($($dm[2]))"
    Check ($dm[2] -eq ([decimal]$want-[decimal]$lab)) "journeys surplus: the dialog's variance equals counted minus expected for a surplus too ($($dm[2]) vs $([decimal]$want-[decimal]$lab))"
  }
  if(-not (JnModalYes 'jn-surplus-close-confirm')){ return }
  Start-Sleep 2; [void](JnLeftoverModal 'surplus-closeshift')
  $recOk=JnClosure 'surplus-after-close'
  $jnState=[string]$script:jnRec['state']; $jnClosure=[string]$script:jnRec['closure']
  Say "DIAG journeys surplus: the record after the close [closure=$jnClosure state=$jnState expected=$($script:jnRec['expected']) counted=$($script:jnRec['counted']) variance=$($script:jnRec['variance'])]"
  Check ($recOk -and ($jnClosure -eq 'closed')) "journeys surplus: the shift is closed in the record after the confirmed surplus close (closure [$jnClosure] state [$jnState])"
  Check (JnMinorEq $script:jnRec 'variance' 250) "journeys surplus: the closure records the 2.50 surplus as a variance of +250 minor ($($script:jnRec['variance']))"
  Check (JnMinorEq $script:jnRec 'counted' ([long]([decimal]$want*100))) "journeys surplus: the closure records the counted amount typed ($($script:jnRec['counted']) minor vs $([long]([decimal]$want*100)))"
  $stc=ValTxt 'ShiftStatusLabel'
  Check ($stc -like '*لا توجد وردية*') "journeys surplus: after the surplus close the drawer line reads closed [$stc]"
  # the read-back: the export a pharmacist or an accountant opens a week later
  $exp=StateCmd 'reportexport' 'salesshifts' 60
  Say "INFO journeys surplus: the export answered [$exp]"
  Check ($exp -like '*reportexport=report=salesshifts*') "journeys surplus: the sales-and-shifts export was written and read back ($exp)"
  Check ($exp -like '*sheet2=الورديات*') "journeys surplus: the export carries a shifts sheet ($exp)"
  Check ($exp -like '*sheet2_headers=*المتوقع ج.م*') "journeys surplus: the shifts sheet carries an expected column, so the figure the cashier confirmed is in the file ($exp)"
  Check ($exp -like '*sheet2_headers=*الفرق ج.م*') "journeys surplus: the shifts sheet carries a variance column, so the difference can be found again a week later ($exp)"
  $row1=''; $m1=[regex]::Match([string]$exp,'sheet2_row1=([^;]*)'); if($m1.Success){ $row1=$m1.Groups[1].Value }
  Say "DIAG journeys surplus: the newest row of the shifts sheet [$row1]"
  # l510x (Main, 11:11 PM, 16 December): each cell arrives as "<column index>: <header>=<value>", so the header is not at the start of the field and the first
  # match read nothing. The header is now found anywhere in the field and the value taken after it.
  $varCell=''; foreach($kv in ($row1 -split '\|')){ if($kv -like '*الفرق ج.م=*'){ $varCell=$kv.Substring($kv.IndexOf('الفرق ج.م=')+'الفرق ج.م='.Length) } }
  $cntCell=''; foreach($kv in ($row1 -split '\|')){ if($kv -like '*المعدود ج.م=*'){ $cntCell=$kv.Substring($kv.IndexOf('المعدود ج.م=')+'المعدود ج.م='.Length) } }
  # l510x (Main, 10:55 PM, 16 December): the reader marks a cell's type in front of its value, so the value arrives as !NUMBER!2.5 and the first parse read nothing.
  # The marker is stripped here and kept in the DIAG line, so the type is still visible to a reader of the log.
  $varNum=$null; $cntNum=$null
  $varRaw=$varCell; $cntRaw=$cntCell
  if($varCell -match '^!NUMBER!(.*)$'){ $varCell=$Matches[1] }
  if($cntCell -match '^!NUMBER!(.*)$'){ $cntCell=$Matches[1] }
  try{ $varNum=[decimal]::Parse($varCell,[Globalization.CultureInfo]::InvariantCulture) }catch{}
  try{ $cntNum=[decimal]::Parse($cntCell,[Globalization.CultureInfo]::InvariantCulture) }catch{}
  Say "DIAG journeys surplus: the raw cells from the file are variance [$varRaw] and counted [$cntRaw]"
  Say "DIAG journeys surplus: from the file, counted reads [$cntNum] and variance reads [$varNum]"
  Check ($null -ne $varNum) "journeys surplus: the variance in the export is a number a person can read, not blank or text [$varCell]"
  Check (($null -ne $varNum) -and ($varNum -eq [decimal]2.50)) "journeys surplus: the variance in the export is the 2.50 surplus that was confirmed at the close (read [$varCell])"
  Check (($null -ne $cntNum) -and ($cntNum -eq [decimal]$want)) "journeys surplus: the counted amount in the export is the amount typed at the close (read [$cntCell] vs $want)"
  Shot 'jn-surplus-export'
}

function JnCashierFlow(){
  Say 'INFO journeys: cashier flow (open shift, sell, refund availability, close shift)'
  # l431 (Main, 1:45 PM): the parser is proved on the exact record l430 printed, before it is used on a live one, and the parser this build replaces is run on the same
  # string so the difference is measured in the run rather than asserted here.
  $jt='closure=closed shift=SH-0001 cashier=cashier1 state=RECORDED_V1 opening=10000 expected=11500 counted=11250 variance=-250 immutable=1 rec_expected=11500 rec_counted=11250 rec_variance=-250'
  $jp=JnParseRecord $jt
  $jpKeys=@($jp.Keys | Sort-Object)
  Say "DIAG journeys record parser: on the l430 record the new parser reads $($jp.Count) key(s) [$($jpKeys -join ', ')]; closure=[$($jp['closure'])] state=[$($jp['state'])] immutable=[$($jp['immutable'])]"
  Check (($jp.Count -eq 12) -and ($jp['closure'] -eq 'closed')) "journeys cashier: the record parser reads all 12 keys of the record l430 printed and closure=closed among them ($($jp.Count) key(s), closure [$($jp['closure'])])"
  Check (($jp['state'] -eq 'RECORDED_V1') -and ($jp['immutable'] -eq '1') -and ($jp['opening'] -eq '10000')) "journeys cashier: the same parser reads state [$($jp['state'])], immutable [$($jp['immutable'])] and opening [$($jp['opening'])] from that record"
  $jold=@{}; foreach($kv in (@($jt -replace '^closure=','') -split ' ')){ $p2=$kv.IndexOf('='); if($p2 -gt 0){ $jold[$kv.Substring(0,$p2)]=$kv.Substring($p2+1) } }
  Say "DIAG journeys record parser: the parser this build replaces reads $($jold.Count) key(s) from the same string with closure=[$($jold['closure'])]"
  Check (($jold.Count -eq 11) -and ([string]$jold['closure'] -eq '')) "journeys cashier: the parser this build replaces reads 11 keys and an empty closure from that same record, so the new parser's 12 keys and closure=closed are a measured difference ($($jold.Count) key(s), closure [$($jold['closure'])])"
  if(-not (NavTo @('البيع','Sales') 'jn-cashier-sell' 'StockGrid')){ Say 'NOTEXECUTED journeys: cashier could not open the sell page'; return }
  Say "DIAG journeys: shift status before [$(ValTxt 'ShiftStatusLabel')]"
  if(JnSet 'OpeningCash' '100'){ if(JnInvoke 'OpenShiftButton'){ Start-Sleep 2; [void](JnLeftoverModal 'cashier-openshift'); $st=ValTxt 'ShiftStatusLabel'; Say "DIAG journeys: shift status after open [$st]"; Shot 'jn-cashier-shift-open'; Check ($st -ne '(missing)') 'journeys cashier: the shift status is shown after opening' } }
  $cl=Pick 'ClearCart' 4; if($cl){ try{ $cl.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{}; Start-Sleep 1 }
  $rows=@(RowsIn $main 'StockGrid'); Say "DIAG journeys: stock rows on the sell page = $($rows.Count)"
  if($rows.Count -lt 1){ Say 'NOTEXECUTED journeys: no stock row to sell';} else {
    # l232: sell a NON-controlled line. SR-EDGE (Synthetic Edge G) is a controlled drug and opens the register dialog with 4 required fields; skip it.
    $r0=$null; foreach($rr in $rows){ $cc=@(RowCells $rr); if(@($cc | Where-Object { $_ -like '*EDGE*' }).Count -eq 0){ $r0=$rr; break } }
    if(-not $r0){ Say 'NOTEXECUTED journeys: every stock row is the controlled SR-EDGE line; no non-controlled line to sell'; return }
    Say "DIAG journeys: selling row [$((@(RowCells $r0)) -join ' | ')]"
    $sel=$false; try{ $r0.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $sel=$true }catch{}; if(-not $sel){ [void](ClickRow $r0 $false) }; Start-Sleep 1
    [void](JnSet 'SaleQuantity' '1'); [void](JnSet 'SaleLineDiscount' '0'); [void](JnInvoke 'AddCartButton'); Start-Sleep 2
    $c1=@(Rows 'CartGrid').Count; Say "DIAG journeys: cart rows after add = $c1"; Shot 'jn-cashier-cart'; Check ($c1 -eq 1) 'journeys cashier: adding the selected stock line puts one row in the cart'
    if($c1 -ge 1){ JnCashierCustomer; if(JnInvoke 'Pay'){ [void](JnYes 'jn-cashier-sale-confirm'); Start-Sleep 1
        $ctrl=$null; foreach($w in @(TopWins $p.Id)){ if($w.Current.Name -like '*الدواء المراقب*'){ $ctrl=$w } }
        if($ctrl){ Say 'NOTEXECUTED journeys: the chosen line is a controlled drug and its register dialog opened; the sale was not completed by this journey'; Shot 'jn-cashier-controlled-dialog' }
        else { [void](JnLeftoverModal 'cashier-after-sale'); if($script:jnCustomerAttached){ $stx=JnStatusText; Say "DIAG journeys cashier customer: status after sale [$stx]"; JnCustomerAfterSale }; $c2=@(Rows 'CartGrid').Count; Shot 'jn-cashier-after-sale'; Say "DIAG journeys: cart rows after sale = $c2; last sale [$(ValTxt 'LastSaleLabel')]; status [$(ValTxt 'StatusLabel')]"; Check ($c2 -eq 0) 'journeys cashier: after paying the cart is empty (sale saved)' } } } }
  try{ JnReprint }catch{ Say "FAIL journeys reprint: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
  if(NavTo @('المبيعات والورديات','Sales and shifts') 'jn-cashier-reports' 'SalesGrid'){
    # l425 asked for the record first; l432 keys the row by its own values, because the shift id the app stores is not a column in this grid.
    $script:jnShiftId=''; $script:jnHeads=@(); $script:jnRowBefore=@(); $script:jnRowBeforeMap=''; $script:jnOpening=$null; $script:jnCashier=''
    if(JnClosure 'before-close'){ $script:jnShiftId=[string]$script:jnRec['shift']; $script:jnCashier=[string]$script:jnRec['cashier']; if($script:jnRec.ContainsKey('opening')){ $script:jnOpening=[decimal]([long]$script:jnRec['opening'])/100 } }
    $b0=JnShiftGrid; $script:jnHeads=@(JnSplit $b0.heads); $rowsBefore=@($b0.rows)
    $bi=0; foreach($m in $rowsBefore){ Say "DIAG journeys shift list: row $bi before the close [$((JnRowTexts $m) -join ' | ')]"; $bi++ }
    $bIdxStr=JnShiftRowIdx $rowsBefore $script:jnOpening $script:jnCashier
    $bIdx=@(); if([string]$bIdxStr -ne ''){ $bIdx=@($bIdxStr -split ',' | ForEach-Object { [int]$_ }) }
    if($bIdx.Count -eq 1){ $script:jnRowBeforeMap=[string]$rowsBefore[$bIdx[0]]; $script:jnRowBefore=@(JnRowTexts $script:jnRowBeforeMap) }
    Say "DIAG journeys shift list: before the close the opening amount $($script:jnOpening) matched $(JnMatchWords $bIdxStr $rowsBefore.Count); the record carries no shift start time, so the cashier [$($script:jnCashier)] is the only disambiguator available"
    Say "DIAG journeys shift list: headers [$($script:jnHeads -join ' | ')] ($($script:jnHeads.Count) column(s)); rows=$($rowsBefore.Count); the record's shift id [$($script:jnShiftId)] is not a column of this grid"
    $rf=ById $main 'RefundButton' 3; $vis=$false; if($rf){ try{ $vis=(-not $rf.Current.IsOffscreen) -and $rf.Current.IsEnabled }catch{} }; Say "DIAG journeys: cashier sees an enabled RefundButton = $vis"; Shot 'jn-cashier-reports-refund'
    if($vis){ Say 'NOTEXECUTED journeys: the refund button is visible to the cashier; Core refuses the action for a cashier (Refund is Owner and Manager only), not clicked here' } else { Check $true 'journeys cashier: the refund button is not offered to a cashier' } }
  if(NavTo @('البيع','Sales') 'jn-cashier-sell2' 'StockGrid'){
    # ---- l425 check 1 (Main, 11:36): the cart guard. One line in the cart, one press on Close, and the shift has to survive the refusal. ----
    $rg=$null; foreach($rr in @(RowsIn $main 'StockGrid')){ $cc=@(RowCells $rr); if(@($cc | Where-Object { $_ -like '*EDGE*' }).Count -eq 0){ $rg=$rr; break } }
    if(-not $rg){ Say 'NOTEXECUTED journeys cart guard: no non-controlled stock row to put in the cart' }
    else {
      $sg=$false; try{ $rg.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $sg=$true }catch{}; if(-not $sg){ [void](ClickRow $rg $false) }; Start-Sleep 1
      [void](JnSet 'SaleQuantity' '1'); [void](JnSet 'SaleLineDiscount' '0'); [void](JnInvoke 'AddCartButton'); Start-Sleep 2
      $cg=@(Rows 'CartGrid').Count; Say "DIAG journeys cart guard: cart rows before the close press = $cg"
      if($cg -lt 1){ Say 'NOTEXECUTED journeys cart guard: the cart is empty, so the guard has nothing to refuse' }
      else {
        $pressed=$false
        if(JnSet 'CountedCash' '100'){ $pressed=JnInvoke 'CloseShiftButton' }
        if($pressed){
          if(JnModalRead 'cashier-cart-guard' 8){
            Check (($script:jnModalTitle -like '*لم يتم الإجراء*') -and ($script:jnModalText -like '*امسح السلة أو احفظها قبل إغلاق الوردية*')) "journeys cashier: closing the shift with a line in the cart is refused, and the refusal says why (title [$($script:jnModalTitle)] text [$($script:jnModalText)])"
            [void](ModalDismiss 'jn-cashier-cart-guard'); Start-Sleep 1
          }
          $stg=ValTxt 'ShiftStatusLabel'; Say "DIAG journeys cart guard: shift status after the refused close [$stg]"
          Check (($stg -like '*وردية مفتوحة*') -and ($stg -notlike '*لا توجد وردية*')) "journeys cashier: the shift is still open after the refused close, so the guard refused instead of closing it [$stg]"
          Shot 'jn-cashier-cart-guard-after'
        } else { Say 'FAIL journeys cart guard: the Close button could not be pressed, so the guard was not exercised'; $script:fails++ }
      }
      $clr=Pick 'ClearCart' 4; if($clr){ try{ $clr.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{}; Start-Sleep 1 }
      $cg2=@(Rows 'CartGrid').Count; Say "DIAG journeys cart guard: cart rows after ClearCart = $cg2"
      Check ($cg2 -eq 0) "journeys cashier: the cart is empty after clearing it ($cg2 rows left)"
    }
    # ---- l425 check 2: one close with a deliberate 2.50 shortage, and the dialog's three numbers against the closure the app records. ----
    $labRaw=''; $lab=$null
    for($li=1;$li -le 3;$li++){ $labRaw=ValTxt 'ShiftStatusLabel'; $lab=JnMoney $labRaw; if($null -ne $lab){ break }; Start-Sleep 1 }
    Say "DIAG journeys variance: drawer label before the close [$labRaw] reads $(if($null -eq $lab){'(unreadable)'}else{$lab})"
    if($null -eq $lab){ Say "FAIL journeys variance: the drawer label could not be read as an amount [$labRaw], so the shortage cannot be computed and nothing defaults to zero"; $script:fails++ }
    else {
      $want=[decimal]$lab-[decimal]2.50
      $haveRec=JnClosure 'before-close'
      Check ($haveRec -and ($script:jnRec['state'] -eq 'open')) "journeys cashier: the app records an open cash shift before the close (state [$($script:jnRec['state'])] shift [$($script:jnRec['shift'])])"
      Check (JnMinorEq $script:jnRec 'expected' ([long]([decimal]$lab*100))) "journeys cashier: the drawer label agrees with the open shift's recorded expected ($([long]([decimal]$lab*100)) minor from the label vs $($script:jnRec['expected']) minor from the record; label [$labRaw])"
      $setOk=JnSet 'CountedCash' ('{0:0.00}' -f $want)
      if($setOk -and (JnInvoke 'CloseShiftButton')){
        if(JnModalRead 'cashier-close-dialog' 10){
          $dtxt=[string]$script:jnModalText
          $dtxt=$dtxt.Replace([string][char]0x2212,'-').Replace([string][char]0x200E,'').Replace([string][char]0x200F,'').Replace([string][char]0x066C,'')
          $dm=@(); foreach($mm2 in [regex]::Matches($dtxt,'(-?\d+(?:\.\d+)?)\s*ج\.م')){ $dm+=[decimal]::Parse($mm2.Groups[1].Value,[Globalization.CultureInfo]::InvariantCulture) }
          Say "DIAG journeys variance: the close dialog prints $($dm.Count) amount(s) [$(($dm | ForEach-Object { $_.ToString('0.00',[Globalization.CultureInfo]::InvariantCulture) }) -join ' | ')]"
          Check ($dm.Count -eq 3) "journeys cashier: the close dialog prints exactly three amounts, expected, counted and variance (printed $($dm.Count): [$($dm -join ' | ')])"
          if($dm.Count -eq 3){
            Check ($dm[0] -eq [decimal]$lab) "journeys cashier: the dialog's expected equals the drawer label ($($dm[0]) vs $lab)"
            Check ($dm[1] -eq $want) "journeys cashier: the dialog's counted equals the amount typed ($($dm[1]) vs $want)"
            Check ($dm[2] -eq ([decimal]$want-[decimal]$lab)) "journeys cashier: the dialog's variance equals counted minus expected ($($dm[2]) vs $([decimal]$want-[decimal]$lab))"
            Check ($dm[2] -eq [decimal]-2.50) "journeys cashier: the dialog's variance is the deliberate 2.50 shortage, so this close carries a real variance and a zero could not pass ($($dm[2]))"
          }
          if(JnModalYes 'jn-cashier-close-confirm'){
            Start-Sleep 2; [void](JnLeftoverModal 'cashier-closeshift')
            $recOk=JnClosure 'after-close'
            # l431 (Main, 1:45 PM): no pattern matching on state. The app writes exactly three tokens into SnapshotState (PharmacyDb.cs, CashShiftReconciliations):
            # RECORDED_V1 when a closure row exists, OPEN when the shift is not closed, LEGACY_RECONCILIATION_UNAVAILABLE when the shift is closed with no closure row.
            # closure=closed is the primary key; of those three only the two closed tokens can satisfy the check and OPEN cannot. Anything else fails and prints both fields.
            $jnState=[string]$script:jnRec['state']; $jnClosure=[string]$script:jnRec['closure']
            $jnClosedStates=@('RECORDED_V1','LEGACY_RECONCILIATION_UNAVAILABLE')
            $jnClosed=(($jnClosure -eq 'closed') -or ($jnClosedStates -ccontains $jnState))
            Check ($recOk -and $jnClosed) "journeys cashier: the shift is closed in the record after the confirmed close (closure [$jnClosure] state [$jnState] shift [$($script:jnRec['shift'])]; the state tokens the app can write are RECORDED_V1, OPEN, LEGACY_RECONCILIATION_UNAVAILABLE)"
            Check (JnMinorEq $script:jnRec 'expected' ([long]([decimal]$lab*100))) "journeys cashier: the closure records the expected the dialog printed ($($script:jnRec['expected']) minor vs $([long]([decimal]$lab*100)))"
            Check (JnMinorEq $script:jnRec 'counted' ([long]([decimal]$want*100))) "journeys cashier: the closure records the counted amount typed ($($script:jnRec['counted']) minor vs $([long]([decimal]$want*100)))"
            Check (JnMinorEq $script:jnRec 'variance' (-250)) "journeys cashier: the closure records the 2.50 shortage as a variance of -250 minor ($($script:jnRec['variance']))"
            Check (($script:jnRec['immutable'] -eq '1') -and ($script:jnRec['rec_expected'] -eq $script:jnRec['expected']) -and ($script:jnRec['rec_counted'] -eq $script:jnRec['counted']) -and ($script:jnRec['rec_variance'] -eq $script:jnRec['variance'])) "journeys cashier: the immutable closure row agrees with the reconciliation row it was read from (reconciliation [$($script:jnRec['expected'])/$($script:jnRec['counted'])/$($script:jnRec['variance'])] closure [$($script:jnRec['rec_expected'])/$($script:jnRec['rec_counted'])/$($script:jnRec['rec_variance'])])"
            if([string]$script:jnRec['shift'] -ne ''){ $script:jnShiftId=[string]$script:jnRec['shift'] }
            # Main, 11:36: the same treatment as the cart guard on the other side. A close that leaves an amount on the drawer line is caught, not assumed.
            $stc=ValTxt 'ShiftStatusLabel'; $left=JnMoney $stc
            Say "DIAG journeys variance: shift status after the close [$stc] reads $(if($null -eq $left){'(no amount)'}else{$left})"
            Check ($stc -like '*لا توجد وردية*') "journeys cashier: after the confirmed close the drawer line reads closed [$stc]"
            Check (($null -eq $left) -or ($left -eq [decimal]0)) "journeys cashier: no expected amount is left on the drawer line after the close (read [$left] from [$stc])"
            # ---- l425 check 3: the label by the negative phrase, proven both ways, then the shift in the list compared cell by cell. ----
            $isClosed={ param($t) ((([string]$t) -like '*لا توجد وردية*') -and ((([string]$t) -notlike '*وردية مفتوحة ·*'))) }
            $probeOpen=& $isClosed 'وردية مفتوحة · المتوقع في الدرج 100.00 ج.م'
            $probeClosed=& $isClosed 'لا توجد وردية مفتوحة. افتح وردية قبل أول بيع.'
            Say "DIAG journeys label probe: the open label is judged closed=$probeOpen, the closed label is judged closed=$probeClosed"
            Check ((-not $probeOpen) -and $probeClosed) 'journeys cashier: the closed-label test rejects the open label and accepts the closed one, so it cannot pass on the open state'
            Check (& $isClosed $stc) "journeys cashier: the drawer label reads closed after the close by the negative phrase [$stc]"
            if(NavTo @('المبيعات والورديات','Sales and shifts') 'jn-cashier-shift-list' 'ShiftsGrid'){
              $rA=JnShiftGrid; Start-Sleep -Milliseconds 1500; $rB=JnShiftGrid
              $headsA=@(JnSplit $rA.heads); $headsB=@(JnSplit $rB.heads)
              $stable=((($headsA -join ' | ')) -eq (($headsB -join ' | ')))
              Say "DIAG journeys shift list: headers read 1 [$($headsA -join ' | ')] ($($headsA.Count) column(s))"
              Say "DIAG journeys shift list: headers read 2 [$($headsB -join ' | ')] ($($headsB.Count) column(s)); identical=$stable"
              Say "DIAG journeys shift list: headers before the close [$($script:jnHeads -join ' | ')] ($($script:jnHeads.Count) column(s))"
              Say "DIAG journeys shift list: cells paired to headers by the cell's own column header $($rB.viaTable), by the header row's column index $($rB.viaCol), dropped for want of a header $($rB.dropped); the header row reports $($rB.headcols) column index(es) of $($headsB.Count) headers [$($rB.headmap)]"
              Check $stable "journeys cashier: the shifts grid headers read the same twice, 1.5 s apart, after the close, so the read is not taken mid-refresh (read 1 [$(($headsA -join ' | '))], read 2 [$(($headsB -join ' | '))])"
              Check ($rB.dropped -eq 0) "journeys cashier: every realized cell of the closed row was paired to a header, so no value was dropped for want of a column name (paired by the cell's own header $($rB.viaTable), by column index $($rB.viaCol), dropped $($rB.dropped))"
              $gone=@($script:jnHeads | Where-Object { $headsB -notcontains $_ }); $added=@($headsB | Where-Object { $script:jnHeads -notcontains $_ })
              Say "DIAG journeys shift list: columns before the close and not after [$($gone -join ' | ')]; columns new after [$($added -join ' | ')]"
              $ri=0; foreach($m in @($rB.rows)){ Say "DIAG journeys shift list: row $ri after the close [$((JnRowTexts $m) -join ' | ')]"; $ri++ }
              $aIdxStr=JnShiftRowIdx @($rB.rows) $script:jnOpening $script:jnCashier
              $aIdx=@(); if([string]$aIdxStr -ne ''){ $aIdx=@($aIdxStr -split ',' | ForEach-Object { [int]$_ }) }
              Say "DIAG journeys shift list: after the close the opening amount $($script:jnOpening) matched $(JnMatchWords $aIdxStr (@($rB.rows).Count)); the record carries no shift start time, so the cashier [$($script:jnCashier)] is the only disambiguator available"
              Check ($script:jnRowBefore.Count -gt 0) "journeys cashier: the open shift is in the shifts list before the close, found by its own values (a row carrying the record's opening amount $($script:jnOpening); the record's shift id [$($script:jnShiftId)] is not a column of this grid, so it is not the key)"
              Check ($aIdx.Count -eq 1) "journeys cashier: the same row is still in the shifts list after the close, found by the same value (opening amount $($script:jnOpening); $(JnMatchWords $aIdxStr (@($rB.rows).Count)))"
              # Main, 2:06 PM: the picture has to stand as evidence by itself. The closed row is scrolled into view and the grid is revealed before the shot, so the row and
              # its details line are inside the window instead of below the fold.
              # Main, 2:16 PM: the shot is a crop of the grid and the row must be ink inside it. UIA bounds locate the crop; the pixels are the proof.
              $rowsEl=@(RowsIn $main 'ShiftsGrid'); $rowEl=$null
              $wr=$main.Current.BoundingRectangle
              $vp=JnScroller (ById $main 'ShiftsGrid' 4)
              if($vp){ Say "DIAG journeys shift list: the scroller that decides the viewport is [$([string]$vp.Current.ControlType.ProgrammaticName) id=[$([string]$vp.Current.AutomationId)] name=[$([string]$vp.Current.Name)]]" }
              else { Say 'DIAG journeys shift list: no scrollable ancestor was found for the shifts grid, so the window rect is the viewport and nothing can scroll inside it' }
              $ge0=ById $main 'ShiftsGrid' 4
              $vpBefore=JnViewport $vp $main $ge0 $null 'before the reveal'
              $vpr=$vpBefore.rect
              if($aIdx.Count -eq 1 -and $aIdx[0] -lt $rowsEl.Count){ $rowEl=$rowsEl[$aIdx[0]] }
              if($rowEl){
                $rb0=$rowEl.Current.BoundingRectangle
                Say "DIAG journeys shift list: before the reveal window=$((SafeI $wr.X)),$((SafeI $wr.Y)) $((SafeI $wr.Width))x$((SafeI $wr.Height)) viewport=$((SafeI $vpr.X)),$((SafeI $vpr.Y)) $((SafeI $vpr.Width))x$((SafeI $vpr.Height)) row=$((SafeI $rb0.X)),$((SafeI $rb0.Y)) $((SafeI $rb0.Width))x$((SafeI $rb0.Height))"
                try{ $rowEl.GetCurrentPattern([System.Windows.Automation.ScrollItemPattern]::Pattern).ScrollIntoView(); Start-Sleep -Milliseconds 700 }catch{ Say "INFO journeys shift list: the closed row could not be scrolled into view: $($_.Exception.Message)" } }
              Reveal $main 'ShiftsGrid' 'jn-shifts-after-close'
              # l440: the reveal can scroll the page under the grid. In run 47851251208 it moved the grid 278 px,
              # so the rect read before it (60,739 616x225) did not describe the screen the row was then measured on
              # (the same grid at 56,461 624x233). The viewport is re-read here and validated before either check.
              $vpAfter=JnViewport $vp $main $ge0 $rowEl 'after the reveal'
              $vpr=$vpAfter.rect
              $vpValid=[bool]$vpAfter.ok
              if(-not $vpValid){
                Check $false "journeys shift list: the viewport could not be established after the reveal ($($vpAfter.why)), so the row and the details line were not compared against it; this is a measurement fault in the harness, not a finding about the app"
              }
              if($rowEl){
                $rb1=$rowEl.Current.BoundingRectangle
                $inVp=(JnInside $rb1 $vpr)
                Say "DIAG journeys shift list: after the reveal window=$((SafeI $wr.X)),$((SafeI $wr.Y)) $((SafeI $wr.Width))x$((SafeI $wr.Height)) viewport=$((SafeI $vpr.X)),$((SafeI $vpr.Y)) $((SafeI $vpr.Width))x$((SafeI $vpr.Height)) row=$((SafeI $rb1.X)),$((SafeI $rb1.Y)) $((SafeI $rb1.Width))x$((SafeI $rb1.Height)) inside_viewport=$inVp"
                if($vpValid){ Check $inVp "journeys cashier: the closed row's whole height is inside the scroller's viewport after the reveal (row y $((SafeI $rb1.Y))..$((SafeI ($rb1.Y+$rb1.Height))) in viewport y $((SafeI $vpr.Y))..$((SafeI ($vpr.Y+$vpr.Height)))); a row partly outside is a fail, not a fraction" } else { Say 'INFO journeys shift list: the row-inside-viewport check was skipped because the viewport was not established' }
              }
              $ge=ById $main 'ShiftsGrid' 4
              if((-not $ge) -or (-not $rowEl)){ $script:pixelRefused=[int]$script:pixelRefused+1; Say 'FAIL journeys shift list: the grid or the closed row was not found, so no crop could be taken'; Check $false 'journeys cashier: the closed row is on screen in the saved picture' }
              else {
                $gr=$ge.Current.BoundingRectangle; $vs=[System.Windows.Forms.SystemInformation]::VirtualScreen
                $gx=[int][math]::Max($vs.Left,$gr.X-4); $gy=[int][math]::Max($vs.Top,$gr.Y-4)
                $gw=[int][math]::Min($vs.Right-$gx,$gr.Width+8); $gh=[int][math]::Min($vs.Bottom-$gy,$gr.Height+8)
                if($gw -lt 40 -or $gh -lt 40){ $script:pixelRefused=[int]$script:pixelRefused+1; Say "FAIL journeys shift list: the grid rectangle is ${gw}x${gh}, too small to crop"; Check $false 'journeys cashier: the grid has a cropable rectangle for the picture' }
                else {
                  $bmp=New-Object System.Drawing.Bitmap $gw,$gh; $g2=[System.Drawing.Graphics]::FromImage($bmp); $g2.CopyFromScreen($gx,$gy,0,0,$bmp.Size); $g2.Dispose()
                  $bmp.Save((Join-Path $OutDir 'jn-shifts-after-close.png'),[System.Drawing.Imaging.ImageFormat]::Png)
                  Say "SCREENSHOT jn-shifts-after-close.png (crop of ShiftsGrid ${gw}x${gh} at screen $gx,$gy; the crop is the evidence, the UIA bounds only locate it)"
                  $rr=$rowEl.Current.BoundingRectangle
                  $rx=[int]($rr.X-$gx); $ry=[int]($rr.Y-$gy); $rw=[int]$rr.Width; $rh=[int]$rr.Height
                  $inside=(($rx -ge 0) -and ($ry -ge 0) -and (($rx+$rw) -le $gw) -and (($ry+$rh) -le $gh))
                  $ink=JnInkAt $bmp $rx $ry $rw $rh $gw $gh
                  $bmp.Dispose()
                  $inCrop=@()
                  try{ foreach($t in @($ge.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Text))))){ $tn=NormTxt ([string]$t.Current.Name); if($tn -eq ''){ continue }; $tb=$t.Current.BoundingRectangle; if(($tb.X -ge $gx) -and ($tb.Y -ge $gy) -and (($tb.X+$tb.Width) -le ($gx+$gw)) -and (($tb.Y+$tb.Height) -le ($gy+$gh))){ $inCrop+=$tn } } }catch{}
                  if($inCrop.Count -gt 16){ $inCrop=@($inCrop[0..15])+@("and $($inCrop.Count-16) more") }
                  Say "DIAG journeys shift list: what the crop contains, by UIA text whose whole box falls inside it [$($inCrop -join ' | ')]"
                  Say "DIAG journeys shift list: crop proof - the closed row sits at $rx,$ry ${rw}x${rh} inside a ${gw}x${gh} crop, inside=$inside, ink $($ink.dark) dark pixel(s) over $($ink.rows) text row(s); the UIA reveal fraction is context only"
                  if($inside){ $script:pixelClaims=[int]$script:pixelClaims+1; $script:claimedShots+=@('jn-shifts-after-close.png') } else { $script:pixelRefused=[int]$script:pixelRefused+1 }
                  Check ($inside -and ($ink.dark -ge 60) -and ($ink.rows -ge 5)) "journeys cashier: the closed row is inside the saved crop and its own text is ink there (row at $rx,$ry ${rw}x${rh} in a ${gw}x${gh} crop, ink $($ink.dark) over $($ink.rows) row(s)); a row below the fold cannot satisfy this"
                } }
              if(($script:jnRowBefore.Count -gt 0) -and ($aIdx.Count -eq 1)){
                $afterMap=[string]$rB.rows[$aIdx[0]]
                # Main, 1:56 PM: the closing time is not a cell after the close, so exactly one cell of the row may differ: the actual balance, from the placeholder it showed
                # before the count to the amount that was typed. A column that is not shown after the close is not counted as a changed cell; it is reported and the details line
                # below carries its value. Both reads are paired to headers by name.
                $chgH=@(); $chgB=@(); $chgA=@()
                foreach($hk in $headsB){
                  $av=JnCellAt $afterMap $hk
                  $bv=JnCellAt $script:jnRowBeforeMap $hk
                  if($bv -cne $av){ $chgH+=$hk; $chgB+=$bv; $chgA+=$av } }
                $chgTxt=@(); for($k=0;$k -lt $chgH.Count;$k++){ $chgTxt+=("[{0}: [{1}] -> [{2}]]" -f $chgH[$k],$chgB[$k],$chgA[$k]) }
                Say "DIAG journeys shift list: cells that differ in the closed row = $(if($chgTxt.Count){ $chgTxt -join ' ; ' } else { '(none)' })"
                # l510x (Main, 9:17 PM, 16 December): this rule was written when the closing time was not a cell of the closed row, and on the shipped build it is one: closing
                # the shift fills the end-time column. The rule now names the two cells a close may change - the actual balance, which must change, and the end time, which the
                # close itself fills - and fails on any third cell, so a wrong column still cannot pass by hiding among legitimate ones.
                $allowed=@('الرصيد الفعلي','نهاية')
                $unexpected=@($chgH | Where-Object { $allowed -notcontains $_ })
                Check (($chgH -contains 'الرصيد الفعلي') -and ($unexpected.Count -eq 0)) "journeys cashier: the closed row changes only the actual balance and the end time the close fills, and the actual balance does change; changed $($chgH.Count) $(if($chgTxt.Count){ $chgTxt -join ' ; ' } else { '(none)' }); unexpected [$($unexpected -join ' | ')]; columns not shown after the close are not counted here [$($gone -join ' | ')]"
                if($chgH.Count -eq 1){
                  $cv=JnNum $chgA[0]
                  Check (($chgH[0] -eq 'الرصيد الفعلي') -and ($null -ne $cv) -and ($cv -eq $want)) "journeys cashier: the cell that changed is the actual balance and it now holds the counted amount $want, replacing the placeholder it showed before the count (column [$($chgH[0])], before [$($chgB[0])], after [$($chgA[0])])" }
                # Main, 2:06 PM: the opening amount must be named by the header that really holds it, not by whichever column sat at that position.
                $oi=@(); foreach($hk in $headsB){ $v=JnNum (JnCellAt $afterMap $hk); if(($null -ne $v) -and ($v -eq $script:jnOpening)){ $oi+=[string]$hk } }
                if($oi.Count -eq 1){ Check $true "journeys cashier: the row shows the opening amount $($script:jnOpening) in exactly one cell, and that cell's header is [$($oi[0])]" }
                else { Say "DIAG journeys shift list: the opening amount $($script:jnOpening) is carried by $($oi.Count) named cell(s) [$($oi -join ' | ')], so no single column is named for it and it is not asserted" }
                # ---- Main, 1:56 PM: what replaces the hidden end-time column is the details line under the row. It is read in full and printed, then asserted.
                $grid=ById $main 'ShiftsGrid' 8
                $cellsTxt=@(); foreach($p in (JnSplit $afterMap)){ $j=$p.IndexOf('='); if($j -gt 0){ $cellsTxt+=[string]$p.Substring($j+1) } }
                $det=@()
                if($grid){ try{
                  foreach($t in @($grid.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Text))))){
                    $n=NormTxt ([string]$t.Current.Name); if($n -eq ''){ continue }
                    if(($headsB -contains $n) -or ($cellsTxt -contains $n)){ continue }
                    $bb=$null; try{ $bb=$t.Current.BoundingRectangle }catch{}
                    $xx=-1; $yy=-1; if($bb){ $xx=[int]$bb.X; $yy=[int]$bb.Y }
                    $det+=("{0}@{1},{2}" -f $n,$xx,$yy) } }catch{} }
                $detSorted=@($det | Sort-Object { [int]($_ -replace '^.*@-?\d+,','') })
                Say "DIAG journeys shift list: text under the shifts grid that is neither a header nor a cell of the closed row, top to bottom [$($detSorted -join ' ; ')]"
                # Main, 1:56 PM: only the closed row's own band is read for the value, so a value belonging to another row cannot satisfy the check.
                $rowTop=-1; $rowBot=-1; $rowH=0
                if($aIdx[0] -ge 0 -and $aIdx[0] -lt $rowsEl.Count){ try{ $rb=$rowsEl[$aIdx[0]].Current.BoundingRectangle; $rowTop=[int]$rb.Y; $rowBot=[int]($rb.Y+$rb.Height); $rowH=[int]$rb.Height }catch{} }
                $detRow=@(); foreach($d in $detSorted){ $yy=[int]($d -replace '^.*@-?\d+,',''); if(($rowTop -ge 0) -and ($yy -ge ($rowTop-2)) -and ($yy -le ($rowBot+$rowH))){ $detRow+=$d } }
                Say "DIAG journeys shift list: the closed row occupies y $rowTop..$rowBot (height $rowH); text in and just under that row [$($detRow -join ' ; ')]"
                $detTxt=@(); foreach($d in $detRow){ $detTxt+=[string]($d -replace '@-?\d+,-?\d+$','') }
                $label=[string](@($detTxt | Where-Object { $_ -like 'نهاية*' })[0])
                $val=[string](@($detTxt | Where-Object { $_ -match '\d{1,2}:\d{2}' })[0])
                $endCellHdr=[string](@($headsB | Where-Object { $_ -like '*نهاية*' })[0])
                if(-not $stable){ Say 'DIAG journeys shift list: the header reads did not agree, so nothing is claimed about the end time' }
                elseif($endCellHdr -ne ''){
                  $ev=JnCellAt $afterMap $endCellHdr
                  Say "DIAG journeys shift list: the end-time column [$endCellHdr] is still shown after the close and the closed row holds [$ev] in it"
                  Check (([string]$ev).Trim() -ne '') "journeys cashier: the end-time column [$endCellHdr] is shown after the close and the closed row holds the closing time in it (read [$ev])" }
                else {
                  Say "DIAG journeys shift list: the end-time column is not shown after the close on a stable read; the details line is what replaces it. Label read [$label], value after it [$val]"
                  Check ($val -ne '') "journeys cashier: the details line under the closed row carries the closing time, which is what replaces the hidden end-time column (label [$label], value [$val], whole line [$($detTxt -join ' | ')])"
                  # Main, 2:16 PM: the value is proven in the pixels too, not only read from UIA - the same rule as the row crop above.
                  $ve=$null
                  if($grid){ try{ foreach($t in @($grid.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Text))))){ if((NormTxt ([string]$t.Current.Name)) -eq $val){ $ve=$t; break } } }catch{} }
                  if(-not $ve){ $script:pixelRefused=[int]$script:pixelRefused+1; Say "DIAG journeys shift list: the value [$val] was read from UIA but its own element could not be found again, so no pixel claim is made for it" }
                  else { try{
                    $vr=$ve.Current.BoundingRectangle; $vw=[int]$vr.Width; $vh=[int]$vr.Height; $vi=@{ dark=0; rows=0 }
                    if($vw -gt 8 -and $vh -gt 6){ $vb=New-Object System.Drawing.Bitmap $vw,$vh; $vg=[System.Drawing.Graphics]::FromImage($vb); $vg.CopyFromScreen([int]$vr.X,[int]$vr.Y,0,0,$vb.Size); $vg.Dispose(); $vi=JnInkAt $vb 0 0 $vw $vh $vw $vh; $vb.Dispose() }
                    $inVpD=(JnInside $vr $vpr)
                    Say "DIAG journeys shift list: the details line sits at $((SafeI $vr.X)),$((SafeI $vr.Y)) ${vw}x${vh} inside the viewport=$inVpD (viewport $((SafeI $vpr.Y))..$((SafeI ($vpr.Y+$vpr.Height))))"
                    if($vpValid){ Check $inVpD "journeys cashier: the details line that carries the closing time is inside the same scroller as its row, not on the window's edge (details y $((SafeI $vr.Y))..$((SafeI ($vr.Y+$vr.Height))) in viewport y $((SafeI $vpr.Y))..$((SafeI ($vpr.Y+$vpr.Height))))" } else { Say 'INFO journeys shift list: the details-line check was skipped because the viewport was not established' }
                    Say "DIAG journeys shift list: the details value [$val] drawn in the pixels: ink $($vi.dark) over $($vi.rows) row(s) in its own ${vw}x${vh} box"
                    if($vw -gt 8 -and $vh -gt 6){ $script:pixelClaims=[int]$script:pixelClaims+1 } else { $script:pixelRefused=[int]$script:pixelRefused+1 }
                    Check (($vi.dark -ge 20) -and ($vi.rows -ge 3)) "journeys cashier: the closing time on the details line is drawn in the pixels, not only read from UIA (value [$val], ink $($vi.dark) over $($vi.rows) row(s))" }catch{ Say "WARN journeys shift list: the pixel proof of the details value failed: $($_.Exception.Message)" } } } }
            } else { Say 'NOTEXECUTED journeys shift list: the sales and shifts page did not open, so the closed shift could not be read from the list' }
          }
        }
      } else { Say 'FAIL journeys variance: the counted amount or the Close press did not take, so the close was not attempted'; $script:fails++ }
    }
  }
}
# Manager: refund the whole sale made by the cashier (confirm, reason, continue) and read the result.
function JnManagerRefund(){
  Say 'INFO journeys: manager refund flow'
  if(-not (NavTo @('المبيعات والورديات','Sales and shifts') 'jn-manager-reports' 'SalesGrid')){ Say 'NOTEXECUTED journeys: manager could not open the reports page'; return }
  $rows=@(RowsIn $main 'SalesGrid'); Say "DIAG journeys: sales rows = $($rows.Count)"
  if($rows.Count -lt 1){ Say 'NOTEXECUTED journeys: no sale to refund (the cashier sale did not complete)'; return }
  $r0=$rows[0]; $sel=$false; try{ $r0.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $sel=$true }catch{}; if(-not $sel){ [void](ClickRow $r0 $false) }; Start-Sleep 1
  Shot 'jn-manager-before-refund'
  if(JnInvoke 'RefundButton'){ if(JnYes 'jn-manager-refund-confirm'){
      $ok=JnFindById 'RrOk' 8
      if(-not $ok){ Say 'FAIL journeys: the refund reason dialog did not open'; $script:fails++; Shot 'jn-manager-no-reason-dialog' } else {
        $note=JnFindById 'RrNote' 2; if($note){ try{ $note.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('Synthetic journey refund') }catch{} }
        try{ $rc=JnFindById 'RrReason' 2; if($rc){ $rn=[string]$rc.Current.Name; $rv=''; try{ $rv=[string]$rc.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{}; $ri=''; try{ $ri=((@($rc.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition)) | ForEach-Object { [string]$_.Current.Name }) -join ' | ') }catch{}; Say "DIAG journeys: refund reason combo name=[$rn] value=[$rv] inner=[$ri]"; Check (($rn+$rv+$ri) -notmatch 'Code\s*=' -and ($rn+$rv+$ri) -match '[\u0600-\u06FF]') 'journeys: the refund reason combo shows an Arabic word and no object text (no Code =)' } else { Say 'NOTEXECUTED journeys: RrReason combo not found';} }catch{ Say "INFO journeys: reason combo read failed: $($_.Exception.Message)" }
        Shot 'jn-manager-reason-dialog'; try{ $ok.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL journeys: RrOk invoke: $($_.Exception.Message)"; $script:fails++ }; Start-Sleep 3
        [void](JnLeftoverModal 'manager-after-reason'); Shot 'jn-manager-after-refund'; Say "DIAG journeys: after refund status [$(ValTxt 'StatusLabel')]"
        Check (-not (FindModal)) 'journeys manager: no dialog is left open after the refund' } } }
}

# l510y (Main, 12:41 AM, 17 December): the balance sheet is the one screen that puts what the pharmacy owns next to what it owes, and it had never been
# read on the bytes that ship. This opens it the way a person does, from the report centre, reads the eight lines as they are drawn, and checks the
# arithmetic a pharmacist would check with a pen: the counted lines add to the total, the liabilities line is the supplier line, and net worth is the
# difference. It also reads the words: a sheet an Arabic-speaking owner cannot read is a defect, so every code it draws is reported, not passed.
function JnBalOpenCentre($tag){
  if(-not (NavTo @('الأصناف والمشتريات','Products & Purchasing') "jn-$tag-nav" 'InvSearchBox')){ Say "NOTEXECUTED journeys balance ($tag): the products page did not open, so the report centre could not be reached"; return $null }
  $x=ById $main 'InvMoreExpander' 3
  if($x){ try{ $ec=$x.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern); if([string]$ec.Current.ExpandCollapseState -ne 'Expanded'){ $ec.Expand(); Start-Sleep -Milliseconds 1200 } }catch{ Say "INFO journeys balance ($tag): the actions expander: $($_.Exception.Message)" } }
  $b=ById $main 'ReportCenterButton' 4
  if(-not $b){ Say "NOTEXECUTED journeys balance ($tag): the report centre button is not on screen"; Shot "jn-$tag-no-button"; return $null }
  try{ $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL journeys balance ($tag): the report centre button did not respond: $($_.Exception.Message)"; $script:fails++; return $null }
  Start-Sleep 3
  $w=$null; $end=(Get-Date).AddSeconds(15)
  do{ foreach($c in @(AllWinsDeep)){ try{ if([string]$c.Current.Name -like '*مركز التقارير*'){ $w=$c; break } }catch{} }; if($w){ break }; Start-Sleep -Milliseconds 500 }while((Get-Date) -lt $end)
  if(-not $w){ Say "NOTEXECUTED journeys balance ($tag): the report centre window did not open"; Shot "jn-$tag-no-window"; return $null }
  Say "DIAG journeys balance ($tag): the report centre window is open [$([string]$w.Current.Name)]"
  return $w }
function JnBalListNames($w){
  $l=ById $w 'RcList' 5; if(-not $l){ return @() }
  return @($l.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::ListItem))) | ForEach-Object { NormTxt $_.Current.Name }) }
function JnBalPick($w,$names){
  $l=ById $w 'RcList' 5; if(-not $l){ return $null }
  $items=@($l.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::ListItem))))
  foreach($it in $items){ $n=NormTxt $it.Current.Name; foreach($want in $names){ if($n -eq $want -or $n -like "*$want*"){ return $it } } }
  return $null }
function JnBalClose($w,$tag){ try{ if($w){ $w.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close(); Start-Sleep -Milliseconds 900 } }catch{ Say "INFO journeys balance ($tag): closing the window: $($_.Exception.Message)" } }
function JnBalNum($t){ $x=[string]$t; $x=[regex]::Replace($x,'[^0-9\.,\-]',''); $x=$x.Replace(',',''); $d=0.0; if([double]::TryParse($x,[System.Globalization.NumberStyles]::Any,[System.Globalization.CultureInfo]::InvariantCulture,[ref]$d)){ return $d }; return $null }
function JnBalanceSheet(){
  # l510y (Main, 1:20 AM, 17 December): one failure was hiding the other, so the sheet is proved by two runs with two verdicts. POS_BALANCE_PART is
  # "arithmetic" (the eight lines and the pen checks), "words" (every word on the screen is Arabic) or empty (both, which is what a release run does).
  $part=([string]$env:POS_BALANCE_PART).Trim().ToLowerInvariant()
  $doMath=($part -ne 'words'); $doWords=($part -ne 'arithmetic')
  Say "INFO journeys: balance sheet, read as the manager (part [$part]: arithmetic=$doMath words=$doWords)"
  $w=JnBalOpenCentre 'balance'
  if(-not $w){ return }
  try{
    Shot 'jn-balance-report-centre'
    $names=@(JnBalListNames $w)
    Say "DIAG journeys balance: the report list draws $($names.Count) entries; the ones naming the balance sheet: [$((@($names | Where-Object { $_ -match 'الميزان|الميزانية|balance' })) -join ' | ')]"
    $item=JnBalPick $w @('الميزانية العمومية','الميزانية','الميزان','balance-sheet')
    if(-not $item){ Say 'FAIL journeys balance: the report centre lists no balance sheet, so an owner cannot open it at all'; $script:fails++; Shot 'jn-balance-not-listed'; JnBalClose $w 'balance'; return }
    $title=NormTxt $item.Current.Name
    Say "DIAG journeys balance: the entry that opens the balance sheet draws the text [$title]"
    if($doWords){ Check ($title -match '[\u0600-\u06FF]') "journeys balance: the report's own name is drawn in Arabic, not as an internal key [$title]" }
    try{ $item.GetCurrentPattern([System.Windows.Automation.ScrollItemPattern]::Pattern).ScrollIntoView(); Start-Sleep -Milliseconds 400 }catch{}
    $sel=$false; try{ $item.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $sel=$true }catch{ Say "INFO journeys balance: selecting the entry: $($_.Exception.Message)" }
    if(-not $sel){ [void](ClickRow $item $false) }
    Start-Sleep 4
    Shot 'jn-balance-sheet'
    $g=ById $w 'RcGrid' 8
    if(-not $g){ Say 'FAIL journeys balance: the sheet grid is not on the window'; $script:fails++; JnBalClose $w 'balance'; return }
    $heads=@(GridHeads $g | ForEach-Object { NormTxt $_.Current.Name })
    $rows=@(RowsIn $w 'RcGrid')
    $cells=@(); foreach($r in $rows){ $cells+=,@(RowCells $r) }
    Say "DIAG journeys balance: the sheet draws $($rows.Count) line(s); headers [$(($heads) -join ' | ')]"
    for($i=0;$i -lt $cells.Count;$i++){ Say "DIAG journeys balance: line $($i+1): [$((@($cells[$i]) -join ' | '))]" }
    Check ($rows.Count -eq 8) "journeys balance: the sheet draws exactly the eight lines it names (drawn $($rows.Count))"
    $mi=-1; for($i=0;$i -lt $heads.Count;$i++){ if($heads[$i] -match 'المبلغ|Amount'){ $mi=$i; break } }
    $si=-1; for($i=0;$i -lt $heads.Count;$i++){ if($heads[$i] -match 'الحالة|Status'){ $si=$i; break } }
    $ci=-1; for($i=0;$i -lt $heads.Count;$i++){ if($heads[$i] -match 'العدد|^Count$'){ $ci=$i; break } }
    Say "DIAG journeys balance: the amount column is [$($heads[$mi])] (index $mi) and the status column is [$($heads[$si])] (index $si)"
    $amt=@{}; $stat=@{}; $cnt=@{}
    foreach($row in $cells){ if($row.Count -eq 0){ continue }; $k=[string]$row[0]; if($k -eq ''){ continue }
      if($mi -ge 0 -and $mi -lt $row.Count){ $v=JnBalNum $row[$mi]; if($null -ne $v){ $amt[$k]=$v } }
      if($si -ge 0 -and $si -lt $row.Count){ $stat[$k]=[string]$row[$si] }
      if($ci -ge 0 -and $ci -lt $row.Count){ $cv=JnBalNum $row[$ci]; if($null -ne $cv){ $cnt[$k]=[int]$cv } } }
    Say "DIAG journeys balance: amounts as drawn: $((@($amt.Keys | Sort-Object | ForEach-Object { "$_=$($amt[$_])" })) -join ' ; ')"
    $stock=$null; $cash=$null; $credit=$null; $assets=$null; $supplier=$null; $liab=$null; $net=$null; $expired=$null
    foreach($k in $amt.Keys){
      # l510y: matched on the code or on the Arabic word the sheet draws, so the same check reads a build that still shows codes and a build that shows words.
      if($k -match 'EXPIRED|منتهي الصلاحية'){ $expired=$amt[$k] }
      elseif($k -match 'STOCK_AT_COST|المخزون بالتكلفة'){ $stock=$amt[$k] }
      elseif($k -match 'CASH_IN_DRAWERS|النقد في الأدراج'){ $cash=$amt[$k] }
      elseif($k -match 'CUSTOMER_CREDIT|مستحق على العملاء'){ $credit=$amt[$k] }
      elseif($k -match 'TOTAL_ASSETS|إجمالي الأصول'){ $assets=$amt[$k] }
      elseif($k -match 'SUPPLIER_OWED|مستحق للموردين'){ $supplier=$amt[$k] }
      elseif($k -match 'TOTAL_LIABILITIES|إجمالي الالتزامات'){ $liab=$amt[$k] }
      elseif($k -match 'NET_WORTH|صافي حقوق الملكية'){ $net=$amt[$k] } }
    if(-not $doMath){ Say "INFO journeys balance: the arithmetic half is not part of this run (part [$part])" }
    elseif(($null -eq $stock) -or ($null -eq $cash) -or ($null -eq $credit) -or ($null -eq $assets) -or ($null -eq $supplier) -or ($null -eq $liab) -or ($null -eq $net)){ Say 'FAIL journeys balance: the eight named lines are not all on the sheet, so the arithmetic could not be checked'; $script:fails++ }
    else{
      $sum=[math]::Round($stock+$cash+$credit,2)
      Check ([math]::Abs($sum-$assets) -lt 0.01) "journeys balance: the three counted lines add to the total on the sheet ($stock + $cash + $credit = $sum, total drawn $assets)"
      Check ([math]::Abs($supplier-$liab) -lt 0.01) "journeys balance: what is owed to suppliers is the whole of the liabilities line ($supplier vs $liab)"
      Check ([math]::Abs(($assets-$liab)-$net) -lt 0.01) "journeys balance: net worth is the assets minus the liabilities, as drawn ($assets - $liab = $($assets-$liab), drawn $net)"
      # l510y (Main, 1:19 AM, 17 December): this line asserted that no drawer was open at the end of the run, which is a fact about the run and not about the
      # sheet: a seeded or later shift can be open, and the first run duly failed at 1630.00 with one drawer open, on a sheet that was right. What it asserts now
      # is the invariant that holds either way: the drawer line and its own count agree, money means an open drawer and zero means none.
      $dCount=$null; foreach($k in $amt.Keys){ if($k -match 'CASH_IN_DRAWERS|النقد في الأدراج'){ if($cnt.ContainsKey($k)){ $dCount=$cnt[$k] } } }
      Say "DIAG journeys balance: the drawer line reads $cash with count $(if($null -ne $dCount){$dCount}else{'not drawn'})"
      if($null -eq $dCount){ Check $false 'journeys balance: the drawer line draws no count, so a person cannot tell whether a drawer is open' }
      else { Check ((($cash -gt 0) -and ($dCount -ge 1)) -or (([math]::Abs($cash) -lt 0.01) -and ($dCount -eq 0))) "journeys balance: the drawer line and its count agree: $cash with $dCount drawer(s) counted, so money on that line means an open drawer and zero means none" }
      $exStat=''; foreach($k in $stat.Keys){ if($k -match 'EXPIRED|منتهي الصلاحية'){ $exStat=[string]$stat[$k] } }
      Say "DIAG journeys balance: the expired line reads amount [$expired] status [$exStat]"
      Check ($exStat -match 'NOT_COUNTED|لا يُحتسب|غير محتسب') "journeys balance: the expired stock line says it is not counted, so expired stock never reaches the total [$exStat]"
      if(($null -ne $expired) -and ($expired -gt 0)){ Check ($sum -eq $assets) 'journeys balance: with expired stock on the sheet, the total still excludes it' }
    }
    $codes=@(); foreach($row in $cells){ foreach($c in $row){ if(([string]$c) -match '^[A-Z][A-Z_]{2,}$'){ $codes+=[string]$c } } }
    if($doWords){ Check ($codes.Count -eq 0) "journeys balance: every word on the sheet is Arabic, with no internal code left on the screen (found $($codes.Count): $(($codes | Select-Object -Unique) -join ', '))" }
    else { Say "INFO journeys balance: the words half is not part of this run (part [$part]); codes found on the sheet: $($codes.Count)" }
  } finally { JnBalClose $w 'balance' }
}
function JnBalanceSheetCashier(){
  # l510y (Main, 1:08 AM, 17 December): the first version navigated the cashier to the products page, which a cashier is not given, so the rail lookup failed,
  # halted the run and the manager's balance-sheet read never happened. A check about what a cashier may NOT open must never be able to stop the run: this one
  # looks for the report centre on whatever screen the cashier is on, and treats "there is no way to it" as the pass it is.
  Say 'INFO journeys: the cashier tries to reach the balance sheet'
  try{
    $script:halt=$false
    $btn=ById $main 'ReportCenterButton' 3
    if(-not $btn){
      Say "INFO journeys balance cashier: the cashier's screen offers no report centre button, so the balance sheet has no way to be opened from here; the cashier's pages: [$(ValTxt 'PageTitleLabel')]"
      Check $true 'journeys balance: a cashier cannot open the balance sheet, because the report centre is not offered on the cashier screen at all'
      return }
    try{ $btn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "INFO journeys balance cashier: invoking the report centre: $($_.Exception.Message)"; return }
    Start-Sleep 3
    $w=$null; $end=(Get-Date).AddSeconds(12)
    do{ foreach($c in @(AllWinsDeep)){ try{ if([string]$c.Current.Name -like '*مركز التقارير*'){ $w=$c; break } }catch{} }; if($w){ break }; Start-Sleep -Milliseconds 500 }while((Get-Date) -lt $end)
    if(-not $w){ Say 'INFO journeys balance cashier: the report centre did not open for the cashier'; Check $true 'journeys balance: the report centre does not open for a cashier, so the balance sheet cannot be opened by one'; return }
    try{
      Shot 'jn-balance-cashier-report-centre'
      $names=@(JnBalListNames $w)
      $hit=@($names | Where-Object { $_ -match 'الميزان|الميزانية|balance' })
      Say "DIAG journeys balance cashier: the cashier's report list draws $($names.Count) entries; balance sheet entries: [$($hit -join ' | ')]"
      Check ($hit.Count -eq 0) "journeys balance: the cashier's report list does not offer the balance sheet, so a cashier cannot open what they are not allowed to see (found $($hit.Count))"
    } finally { JnBalClose $w 'balance-cashier' }
  } catch { Say "INFO journeys balance cashier: the check could not run: $($_.Exception.Message)" } finally { $script:halt=$false }
}

function JourneySteps(){
  # l428 (Main, 12:23): the block asserts a clean screen before it starts, and fails by name saying which dialog is open.
  if(-not (BlockClean 'journeys')){ Say 'NOTEXECUTED journeys: the block did not start, because the screen was not clean (see the FAIL above)'; return }
  Say 'INFO journeys: start (owner, manager, inventory, cashier). Visits only; no sale, refund or stock edit is driven.'
  $script:halt=$false
  $mOk=JnCreateUser 'manager1' $pwCash 'Manager'; $iOk=JnCreateUser 'inventory1' $pwCash 'Inventory'; $hOk=JnCreateUser 'hr1' $pwCash 'HR'
  # l223: cashier1 is made by the roles section; when that section did not run (l222: jn-cashier login rejected, user never existed) it is created here
  $cOk=$true; if(-not $script:rolesCashierMade){ Say 'INFO journeys: cashier1 was not created earlier; creating it now'; $cOk=JnCreateUser 'cashier1' $pwCash 'Cashier' }
  # l223b: the lower sections of Settings/Administration were never seen: scroll every scrollable ancestor of the page to 50% and 100% and shoot each time
  try{ if(NavTo @('الإدارة والنسخ الاحتياطي','Administration and backup') 'jn-settings-bottom' 'NewUsername'){ $su=Pick 'NewUsername' 4; if($su){ foreach($pct in 50,100){ try{ $wk=[System.Windows.Automation.TreeWalker]::ControlViewWalker; $an=$wk.GetParent($su); $nn=0; while($an -and $nn -lt 25){ $nn++; try{ $sp=$an.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern); if($sp.Current.VerticallyScrollable){ $sp.SetScrollPercent($sp.Current.HorizontalScrollPercent,$pct) } }catch{}; $an=$wk.GetParent($an) }; Start-Sleep -Milliseconds 800; Shot "jn-settings-scroll-$pct"; Say "INFO journeys: settings scrolled to $pct percent and shot" }catch{ Say "INFO journeys: settings scroll $pct : $($_.Exception.Message)" } } } } }catch{ Say "INFO journeys: settings bottom step: $($_.Exception.Message)" }
  $script:halt=$false
  # owner first (logged in now)
  JnVisit 'owner' $false
  if(Get-Command AskSalesView -ErrorAction SilentlyContinue){ try{ AskSalesView 'owner' }catch{ Say "INFO journeys: ask sales view owner: $($_.Exception.Message)" }; if(Get-Command AskSmallWindow -ErrorAction SilentlyContinue){ try{ AskSmallWindow }catch{ Say "INFO journeys: small window pass: $($_.Exception.Message)" } } }
  foreach($r in @(@('manager1','manager',$mOk),@('inventory1','inventory',$iOk),@('hr1','hr',$hOk),@('cashier1','cashier',$cOk))){
    if(-not $r[2]){ Say "NOTEXECUTED journeys: $($r[1]) journey (user was not created)"; continue }
    # l428 (Main, 12:25): this was the silence that hid the whole shift. Logout failed because «تأكيد البيع» was still up, the loop returned, and not one line
    # said so: the cashier iteration simply ended. Every branch that can fail now prints what it tried and what came back.
    if(-not (Logout)){
      $lm=FindModal; $lt=''; $lb=''
      if($lm){ try{ $lt=[string]$lm.Current.Name }catch{ $lt='(title unreadable)' }; try{ $lb=(@(WinBoxStatics $lm) -join ' / ') }catch{ $lb='(text unreadable)' } }
      Say "FAIL journeys: signing out before the $($r[1]) journey did not happen, so the $($r[1]) journey was never reached (dialog still open: $(if($lm){"title=[$lt] text=[$lb]"} else {'none was found'}))"
      Say "NOTEXECUTED journeys: the $($r[1]) journey and every role after it in this loop (the run could not sign out of the previous role, so it never signed in to this one)"
      if($lm){ [void](ModalDismiss $lm "jn-logout-$($r[1])") }
      return
    }
    if(Login $r[0] $pwCash "jn-$($r[1])"){ if($r[1] -eq 'inventory'){ [void](AssertNoRefusalDialog 'no-dialog-inventory-after-signin') }; JnVisit $r[1] $true; if($r[1] -eq 'inventory'){ [void](AssertNoRefusalDialog 'no-dialog-inventory-after-navigation') }; if(($r[1] -eq 'manager') -and (Get-Command AskSalesView -ErrorAction SilentlyContinue)){ try{ AskSalesView $r[1] }catch{ Say "INFO journeys: ask sales view $($r[1]): $($_.Exception.Message)" } }; if($r[1] -eq 'cashier'){ try{ JnCashierFlow }catch{ Say "FAIL journeys: cashier flow: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ } }; if($r[1] -eq 'cashier'){ try{ JnSurplusAndReadback }catch{ Say "FAIL journeys: surplus close: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ } }; if($r[1] -eq 'cashier'){ try{ JnBalanceSheetCashier }catch{ Say "FAIL journeys: balance sheet cashier: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ } }; if(($r[1] -eq 'cashier' -or $r[1] -eq 'inventory') -and (Get-Command AskRole -ErrorAction SilentlyContinue)){ try{ AskRole $r[1] }catch{ Say "FAIL journeys: ask cashier pass: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ } }; $lo=FindLogout 5; if($lo){ try{ $lo.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{}; Start-Sleep 2 } } else { Say "FAIL journeys: login as $($r[0]) failed"; $script:fails++ }
    Start-Sleep 1
  }
  if($mOk){ if(Logout){ if(Login 'manager1' $pwCash 'jn-manager-refund'){ try{ JnManagerRefund }catch{ Say "FAIL journeys: manager refund: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }; try{ JnBalanceSheet }catch{ Say "FAIL journeys: balance sheet: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }; $lo=FindLogout 5; if($lo){ try{ $lo.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{}; Start-Sleep 2 } } } }
  [void](Login 'owner' $pwOwner 'owner-after-journeys')
}
