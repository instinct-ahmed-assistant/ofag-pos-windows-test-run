# l451 forced failures (Main, 5:12 AM; approved 5:12 AM as scoped). One L451CASE line per case and one
# L451RESULT line at the end carry the slice's own counters.
# l456 (Main, 6:45 AM, from the l455 run): the cases are counted in the run's own counters, at the end of each
# slice, and the fold prints both sides of the change. The l455 run printed "RESULT PARTIAL slice-l451 fails=0"
# and the step exited 1 on a failed case, because this file kept its counters to itself: a run whose counters
# say zero failures while its job is red is a run nobody can read at a glance. A case that is NOTEXECUTED is a
# step that should have run and did not, so it is counted too, and the block reads PARTIAL rather than PASSED.
#
# What it does: forces each of the eight failures l451 shapes, then reads the sentence the cashier actually sees
# and whether any technical text is left on screen. l452 shapes two surfaces for the backup failure, so that case
# reads both: the main window's status line and the «آخر خطأ» line on the backup settings screen, which used to
# print BackupSettings.LastError raw (OpsWindow 733), and l453 stops the restore drill screen printing
# RestoreDrillResult.Message raw. Ten assertions run in one launch and two on the backup's own launch.
#
# Four rules this file keeps, each of them earned:
#  1. A case whose reader finds no expected sentence is NOTEXECUTED, never a pass. An empty read is the failure
#     mode this whole step exists to catch, so it cannot be the one thing that counts as clean.
#  2. The latin-run rule (4 or more latin letters in a row) is applied to the element that carries the sentence,
#     NOT to the whole window. A window scan trips on product names and on EGP and hands back a false pass.
#     A leak into some other control is caught separately, by searching the window for the technical tokens
#     this case actually produced, and printing every hit.
#  3. A forced failure proves the shaping at that catch, not a customer's real crash. Every case says so.
#  4. The trial database is disposable, so the schema is changed destructively where that is the only way to
#     break one call while the rest of the app keeps working. Nothing is restored for a real shop because
#     nothing here touches one.
#
# Two self-tests run before the cases: the rule is shown to flag technical text and to leave Arabic and EGP
# alone, and one case (the item card's own Arabic detail) proves the reader can see appended text at all.

$script:l451Force = Join-Path $PSScriptRoot 'force/dbforce.py'
$script:l451Py = $null
$script:l451PyDone = $false
$script:l451Cases = 0
$script:l451Pass = 0
$script:l451Fail = 0
$script:l451Skip = 0
# Tokens that are technical text wherever they appear. Deliberately not a word list of everything ugly: a
# window-wide scan for "looks technical" is the cheap version that reports false passes, so this is only used
# for the narrow leak check, and every hit is printed with the text it was found in.
$script:l451Tokens = @('SQLite', 'no such table', 'no such column', 'constraint failed', 'Exception', 'System.', 'Customer not found', 'Object reference', 'not valid', 'Unknown image', 'Parameter is not valid')

function L451Python(){
  if($script:l451PyDone){ return $script:l451Py }
  $script:l451PyDone = $true
  foreach($c in @('python','python3','py')){
    $cmd = Get-Command $c -ErrorAction SilentlyContinue
    if($cmd){ $script:l451Py = $cmd.Source; break }
  }
  if(-not $script:l451Py){
    Say 'NOTEXECUTED l451: no Python on this runner, so no database case can be forced (and none of them is a pass)'
    return $null
  }
  $v = & $script:l451Py $script:l451Force --db x --sql x --version 2>&1 | Out-String
  Say ("L451HELPER " + ($v.Trim() -replace '\r?\n',' | '))
  return $script:l451Py
}

function L451Db([string]$sql, [string]$tag){
  $py = L451Python
  if(-not $py){ return $false }
  $dbp = Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL\pharmacy.db'
  if(-not (Test-Path -LiteralPath $dbp)){ Say "NOTEXECUTED l451 ${tag}: no trial database at $dbp"; return $false }
  $out = & $py $script:l451Force --db $dbp --sql $sql 2>&1 | Out-String
  Say ("L451SQL ${tag}: " + ($out.Trim() -replace '\r?\n',' | '))
  if($LASTEXITCODE -eq 0){
    # l460: prove the change is on the file the app reads, not only that the statement returned 0. A schema change
    # that reported OK while the app still saw the old columns is one of the two readings of card-open on l459.
    if($sql -match 'ALTER\s+TABLE\s+([A-Za-z_][A-Za-z0-9_]*)'){
      $t = $Matches[1]
      $probe = & $py $script:l451Force --db $dbp --sql "SELECT group_concat(name,',') FROM pragma_table_info('$t')" 2>&1 | Out-String
      Say ("L451SCHEMA ${tag}: $t columns now [" + (($probe -replace '\r?\n',' | ').Trim()) + "]")
    }
    return $true }
  Say "NOTEXECUTED l451 ${tag}: the database could not be changed for the forced failure, so the case is not a pass"
  return $false
}

# Strip the marks that vary between the tree, the log and the screen, so a sentence is compared as words and not
# as code points. Arabic diacritics, tatweel and the bidi marks go; latin and digits stay exactly as written.
function L451Norm([string]$t){
  if($null -eq $t){ return '' }
  $x = [regex]::Replace([string]$t, '[\u064B-\u0652\u0670\u0640\u200E\u200F\u202A-\u202E\u2066-\u2069]', '')
  return ($x -replace '\s+', ' ').Trim()
}

function L451Latin([string]$t){
  if(-not $t){ return @() }
  return @([regex]::Matches([string]$t, '[A-Za-z]{4,}') | ForEach-Object { $_.Value })
}

# l460: a UIA call that can block runs in a child runspace with a hard budget. On l459 the UIA lookup inside the
# file dialog blocked for 18 minutes before falling back to Win32, and the step it sat in was killed at 40 minutes,
# which cost the whole 125 scale its l451 block. A call that overruns is abandoned and the caller is told, so one
# lookup cannot take a step with it again.
function L451UiaGuarded([int]$hwnd, [string]$body, [int]$ms = 15000, [string]$tag = 'uia'){
  if($hwnd -eq 0){ return $null }
  $ps = [powershell]::Create()
  try{
    [void]$ps.AddScript('param($h,$b) Add-Type -AssemblyName UIAutomationClient; Add-Type -AssemblyName UIAutomationTypes; $root=[System.Windows.Automation.AutomationElement]::FromHandle([IntPtr]$h); if(-not $root){ return $null }; & ([scriptblock]::Create($b)) $root').AddArgument($hwnd).AddArgument($body)
    $t = $ps.BeginInvoke()
    if(-not $t.AsyncWaitHandle.WaitOne($ms)){
      try{ $ps.Stop() }catch{}
      Say "L451INFO ${tag}: the UIA call did not answer within ${ms} ms and was abandoned (nothing was read from it)"
      return $null }
    $out = $ps.EndInvoke($t)
    return ($out | Select-Object -Last 1)
  }catch{ Say "L451INFO ${tag}: the guarded UIA call failed: $($_.Exception.Message)"; return $null }
  finally{ try{ $ps.Dispose() }catch{} }
}

function L451Texts($win){
  # l460: never read a common/shell dialog. A file dialog in our own process is class #32770, and on l459 its
  # address bar put the string [System.] in front of the leak scan, so logo-remove failed on a Windows window and
  # not on the app's text. The walk prunes that subtree, and it runs under a hard budget.
  $hwnd = 0; try{ $hwnd = [int]$win.Current.NativeWindowHandle }catch{}
  $body = @'
param($root)
$o = New-Object System.Collections.ArrayList
$walker = [System.Windows.Automation.TreeWalker]::ControlViewWalker
$stack = New-Object System.Collections.Stack
try{ $c = $walker.GetFirstChild($root); while($c){ [void]$stack.Push($c); $c = $walker.GetNextSibling($c) } }catch{}
while($stack.Count -gt 0){
  $e = $stack.Pop()
  $cls = ''; try{ $cls = [string]$e.Current.ClassName }catch{}
  if($cls -eq '#32770'){ continue }
  try{
    $ct = $e.Current.ControlType
    if($ct -eq [System.Windows.Automation.ControlType]::Text -or $ct -eq [System.Windows.Automation.ControlType]::Pane){
      $n = [string]$e.Current.Name; if($n.Length -gt 0){ [void]$o.Add($n) } }
  }catch{}
  # l506b changed where the ops screen keeps its sentence: the message and the detail now carry accessible NAMES of their
  # own ("OpsMessage", "OpsMessageDetail"), and a read-only TextBox puts its text in ValuePattern. A reader that only
  # collects Names therefore sees two labels and no sentence, which is what the logo-save and logo-remove cases read on the
  # first l506e run: 25 texts, sentence_found=False. Every element's value and document text is collected as well now, so a
  # sentence in a TextBox or a TextBlock is read wherever the build puts it.
  try{ $vp=$null; if($e.TryGetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern,[ref]$vp)){ $v=[string]$vp.Current.Value; if($v.Length -gt 0){ [void]$o.Add($v) } } }catch{}
  try{ $tp=$null; if($e.TryGetCurrentPattern([System.Windows.Automation.TextPattern]::Pattern,[ref]$tp)){ $g=[string]$tp.DocumentRange.GetText(4000); if($g.Length -gt 0){ [void]$o.Add($g) } } }catch{}
  try{ $c = $walker.GetFirstChild($e); while($c){ [void]$stack.Push($c); $c = $walker.GetNextSibling($c) } }catch{}
}
return ,($o.ToArray())
'@
  # l461: record whether the walk answered, so a reader can tell "nothing on screen" from "the walk did not answer".
  $script:l451WalkOk = $false
  $script:l451WalkWhy = 'the window had no handle'
  if($hwnd -ne 0){ $script:l451WalkWhy = 'the guarded UIA walk returned nothing (timeout or failure, see the L451INFO line above)' }
  $r = L451UiaGuarded $hwnd $body 15000 'L451Texts'
  if($null -eq $r){ return @() }
  $script:l451WalkOk = $true
  $script:l451WalkWhy = ''
  return @($r)
}

function L451SelfTest(){
  $a = @(L451Latin 'SQLite Error 19: CHECK constraint failed')
  $b = @(L451Latin 'تعذر فتح البطاقة.')
  $c = @(L451Latin 'المجموع EGP 12.50')
  $d = @(L451Latin 'الفاتورة رقم 42')
  $ok = ($a.Count -ge 1) -and ($b.Count -eq 0) -and ($c.Count -eq 0) -and ($d.Count -eq 0)
  Say ("L451SELFTEST rule ok=$ok technical=[$($a -join ',')] arabic=[$($b -join ',')] egp=[$($c -join ',')] digits=[$($d -join ',')]")
  return $ok
}

# One case: the sentence must be on screen, the element that carries it must carry no technical text, and no
# technical token may appear anywhere else in the window. $tokens adds this case's own known technical strings.
function L451Read([string]$tag, $win, [string]$sentence, [string[]]$extraTokens = @()){
  $script:l451Cases++
  if(-not $win){ Say "L451CASE $tag notexecuted=the window was not open, so nothing could be read"; $script:l451Skip++; return }
  $want = L451Norm $sentence
  $texts = @(L451Texts $win)
  if(-not $script:l451WalkOk){
    Say "L451CASE $tag window=[$($win.Current.Name)] texts=0 walk_answered=False"
    $script:l451Skip++
    Say "L451VERDICT $tag notexecuted=the window walk did not answer ($($script:l451WalkWhy)), so nothing was read (an empty read is not a pass)"
    return }
  $hit = $null
  foreach($t in $texts){ if((L451Norm $t).Contains($want)){ $hit = [string]$t; break } }
  Say "L451CASE $tag window=[$($win.Current.Name)] texts=$($texts.Count) sentence_found=$([bool]$hit)"
  if(-not $hit){
    $script:l451Skip++
    Say "L451VERDICT $tag notexecuted=the expected sentence [$sentence] is not on screen, so nothing was read (an empty read is not a pass)"
    Say ("L451SEEN $tag " + (($texts | Select-Object -First 10) -join ' || '))
    return
  }
  Say "L451TEXT $tag [$hit]"
  $runs = @(L451Latin $hit)
  $tokens = @($script:l451Tokens) + @($extraTokens)
  $leaks = @()
  foreach($t in $texts){
    foreach($k in $tokens){
      if($t -and $t.Contains($k)){ $leaks += "[$k] in [$t]" }
    }
  }
  $ok = ($runs.Count -eq 0) -and ($leaks.Count -eq 0)
  if($ok){ $script:l451Pass++ } else { $script:l451Fail++ }
  Say "L451VERDICT $tag verdict=$(if($ok){'passed'}else{'failed'}) latin_runs=[$($runs -join ',')] leaks=$($leaks.Count)"
  if($leaks.Count -gt 0){ Say ("L451LEAK $tag " + ($leaks -join ' ;; ')) }
}

# The same read for a system MessageBox, whose body is a Pane, not a Text control (the l431 lesson).
function L451ReadDialog([string]$tag, $dlg, [string]$sentence, [string[]]$extraTokens = @()){
  $script:l451Cases++
  if(-not $dlg){ Say "L451CASE $tag notexecuted=no dialog was open, so nothing could be read"; $script:l451Skip++; return }
  $want = L451Norm $sentence
  $texts = @(WinBoxStatics $dlg)
  $hit = $null
  foreach($t in $texts){ if((L451Norm $t).Contains($want)){ $hit = [string]$t; break } }
  Say "L451CASE $tag dialog=[$($dlg.Current.Name)] texts=$($texts.Count) sentence_found=$([bool]$hit)"
  if(-not $hit){
    $script:l451Skip++
    Say "L451VERDICT $tag notexecuted=the expected sentence [$sentence] is not in the dialog, so nothing was read (an empty read is not a pass)"
    Say ("L451SEEN $tag " + (($texts | Select-Object -First 10) -join ' || '))
    return
  }
  Say "L451TEXT $tag [$hit]"
  $runs = @(L451Latin $hit)
  $tokens = @($script:l451Tokens) + @($extraTokens)
  $leaks = @()
  foreach($t in $texts){ foreach($k in $tokens){ if($t -and $t.Contains($k)){ $leaks += "[$k] in [$t]" } } }
  $ok = ($runs.Count -eq 0) -and ($leaks.Count -eq 0)
  if($ok){ $script:l451Pass++ } else { $script:l451Fail++ }
  Say "L451VERDICT $tag verdict=$(if($ok){'passed'}else{'failed'}) latin_runs=[$($runs -join ',')] leaks=$($leaks.Count)"
  if($leaks.Count -gt 0){ Say ("L451LEAK $tag " + ($leaks -join ' ;; ')) }
}

function L451Close($win){ if(-not $win){ return }; try{ $win.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{}; Start-Sleep 1 }

# l457 (Main, 6:52 AM): the same read for one named element, so a case that knows which control carries the sentence
# cannot be satisfied by another control's text.
function L451ReadElem([string]$tag, $win, [string]$id, [string[]]$sentences, [string[]]$extraTokens = @()){
  $script:l451Cases++
  if(-not $win){ Say "L451CASE $tag notexecuted=the window was not open, so nothing could be read"; $script:l451Skip++; return }
  $e = ById $win $id 5
  if(-not $e){ Say "L451CASE $tag notexecuted=$id was not found in the window, so nothing was read"; $script:l451Skip++; return }
  $t0 = ''
  try{ $t0 = [string]$e.Current.Name }catch{}
  Say "L451CASE $tag element=[$id] text_len=$($t0.Length)"
  $want = $null
  foreach($sn in $sentences){ if((L451Norm $t0).Contains((L451Norm $sn))){ $want = $sn; break } }
  if(-not $want){ $script:l451Skip++; Say "L451VERDICT $tag notexecuted=the element's text carries none of the expected sentences, so nothing was read (an empty read is not a pass): [$t0]"; return }
  Say "L451TEXT $tag [$t0]"
  $runs = @(L451Latin $t0)
  $texts = @(L451Texts $win)
  if((-not $script:l451WalkOk) -or $texts.Count -eq 0){
    $why = if(-not $script:l451WalkOk){ $script:l451WalkWhy } else { 'the walk answered with zero texts' }
    $script:l451Skip++
    Say "L451VERDICT $tag notexecuted=the leak scan read nothing ($why), so leaks=0 would be a false clean; the element's own text was [$t0]"
    return }
  $tokens = @($script:l451Tokens) + @($extraTokens)
  $leaks = @()
  foreach($t in $texts){ foreach($k in $tokens){ if($t -and $t.Contains($k)){ $leaks += "[$k] in [$t]" } } }
  $ok = ($runs.Count -eq 0) -and ($leaks.Count -eq 0)
  if($ok){ $script:l451Pass++ } else { $script:l451Fail++ }
  Say "L451VERDICT $tag verdict=$(if($ok){'passed'}else{'failed'}) sentence=[$want] latin_runs=[$($runs -join ',')] leaks=$($leaks.Count)"
  if($leaks.Count -gt 0){ Say ("L451LEAK $tag " + ($leaks -join ' ;; ')) }
}

# l456 (Main, 6:45 AM): a window a case opens is closed by that case, and the slice does not start on top of one
# somebody else left open. The l455 run halted at the sell case with an unexpected modal open, title
# [مسودة استلام من صورة فاتورة], and the four cases behind it were never executed.
function L451WinsLike($like){
  $o=@()
  foreach($w in @(AllWinsDeep)){ try{ if($w.Current.ClassName -ne '#32770' -and [string]$w.Current.Name -like $like){ $o+=$w } }catch{} }
  return $o }

function L451CloseAll($like,[string]$tag){
  $before=@(L451WinsLike $like)
  if($before.Count -eq 0){ return 0 }
  foreach($w in $before){ try{ $w.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{} }
  Start-Sleep 2
  $left=@(L451WinsLike $like)
  if($left.Count -gt 0){
    foreach($w in $left){ try{ $hw=[IntPtr][int]$w.Current.NativeWindowHandle; if($hw -ne [IntPtr]::Zero){ [void][W.S]::SendMessage($hw,0x0010,[IntPtr]::Zero,[IntPtr]::Zero) } }catch{} }
    Start-Sleep 2
    $left=@(L451WinsLike $like) }
  Say "L451INFO ${tag}: $($before.Count) window(s) matched [$like] before the close and $($left.Count) after it"
  return $left.Count }

# l456: one place that puts this slice's cases into the run's counters and prints both sides of the change, so the
# block's RESULT line and the step's exit code can be read against each other.
function L451Fold([string]$tag){
  $f0=[int]$script:fails; $n0=[int]$script:notexec
  $script:fails=$f0+[int]$script:l451Fail
  $script:notexec=$n0+[int]$script:l451Skip
  Say "L451FOLD ${tag}: the run's counters now carry this slice's cases (fails $f0 -> $($script:fails), notexecuted $n0 -> $($script:notexec), halted=$($script:everHalted)); the block's RESULT line follows this one and has to agree with the exit code" }

# l459 (Main, 8:00 AM): three cases live behind the item card window, and when that window does not open they used
# to vanish: the l457 run printed cases=9 with card-save-readable-detail, card-open and card-save-technical in no
# line at all. A case that does not run is counted as not executed, with the reason the card path stopped.
function L451CardCases([string]$why){
  foreach($c in @('card-save-readable-detail','card-open','card-save-technical')){
    Say "L451CASE $c notexecuted=$why"
    $script:l451Cases++; $script:l451Skip++ } }

function L451WinLike($like, $sec){
  $end = (Get-Date).AddSeconds($sec)
  do{
    foreach($w in @(AllWinsDeep)){ try{ if($w.Current.ClassName -ne '#32770' -and [string]$w.Current.Name -like $like){ return $w } }catch{} }
    Start-Sleep -Milliseconds 400
  }while((Get-Date) -lt $end)
  return $null
}

# The Operations window. Modelled on the harness's own OpenOps, which lives inside a block scope and is not
# visible here, so it is written out rather than borrowed.
# l460: reach the Products page with whatever the calling step has loaded. The backup slice does not dot-source
# business-steps.ps1, so BizNavOpt was absent there and the Operations window never opened ("BizNavOpt is not
# loaded" at both scales on l459). NavTo is this slice's own navigator; the rail is the last resort.
function L451GotoProducts(){
  if(Get-Command NavTo -ErrorAction SilentlyContinue){
    try{ if(NavTo @('الأصناف والمشتريات','Products & Purchasing') 'l451-ops-page' 'ProductGrid'){ return $true } }catch{ Say "L451INFO ops: NavTo failed: $($_.Exception.Message)" } }
  if(Get-Command BizNavOpt -ErrorAction SilentlyContinue){
    try{ if(BizNavOpt @('الأصناف والمشتريات','Products & Purchasing') 'l451-ops-page' 'ProductGrid'){ return $true } }catch{ Say "L451INFO ops: BizNavOpt failed: $($_.Exception.Message)" } }
  try{
    $ri = @(RailItems | Where-Object { try{ $_.Label -like '*الأصناف*' }catch{ $false } })
    if($ri.Count -eq 1){ $ri[0].El.SetFocus(); Start-Sleep -Milliseconds 400; [System.Windows.Forms.SendKeys]::SendWait(' '); Start-Sleep 2; Say 'L451INFO ops: reached the Products page through the rail'; return $true }
    Say "L451INFO ops: rail items matching the Products page: $($ri.Count)"
  }catch{ Say "L451INFO ops: rail fallback failed: $($_.Exception.Message)" }
  return $false }

function L451Ops(){
  foreach($w in @(AllWinsDeep)){ try{ if([string]$w.Current.Name -like 'العمليات:*'){ return $w } }catch{} }
  # l458: the entry lives in the settings expander, which starts collapsed and is therefore absent from UIA. In the
  # backup slice nothing had expanded it, so the window never opened and the last-error line was never read.
  try{
    $x=ById $main 'InvMoreExpander' 1
    if($x){ $ec=$x.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern)
      if([string]$ec.Current.ExpandCollapseState -ne 'Expanded'){ $ec.Expand(); Start-Sleep -Milliseconds 900; Say 'L451INFO ops: InvMoreExpander expanded to look for the operations entry' } }
  }catch{ Say "L451INFO ops: expander: $($_.Exception.Message)" }
  # l459 (corrected by the POS agent, from the app source): the entry's name was never the problem. The button
  # (MainWindow.xaml:561, the inv.btn.ops label «العمليات والنسخ الاحتياطي») sits inside Border InvMoreOverlay, whose
  # Visibility is bound to InvMoreExpander.IsExpanded, and InvMoreExpander is declared IsExpanded="False" (xaml:523
  # and xaml:584). While it is collapsed the button is not in the UI tree at all, so no lookup by name or by id can
  # find it. The expander is also absent when the window is showing another page: the l458 backup slice runs on a
  # fresh window that had never been the Products page, which is why its diagnostic found only the rail item.
  if(-not (ById $main 'InvMoreExpander' 1)){
    try{
      if(-not (L451GotoProducts)){ Say 'L451INFO ops: the Products page could not be opened, so the More panel was never in the tree' }
    }catch{ Say "L451INFO ops: could not reach the Products page: $($_.Exception.Message)" }
    Start-Sleep -Milliseconds 800 }
  try{
    $x=ById $main 'InvMoreExpander' 1
    if(-not $x){ Say 'L451INFO ops: InvMoreExpander is not in the tree even on the Products page, so the More panel cannot be opened' }
    else{
      $ec=$x.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern)
      $st0=[string]$ec.Current.ExpandCollapseState
      if($st0 -ne 'Expanded'){ $ec.Expand(); Start-Sleep -Milliseconds 900; Say "L451INFO ops: InvMoreExpander $st0 -> $([string]$ec.Current.ExpandCollapseState) so the operations entry is in the tree" }
      else { Say "L451INFO ops: InvMoreExpander was already expanded" }
    }
  }catch{ Say "L451INFO ops: expander: $($_.Exception.Message)" }
  $ob = $null
  try{ $ob = $main.FindFirst($TS::Descendants, (New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty, 'العمليات والنسخ الاحتياطي'))) }catch{}
  if($ob){ try{ $ob.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep 3 }catch{ Say "L451INFO ops button invoke: $($_.Exception.Message)" } }
  if(-not $ob){
    $ri = @(RailItems | Where-Object { $_.Label -ceq 'العمليات والنسخ' })
    if($ri.Count -eq 1){ try{ $ri[0].El.SetFocus(); Start-Sleep -Milliseconds 400; [System.Windows.Forms.SendKeys]::SendWait(' '); Start-Sleep 3 }catch{} }
    else { Say "L451INFO ops rail items matching: $($ri.Count)"
      $names=@(); try{ $bc=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)
        foreach($b in @($main.FindAll($TS::Descendants,$bc))){ $n=[string]$b.Current.Name; if($n -like '*العمليات*'){ $names+=$n } } }catch{}
      Say "L451INFO ops: buttons on the main window that name العمليات: [$($names -join ' / ')]" }
  }
  return (L451WinLike 'العمليات:*' 10)
}

# Select the tab that holds $id, so a control on a tab the window did not open on is still reachable.
function L451TabFor($win, [string]$id){
  if(ById $win $id 2){ return 'current' }
  $names = @()
  try{
    $tc = New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty, [System.Windows.Automation.ControlType]::TabItem)
    foreach($t in @($win.FindAll($TS::Descendants, $tc))){
      $n = [string]$t.Current.Name; if($n.Length -eq 0){ continue }
      $names += $n
      try{ $t.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ continue }
      Start-Sleep 1
      if(ById $win $id 2){ Say "L451INFO tab [$n] holds $id"; return $n }
    }
  }catch{}
  Say "L451INFO tabs tried for ${id}: [$($names -join ' / ')]"
  return $null
}

# Drive a native OpenFileDialog: set the file name, press Open. UIA first, Win32 second, and if neither works the
# case reports NOTEXECUTED rather than pretending a file was chosen (the l243 lesson: a stuck dialog hangs a run).
function L451PickFile($procId,[string]$path,[string]$tag,[string]$title = ''){
  # l460: Win32 first, and the dialog has to be gone before this returns true.
  # Why: on l459 the UIA branch took the first Edit in the dialog because of its "-not $set" condition. In a
  # Vista-style file dialog the first Edit is the SEARCH box (AutomationId SearchEditBox), so the path went into
  # search, the list filtered to "No items match your search.", the file-name field stayed empty, and the Open it
  # posted had nothing to accept: the app's ReadImage never received a path, its catch never ran, and the case read
  # an empty message. The same UIA call blocked for 18 minutes on the 125 runner. The file-name control is the
  # ComboBox/Edit with control id 1148 (or the Edit with 1001); WM_SETTEXT into it plus WM_COMMAND IDOK to the
  # dialog is the path that completed in 0.8 s there.
  $dlg = $null
  $end = (Get-Date).AddSeconds(20)
  $seen = @()
  do{
    $seen = @()
    foreach($w in @(AllWinsDeep | Where-Object { try{ $_.Current.ProcessId -eq $procId }catch{ $false } })){ try{
      $cn=[string]$w.Current.ClassName; $nm=[string]$w.Current.Name; $seen += "$nm [$cn]"
      if($cn -eq '#32770'){ $dlg = $w }
      elseif($title -and $nm -eq $title){ $dlg = $w }
    }catch{} }
    if(-not $dlg){ Start-Sleep -Milliseconds 400 }
  }while(-not $dlg -and (Get-Date) -lt $end)
  if(-not $dlg){ Say "L451INFO ${tag}: no file dialog appeared within 20 s; the process's top-level windows were: $($seen -join ' | ')"; return $false }
  $dh = 0; try{ $dh = [int]$dlg.Current.NativeWindowHandle }catch{}
  Say "L451INFO ${tag}: file dialog [$($dlg.Current.Name)] opened (handle $dh)"

  # 1. the file-name control, by control id, never by "the first Edit"
  $set = $false
  try{
    if(-not ('W.S' -as [type])){ throw 'the Win32 helper type is not loaded in this step' }
    $script:l451PickH = [IntPtr]::Zero
    $script:l451PickEdit = [IntPtr]::Zero
    $cb = [W.S+EnumProc]{ param($h, $x)
      $id = [W.S]::GetDlgCtrlID($h)
      $cls = New-Object System.Text.StringBuilder 64
      [void][W.S]::GetClassName($h, $cls, 64)
      if($id -eq 1148 -or $id -eq 1001){ $script:l451PickH = $h; return $false }
      if($cls.ToString() -eq 'ComboBox' -and $script:l451PickH -eq [IntPtr]::Zero){ $script:l451PickH = $h }
      if($cls.ToString() -eq 'Edit' -and $script:l451PickEdit -eq [IntPtr]::Zero){ $script:l451PickEdit = $h }
      return $true }
    [void][W.S]::EnumChildWindows([IntPtr]$dh, $cb, [IntPtr]::Zero)
    if($script:l451PickH -eq [IntPtr]::Zero){ $script:l451PickH = $script:l451PickEdit }
    if($script:l451PickH -eq [IntPtr]::Zero){ throw 'no file-name control (ids 1148/1001 and no ComboBox) in the dialog' }
    [void][W.S]::SendMsgStr([IntPtr]$script:l451PickH, 0x000C, [IntPtr]::Zero, $path)
    $back = ''
    try{ $sb = New-Object System.Text.StringBuilder 512; [void][W.S]::SendMsgSb([IntPtr]$script:l451PickH, 0x000D, [IntPtr]512, $sb); $back = $sb.ToString() }catch{}
    Say "L451INFO ${tag}: file name set through Win32 WM_SETTEXT on control id $([W.S]::GetDlgCtrlID($script:l451PickH)); the control reads back [$back]"
    if($back -ne $path){ Say "L451INFO ${tag}: the control did not take the whole path, so the Open below was posted with [$back]" }
    $set = $true
  }catch{ Say "L451INFO ${tag}: Win32 set failed: $($_.Exception.Message)" }

  # 1b. bounded UIA fallback, and only on a control that names itself as the file-name field
  if(-not $set){
    $ub = @'
param($root)
$cond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Edit)
foreach($e in @($root.FindAll([System.Windows.Automation.TreeScope]::Descendants, $cond))){
  $aid = ''; try{ $aid = [string]$e.Current.AutomationId }catch{}
  if($aid -eq '1148' -or $aid -eq '1001'){
    try{ $e.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($env:L451PICK_PATH); return "set:$aid" }catch{ return "failed:$aid" } } }
return 'no-named-edit'
'@
    $env:L451PICK_PATH = $path
    $r = L451UiaGuarded $dh $ub 8000 $tag
    try{ Remove-Item Env:L451PICK_PATH -ErrorAction SilentlyContinue }catch{}
    Say "L451INFO ${tag}: UIA fallback answered [$r] (named ids only, so it cannot land in the search box)"
    if("$r" -like 'set:*'){ $set = $true }
  }
  if(-not $set){ Say "L451INFO ${tag}: the file name could not be put into the dialog; closing it"; try{ $dlg.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{}; return $false }

  # 2. press Open: the button with control id 1, else WM_COMMAND IDOK to the dialog
  Start-Sleep -Milliseconds 600
  $pressed = $false
  try{
    $script:l451Ok = [IntPtr]::Zero
    $cb2 = [W.S+EnumProc]{ param($h, $x)
      $cls = New-Object System.Text.StringBuilder 64
      [void][W.S]::GetClassName($h, $cls, 64)
      if([W.S]::GetDlgCtrlID($h) -eq 1 -and $cls.ToString() -eq 'Button'){ $script:l451Ok = $h; return $false }
      return $true }
    [void][W.S]::EnumChildWindows([IntPtr]$dh, $cb2, [IntPtr]::Zero)
    if($script:l451Ok -ne [IntPtr]::Zero){ [void][W.S]::SendMessage([IntPtr]$script:l451Ok, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero); $pressed = $true; Say "L451INFO ${tag}: pressed the Open button (control id 1) with BM_CLICK" }
  }catch{}
  if(-not $pressed){ try{ [void][W.S]::SendMessage([IntPtr]$dh, 0x0111, [IntPtr]1, [IntPtr]::Zero); $pressed = $true; Say "L451INFO ${tag}: posted WM_COMMAND IDOK" }catch{ Say "L451INFO ${tag}: Win32 OK failed: $($_.Exception.Message)" } }

  # 3. the dialog has to be gone, or the app was never given a file
  $closed = $false
  $wait = (Get-Date).AddSeconds(15)
  do{
    Start-Sleep -Milliseconds 400
    $still = $false
    try{ foreach($w in @(AllWinsDeep | Where-Object { try{ $_.Current.ProcessId -eq $procId }catch{ $false } })){ try{ if([int]$w.Current.NativeWindowHandle -eq $dh){ $still = $true; break } }catch{} } }catch{}
    if(-not $still){ $closed = $true }
  }while(-not $closed -and (Get-Date) -lt $wait)
  if(-not $closed){
    Say "L451INFO ${tag}: the dialog was still open 15 s after Open was pressed, so the app was never given a file; closing it"
    try{ $dlg.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{}
    return $false }
  Say "L451INFO ${tag}: the dialog closed, so the app received a file name"
  return $true
}

function SliceForcedFailures(){
  Say '==== l451 forced failures: the cases are read here and counted in the run at the end of the slice ===='
  # l459: where this slice starts in the run's own log, so the case names it prints can be read back at the end
  # and a case that printed nothing at all can still be named and counted.
  $script:l451LogLen = 0
  try{ $script:l451LogLen = @(Get-Content -LiteralPath $script:log -ErrorAction Stop).Count }catch{}
  $rule = L451SelfTest
  Say "L451SELFTEST rule_ok=$rule"
  # l456: the slice starts from a known state rather than from whatever the step before it left on screen.
  $leftover=@(L451WinsLike '*مسودة استلام*')
  if($leftover.Count -gt 0){
    $lt=''; try{ $lt=[string]$leftover[0].Current.Name }catch{}
    Say "L451INFO slice start: $($leftover.Count) window(s) were open before any case ran, first title=[$lt]; closing them so no case is blocked by a window it did not open"
    [void](L451CloseAll '*مسودة استلام*' 'slice-start') }
  Say "L451INFO slice start: halted_before=$($script:everHalted)"

  # ---- 1. the age read: rename the ledger table the ageing query joins, open the ageing book, read the sentence
  if(NavTo @('العملاء','Customers') 'l451-customers' 'CustomersGrid'){
    $ab = Pick 'CustAgeingButton' 6
    if(-not $ab){ Say 'L451CASE ageing notexecuted=CustAgeingButton was not found on the customers page'; $script:l451Cases++; $script:l451Skip++ }
    elseif(L451Db 'ALTER TABLE customer_ledger RENAME TO customer_ledger_x' 'ageing'){
      try{ $ab.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "L451INFO ageing invoke: $($_.Exception.Message)" }
      Start-Sleep 3
      $aw = L451WinLike 'أعمار ديون العملاء*' 10
      L451Read 'ageing' $aw 'تعذر قراءة أعمار الديون' @('no such table')
      L451Close $aw
      [void](L451Db 'ALTER TABLE customer_ledger_x RENAME TO customer_ledger' 'ageing-restore')
    } else { Say 'L451CASE ageing notexecuted=the customer ledger table could not be renamed, so the ageing read could not be forced'; $script:l451Cases++; $script:l451Skip++ }
  } else { Say 'L451CASE ageing notexecuted=the customers page did not open'; $script:l451Cases++; $script:l451Skip++ }

  # ---- 3 and 4. the item card: the readable detail (also the reader's own self-test), then a forced open and a forced save
  if(NavTo @('الأصناف والمشتريات','Products & Purchasing') 'l451-items' 'InvSearchBox'){
    # l459: AllWinsDeep, not TopWins. TopWins lists only the windows that sit directly under the desktop root, and
    # this app's owned windows are nested in the UIA tree: the l458 run's own diagnostic listed just the main window
    # while the Operations window was demonstrably open and readable. An owned card window is missed the same way.
    $cardWin = { foreach($w in (AllWinsDeep)){ if([string]$w.Current.Name -eq 'بطاقة الصنف' -and [string]$w.Current.Name -ne [string]$main.Current.Name){ return $w } }; return $null }
    $rows = @(RowsIn $main 'ProductGrid')
    if($rows.Count -lt 1){ Say 'L451CASE itemcard notexecuted=no product row to open a card for'; $script:l451Cases++; $script:l451Skip++; L451CardCases 'no product row was available, so no card window could be opened' }
    else {
      try{ $rows[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ try{ [void](ClickRow $rows[0] $false) }catch{} }
      Start-Sleep 1
      $cb = Pick 'ItemCardButton' 6
      if(-not $cb){ Say 'L451CASE itemcard notexecuted=ItemCardButton was not found'; $script:l451Cases++; $script:l451Skip++; L451CardCases 'ItemCardButton was not found, so no card window could be opened' }
      else {
        # l458: the click handler reads ProductGrid.SelectedItem, and the panel work above can drop that selection, so
        # the row is selected again immediately before the press; the window is looked for for 10 s rather than 3, and
        # when it does not appear the app's status line is printed, because that line carries its own refusal.
        try{ $rows[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{}
        Start-Sleep -Milliseconds 500
        try{ $cb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{}
        $cw = $null
        $cwEnd = (Get-Date).AddSeconds(10)
        do{ Start-Sleep -Milliseconds 500; $cw = & $cardWin }while(-not $cw -and (Get-Date) -lt $cwEnd)
        if(-not $cw){
          $st = ''
          try{ $sl = ById $main 'StatusLabel' 1; if($sl){ $st = [string]$sl.Current.Name } }catch{}
          Say "L451CASE itemcard notexecuted=the card window did not open within 10 s of the press; the app's status line read [$st]"
          $script:l451Cases++; $script:l451Skip++
          L451CardCases "the card window did not open within 10 s of the press (the app's status line read [$st])" }
        else {
          $setv = { param($id, $v) $e = ById $cw $id 4; if(-not $e){ return $false }; try{ $e.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($v); return $true }catch{ return $false } }
          # 4a: a card row has to exist before the read can fail on a column, and this save also gives the reader
          # its self-test: the app's own Arabic refusal is readable, so Msg.Plain keeps it and the cashier must see it.
          [void](& $setv 'CardMinStock' '5'); [void](& $setv 'CardStrip' '12'); [void](& $setv 'CardBox' '0')  # 12 vs 0 is the app's own Arabic refusal; an empty box would raise a latin FormatException instead and prove nothing about the shaping
          $sv = ById $cw 'CardSave' 4
          if($sv){ try{ $sv.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{} }
          Start-Sleep 2
          L451Read 'card-save-readable-detail' $cw 'لم تحفظ البطاقة' @()
          $cm = ById $cw 'CardMessage' 3
          $ct = if($cm){ [string]$cm.Current.Name } else { '' }
          $readerOk = (L451Norm $ct).Contains((L451Norm 'عدد الشريط'))
          Say "L451SELFTEST reader_sees_detail=$readerOk control=[$ct]"
          # l461 (Main, 11:38): itemcard had no success-path outcome line, so it was counted as not executed on l460 even
          # though the card opened and the app's own detail was read from it.
          $script:l451Cases++
          if($readerOk){
            $script:l451Pass++
            Say "L451CASE itemcard window=[$($cw.Current.Name)] card_opened=True handle=$([int]$cw.Current.NativeWindowHandle) detail_read=True"
            Say 'L451VERDICT itemcard verdict=passed the card window opened on a product row and the app''s own Arabic detail was read from it'
          } else {
            $script:l451Skip++
            Say 'L451CASE itemcard notexecuted=the card opened but the reader did not see the app''s own Arabic detail, so nothing was proven' }
          if(-not $readerOk){ Say 'L451INFO the reader did not see the app''s own Arabic detail, so every later case is reported NOTEXECUTED rather than passed' }
          L451Close $cw
          Start-Sleep 1
          # 3: the card will not open
          # l461 (in-code reading, PharmacyDb.cs:5510): GetItemCard returns an empty card without reading any column when
          # the product has no product_card row, and the self-test save above is refused on purpose, so no row exists.
          # Make sure every product has a row, and print the counts so the precondition is shown and not assumed.
          if($readerOk){
            [void](L451Db 'INSERT OR IGNORE INTO product_card(product) SELECT id FROM products' 'card-open-row')
            [void](L451Db 'SELECT (SELECT count(*) FROM product_card) AS card_rows, (SELECT count(*) FROM products) AS products' 'card-open-rowcount') }
          if($readerOk -and (L451Db 'ALTER TABLE product_card RENAME COLUMN shelf TO shelf_x' 'card-open')){
            try{ $cb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{}
            Start-Sleep 3
            $cw2 = & $cardWin
            if($cw2){
              $h2 = 0; try{ $h2 = [int]$cw2.Current.NativeWindowHandle }catch{}
              $m2 = ''; try{ $me2 = ById $cw2 'CardMessage' 3; if($me2){ $m2 = [string]$me2.Current.Name } }catch{}
              Say "L451INFO card-open: the card window read has handle $h2 and its message element reads [$m2]; an empty message means the card loaded, so the schema change was not visible to the app" }
            L451Read 'card-open' $cw2 'تعذر فتح البطاقة' @('no such column','does not belong to table')
            L451Close $cw2
            [void](L451Db 'ALTER TABLE product_card RENAME COLUMN shelf_x TO shelf' 'card-open-restore')
          } else { $script:l451Cases++; $script:l451Skip++; Say 'L451CASE card-open notexecuted=the reader self-test or the schema change did not hold' }
          # 4b: the card will not save, with technical text this time
          if($readerOk -and (L451Db 'ALTER TABLE product_card RENAME COLUMN notes TO notes_x' 'card-save')){
            try{ $cb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{}
            Start-Sleep 3
            $cw3 = & $cardWin
            if($cw3){
              $sv3 = ById $cw3 'CardSave' 4
              if($sv3){ try{ $sv3.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{} }
              Start-Sleep 2
              L451Read 'card-save-technical' $cw3 'لم تحفظ البطاقة' @('no such column')
              L451Close $cw3
            } else { $script:l451Cases++; $script:l451Skip++; Say 'L451CASE card-save-technical notexecuted=the card window did not open' }
          } else { $script:l451Cases++; $script:l451Skip++; Say 'L451CASE card-save-technical notexecuted=the reader self-test or the schema change did not hold' }
        }
      }
    }
  } else { Say 'L451CASE itemcard notexecuted=the items page did not open'; $script:l451Cases++; $script:l451Skip++; L451CardCases 'the items page did not open, so no card window could be opened' }

  # ---- 2. the image read: the draft screen's picker reads its path from a hook file, so a file that cannot
  # decode reaches the same catch without a file dialog anywhere near the run.
  try{
    $db1 = Pick 'DraftReceiveButton' 6
    if(-not $db1){ Say 'L451CASE image-read notexecuted=DraftReceiveButton was not found'; $script:l451Cases++; $script:l451Skip++ }
    else {
      try{ $db1.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{}
      Start-Sleep 3
      $dw = L451WinLike '*مسودة استلام*' 10
      if(-not $dw){ Say 'L451CASE image-read notexecuted=the draft window did not open'; $script:l451Cases++; $script:l451Skip++ }
      else {
        # l458: DraftPickImage opens a real OpenFileDialog (DraftReceiveWindow.ReadImage); the hook file
        # test-ocr-image2.txt belongs to DraftAddPhotoPage, the next-page button, not to this one. That is why this
        # case never executed on l455 or l457: it wrote a hook nothing reads, a real dialog opened instead, and the
        # harness waited 45 s for a sentence that could not arrive. The dialog is driven here, by its own title.
        try{
        $dir = Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL'
        $bad = Join-Path $dir 'l451-not-an-image.png'
        Set-Content -LiteralPath $bad -Value 'this is not an image, and the decode must fail on it' -Encoding ascii
        $pk = ById $dw 'DraftPickImage' 5
        if($pk){ try{ $pk.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{} }
        # l459: ReadImage() checks this hook file first and never builds a dialog while it exists. The main flow's
        # OCR block writes it (trial-l118-fresh.ps1, the l135 A step) and leaves it behind, so it is removed here
        # before the dialog is driven; otherwise this case waits 20 s for a dialog the app will never open.
        $hookFile = Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL\test-ocr-image.txt'
        if(Test-Path -LiteralPath $hookFile){ Remove-Item -LiteralPath $hookFile -Force -ErrorAction SilentlyContinue; Say 'L451INFO image-read: removed the hook file the main flow leaves behind, so the app will open its own file dialog' }
        $picked = L451PickFile $p.Id $bad 'image-read' 'صورة الفاتورة'
        if(-not $picked){ Say 'L451CASE image-read notexecuted=the file dialog for the invoice image could not be driven, so no image was chosen (a stuck dialog is not a pass)'; $script:l451Cases++; $script:l451Skip++ }
        else {
          $msg = ''
          $end = (Get-Date).AddSeconds(45)
          do{
            Start-Sleep 2
            $me = ById $dw 'DraftMessage' 1
            $msg = if($me){ [string]$me.Current.Name } else { '' }
          }while(-not ((L451Norm $msg).Contains((L451Norm 'تعذرت قراءة الصورة'))) -and (Get-Date) -lt $end)
          L451Read 'image-read' $dw 'تعذرت قراءة الصورة على هذا الجهاز' @('not valid', 'Unknown image', 'Exception')
        }
        } finally {
          # l456: whatever happened above, this case leaves no window behind, and it says so when it cannot.
          Remove-Item -LiteralPath (Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL\test-ocr-image2.txt') -Force -ErrorAction SilentlyContinue
          $leftN = L451CloseAll '*مسودة استلام*' 'image-read'
          if($leftN -gt 0){ $script:l451Cases++; $script:l451Fail++; Say "L451VERDICT image-read-close verdict=failed $leftN draft window(s) were still open after the case, so the next case would have been blocked by it" } }
      }
    }
  }catch{ Say "L451CASE image-read notexecuted=the image case threw before it could read anything: $($_.Exception.Message)"; $script:l451Cases++; $script:l451Skip++ }

  # ---- 5. the sale is saved but its customer link fails: the customer is deactivated after it is chosen
  try{
    $need = @('JnSet','JnInvoke','JnYes','BizPickCombo','BizInvoke')
    $missing = @($need | Where-Object { -not (Get-Command $_ -ErrorAction SilentlyContinue) })
    if($missing.Count -gt 0){ Say "L451CASE sale-link notexecuted=the step helpers [$($missing -join ',')] are not loaded in this flow, so the sale cannot be driven"; $script:l451Cases++; $script:l451Skip++ }
    elseif(-not (NavTo @('البيع','Sales') 'l451-sell' 'StockGrid')){ Say 'L451CASE sale-link notexecuted=the sell page did not open'; $script:l451Cases++; $script:l451Skip++ }
    else {
      $cl = Pick 'ClearCart' 4; if($cl){ try{ $cl.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{}; Start-Sleep 1 }
      $srows = @(RowsIn $main 'StockGrid')
      $r0 = $null
      foreach($rr in $srows){ $cc = @(RowCells $rr); if(@($cc | Where-Object { $_ -like '*EDGE*' }).Count -eq 0){ $r0 = $rr; break } }
      if(-not $r0){ Say 'L451CASE sale-link notexecuted=no non-controlled stock row to sell'; $script:l451Cases++; $script:l451Skip++ }
      else {
        try{ $r0.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ try{ [void](ClickRow $r0 $false) }catch{} }
        Start-Sleep 1
        [void](JnSet 'SaleQuantity' '1'); [void](JnSet 'SaleLineDiscount' '0'); [void](JnInvoke 'AddCartButton'); Start-Sleep 2
        $c1 = @(Rows 'CartGrid').Count
        $attached = $false
        if($c1 -ge 1){
          $sb = Pick 'SaleCustomerButton' 4
          if($sb){
            try{ $sb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{}
            Start-Sleep 2
            $cwin = WinByTitle 'عميل للبيع' 10
            if($cwin){
              $pn = BizPickCombo $cwin 'CsCustomer' '*Synthetic Customer*'
              if(-not $pn){ $pn = BizPickCombo $cwin 'CsCustomer' '' }
              Say "L451INFO sale-link: customer chosen [$pn]"
              if($pn -and (BizInvoke $cwin 'CsUseNext')){ Start-Sleep 1; $attached = $true }
              else { try{ $cwin.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{} }
            }
          }
        }
        if(-not $attached){ Say "L451CASE sale-link notexecuted=no customer could be attached to the next sale (cart rows=$c1)"; $script:l451Cases++; $script:l451Skip++ }
        else {
          $forOk = L451Db "UPDATE customers SET active=0 WHERE name='Synthetic Customer'" 'sale-link'
          if(-not $forOk){ Say 'L451CASE sale-link notexecuted=the synthetic customer could not be deactivated, so the link failure could not be forced'; $script:l451Cases++; $script:l451Skip++ }
          else {
            $paid = JnInvoke 'Pay'
            Start-Sleep 1
            [void](JnYes 'l451-sale-link-confirm')
            Start-Sleep 3
            $md = FindModal
            L451ReadDialog 'sale-link' $md 'تم حفظ البيع لكن لم يربط بالعميل' @('Customer not found')
            if($md){ [void](ModalDismiss 'l451-sale-link') }
            Say "L451INFO sale-link: pay pressed=$paid, modal was $([bool]$md)"
          }
        }
      }
    }
  }catch{ Say "L451CASE sale-link notexecuted=the sale case threw before it could read anything: $($_.Exception.Message)"; $script:l451Cases++; $script:l451Skip++ }

  # ---- 10. the restore drill: a FAILED verdict, read on screen, plus the record that must survive the fix
  # l453 stops this screen printing RestoreDrillResult.Message raw. Two things about forcing it come from the
  # source rather than from a guess: a folder with NO backup throws "No backup file was found in the folder."
  # before any verdict is decided, and that throw reaches the window's generic error path, so the FAILED sentence
  # would never appear; and ListBackups only picks up ^pharmacy-backup-\d{8}-\d{6}(-\d+)?\.db$, so the planted
  # file has to carry that name and be something the integrity check rejects.
  # The record is asserted as it actually is: Audit(s, "RESTORE_DRILL_FAIL", Path.GetFileName(latest)) writes the
  # backup file name as the reference, and the raw exception only ever lived in the result message the screen
  # printed. So the assertion is that the row still exists with that file name, which is what proves the fix
  # cleaned the screen without silencing the audit. Writing the raw exception into the record is a separate item
  # with its own reasoning (Main, 5:21 AM), not a property this fix has to protect.
  try{
    $drillDir = Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL\l451-drill'
    New-Item -ItemType Directory -Force -Path $drillDir | Out-Null
    $planted = Join-Path $drillDir 'pharmacy-backup-20990101-000000.db'
    Set-Content -LiteralPath $planted -Value 'not a database, and the integrity check has to reject it' -Encoding ascii
    if(-not (L451Db "INSERT INTO meta(key,value) VALUES('ops_backup_folder','$drillDir') ON CONFLICT(key) DO UPDATE SET value=excluded.value" 'drill-folder')){
      Say 'L451CASE drill notexecuted=the backup folder could not be pointed at the planted file'; $script:l451Cases++; $script:l451Skip++
    } else {
      $bw = $null
      if(Get-Command BizOpen -ErrorAction SilentlyContinue){ $bw = BizOpen 'BusinessToolsButton' 'أدوات الأعمال' }
      if(-not $bw){ Say 'L451CASE drill notexecuted=the Business tools window did not open'; $script:l451Cases++; $script:l451Skip++ }
      else {
        if(Get-Command BizSelectTab -ErrorAction SilentlyContinue){ [void](BizSelectTab $bw 'صحة النسخ الاحتياطي') }
        $dr = ById $bw 'BtRestoreDrill' 6
        if(-not $dr){ Say 'L451CASE drill notexecuted=BtRestoreDrill was not found on the backup tab'; $script:l451Cases++; $script:l451Skip++ }
        else {
          try{ $dr.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "L451INFO drill invoke: $($_.Exception.Message)" }
          $dout = ''
          $dend = (Get-Date).AddSeconds(60)
          do{
            Start-Sleep 2
            $de = ById $bw 'BtRestoreDrillResult' 1
            $dout = if($de){ [string]$de.Current.Name } else { '' }
          }while(-not ((L451Norm $dout).Contains((L451Norm 'فشل التمرين'))) -and (Get-Date) -lt $dend)
          L451Read 'drill' $bw 'فشل التمرين: النسخة لا تفتح أو غير سليمة' @('SQLite', 'not a database', 'Exception', 'file is not')
          $script:l451Cases++
          $py = L451Python
          $arow = ''
          if($py){
            $dbp = Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL\pharmacy.db'
            $arow = & $py $script:l451Force --db $dbp --sql "SELECT action, reference FROM audit WHERE action='RESTORE_DRILL_FAIL' ORDER BY rowid DESC LIMIT 1" 2>&1 | Out-String
          }
          Say ("L451AUDIT drill: " + ($arow.Trim() -replace '\r?\n',' | '))
          if(($arow -match 'RESTORE_DRILL_FAIL') -and ($arow -match 'pharmacy-backup-')){
            $script:l451Pass++
            Say 'L451VERDICT drill-audit verdict=passed the record still carries RESTORE_DRILL_FAIL with the backup file name as its reference (the screen was cleaned, the audit was not silenced)'
          } else {
            $script:l451Fail++
            Say 'L451VERDICT drill-audit verdict=failed the audit record no longer names the failed drill and the file it was made on'
          }
        }
        if(Get-Command BizCloseWin -ErrorAction SilentlyContinue){ BizCloseWin $bw 'أدوات الأعمال' }
      }
    }
  }catch{ Say "L451CASE drill notexecuted=the drill case threw before it could read anything: $($_.Exception.Message)"; $script:l451Cases++; $script:l451Skip++ }

  # ---- 11. the backup health line: the same class as the drill, on the same tab.
  # l457 (Main, 6:52 AM): this line printed the newest backup's file name and the verifier's English message. The
  # case forces a failed verify on the planted file the drill case already put in the folder, then reads the status
  # element itself, so another control's text cannot satisfy it.
  try{
    $hw = $null
    if(Get-Command BizOpen -ErrorAction SilentlyContinue){ $hw = BizOpen 'BusinessToolsButton' 'أدوات الأعمال' }
    if(-not $hw){ Say 'L451CASE backup-health-line notexecuted=the Business tools window did not open'; $script:l451Cases++; $script:l451Skip++ }
    else {
      if(Get-Command BizSelectTab -ErrorAction SilentlyContinue){ [void](BizSelectTab $hw 'صحة النسخ الاحتياطي') }
      $vfy = ById $hw 'BtBackupVerify' 6
      if(-not $vfy){ Say 'L451CASE backup-health-line notexecuted=BtBackupVerify was not found on the backup tab'; $script:l451Cases++; $script:l451Skip++ }
      else {
        $he0 = ById $hw 'BtBackupStatus' 2
        $hbefore = if($he0){ [string]$he0.Current.Name } else { '' }
        try{ $vfy.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "L451INFO backup-health-line invoke: $($_.Exception.Message)" }
        $hend = (Get-Date).AddSeconds(45)
        $hout = ''
        do{
          Start-Sleep 2
          $he = ById $hw 'BtBackupStatus' 1
          $hout = if($he){ [string]$he.Current.Name } else { '' }
        }while(-not ($hout.Length -gt 0 -and $hout -ne $hbefore) -and (Get-Date) -lt $hend)
        L451ReadElem 'backup-health-line' $hw 'BtBackupStatus' @('فشل آخر فحص','توجد نسخة أحدث لم تفحص','لم تفحص أبدا','سليمة','لا توجد نسخة','الفحص قديم') @('.db','pharmacy-backup','FAILED','OK:')
      }
      if(Get-Command BizCloseWin -ErrorAction SilentlyContinue){ BizCloseWin $hw 'أدوات الأعمال' }
    }
  }catch{ Say "L451CASE backup-health-line notexecuted=the health case threw before it could read anything: $($_.Exception.Message)"; $script:l451Cases++; $script:l451Skip++ }

  # ---- 7 and 8. the receipt logo: a file the app refuses, then a removal that cannot be written
  try{
    $ow = L451Ops
    if(-not $ow){ Say 'L451CASE logo-save notexecuted=the Operations window did not open'; $script:l451Cases++; $script:l451Skip++; Say 'L451CASE logo-remove notexecuted=the Operations window did not open'; $script:l451Cases++; $script:l451Skip++ }
    else {
      $tab = L451TabFor $ow 'OpsPickLogo'
      Say "L451INFO logo: tab holding the logo row [$tab]"
      $empty = Join-Path $env:TEMP 'l451-empty.png'
      Set-Content -LiteralPath $empty -Value '' -Encoding ascii
      $pk = ById $ow 'OpsPickLogo' 5
      if(-not $pk){ Say 'L451CASE logo-save notexecuted=OpsPickLogo was not found'; $script:l451Cases++; $script:l451Skip++ }
      else {
        try{ $pk.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{}
        $picked = L451PickFile $p.Id $empty 'logo-save'
        if(-not $picked){ Say 'L451CASE logo-save notexecuted=the file dialog could not be driven, so no file was chosen (a stuck dialog is not a pass)'; $script:l451Cases++; $script:l451Skip++ }
        else { Start-Sleep 2; L451Read 'logo-save' $ow 'لم يحفظ الشعار' @('empty') }
      }
      # 8: the removal cannot be written, and this is done last because it leaves the settings table broken
      if(L451Db 'ALTER TABLE meta RENAME COLUMN key TO key_x' 'logo-remove'){
        $clr = ById $ow 'OpsClearLogo' 5
        if($clr){ try{ $clr.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{}; Start-Sleep 2; L451Read 'logo-remove' $ow 'لم تتم إزالة الشعار' @('no such column') }
        else { Say 'L451CASE logo-remove notexecuted=OpsClearLogo was not found'; $script:l451Cases++; $script:l451Skip++ }
      } else { Say 'L451CASE logo-remove notexecuted=the settings table could not be renamed, so the removal failure could not be forced'; $script:l451Cases++; $script:l451Skip++ }
      L451Close $ow
    }
  }catch{
    foreach($c in @('logo-save','logo-remove')){
      Say "L451CASE $c notexecuted=the logo cases threw before they could read anything: $($_.Exception.Message)"
      $script:l451Cases++; $script:l451Skip++ } }

  # l459 (Main, 8:00 AM): the slice has a fixed set of cases and every one of them has to appear in the counter.
  # l457 printed cases=9 while three of the slice's cases never ran and were named in no line, so the block's own
  # count could not be read against the list. This reads back what the slice actually printed and names every case
  # that produced no outcome line at all, so the count and the case list agree whichever path the run takes.
  $expected = @('ageing','itemcard','card-save-readable-detail','card-open','card-save-technical','image-read',
                'sale-link','drill','drill-audit','backup-health-line','logo-save','logo-remove')
  $seen = @{}
  try{
    foreach($ln in @(Get-Content -LiteralPath $script:log -ErrorAction Stop | Select-Object -Skip $script:l451LogLen)){
      if(([string]$ln) -match 'L451(?:CASE|VERDICT)\s+([A-Za-z0-9._-]+)'){ $seen[$Matches[1]] = $true } }
  }catch{ Say "L451INFO forced-failures: this slice's own log could not be read back ($($_.Exception.Message)), so a case that printed nothing cannot be named here" }
  # l461 (Main, 11:38): a case that printed an outcome but is not in the list used to bump the counter silently, so a run
  # could print 13 against a 12-name list. Names seen and not expected are printed, and the may-appear list is explicit.
  $mayAppear = @('image-read-close')
  $unexpected = @($seen.Keys | Where-Object { ($expected -notcontains $_) } | Sort-Object)
  $unlisted = @($unexpected | Where-Object { $mayAppear -notcontains $_ })
  if($unexpected.Count -gt 0){ Say "L451INFO forced-failures: outcome lines were printed for name(s) not in the case list: [$($unexpected -join ',')]; of these, may-appear (counted in cases, outside the list): [$((@($unexpected | Where-Object { $mayAppear -contains $_ })) -join ',')], unexpected: [$($unlisted -join ',')]" }
  $missing = @($expected | Where-Object { -not $seen.ContainsKey($_) })
  foreach($c in $missing){
    Say "L451CASE $c notexecuted=no outcome line was printed for this case, so it is counted here rather than dropped: a case that does not run is not a pass"
    $script:l451Cases++; $script:l451Skip++ }
  Say "L451INFO forced-failures: the slice's case list has $($expected.Count) name(s), $($expected.Count - $missing.Count) of them printed an outcome line, and $($missing.Count) were named and counted by this check; the counter reads $($script:l451Cases) against $($expected.Count) listed name(s) plus $($unexpected.Count) extra name(s) seen"
  Say "L451RESULT forced-failures cases=$($script:l451Cases) passed=$($script:l451Pass) failed=$($script:l451Fail) notexecuted=$($script:l451Skip) rule_selftest=$rule halted=$($script:everHalted)"
  L451Fold 'forced-failures'
}

# The automatic backup is the one case that arrives on a timer: its target is stored, then the app's own five
# minute tick has to try it. It gets its own launch so the wait does not hold the other seven.
# l452 shapes two surfaces for this failure, so both are read: the main window's status line, and the backup
# settings screen's «آخر خطأ» line, which used to print BackupSettings.LastError raw (OpsWindow 733).
function SliceForcedBackup(){
  $script:l451Cases=0; $script:l451Pass=0; $script:l451Fail=0; $script:l451Skip=0
  Say '==== l451/l452 forced failure: the automatic backup, both surfaces ===='
  $set = L451Db "INSERT INTO meta(key,value) VALUES('ops_backup_folder','Z:\l451-no-such-drive\backups') ON CONFLICT(key) DO UPDATE SET value=excluded.value" 'backup-folder'
  if(-not $set){ $script:l451Cases=2; $script:l451Skip=2; Say 'L451RESULT forced-backup cases=2 passed=0 failed=0 notexecuted=2'; L451Fold 'forced-backup'; return }
  [void](L451Db "INSERT INTO meta(key,value) VALUES('ops_backup_last','2000-01-01T00:00:00.0000000+00:00') ON CONFLICT(key) DO UPDATE SET value=excluded.value" 'backup-due')
  Say 'L451INFO backup: the target is a drive that does not exist and the last success is in 2000, so the next tick is due'
  $hit = $null
  $end = (Get-Date).AddMinutes(6)
  do{
    Start-Sleep 10
    foreach($t in @(L451Texts $main)){ if((L451Norm $t).Contains((L451Norm 'فشل النسخ الاحتياطي التلقائي'))){ $hit = $t; break } }
    if(-not $hit){ $md2 = FindModal; if($md2){ foreach($t in @(WinBoxStatics $md2)){ if((L451Norm $t).Contains((L451Norm 'فشل النسخ الاحتياطي التلقائي'))){ $hit = $t; break } } } }
  }while(-not $hit -and (Get-Date) -lt $end)
  if(-not $hit){
    Say 'L451CASE backup-status-line notexecuted=no backup failure line appeared on the main window within 6 minutes, so nothing was read (an empty read is not a pass)'
    $script:l451Cases++; $script:l451Skip++
  } else {
    L451Read 'backup-status-line' $main 'فشل النسخ الاحتياطي التلقائي' @('Could not find', 'DirectoryNotFound', 'UnauthorizedAccess', 'IOException')
  }

  # the second surface: the backup settings screen's own last-error line
  $ow = L451Ops
  if(-not $ow){
    Say 'L451CASE backup-settings-line notexecuted=the Operations window did not open, so the last-error line could not be read'
    $script:l451Cases++; $script:l451Skip++
  } else {
    $found = $false
    try{
      $tc = New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty, [System.Windows.Automation.ControlType]::TabItem)
      foreach($tb in @($ow.FindAll($TS::Descendants, $tc))){
        try{ $tb.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ continue }
        Start-Sleep 1
        foreach($t in @(L451Texts $ow)){ if((L451Norm $t).Contains((L451Norm 'آخر خطأ'))){ $found = $true; break } }
        if($found){ Say "L451INFO backup-settings-line: the last-error line is on tab [$([string]$tb.Current.Name)]"; break }
      }
    }catch{}
    L451Read 'backup-settings-line' $ow 'آخر خطأ' @('Could not find', 'DirectoryNotFound', 'UnauthorizedAccess', 'IOException')
    L451Close $ow
  }
  Say "L451RESULT forced-backup cases=$($script:l451Cases) passed=$($script:l451Pass) failed=$($script:l451Fail) notexecuted=$($script:l451Skip) halted=$($script:everHalted)"
  L451Fold 'forced-backup'
}
