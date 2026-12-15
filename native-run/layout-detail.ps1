# l384 layout-detail v2: the app's own layout sweep captured twice on the same app process, once straight after login and once after the rail exercise (rail-only.ps1), with the detail behind the clipped-cell count written out for the POS lead. No app code is changed. Synthetic data only.
. (Join-Path $PSScriptRoot 'rail-only.ps1')
function LD_Trunc($t,$n){ $s=[string]$t; $s=($s -replace '[\r\n\t]+',' ').Trim(); if($s.Length -gt $n){ return $s.Substring(0,$n)+'...' } return $s }
# l493 (Main, 12:31 PM): the compact layout needs a 1024x700 DIP window, and every window the app records is measured against that
# floor here. Under it is honours_min=False, which counts as a fail of this block unless POS_WINDOW_FLOOR=measure-under-floor, the
# run that is deliberately the «تحت الحد الأدنى» measurement and decides nothing.
$script:MinWinW=1024; $script:MinWinH=700
$script:MinWinOnly=($env:POS_WINDOW_FLOOR -eq 'measure-under-floor')
# l493 (Main, 12:51 PM): a below-minimum measurement is a run that says out loud it is under the floor. The app reads
# POS_BELOW_MIN_MEASURE and writes expected_below_min into its record; the record and the flag have to agree, and a run that
# claims to be under the floor must actually land under it. Both are checked here, and either one counts as a fail of this block.
$script:BelowMin=($env:POS_BELOW_MIN_MEASURE -eq '1')
$script:HasWindowAssert=$false
# l496 (Main, 1:44 PM): the app writes its own window_assert into the record: the floor it declares, the floor it enforces at
# run time, the window it actually got, the work area it got it in, whether it says it honoured the floor, and whether it was
# told to expect to be under it. That field is the authority here, not a recomputation from the window_scroll entries, so it is
# read first and printed as one line. The window_scroll path below stays for a record that does not carry it.
function LD_TextList($w){
  # Every word the window exposes: each element's name, its value when it has one (a read-only TextBox keeps its text there) and its
  # document text when it offers a text pattern. The l506e runs showed both halves are needed: a TextBox hides its text from Name, and a
  # TextBlock with an explicit accessible name hides it from everything.
  $o=@()
  try{ foreach($e in @($w.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){
    try{ $n=[string]$e.Current.Name; if($n.Trim().Length -gt 0){ $o+=$n } }catch{}
    try{ $vp=$null; if($e.TryGetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern,[ref]$vp)){ $v=[string]$vp.Current.Value; if($v.Trim().Length -gt 0){ $o+=$v } } }catch{}
    try{ $tp=$null; if($e.TryGetCurrentPattern([System.Windows.Automation.TextPattern]::Pattern,[ref]$tp)){ $g=[string]$tp.DocumentRange.GetText(2000); if($g.Trim().Length -gt 0){ $o+=$g } } }catch{}
  } }catch{}
  return ,$o
}
function LD_WinText($w,$sec){
  # l506e: the dose sheet is a FlowDocument inside a FlowDocumentScrollViewer, so its words are not a Text control's Name. This read
  # takes the longest TextPattern range found anywhere in the window and, only when no element offers TextPattern, falls back to the
  # elements' own names. Both are driver-side reads of what the app painted, not an assumption about what it should say.
  $end=(Get-Date).AddSeconds($sec); $best=''
  do{
    $tpBest=''; $names=@()
    try{ foreach($e in @($w.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){
      try{ $tp=$e.GetCurrentPattern([System.Windows.Automation.TextPattern]::Pattern); $g=[string]$tp.DocumentRange.GetText(20000); if($g.Length -gt $tpBest.Length){ $tpBest=$g } }catch{}
      try{ $n=[string]$e.Current.Name; if($n.Trim().Length -gt 0){ $names+=$n } }catch{}
    } }catch{}
    if($tpBest.Trim().Length -gt 0){ $best=$tpBest } elseif($names.Count -gt 0){ $best=($names -join "`n") }
    if($best.Trim().Length -gt 0){ return $best }
    Start-Sleep -Milliseconds 500
  }while((Get-Date) -lt $end)
  return $best
}
function LD_WindowAssert($tag,$js){
  $wa=$null; try{ if($js.PSObject.Properties['window_assert']){ $wa=$js.window_assert } }catch{}
  if(-not $wa){ return }
  $script:HasWindowAssert=$true
  $dw=0;$dh=0;$rw=0;$rh=0;$aw=0;$ah=0;$ww=0;$wh=0;$ok=$false;$ebm=$false;$why=''
  try{ $dw=[int]$wa.declared.w; $dh=[int]$wa.declared.h }catch{}
  try{ $rw=[int]$wa.runtime_min.w; $rh=[int]$wa.runtime_min.h }catch{}
  try{ $ww=[int]$wa.actual.w; $wh=[int]$wa.actual.h }catch{}
  try{ $aw=[int]$wa.work_area.w; $ah=[int]$wa.work_area.h }catch{}
  try{ $ok=[bool]$wa.ok }catch{}
  try{ $ebm=[bool]$wa.expected_below_min }catch{}
  try{ $why=[string]$wa.why }catch{}
  $sw=[math]::Max(0,($script:MinWinW-$ww)); $sh=[math]::Max(0,($script:MinWinH-$wh))
  $hm='honours_min=True'; if(-not $ok){ $hm='honours_min=False' }
  Say "WINDOWASSERT ${tag} source=record scale=$($js.scale_percent) declared=${dw}x${dh} runtime_min=${rw}x${rh} actual=${ww}x${wh} work_area=${aw}x${ah} shortfall=${sw}x${sh} $hm expected_below_min=$ebm why=[$why]"
  if(-not $ok -and -not $script:MinWinOnly){ Say "FAIL windowmin ${tag}: the app's own window_assert reads ok=False - actual=${ww}x${wh} against declared ${dw}x${dh}, work area ${aw}x${ah}"; $script:fails++ }
}
function LD_MinWindow($tag,$w,$where){
  if($script:HasWindowAssert){ return }
  $ww=0;$wh=0;$aw=0;$ah=0;$sc=0
  try{ $ww=[int]$w.window_size.w; $wh=[int]$w.window_size.h }catch{}
  try{ $aw=[int]$w.work_area.w; $ah=[int]$w.work_area.h }catch{}
  try{ $sc=[int]$w.scale }catch{}
  if($ww -le 0 -or $wh -le 0){ Say "WINDOWASSERT ${tag} ${where} NOTMEASURED: the record carries no window_size, so the floor cannot be checked"; return }
  $dw=[math]::Max(0,($script:MinWinW-$ww)); $dh=[math]::Max(0,($script:MinWinH-$wh))
  $ok=($ww -ge $script:MinWinW -and $wh -ge $script:MinWinH)
  $room=($aw -ge $script:MinWinW -and $ah -ge $script:MinWinH)
  $hm='honours_min=True'; if(-not $ok){ $hm='honours_min=False' }
  $roomTxt='room=True'; if(-not $room){ $roomTxt='room=False' }
  Say "WINDOWASSERT ${tag} ${where} scale=$sc declared=$($script:MinWinW)x$($script:MinWinH) actual=${ww}x${wh} shortfall=${dw}x${dh} work_area=${aw}x${ah} $roomTxt $hm"
  if($ok){
    if($script:BelowMin){ Say "FAIL belowmin ${tag} ${where} scale=$sc actual=${ww}x${wh} is at or above the declared $($script:MinWinW)x$($script:MinWinH) floor in a run named BELOW MINIMUM MEASUREMENT - the label and the measurement disagree"; $script:fails++ } }
  elseif($script:MinWinOnly){ Say "BELOWMIN ${tag} ${where} scale=$sc actual=${ww}x${wh} shortfall=${dw}x${dh} label=«تحت الحد الأدنى» - the under-the-floor measurement, not a verdict" }
  else { Say "FAIL windowmin ${tag} ${where} scale=$sc declared=$($script:MinWinW)x$($script:MinWinH) actual=${ww}x${wh} shortfall=${dw}x${dh} - the window is under the floor the compact layout needs, so this block cannot judge it"; $script:fails++ }
}
# l496 (Main, 1:02 PM): the items table's row proof. The app writes details_proof into its record; the harness reads it here,
# prints the four numbers it carries and the keys the record actually used, and prints NOTMEASURED when the field is absent -
# an absent field is never a pass. The reader is proved on a synthetic record before its zeroes are believed.
# l496 (Main, 1:46 PM): a version number is not proof that the exe is the code. The record can now carry build_sha and
# build_dirty; when it does, and this run was told which commit it expects, a different commit fails the block, because nothing
# the build measured can be attributed to the commit the run claims. A build that does not write the field yet says so as
# build_sha=absent and is not failed for it: the note is the record, and the first build that writes it is what starts the check.
# build_dirty=True is printed as its own line and does not fail: a tree with uncommitted changes is a caveat for the reader,
# not a mismatch of the sha it names.
function LD_BuildSha($tag,$js){
  $has=$false; $sha=''; $dirty='?'
  try{ if($js.PSObject.Properties['build_sha']){ $has=$true; $sha=([string]$js.build_sha).Trim() } }catch{}
  try{ if($js.PSObject.Properties['build_dirty']){ $dirty=[string]$js.build_dirty } }catch{}
  $want=([string]$env:POS_EXPECT_BUILD_SHA).Trim()
  if(-not $has){ Say "BUILDSHA ${tag}: build_sha=absent build_dirty=$dirty - this build does not write its commit into the record, so the exe cannot be tied to a commit from the record"; return }
  $cmp=''; $src=''
  if($want -ne ''){ $cmp=$want; $src='this run' }
  else {
    # l496 (Main, 1:47 PM): the claim has to be written in two places, not one. With no commit declared for the run, the
    # release's own description is the second place: a record that names a commit beside a release that names none is a
    # failure, not a pass, and a release that cannot be read is reported as what it is.
    $ctag=([string]$env:POS_CANDIDATE_TAG).Trim(); $repo=([string]$env:GITHUB_REPOSITORY).Trim(); $tok=([string]$env:GITHUB_TOKEN).Trim()
    if($ctag -eq '' -or $repo -eq ''){
      Say "FAIL buildsha ${tag}: build_sha=$sha is present, no commit is declared for this run and no candidate tag is configured, so the claim cannot be checked in a second place"; $script:fails++ }
    else {
      try{
        $hd=@{ 'Authorization'="Bearer $tok"; 'Accept'='application/vnd.github+json'; 'User-Agent'='ofag-harness' }
        $rel=Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/releases/tags/$ctag" -Headers $hd -TimeoutSec 30
        $body=[string]$rel.body
        $cands=@([regex]::Matches($body,'(?<![0-9a-fA-F])[0-9a-fA-F]{7,40}(?![0-9a-fA-F])') | ForEach-Object { $_.Value })
        # the asset name carries 8 hex of the exe hash and the hashes themselves are 64, so the full 40-hex commit is preferred
        # over whichever token happens to come first in the text.
        $full=@($cands | Where-Object { $_.Length -eq 40 })
        if($full.Count -gt 0){ $cands=$full }
        if($cands.Count -eq 0){ Say "FAIL buildsha ${tag}: build_sha=$sha is present but no commit is declared in the release $ctag - the claim has to be written in two places, not one"; $script:fails++ }
        else { $cmp=[string]$cands[0]; $src="release $ctag" }
      } catch { Say "FAIL buildsha ${tag}: build_sha=$sha is present and the release $ctag could not be read, so the claim cannot be checked: $($_.Exception.Message)"; $script:fails++ }
    }
  }
  if($cmp -ne ''){
    $a=$sha.ToLower(); $b=$cmp.ToLower()
    if($a -eq $b -or $a.StartsWith($b) -or $b.StartsWith($a)){ Say "BUILDSHA ${tag}: build_sha=$sha build_dirty=$dirty declared=$cmp from=$src MATCH" }
    else { Say "FAIL buildsha ${tag}: the record says build_sha=$sha and $src declares $cmp - the published exe is not the build this run claims, so nothing it measured can be attributed to that commit"; $script:fails++ }
  }
  if($dirty -match '(?i)^true$'){
    Say "BUILDDIRTY ${tag}: the build says build_dirty=True - it was built from a tree with uncommitted changes, so its bytes are not the commit it names"
    Say "FAIL builddirty ${tag}: a dirty build cannot match any commit, so this run's numbers cannot be attributed to code"; $script:fails++ }
}
function LD_DetailProofRead($dp){
  $o=[ordered]@{grids_with_hidden_columns='?';proved='?';found='?';missing='?';no_row='?';duplicate_grids='?';grids_measured_more_than_once='?';rule=''}
  foreach($k in @('grids_with_hidden_columns','proved','found','missing','no_row','duplicate_grids','grids_measured_more_than_once')){
    try{ if($dp.PSObject.Properties[$k]){ $o[$k]=[string]$dp.$k } }catch{} }
  try{ if($dp.PSObject.Properties['rule']){ $o.rule=[string]$dp.rule } }catch{}
  return $o
}
function LD_DetailProofSelfTest($tag){
  $syn=[pscustomobject]@{grids_with_hidden_columns=6;proved=6;found=5;missing=0;no_row=0;duplicate_grids=3;rule='synthetic'}
  $r=LD_DetailProofRead $syn
  $ok=(([string]$r.grids_with_hidden_columns -eq '6') -and ([string]$r.missing -eq '0') -and ([string]$r.duplicate_grids -eq '3'))
  Say "DETAILSPROOF-SELFTEST ${tag}: reader_ok=$ok grids_with_hidden_columns=$($r.grids_with_hidden_columns) missing=$($r.missing) duplicate_grids=$($r.duplicate_grids) - a synthetic record of 6 hidden, 0 missing, 3 repeated read back as those numbers"
  if(-not $ok){ Say "FAIL detailsproof ${tag}: the reader did not read a synthetic record, so its numbers on the real one are not trusted"; $script:fails++ }
}
# l500 (Main, 3:19 PM): a grid that hides a column and does not draw the details line hides that value from the cashier for good.
# The l499 below-minimum record showed it twice: CustomersGrid hid حد الائتمان = 1000 and DraftGrid hid its review note, and neither drew a
# line to carry them. The record already names every measured grid under hidden_columns, so the rule is checked on every grid the record
# names and not on the two that happened to be missing in one run. Three states per grid, because a grid with no realised row cannot show
# whether it draws a line: readable, unreadable (a value that exists is not on any line), unproven (no row, so the rule could not be observed).
function LD_HiddenEntries($js){
  $h=@(); try{ if($js.PSObject.Properties['hidden_columns']){ $h=@($js.hidden_columns) } }catch{}
  $out=@()
  foreach($e in $h){
    if(-not $e){ continue }
    $win=''; $grid=''; $dl='?'; $hid=@(); $rs='?'; $fd='?'; $mi='?'; $nv='?'; $ul='?'; $ln=''
    try{ $win=[string]$e.window }catch{}
    try{ $grid=[string]$e.grid }catch{}
    try{ $dl=[string]$e.details_line }catch{}
    try{ if($e.PSObject.Properties['hidden']){ $hid=@($e.hidden) } }catch{}
    try{ $p=$e.details_proof; if($p){ $rs=[string]$p.rows_seen; $fd=[string]$p.found; $mi=[string]$p.missing; $nv=[string]$p.no_value
      # l502 (Main, 3:40 PM): the l500 record also counts a value drawn without its header apart (found_unlabeled) and keeps the drawn
      # line's own text. Both are read here so the log carries them and neither a renamed field nor an absent one can pass silently.
      if($p.PSObject.Properties['found_unlabeled']){ $ul=[string]$p.found_unlabeled } elseif($p.PSObject.Properties['unlabeled']){ $ul=[string]$p.unlabeled }
      if($p.PSObject.Properties['line']){ $ln=[string]$p.line } } }catch{}
    $out+=[pscustomobject]@{window=$win;grid=$grid;hidden=$hid;details_line=$dl;rows_seen=$rs;found=$fd;missing=$mi;no_value=$nv;unlabeled=$ul;line=$ln} }
  return $out
}
function LD_HiddenVerdict($entries){
  # one row per distinct table: a table measured twice is counted once, and the pass whose details line was drawn is the one taken.
  $by=@{}
  foreach($e in $entries){ $k="$($e.window)|$($e.grid)"; if(-not $by.ContainsKey($k)){ $by[$k]=@() }; $by[$k]+=$e }
  $rows=@(); $unreadable=@(); $unproven=@()
  foreach($k in @($by.Keys)){
    $g=@($by[$k])
    # l503d (Main, 5:47 PM): the pass whose details line was drawn is taken first; when no pass drew one, the pass with a realised row is
    # taken next, because the rule is about a table that hid a column AND has a row. Taking the first entry instead let a duplicate's empty
    # pass stand for the whole table: on run 48576235476 the control took SuppliersGrid's rows_seen=0 pass, read not_applicable where it had
    # to read unreadable, and the control reported itself failed. The record's own two entries are [rows_seen=0 details_line=False,
    # rows_seen=1 details_line=True] in that order, so the first entry was the empty one.
    $take=$g[0]
    foreach($x in $g){ if([string]$x.details_line -match '(?i)^true$'){ $take=$x; break } }
    if(-not ([string]$take.details_line -match '(?i)^true$')){
      foreach($x in $g){ $r0=0; [void][int]::TryParse([string]$x.rows_seen,[ref]$r0); if($r0 -gt 0){ $take=$x; break } } }
    $hid=@($take.hidden)
    $mi=0; [void][int]::TryParse([string]$take.missing,[ref]$mi)
    $rs=0; [void][int]::TryParse([string]$take.rows_seen,[ref]$rs)
    $drawn=([string]$take.details_line -match '(?i)^true$')
    $v='readable'
    # a table with no realised row cannot show whether it draws the line, so the rule does not apply to it (Main, 3:21 PM).
    if($rs -eq 0){ $v='not_applicable'; $unproven+=[string]$take.grid }
    elseif($mi -gt 0){ $v='unreadable'; $unreadable+=[string]$take.grid }
    elseif($hid.Count -gt 0 -and -not $drawn){ $v='unreadable'; $unreadable+=[string]$take.grid }
    $ulN=0; [void][int]::TryParse([string]$take.unlabeled,[ref]$ulN)
    $rows+=[pscustomobject]@{grid=[string]$take.grid;passes=$g.Count;hidden=($hid -join '|');details_line=[string]$take.details_line;rows_seen=[string]$take.rows_seen;found=[string]$take.found;missing=[string]$take.missing;no_value=[string]$take.no_value;unlabeled=[string]$take.unlabeled;line=[string]$take.line;verdict=$v} }
  return [pscustomobject]@{distinct=$by.Count;unreadable=@($unreadable);unproven=@($unproven);rows=$rows}
}
function LD_HiddenLine($tag,$js){
  $entries=LD_HiddenEntries $js
  if($entries.Count -eq 0){ return $null }
  $v=LD_HiddenVerdict $entries
  foreach($r in $v.rows){
    $lt=[string]$r.line; $lc=$lt.Length
    if($lc -gt 120){ $lt=$lt.Substring(0,120)+'...' }
    Say "HIDDENLINE ${tag} grid=$($r.grid) passes=$($r.passes) hidden=[$($r.hidden)] details_line=$($r.details_line) rows_seen=$($r.rows_seen) found=$($r.found) missing=$($r.missing) no_value=$($r.no_value) unlabeled=$($r.unlabeled) line_chars=$lc line=[$lt] verdict=$($r.verdict)" }
  $u=if($v.unreadable.Count -gt 0){ $v.unreadable -join ',' } else { 'none' }
  $n=if($v.unproven.Count -gt 0){ $v.unproven -join ',' } else { 'none' }
  $w=if($v.unreadable.Count -gt 0){ 'FAIL' } elseif($v.unproven.Count -gt 0){ 'PASS-WITH-NOT-APPLICABLE' } else { 'PASS' }
  $ulT=0; foreach($r in $v.rows){ $x=0; [void][int]::TryParse([string]$r.unlabeled,[ref]$x); $ulT=$ulT+$x }
  Say "HIDDENLINE ${tag} SUMMARY distinct_grids=$($v.distinct) readable=$($v.distinct - $v.unreadable.Count - $v.unproven.Count) unreadable=$($v.unreadable.Count) [$u] not_applicable_no_row=$($v.unproven.Count) [$n] unlabeled_total=$ulT -> $w"
  return $v
}
function LD_HiddenRule($tag,$js,$listCount){
  # l504r (Main, 7:25 AM): an empty hidden_columns list and an absent one are different facts, and until now this reader refused both
  # with the same sentence. The app writes a hidden_rule block beside the list, so the reader reads which one it has: state
  # ran_no_table_hides_a_column with tables_measured above zero means the rule ran over every table and none hides a column, so the
  # list is empty because there was nothing to list. A rule that did not run, a block whose counts contradict its own state, and a
  # state this reader does not know all stay failures: an unchecked rule is still not a pass.
  $hr=$null; try{ if($js.PSObject.Properties['hidden_rule']){ $hr=$js.hidden_rule } }catch{}
  if(-not $hr){ return [pscustomobject]@{present=$false;state='absent';list_present='?';ran='?';measured='?';hiding='?';ok=$false;why='the record carries no hidden_rule block, so whether the rule ran is not readable from the record, and an unreadable rule is not a pass'} }
  $st=''; $tm='?'; $th='?'; $lp='?'; $ran='?'
  try{ $st=[string]$hr.state }catch{}
  try{ $tm=[string]$hr.tables_measured }catch{}
  try{ $th=[string]$hr.tables_hiding }catch{}
  try{ $lp=[string]$hr.list_present }catch{}
  try{ $ran=[string]$hr.ran }catch{}
  Say "HIDDENRULE ${tag} state=[$st] ran=$ran list_present=$lp tables_measured=$tm tables_hiding=$th hidden_columns_entries=$listCount"
  $tmN=-1; $thN=-1; [void][int]::TryParse($tm,[ref]$tmN); [void][int]::TryParse($th,[ref]$thN)
  if($st -eq 'not_run'){ return [pscustomobject]@{present=$true;state=$st;list_present=$lp;ran=$ran;measured=$tm;hiding=$th;ok=$false;why="the record says the rule did not run (hidden_rule state=not_run, ran=$ran), so nothing was checked and an unchecked rule is not a pass"} }
  if($st -eq 'ran_no_table_hides_a_column'){
    if($listCount -gt 0){ return [pscustomobject]@{present=$true;state=$st;list_present=$lp;ran=$ran;measured=$tm;hiding=$th;ok=$false;why="the record carries $listCount table(s) in hidden_columns and its hidden_rule block says no table hides a column, so the list and the block disagree"} }
    if(($tm -notmatch '^[0-9]+$') -or ($th -notmatch '^[0-9]+$')){ return [pscustomobject]@{present=$true;state=$st;list_present=$lp;ran=$ran;measured=$tm;hiding=$th;ok=$false;why="the hidden_rule block says $st and its counts are not both numbers (tables_measured=$tm tables_hiding=$th), so the claim cannot be checked"} }
    if($tmN -le 0){ return [pscustomobject]@{present=$true;state=$st;list_present=$lp;ran=$ran;measured=$tm;hiding=$th;ok=$false;why="the hidden_rule block says no table hides a column and tables_measured=$tmN, so it measured no table at all, which is not the same as measuring every table and finding none"} }
    if($thN -ne 0){ return [pscustomobject]@{present=$true;state=$st;list_present=$lp;ran=$ran;measured=$tm;hiding=$th;ok=$false;why="the hidden_rule block says no table hides a column and tables_hiding=$thN, so the block contradicts itself"} }
    return [pscustomobject]@{present=$true;state=$st;list_present=$lp;ran=$ran;measured=$tm;hiding=$th;ok=$true;why=''} }
  if($st -eq 'ran_with_hidden_columns'){ if($listCount -gt 0){ return [pscustomobject]@{present=$true;state=$st;list_present=$lp;ran=$ran;measured=$tm;hiding=$th;ok=$true;why=''} }
    return [pscustomobject]@{present=$true;state=$st;list_present=$lp;ran=$ran;measured=$tm;hiding=$th;ok=$false;why="the hidden_rule block says the rule ran and tables_hiding=$th, and no hidden_columns list came with it, so the list and the block disagree"} }
  return [pscustomobject]@{present=$true;state=$st;list_present=$lp;ran=$ran;measured=$tm;hiding=$th;ok=$false;why="the hidden_rule block carries state=[$st], which this reader does not know, and an unknown state is not a pass"}
}
function LD_HiddenLineEmpty($tag,$hr){
  # the empty-list branch: a PASS only when the record proves the rule ran over at least one table and no table hides a column.
  if($hr.ok){ Say "PASS hiddenline ${tag}: the rule ran and no table hides a column - hidden_rule state=$($hr.state) tables_measured=$($hr.measured) tables_hiding=$($hr.hiding) list_present=$($hr.list_present), so the hidden_columns list is empty because there was nothing to list"; return }
  Say "FAIL hiddenline ${tag}: $($hr.why) - hidden_columns entries=0, hidden_rule present=$($hr.present) state=[$($hr.state)] tables_measured=$($hr.measured) tables_hiding=$($hr.hiding)"; $script:fails++
}
function LD_HiddenLineControl($tag,$js,$live){
  # the negative control: take the details line off a grid that draws it, with the numbers that grid would then carry, and the same
  # reader must name that grid as unreadable. A reader that does not flip on that copy is not trusted to say PASS on the real record.
  if(-not $live){ return }
  $subj=''
  foreach($r in $live.rows){ if(([string]$r.details_line -match '(?i)^true$') -and ([string]$r.verdict -eq 'readable')){ $subj=[string]$r.grid; break } }
  if($subj -eq ''){
    if($live.unreadable.Count -eq 0 -and $live.unproven.Count -eq 0){ Say "FAIL hiddenline ${tag}: the reader returned a pass and no grid in the record draws a details line, so the control could not be run and the pass is not trusted"; $script:fails++ }
    else { Say "HIDDENLINE-SELFTEST ${tag} NOTEXECUTED: no grid in this record draws a details line, so there was nothing to take off for the control; the gate above is already not a pass" }
    return }
  $copy=@(); try{ $copy=@($js.hidden_columns | ConvertTo-Json -Depth 8 | ConvertFrom-Json) }catch{ $copy=@() }
  if($copy.Count -eq 0){ Say "FAIL hiddenline ${tag}: the record could not be copied for the control"; $script:fails++; return }
  $flipped=0
  foreach($e in $copy){ if(([string]$e.grid) -eq $subj){ $e.details_line=$false; try{ $e.details_proof.found=0; $e.details_proof.missing=@($e.hidden).Count; $e.details_proof.no_value=0 }catch{}; $flipped++ } }
  if($flipped -eq 0){ Say "FAIL hiddenline ${tag}: the control subject [$subj] is not in the copied list"; $script:fails++; return }
  $v=LD_HiddenVerdict (LD_HiddenEntries ([pscustomobject]@{hidden_columns=$copy}))
  $named=@($v.unreadable | Where-Object { $_ -eq $subj }).Count
  $ok=(($named -ge 1) -and ($v.unreadable.Count -eq ($live.unreadable.Count + 1)))
  Say "HIDDENLINE-SELFTEST ${tag}: control=removed_details_line_from=[$subj] entries_flipped=$flipped unreadable_before=$($live.unreadable.Count) unreadable_after=$($v.unreadable.Count) named_in_failing_list=$named control_ok=$ok"
  if(-not $ok){ Say "FAIL hiddenline ${tag}: the reader did not name [$subj] unreadable when its details line was taken off, so its verdict on the real record is not trusted"; $script:fails++ }
}
function LD_ProvedRule($tag,$js,$names){
  # l503b (Main, 5:05 PM): the record's own two numbers are checked here, and this rule fires even when the app's gate says PASS and even when
  # the two implementations agree: a hidden column's value that was found and not proved is not guaranteed to be readable on that window.
  # proved counts tables and found counts values, so they are never compared to each other (Main, 5:06 PM): the rule is proved=0 with found>0,
  # the one case where nothing on the window was proved. The table that carries the unproven value is named from hidden_columns, and every line
  # says where the name came from, because the gate's numbers are totals with no names beside them.
  $lines=@(); $applied=0; $failed=0; $nm=@(); $notread=0
  $dpe=@()
  try{ if($js.PSObject.Properties['details_proof']){ $d0=$js.details_proof
      if($d0 -is [string]){ try{ if(([string]$d0).Trim()){ $d0=$d0 | ConvertFrom-Json } }catch{} }
      if($d0){ try{ if($d0.PSObject.Properties['tables']){ $dpe=@($d0.tables) } else { $dpe=@($d0) } }catch{ $dpe=@() } } } }catch{}
  $pn=if($names.Count -gt 0){ $names -join ',' } else { 'unnamed' }
  $pi=0
  foreach($e in $dpe){
    $pi++
    $pv=$null; $fv=$null
    try{ if($e.PSObject.Properties['proved']){ $t=0; if([int]::TryParse([string]$e.proved,[ref]$t)){ $pv=$t } } }catch{}
    try{ if($e.PSObject.Properties['found']){ $t=0; if([int]::TryParse([string]$e.found,[ref]$t)){ $fv=$t } } }catch{}
    if(($null -eq $pv) -or ($null -eq $fv)){ $notread++
      $lines+="PROVEDCHECK ${tag} entry $pi NOTREAD: the record carries no numeric proved/found pair on this entry, so the proved rule was not applied to it - this is not a pass"; continue }
    $applied++
    $uv='no'; if(($pv -eq 0) -and ($fv -gt 0)){ $uv='yes' }
    $lines+="PROVEDCHECK ${tag} entry $pi proved=$pv found=$fv unproved=$uv fail_tables=[$pn] named_from=hidden_columns"
    if(($pv -eq 0) -and ($fv -gt 0)){ $failed++
      $lines+="FAIL dpgate ${tag}: PROVED-0 proved=0 found=$fv - the record found a hidden column's value and proved none of them, so no value on this window is guaranteed to be readable; the gate's own numbers say not-proved, and a value that is not proved does not pass [tables=$pn from hidden_columns]"
      foreach($x in @($names)){ $nm+=[string]$x } }
  }
  return [pscustomobject]@{lines=$lines;applied=$applied;failed=$failed;names=$nm;notread=$notread}
}
function LD_ProvedSelftest($tag){
  # l503c (Main, 5:07 PM): a green run does not prove this rule. If the app is fixed and the real record comes back with proved>0, the rule never
  # fires and its silence would read as agreement. So the same rule is run here on a synthetic record that carries proved=0 and found=1 with one
  # grid whose details line was not drawn, and the control is met only when it fires and names that grid. A control that does not fire counts as
  # not executed, never as a pass.
  $synHc=@([pscustomobject]@{grid='SyntheticGrid';details_line=$false;hidden=@('synthetic');details_proof=[pscustomobject]@{rows_seen='1';found='0';missing='0';no_value='1'}})
  # l503d (Main, 5:47 PM): rows_seen lives inside details_proof in the record, and the reader reads it from there. Written on the entry
  # instead it was read as absent, the grid came back not_applicable, and the control failed on its own bookkeeping rather than on the rule
  # (run 48576235476 printed unreadable_from_hidden_columns=[] for this reason).
  $hv=LD_HiddenVerdict (LD_HiddenEntries ([pscustomobject]@{hidden_columns=$synHc}))
  $syn=[pscustomobject]@{details_proof=[pscustomobject]@{grids_with_hidden_columns='1';proved='0';found='1';missing='0';no_row='0'};hidden_columns=$synHc}
  $r=LD_ProvedRule 'SELFTEST' $syn @($hv.unreadable)
  $named=0; foreach($x in @($r.names)){ if([string]$x -eq 'SyntheticGrid'){ $named++ } }
  $ok=(($r.applied -ge 1) -and ($r.failed -ge 1) -and ($named -ge 1))
  Say "PROVEDCHECK-SELFTEST ${tag}: synthetic_record grids_with_hidden_columns=1 proved=0 found=1 unreadable_from_hidden_columns=[$(@($hv.unreadable) -join ',')] -> applied=$($r.applied) failed=$($r.failed) named=[$(@($r.names) -join ',')] named_the_grid=$named selftest_ok=$ok"
  if(-not $ok){ Say "PROVEDCHECK-SELFTEST ${tag} NOTEXECUTED: the proved rule did not fire on a synthetic record carrying proved=0 and found=1 [applied=$($r.applied) failed=$($r.failed) named_the_grid=$named], so the rule is not proven by this run and its silence on the real record is not a pass"; $script:notexec++ }
}
function LD_DetailProofGate($tag,$js,$hl){
  # l501 (Main, 3:30 PM): the rule now lives in the app (DetailsProof.Gate) and the record carries its verdict. That verdict is the source of
  # truth and a FAIL fails the run. The HIDDENLINE reader above stays as a cross-check on the same rule and is not a second judge: two
  # implementations of one rule that disagree is a fault in itself, so a disagreement fails the run and says so instead of one side being
  # taken and the other absorbed. A record that carries no gate at all is reported as gate_absent and is not a pass.
  LD_ProvedSelftest $tag
  $g=$null; $src='details_proof_gate'
  try{ if($js.PSObject.Properties['details_proof_gate']){ $g=$js.details_proof_gate } }catch{}
  if($g -is [string]){ try{ if(([string]$g).Trim()){ $g=$g | ConvertFrom-Json } }catch{} }
  if(-not $g){
    try{ if($js.PSObject.Properties['details_proof']){ $d2=$js.details_proof; if($d2 -and $d2.PSObject.Properties['gate']){ $g=$d2.gate; $src='details_proof.gate' } } }catch{} }
  if(-not $g){
    Say "DPGATE ${tag} gate_absent: the record carries no details_proof_gate, so the app's own verdict for the hidden-column rule is not in the record - this is not a pass"
    $script:notexec++
    return }
  $v='?'; $ap='?'; $ps='?'; $fa='?'; $ft=@()
  try{ $v=[string]$g.verdict }catch{}
  try{ $ap=[string]$g.applicable }catch{}
  try{ $ps=[string]$g.passed }catch{}
  try{ $fa=[string]$g.failed }catch{}
  try{ if($g.PSObject.Properties['fail_tables']){ $ft=@($g.fail_tables) } }catch{}
  $keys=''; try{ $keys=(@($g.PSObject.Properties.Name) -join ',') }catch{}
  $ftTxt=if($ft.Count -gt 0){ ($ft -join ',') } else { 'none' }
  Say "DPGATE ${tag}: record_verdict=$v record_applicable=$ap record_passed=$ps record_failed=$fa record_fail_tables=[$ftTxt] source=$src keys=[$keys]"
  $appFail=($v -match '(?i)^fail$')
  if($appFail){ Say "FAIL dpgate ${tag}: the app's own gate says FAIL for the hidden-column rule [$ftTxt] - a column the cashier cannot read on this window"; $script:fails++ }
  # l501b (Main, 3:36 PM): the record's numbers and the numbers this reader derives are printed on separate lines under separate names, so a
  # difference between the two implementations is readable straight from the log without opening the record.
  $myFail=$false; $myN=0; $myNames=@(); $myDistinct='?'; $myNa=0; $myUl=0
  if($hl){ $myN=$hl.unreadable.Count; $myNames=@($hl.unreadable); $myNa=$hl.unproven.Count; $myDistinct=[string]$hl.distinct
    foreach($rr in $hl.rows){ $x=0; [void][int]::TryParse([string]$rr.unlabeled,[ref]$x); $myUl=$myUl+$x }
    if($myN -gt 0){ $myFail=$true } }
  $dv=if($myFail){'FAIL'}else{'PASS'}
  $dap='?'; $dps='?'
  if($hl){ $dap=[string]([int]$hl.distinct - [int]$hl.unproven.Count); $dps=[string]([int]$hl.distinct - [int]$hl.unreadable.Count - [int]$hl.unproven.Count) }
  Say "DPGATE ${tag}: derived_verdict=$dv derived_applicable=$dap derived_passed=$dps derived_failed=$myN derived_unreadable=$myN derived_not_applicable_no_row=$myNa derived_distinct=$myDistinct derived_unlabeled_total=$myUl derived_fail_tables=[$($myNames -join ',')] derived_from=hidden_columns"
  # l503b/c (Main, 5:05-5:07 PM): a value the record says it found and did not prove is not a pass. On the l500 run the app's gate returned
  # PASS on an entry carrying proved=0 and found=1, so no value on that window was proved to be drawn and the run still read green. The rule
  # itself is LD_ProvedRule above, and the selftest at the top of this function runs the same rule on a synthetic record, so this run proves the
  # rule fired whether the real record turns out red or green.
  $pr=LD_ProvedRule $tag $js $myNames
  foreach($pl in @($pr.lines)){ Say $pl }
  for($pk=0; $pk -lt [int]$pr.failed; $pk++){ $script:fails++ }
  if([int]$pr.notread -gt 0){ $script:notexec++ }
  if([int]$pr.applied -eq 0){ Say "PROVEDCHECK ${tag} NOTAPPLIED: no details_proof entry in this record carries a numeric proved/found pair, so the proved rule was not applied to this record - this is not a pass"; $script:notexec++ }

  $a=@($ft | ForEach-Object { [string]$_ } | Sort-Object)
  $b=@($myNames | ForEach-Object { [string]$_ } | Sort-Object)
  $namesAgree=(($a -join ',') -eq ($b -join ','))
  $countsAgree=$true; $why=@()
  if(($fa -match '^[0-9]+$') -and $hl){ if([int]$fa -ne $myN){ $countsAgree=$false; $why+="failed $fa vs unreadable $myN" } }
  if(($ap -match '^[0-9]+$') -and $hl){ if([int]$ap -ne [int]$dap){ $countsAgree=$false; $why+="applicable $ap vs derived $dap" } }
  if(($ps -match '^[0-9]+$') -and $hl){ if([int]$ps -ne [int]$dps){ $countsAgree=$false; $why+="passed $ps vs derived $dps" } }
  if(($appFail -ne $myFail) -or (-not $namesAgree) -or (-not $countsAgree)){
    $whyTxt=if($why.Count -gt 0){ $why -join '; ' } else { 'the two disagree on the verdict or on the tables named' }
    Say "FAIL dpgate ${tag}: DISAGREE record_verdict=$v record_failed=$fa [$ftTxt] derived_verdict=$dv derived_unreadable=$myN [$($myNames -join ',')] why=[$whyTxt] - two implementations of one rule that disagree is a fault, not a tie to be broken silently"; $script:fails++ }
  else { Say "DPGATE ${tag} AGREE: record_verdict=$v [$ftTxt] and derived_verdict=$dv [$($myNames -join ',')] name the same tables and the same counts" }
}
function LD_DetailProof($tag,$js){
  LD_DetailProofSelfTest $tag
  $hlist=LD_HiddenEntries $js
  $dp=$null
  try{ if($js.PSObject.Properties['details_proof']){ $dp=$js.details_proof } }catch{}
  if($dp -is [string]){ try{ if(([string]$dp).Trim()){ $dp=$dp | ConvertFrom-Json } }catch{} }
  $items=@()
  if(-not $dp){
    # the hidden-column gate below still runs: a record that carries no details_proof at all must not also skip the rule.
    Say "DETAILSPROOF ${tag} NOTMEASURED: the record carries no details_proof field, so the items table's row proof was not read and its absence is not a pass" }
  else {
    $items=@($dp)
    try{ if($dp.PSObject.Properties['tables']){ $items=@($dp.tables) } }catch{} }
  $i=0
  foreach($d in $items){
    $i++
    $r=LD_DetailProofRead $d
    # every scalar the record carries is printed as it is named there, so a renamed field is visible instead of silently '?'
    $parts=@(); try{ foreach($pp in @($d.PSObject.Properties)){ if($pp.Name -eq 'rule'){ continue }; if($pp.Value -is [System.Array]){ continue }; $parts+="$($pp.Name)=$($pp.Value)" } }catch{}
    Say "DETAILSPROOF ${tag} SUMMARY entry $i $($parts -join ' ')"
    $moreTxt=[string]$r.grids_measured_more_than_once
    $dupNames=@(); $dupFrom=''
    try{ if($d.PSObject.Properties['duplicate_tables']){ $dupNames=@($d.duplicate_tables); $dupFrom='details_proof.duplicate_tables' } }catch{}
    if($hlist.Count -gt 0){
      $hk=@{}; foreach($he in $hlist){ $hk["$($he.window)|$($he.grid)"]=1 }
      $more=$hlist.Count - $hk.Count
      if($moreTxt -eq '?' -or $moreTxt -eq ''){ $moreTxt="$more computed_from=hidden_columns entries=$($hlist.Count) distinct=$($hk.Count)" }
      if($dupNames.Count -eq 0){
        $derived=@()
        foreach($he in $hlist){ $k="$($he.window)|$($he.grid)"; $c=0; foreach($hx in $hlist){ if("$($hx.window)|$($hx.grid)" -eq $k){ $c++ } }; if($c -gt 1 -and ($derived -notcontains [string]$he.grid)){ $derived+=[string]$he.grid } }
        $dupNames=@($derived); $dupFrom='hidden_columns' } }
    elseif($moreTxt -eq '?' -or $moreTxt -eq ''){ $moreTxt='? why=the record carries no per-table list to count it from' }
    $dupTxt=if($dupNames.Count -gt 0){ $dupNames -join ',' } else { 'none' }
    $dupSrc=if($dupFrom -ne ''){ $dupFrom } else { 'none' }
    Say "DETAILSPROOF ${tag} DUPCOUNTS entry $i duplicate_grids=$($r.duplicate_grids) grids_measured_more_than_once=$moreTxt duplicate_tables=[$dupTxt] duplicate_tables_from=$dupSrc"
    $keys=''; try{ $keys=(@($d.PSObject.Properties.Name) -join ',') }catch{}
    Say "DETAILSPROOF ${tag} FULL entry $i keys=[$keys] rule=[$($r.rule)] full=$($d | ConvertTo-Json -Compress -Depth 6)"
    $list=$null
    if($hlist.Count -gt 0){
      $groups=@{}
      foreach($he in $hlist){ $k="$($he.window)|$($he.grid)"; if(-not $groups.ContainsKey($k)){ $groups[$k]=@() }; $groups[$k]+=$he }
      $any=$false
      foreach($k in @($groups.Keys)){
        $g=@($groups[$k])
        $named=@($dupNames | Where-Object { [string]$_ -eq [string]$g[0].grid }).Count
        if($g.Count -lt 2 -and $named -eq 0){ continue }
        $any=$true
        $take=$g[0]
        foreach($x in $g){ if([string]$x.details_line -match '(?i)^true$'){ $take=$x; break } }
        $passes=@(); foreach($x in $g){ $passes+=("{0}:details_line={1},rows_seen={2},found={3},missing={4}" -f $x.grid,$x.details_line,$x.rows_seen,$x.found,$x.missing) }
        Say "HIDDENDUP ${tag} table=[$($take.grid)] passes=$($g.Count) columns_hidden=[$(@($take.hidden) -join ',')] details_line=[$($take.details_line)] taken=[the pass whose details line was drawn] source=$dupSrc passes_detail=[$($passes -join ' | ')]" }
      $dupN=[string]$r.duplicate_grids
      if(-not $any -and ($dupN -match '^[0-9]+$') -and ([int]$dupN -gt 0)){
        Say "HIDDENDUP ${tag} MISMATCH: the summary counts duplicate_grids=$dupN and the hidden_columns list of $($hlist.Count) entries holds no repeated table - the two parts of the record disagree" }
      if(-not $any -and ($dupN -match '^[0-9]+$') -and ([int]$dupN -eq 0)){ Say "HIDDENDUP ${tag}: duplicate_grids=0 and no table in the hidden_columns list is repeated, so there is nothing to name" } }
    else { foreach($nk in @('duplicates','duplicate_list','duplicate_tables','repeated','repeated_grids','grids','tables')){
      try{ if($d.PSObject.Properties[$nk] -and ($d.$nk -isnot [string])){ $list=@($d.$nk); break } }catch{} } }
    if($list -and $list.Count -gt 0){
      foreach($e in $list){
        $g=''; $ps=''; $ch=''; $dl=''; $tk=''
        try{ $g=[string]$e.grid }catch{}
        try{ $ps=[string]$e.passes }catch{}
        try{ $ch=[string]$e.columns_hidden }catch{}
        try{ $dl=[string]$e.details_line }catch{}
        try{ $tk=[string]$e.taken }catch{}
        Say "HIDDENDUP ${tag} table=[$g] passes=[$ps] columns_hidden=[$ch] details_line=[$dl] taken=[$tk] full=$($e | ConvertTo-Json -Compress -Depth 4)" } }
    elseif($hlist.Count -eq 0 -and ($r.duplicate_grids -match '^[0-9]+$') -and ([int]$r.duplicate_grids -gt 0)){
      Say "HIDDENDUP ${tag} NOTMEASURED: duplicate_grids=$($r.duplicate_grids) and the record carries neither a hidden_columns list nor any other per-table list, so which tables repeated is not readable from the record" }
  }
  $hl=LD_HiddenLine $tag $js
  $hlN=if($hl){ @($hl.rows).Count } else { 0 }
  $hr=LD_HiddenRule $tag $js $hlN
  if(-not $hl){
    LD_HiddenLineEmpty $tag $hr }
  else {
    if($hr.present -and ($hr.state -eq 'ran_no_table_hides_a_column' -or $hr.state -eq 'not_run')){
      Say "FAIL hiddenline ${tag}: the record carries $hlN table(s) in hidden_columns and its hidden_rule block says state=[$($hr.state)], so the list and the block disagree"; $script:fails++ }
    if($hl.unreadable.Count -gt 0){
      Say "FAIL hiddenline ${tag}: $($hl.unreadable.Count) grid(s) hide a column whose value is not on any details line [$($hl.unreadable -join ',')] - a cashier on this window cannot read that value at all"; $script:fails++ }
    if($hl.unproven.Count -gt 0){
      Say "HIDDENLINE ${tag} NOTAPPLICABLE: $($hl.unproven.Count) grid(s) hide a column and had no realised row [$($hl.unproven -join ',')], so the rule does not apply to them - not a failure and not a missing value (Main, 3:21 PM)" }
    LD_HiddenLineControl $tag $js $hl }
  LD_DetailProofGate $tag $js $hl
}
function LD_KeepRawRecord($tag,$js,$dest){
  # l504s (Main, 9:26 AM): when the app cannot parse its own record it writes a stub that names the raw file it failed on. Until now
  # the harness copied the stub and nothing else, so the malformed bytes died with the runner and the failure arrived without its
  # evidence - l504s named byte 652341 of a 772932-byte file and the bytes were gone. The raw file is kept beside the record now, and
  # a raw file that is named but absent is said out loud rather than passed over: silence here is the same evidence gap again.
  $rf=''; try{ if($js.PSObject.Properties['raw_file']){ $rf=[string]$js.raw_file } }catch{}
  $ji=''; try{ if($js.PSObject.Properties['json_invalid']){ $ji=[string]$js.json_invalid } }catch{}
  if($ji -eq '' -and $rf -eq ''){ return }
  if($rf -eq ''){ Say "RAWKEEP ${tag}: the record reports json_invalid but names no raw_file, so there is nothing to keep"; return }
  $src=$rf -replace '/','\'
  if(-not (Test-Path -LiteralPath $src)){ Say "RAWKEEP ${tag}: the record names raw_file=$rf and no such file exists on this runner, so its bytes were not kept"; return }
  $dst=Join-Path $dest 'layout-sweep-raw-unparsed.txt'
  try{ Copy-Item -LiteralPath $src -Destination $dst -Force
    Say "RAWKEEP ${tag}: the record did not parse, so the app's own raw file was kept as $dst ($((Get-Item -LiteralPath $dst).Length) bytes) json_invalid=[$ji]" }
  catch{ Say "RAWKEEP ${tag}: the record did not parse and copying raw_file=$rf failed: $($_.Exception.Message)" }
}
function LD_Collect($tag){
  $sf=$env:POS_UI_STATE; $lf="$sf.layout.json"; $ld="$sf.layout"
  $dest=Join-Path (Join-Path $OutDir 'layout-detail') $tag
  New-Item -ItemType Directory -Force -Path $dest | Out-Null
  if(Test-Path $lf){ Copy-Item $lf (Join-Path $dest 'layout-sweep-raw.json') -Force; Say "RAWCOPY ${tag}: the app's sweep file kept before parsing ($((Get-Item $lf).Length) bytes)" } else { Say "RAWCOPY ${tag}: no sweep file at $lf" }
  $js=$null; try{ $js=Get-Content $lf -Raw | ConvertFrom-Json }catch{ Say "RAWPARSE ${tag}: the app's sweep file did not parse: $($_.Exception.Message)" }
  if($js){ LD_KeepRawRecord $tag $js $dest }
  if($js){ $rs=''; $rf=''; try{ if($js.PSObject.Properties['records_serialized']){ $rs=[string]$js.records_serialized } }catch{}; try{ if($js.PSObject.Properties['record_failures']){ $rf=($js.record_failures | ConvertTo-Json -Compress -Depth 4) } }catch{}
    if($rs -ne '' -or $rf -ne ''){ Say "SERIALIZER ${tag}: records_serialized=$rs record_failures=$rf" }
    $rc=$null; try{ if($js.PSObject.Properties['record_check']){ $rc=$js.record_check } }catch{}
    if($rc){ $rcp=''; $rcg=''; try{ $rcp=[string]$rc.pages }catch{}; try{ $rcg=[string]$rc.geometry_tables }catch{}
      Say "RECORDCHECK ${tag}: the app parsed its own record before writing it - pages=$rcp geometry_tables=$rcg" }
    else { Say "RECORDCHECK ${tag}: no record_check in the record" }
    $arith=@(); try{ foreach($ap in $js.PSObject.Properties){ if(([string]$ap.Name) -match '(?i)found|measured|named|revealed|arithmetic'){ $arith+="$($ap.Name)=$($ap.Value | ConvertTo-Json -Compress -Depth 4)" } } }catch{}
    if($arith.Count -gt 0){ Say "ARITHMETIC ${tag}: $($arith -join ' ')" } else { Say "ARITHMETIC ${tag}: the record carries no found/measured/named/revealed fields" }
    foreach($rn in @('json_invalid','raw_file','raw_text_file','raw_path')){ try{ if($js.PSObject.Properties[$rn] -and ([string]$js.$rn) -ne ''){ Say "RECORDSTUB ${tag}: the app reports $rn = $($js.$rn)" } }catch{} } }
  if(-not $js -or $js.done -ne $true){ Say "FAIL layout-detail ${tag}: no finished sweep file"; $script:fails++; return $null } 
  $bmHas=$false; $bmRec=$false
  try{ if($js.PSObject.Properties['expected_below_min']){ $bmHas=$true; $bmRec=[bool]$js.expected_below_min } }catch{}
  if(-not $bmHas){ try{ if($js.PSObject.Properties['window_assert'] -and $js.window_assert.PSObject.Properties['expected_below_min']){ $bmHas=$true; $bmRec=[bool]$js.window_assert.expected_below_min } }catch{} }
  if($script:BelowMin){
    if(-not $bmHas){ Say "FAIL belowmin ${tag}: POS_BELOW_MIN_MEASURE=1 was passed to the app and the record carries no expected_below_min field, so this run cannot show it was told to run under the floor"; $script:fails++ }
    elseif(-not $bmRec){ Say "FAIL belowmin ${tag}: POS_BELOW_MIN_MEASURE=1 was passed and the record says expected_below_min=$bmRec - the flag and the record disagree"; $script:fails++ }
    else { Say "BELOWMIN ${tag}: flag=1 and the record says expected_below_min=True, so this run is the under-the-floor measurement" } }
  else {
    if($bmHas -and $bmRec){ Say "FAIL belowmin ${tag}: the record says expected_below_min=True and no POS_BELOW_MIN_MEASURE was passed - the flag and the record disagree"; $script:fails++ }
    else { Say "BELOWMIN ${tag}: flag not set; the record carries expected_below_min=$bmHas value=$bmRec" } } 
  LD_WindowAssert $tag $js
  LD_BuildSha $tag $js
  LD_DetailProof $tag $js
  $worst=Join-Path $dest 'worst-pages'; $allp=Join-Path $dest 'all-pages'; $dashp=Join-Path $dest 'dashboard-pages'
  # l496 (Main, 1:44 PM): the line above used to be glued to the $worst assignment with no separator, so $worst was never set
  # and the copy died on "Cannot bind argument to parameter 'Path' because it is null" with no word about which path. The four
  # paths are now named before they are used, and a missing one says its own name instead of the binder's sentence.
  $missing=@(); foreach($pr in @(@('dest',$dest),@('worst-pages',$worst),@('all-pages',$allp),@('dashboard-pages',$dashp))){ if(-not $pr[1]){ $missing+=$pr[0] } }
  if($missing.Count -gt 0){ Say "FAIL layout-detail ${tag}: the evidence paths are empty before the copy: $($missing -join ', ') (dest=[$dest] worst=[$worst] all=[$allp] dash=[$dashp]); this is a harness fault, not the app's"; $script:fails++; return $null }
  foreach($d in $dest,$worst,$allp,$dashp){ New-Item -ItemType Directory -Force -Path $d | Out-Null }
  Copy-Item $lf (Join-Path $dest 'layout-sweep.json') -Force
  if(Test-Path $ld){ Copy-Item -Path "$ld\*.png" -Destination $allp -Force -ErrorAction SilentlyContinue }
  $cells=@(); $rank=@(); $clippages=@()

  # l403: the cell list is now one row per unreachable column with its row count and its first realised cell, so its row count is a count of columns and must not be used as a cell count. The gate counts tables, from the two fields the record now carries.
  $twOut=-1; $twUn=-1; $twOutNames=@(); $twUnNames=@()
  try{ if($js.PSObject.Properties['tables_with_cells_outside']){ $v=$js.tables_with_cells_outside; if($v -is [string]){ $twOutNames=@($v -split ',' | Where-Object { $_.Trim() -ne '' }); $twOut=$twOutNames.Count } elseif($v -is [System.Array]){ $twOutNames=@($v); $twOut=$twOutNames.Count } else { $twOut=[int]$v } } }catch{}
  try{ if($js.PSObject.Properties['tables_with_cells_unreachable']){ $v=$js.tables_with_cells_unreachable; if($v -is [string]){ $twUnNames=@($v -split ',' | Where-Object { $_.Trim() -ne '' }); $twUn=$twUnNames.Count } elseif($v -is [System.Array]){ $twUnNames=@($v); $twUn=$twUnNames.Count } else { $twUn=[int]$v } } }catch{}
  if($twOut -ge 0){ Say "CELLTABLES ${tag}: tables_with_cells_outside=$twOut tables_with_cells_unreachable=$twUn - counted from the record's own fields, not from the rows of clipped-cells.csv" }
  else { Say "NOTEXECUTED cells: the record carries no tables_with_cells_outside field, so the gate cannot count tables" }

  # l408: the record's own numbers are read here and printed under names that say they are the record's, so a gate line can never print my own counter as if it were the record's field.
  $cot=''; $col_l=''; $lc=''; $um=-1; $ck=''; $recbad=@()
  try{ $cot=[string]$js.columns_outside_total }catch{}
  try{ $col_l=[string]$js.columns_outside_listed }catch{}
  try{ $lc=[string]$js.list_capped }catch{}
  try{ if($js.PSObject.Properties['unmeasured_tables']){ $um=@($js.unmeasured_tables).Count } }catch{}
  try{ $ck=[string]$js.cells_known }catch{}
  Say "RECORDCOLS ${tag}: columns_outside_total=[$cot] columns_outside_listed=[$col_l] list_capped=[$lc] - read from the record's own fields"
  if($cot -ne '' -and $col_l -ne '' -and $cot -ne $col_l -and $lc -ne 'True'){ Say "RECORDBAD ${tag}: columns_outside_listed=$col_l differs from columns_outside_total=$cot and list_capped is not true"; $recbad+="columns_outside_listed $col_l vs total $cot" }
  Say "RECORDCELLS ${tag}: cells_known=[$ck] unmeasured_tables=$um tables_unmeasured=$([string]$js.tables_unmeasured) tables_read_for_cells=$([string]$js.tables_read_for_cells) pages_read_for_cells=$([string]$js.pages_read_for_cells) cells_outside_viewport=$([string]$js.cells_outside_viewport) cells_unreachable=$([string]$js.cells_unreachable) cells_listed_total=$([string]$js.cells_listed_total)"
  if($um -gt 0){ Say "RECORDBAD ${tag}: unmeasured_tables holds $um entries"; $recbad+="unmeasured_tables holds $um entries" }
  if($ck -eq 'False'){ Say "RECORDBAD ${tag}: cells_known reads false"; $recbad+="cells_known false" }
  $rawtext=''; try{ $rawtext=Get-Content $lf -Raw }catch{}
  if($rawtext -ne ''){ if($rawtext -match '"clamp_count"'){ Say "RECORDCLAMP ${tag}: the record still carries a bare clamp_count key (l408 renames the app's own count fit_clamp_count and adds clamps_count)"; $recbad+="bare clamp_count key in the record" } else { Say "RECORDCLAMP ${tag}: no bare clamp_count key in the record" } }
  else { Say "RECORDCLAMP ${tag}: the raw sweep file could not be read, so the bare clamp_count key could not be checked" }
  $sideNames=@('SalesGrid','ShiftsGrid','SyncGrid','DraftGrid','CtrlRegGrid','AltGrid')
  $geoOutNames=@()
  foreach($pg in @($js.pages)){
    $c=@($pg.clipped); $pic=''; try{ $pic=[string]$pg.picture }catch{}; $leaf=''; if($pic){ $leaf=Split-Path $pic -Leaf }
    $cw=-1; $cc=-1; try{ if($pg.PSObject.Properties['clip_windows']){ $cw=[int]$pg.clip_windows.visible; $cc=[int]$pg.clip_windows.counted } }catch{}
    if($c.Count -gt 0){ $clippages+="$($pg.title)(p$($pg.index) $($c.Count))" }
    $rank+=[pscustomobject]@{ page_index=$pg.index; page=$pg.title; clipped_entries=$c.Count; picture=$leaf; scrolling_tables=((@($pg.scrolling)) -join ' ; '); clip_visible=$cw; clip_counted=$cc }
    foreach($s in $c){ $parts=([string]$s -split '\|',3); $grid=$parts[0]; $col=$(if($parts.Count -gt 1){ $parts[1] } else { '' }); $txt=$(if($parts.Count -gt 2){ $parts[2] } else { '' })
      $kind='cell text wider than its cell'; if($txt -match '^\[edge\] '){ $kind='cell partly outside the visible area (edge)'; $txt=$txt.Substring(7) } elseif($txt -match '\[need [0-9.]+ px, box'){ $kind='header: longest word wider than its box' }
      $cells+=[pscustomobject]@{ page_index=$pg.index; page=$pg.title; grid=$grid; column=$col; kind=$kind; text=(LD_Trunc $txt 90); row='not recorded by the app'; picture=$leaf } }
  }
  try{ $kn=@(); if(@($js.pages).Count -gt 0){ $kn=@($js.pages[0].PSObject.Properties.Name) }; Say "PAGEKEYS ${tag}: page fields in the sweep file: $($kn -join ',')" }catch{}
  $exc=@(); $gtab=0; $unreach=@(); $noscr=@(); $cutedge=@(); $prio=@(); $priomiss=@(); $selfbad=@(); $cutscroll=@(); $pagescroll=@()
  $prioNames=@('StockGrid','CustomersGrid','ShiftsGrid','SupUnassignedGrid','SuppliersGrid','ExpiryGrid','DraftGrid')
  foreach($pg2 in @($js.pages)){
    $geo=@()
    foreach($nm in @('geometry','tables','grids')){
      try{ if($pg2.PSObject.Properties[$nm]){ $gv=$pg2.$nm; if($gv -is [string]){ if(([string]$gv).Trim()){ $gv=$gv | ConvertFrom-Json } }; if($gv){ $geo=@($gv) } } }catch{}
    }
    if($pg2.PSObject.Properties['window_scroll']){ foreach($w in @($pg2.window_scroll)){ Say "WINDOWSCROLL ${tag} page $($pg2.index) [$($pg2.title)] window=[$($w.window)] tried=$($w.tried) widened_table=$($w.widened_table) scrollable=$($w.scrollable) before=$($w.before) after=$($w.after) moved=$($w.moved) outside_moved=$($w.outside_moved) restored=$($w.restored) full=$($w | ConvertTo-Json -Compress -Depth 6)"; LD_MinWindow $tag $w ("page $($pg2.index)") } }
    if($pg2.PSObject.Properties['no_columns']){ foreach($n in @($pg2.no_columns)){ Say "NOCOLUMNS ${tag} page $($pg2.index) [$($pg2.title)] grid=[$($n.grid)] left_out=$($n.left_out)" } }
    $pextra=@(); try{ foreach($pp in $pg2.PSObject.Properties){ if(([string]$pp.Name) -match '(?i)offset|moved|shift|push'){ $pextra+="$($pp.Name)=$($pp.Value)" } } }catch{}
    if($pextra.Count -gt 0){ Say "WINDOWPUSH ${tag} page $($pg2.index) [$($pg2.title)] $($pextra -join ' ')" }
    if($geo.Count -eq 0){ Say "PAGEGEOM ${tag} page $($pg2.index) [$($pg2.title)] no per-table geometry in the record" }
    foreach($g in $geo){
      $cols=''; $vis=''; $ins=''; $cut=''; $reach=''; $scr=''; $pscr=''; $soff=''; $ext=''; $vp=''; $gw=''; $pvp=''; $gname=''; $gdet=''
      try{ $cols=[string]$g.columns }catch{}; try{ $vis=[string]$g.visible_columns }catch{}; try{ $ins=[string]$g.visible_inside }catch{}
      try{ $cut=[string]$g.columns_cut_at_edge }catch{}; try{ $reach=[string]$g.reachable }catch{}; try{ $scr=[string]$g.scrolls }catch{}
      try{ $pscr=[string]$g.page_scrolls }catch{}; try{ $soff=[string]$g.scroll_offset }catch{}; try{ $ext=[string]$g.extent }catch{}
      try{ $vp=[string]$g.viewport }catch{}; try{ $gw=[string]$g.grid_width }catch{}; try{ $pvp=[string]$g.panel_viewport }catch{}
      try{ $gname=[string]$g.grid }catch{}; try{ $gdet=[string]$g.row_details }catch{}
      $wc=''; $cc=''; $ccn=''; $cln=-1; try{ $wc=[string]$g.widen_count }catch{}; try{ $cc=[string]$g.clamp_count }catch{}; if($cc -eq ''){ try{ $cc=[string]$g.fit_clamp_count }catch{} }; try{ $ccn=[string]$g.clamps_count }catch{}; try{ if($g.PSObject.Properties['clamps']){ $cln=@($g.clamps).Count } }catch{}
      $rstate=''; $rwhy=''; $pm=''; $pvw=''; $paw=''; $parw=''
      try{ $rstate=[string]$g.reach_state }catch{}; try{ $rwhy=[string]$g.reach_why }catch{}; try{ $pm=[string]$g.panel_measured }catch{}
      try{ $pvw=[string]$g.panel_viewport_width }catch{}; try{ $paw=[string]$g.panel_actual_width }catch{}; try{ $parw=[string]$g.parent_width }catch{}; $gco=''; try{ $gco=[string]$g.columns_outside }catch{}
      $rows=''; try{ if($g.PSObject.Properties['rows']){ $rows=[string]$g.rows } }catch{}
      if($rows -ne ''){ Say "ROWCOUNT ${tag} page $($pg2.index) [$($pg2.title)] grid=[$gname] rows=$rows" }
      $gextra=@(); try{ foreach($gp in $g.PSObject.Properties){ if(([string]$gp.Name) -match '(?i)offset|moved|shift|push|outside'){ $gextra+="$($gp.Name)=$($gp.Value)" } } }catch{}
      if($gextra.Count -gt 0){ Say "WINDOWPUSH ${tag} page $($pg2.index) [$($pg2.title)] grid=[$gname] $($gextra -join ' ')" }
      $cby=''; $pwd=''; $ovr=''; try{ $cby=[string]$g.clip_by }catch{}; try{ $pwd=[string]$g.parent_width }catch{}; try{ $ovr=[string]$g.overflow_right }catch{}
      Say "PAGEGEOM ${tag} page $($pg2.index) [$($pg2.title)] grid=[$gname] widen_count=$wc clamp_count=$cc columns=$cols visible_columns=$vis visible_inside=$ins cut_at_edge=$cut reachable=$reach scrolls=$scr page_scrolls=$pscr scroll_offset=$soff extent=$ext viewport=$vp grid_width=$gw panel_viewport=$pvp clip_by=$cby parent_width=$pwd overflow_right=$ovr row_details=$gdet clamps_count=$ccn clamps_entries=$cln reach_state=[$rstate]"
      if($gco -match '^[0-9]+$' -and [int]$gco -gt 0){ $geoOutNames+="$gname(p$($pg2.index))" }
      if($sideNames -contains $gname){ Say "REACHSIDE ${tag} page $($pg2.index) [$($pg2.title)] grid=[$gname] reach_state=[$rstate] reach_why=[$rwhy] panel_measured=[$pm] panel_viewport_width=[$pvw] panel_actual_width=[$paw] parent_width=[$parw]" }
      if($rstate -eq 'reachable' -and $rwhy -match '^\s*not reachable'){ Say "RECORDBAD ${tag} page $($pg2.index) grid=[$gname] reach_state says reachable while its own sentence opens 'not reachable'"; $recbad+="$gname(p$($pg2.index)) state and sentence disagree" }
      if($rstate -match '^(not reachable|unreachable|no)$' -and $rwhy -match '^\s*reachable'){ Say "RECORDBAD ${tag} page $($pg2.index) grid=[$gname] reach_state says $rstate while its own sentence opens 'reachable'"; $recbad+="$gname(p$($pg2.index)) state and sentence disagree" }
      if($rwhy -match 'panel viewport 0 px' -and $pm -ne 'True' -and $parw -match '^[0-9.]+$' -and [double]$parw -gt 0){ Say "RECORDBAD ${tag} page $($pg2.index) grid=[$gname] the sentence quotes a panel viewport of 0 px while the record says the panel was not measured and the parent is $parw px wide"; $recbad+="$gname(p$($pg2.index)) zero panel in sentence beside parent $parw" }
      if($cln -ge 0 -and $ccn -match '^[0-9]+$' -and [int]$ccn -ne $cln){ Say "RECORDBAD ${tag} page $($pg2.index) grid=[$gname] clamps_count=$ccn but the clamps list holds $cln entries"; $recbad+="$gname(p$($pg2.index)) clamps_count $ccn vs $cln entries" }
      if($cln -gt 0){ Say "RECORDCLAMP ${tag} page $($pg2.index) grid=[$gname] clamps_count=[$ccn] clamps_entries=$cln - a clamp moved this table's numbers, so the count and the list must agree" }
      $coln=-1; try{ $coln=[int]$cols }catch{ $coln=-1 }
      if($coln -gt 0){ $gtab++ } elseif($cols -ne ''){ Say "ZEROCOL ${tag} page $($pg2.index) [$($pg2.title)] grid=[$gname] columns=$cols - a table with no columns, not counted as a measured table" }
      if($reach -ne '' -and $reach -ne 'True'){ Say "UNREACH ${tag} page $($pg2.index) [$($pg2.title)] grid=[$gname] columns=$cols visible_inside=$ins scrolls=$scr - the table does not read as reachable"; $unreach+="$gname(p$($pg2.index))" }
      $isPrio=($prioNames -contains $gname)
      if($ins -ne '' -and $cols -ne ''){ try{ if([int]$ins -lt [int]$cols -and $scr -ne 'True' -and -not $isPrio){ Say "WIDENOSCROLL ${tag} page $($pg2.index) [$($pg2.title)] grid=[$gname] columns=$cols visible_inside=$ins scrolls=$scr - columns off screen and no scroller"; $noscr+="$gname(p$($pg2.index) [$($pg2.title)] $ins/$cols)" } }catch{} }
      if($ins -ne '' -and $cols -ne ''){ try{ if([int]$ins -gt [int]$cols){ Say "SELFBAD ${tag} page $($pg2.index) [$($pg2.title)] grid=[$gname] columns=$cols visible_inside=$ins - the inside count exceeds the column count, so the measurement is broken"; $selfbad+="$gname(p$($pg2.index) inside=$ins>columns=$cols)" } }catch{} }
      if($cut -ne ''){ try{ if([int]$cut -ne 0){
        if($scr -eq 'True'){ Say "CUTNOTE ${tag} page $($pg2.index) [$($pg2.title)] grid=[$gname] columns_cut_at_edge=$cut overflow_right=$ovr scrolls=True - a column is partly visible at the edge of a scrolling table, ordinary scrolling, not a failure"; $cutscroll+="$gname(p$($pg2.index) cut=$cut)" }
        else { Say "CUTEDGE ${tag} page $($pg2.index) [$($pg2.title)] grid=[$gname] columns_cut_at_edge=$cut overflow_right=$ovr scrolls=False - a column nobody can reach"; $cutedge+="$gname(p$($pg2.index) $cut)"
          if($ovr -eq '0'){ Say "SELFBAD ${tag} page $($pg2.index) [$($pg2.title)] grid=[$gname] columns_cut_at_edge=$cut overflow_right=0 scrolls=False - a column is cut, nothing overflows and there is no scroller" } } } }catch{} }
      if($vis -ne '' -and $cols -ne ''){ try{ if([int]$vis -lt [int]$cols){ $exc+="$gname(p$($pg2.index) $cols/$vis)" } }catch{} }
      if($pscr -eq 'True' -and $gw -ne '' -and $pvp -ne ''){ try{ if([int]$gw -gt [int]$pvp){ Say "PAGESCROLL ${tag} page $($pg2.index) [$($pg2.title)] grid=[$gname] grid_width=$gw panel_viewport=$pvp page_scrolls=True - the window scrolls sideways instead of the table's own area"; $pagescroll+="$gname(p$($pg2.index) $gw/$pvp)" } }catch{} }
      if($prioNames -contains $gname){ $prio+=[pscustomobject]@{ grid=$gname; page=$pg2.index; page_title=[string]$pg2.title; widen_count=$wc; clamp_count=$cc; columns=$cols; visible_columns=$vis; visible_inside=$ins; cut_at_edge=$cut; reachable=$reach; scrolls=$scr; extent=$ext; viewport=$vp } }
    }
  }
  foreach($pn in $prioNames){ if(-not (@($prio | Where-Object { $_.grid -eq $pn }))){ $priomiss+=$pn } }
  # l409: the columns-outside total must have a list behind it, and the listed count must be the sum the lists actually carry, not the total computed a second time.
  $otl=@(); try{ if($js.PSObject.Properties['outside_tables']){ $otl=@($js.outside_tables) } }catch{}
  $otSum=0; $otNames=@()
  foreach($oe in $otl){ $on=''; try{ $on=[string]$oe.grid }catch{}; $oc=0; try{ $oc=[int]$oe.columns_outside }catch{}; $op=''; try{ $op=[string]$oe.page }catch{}; $otSum+=$oc; $otNames+="$on@[$op]=$oc" }
  Say "RECORDOUTSIDE ${tag}: outside_tables holds $($otl.Count) entries, outside_tables_listed=$([string]$js.outside_tables_listed), their columns_outside sum to $otSum - $($otNames -join ' ; ')"
  Say "RECORDOUTSIDE ${tag}: geometry entries that carry columns outside: $($geoOutNames.Count) - $($geoOutNames -join ' ; ')"
  $listSum=$otSum
  foreach($le in @($js.unmeasured_tables)){ try{ $listSum+=[int]$le.columns_outside }catch{} }
  foreach($le in @($js.unreachable_tables)){ try{ $listSum+=[int]$le.columns_outside }catch{} }
  Say "RECORDOUTSIDE ${tag}: the three lists carry columns_outside summing to $listSum against columns_outside_listed=[$col_l] and columns_outside_total=[$cot]"
  if($cot -match '^[0-9]+$' -and [int]$cot -gt 0 -and $otl.Count -eq 0){ Say "RECORDBAD ${tag}: columns_outside_total is $cot and outside_tables names no table"; $recbad+="no outside_tables entries beside a total of $cot" }
  if($col_l -match '^[0-9]+$' -and [int]$col_l -ne $listSum){ Say "RECORDBAD ${tag}: columns_outside_listed=$col_l is not the sum the three lists carry ($listSum)"; $recbad+="columns_outside_listed $col_l vs list sum $listSum" }
  foreach($gn in $geoOutNames){ $gonly=($gn -replace '\(p[0-9]+\)$',''); $named=$false; foreach($oe in $otl){ try{ if([string]$oe.grid -eq $gonly){ $named=$true; break } }catch{} }; if(-not $named){ Say "RECORDBAD ${tag}: $gn carries columns outside and is named in no outside_tables entry"; $recbad+="$gn has columns outside but no list entry" } }
  $wsmoved=@(); $wsoutside=@()
  try{ $wsall=@(); if($js.PSObject.Properties['window_scroll']){ $wsall=@($js.window_scroll) }
    foreach($w in $wsall){ Say "WINDOWSCROLL ${tag} sweep window=[$($w.window)] tried=$($w.tried) widened_table=$($w.widened_table) scrollable=$($w.scrollable) before=$($w.before) after=$($w.after) moved=$($w.moved) outside_moved=$($w.outside_moved) restored=$($w.restored) full=$($w | ConvertTo-Json -Compress -Depth 6)"
      LD_MinWindow $tag $w "sweep"
      if([string]$w.moved -eq 'True'){ $wsmoved+="$($w.window)" }
      if([string]$w.outside_moved -eq 'True'){ $wsoutside+="$($w.window)" } }
    Say "WINDOWSCROLL ${tag} sweep: windows_tried=$($wsall.Count) moved=$($wsmoved.Count) outside_moved=$($wsoutside.Count)"
  }catch{}
  try{ if($js.PSObject.Properties['no_columns']){ $ncall=@($js.no_columns); $ncnames=@($ncall | ForEach-Object { "$($_.grid)@[$($_.window)]" }); Say "NOCOLUMNS ${tag} sweep: $($ncall.Count) table(s) left out for having no columns - $($ncnames -join ' ; ')" } }catch{}
  if($wsoutside.Count -gt 0){ Say "WINDOWMOVEDLIST ${tag}: $($wsoutside -join ' ; ')" }
  Say "GEOMCHECK ${tag}: tables_read=$gtab tables_with_hidden_columns=$($exc.Count)"
  if($exc.Count -eq 0){ Say "EXCEPTIONS ${tag}: none - every table in this sweep shows every column it has" } else { Say "EXCEPTIONS ${tag}: $($exc.Count) hidden-column record(s), informational under the l392 gate - $($exc -join ' ')" }
  foreach($p in $prio){ Say "PRIORITY7 ${tag} page $($p.page) [$($p.page_title)] grid=[$($p.grid)] widen_count=$($p.widen_count) clamp_count=$($p.clamp_count) columns=$($p.columns) visible_columns=$($p.visible_columns) visible_inside=$($p.visible_inside) cut_at_edge=$($p.cut_at_edge) reachable=$($p.reachable) scrolls=$($p.scrolls) extent=$($p.extent) viewport=$($p.viewport)" }
  if($priomiss.Count -eq 0){ Say "PRIORITY7 ${tag}: all seven priority grids appear in the records" } else { Say "PRIORITY7 ${tag}: MISSING from the records - $($priomiss -join ' ')" }
  if($unreach.Count -gt 0){ Say "UNREACHLIST ${tag}: $($unreach -join ' ')" }
  if($noscr.Count -gt 0){ Say "WIDENOSCROLLLIST ${tag}: $($noscr -join ' ')" }
  if($cutedge.Count -gt 0){ Say "CUTEDGELIST ${tag}: $($cutedge -join ' ')" }
  if($cutscroll.Count -gt 0){ Say "CUTNOTELIST ${tag}: $($cutscroll -join ' ') (partial columns on scrolling tables, not failures)" }
  if($pagescroll.Count -gt 0){ Say "PAGESCROLLLIST ${tag}: $($pagescroll -join ' ')" }
  if($clippages.Count -gt 0){ Say "CLIPPAGE ${tag}: $($clippages.Count) page(s) with a column outside the viewport - $($clippages -join ' ') (detail only: the gate counts tables_with_cells_unreachable, which reads $twUn)" }
  foreach($c1 in $cells){ Say "CLIPPAGELIST ${tag} page $($c1.page_index) [$($c1.page)] grid=$($c1.grid) column=[$($c1.column)] kind=[$($c1.kind)] picture=$($c1.picture)" }
  $gatepass=($unreach.Count -eq 0 -and $noscr.Count -eq 0 -and $cutedge.Count -eq 0 -and $priomiss.Count -eq 0 -and $selfbad.Count -eq 0 -and $pagescroll.Count -eq 0 -and $twUn -eq 0 -and $recbad.Count -eq 0)
  Say "SELFCHECK ${tag}: broken_measurements=$($selfbad.Count)"
  if($selfbad.Count -gt 0){ Say "SELFBADLIST ${tag}: $($selfbad -join ' ')" }
  Say "GEOMGATE ${tag}: pass=[$gatepass] tables_read=$gtab unreachable=$($unreach.Count) wide_no_scroll=$($noscr.Count) columns_cut_at_edge=$($cutedge.Count) cut_at_edge_scrolling=$($cutscroll.Count) page_scrolls=$($pagescroll.Count) priority_missing=$($priomiss.Count) broken_measurements=$($selfbad.Count) hidden_column_records=$($exc.Count) tables_with_cells_outside=$twOut tables_with_cells_unreachable=$twUn record_columns_outside_total=[$cot] record_columns_outside_listed=[$col_l] record_list_capped=[$lc] clipped_rows_listed=$($cells.Count) pages_with_cells_outside=$($clippages.Count)"
  if($recbad.Count -gt 0){ Say "FAIL layout-detail ${tag}: the record contradicts itself in $($recbad.Count) place(s) - $($recbad -join ' ; ')"; $script:fails++ }
  if(-not $gatepass){ Say "FAIL layout-detail ${tag}: layout gate failed - unreachable=$($unreach.Count) wide_no_scroll=$($noscr.Count) cut_at_edge=$($cutedge.Count) page_scrolls=$($pagescroll.Count) priority_missing=$($priomiss.Count) broken_measurements=$($selfbad.Count) tables_with_cells_unreachable=$twUn"; $script:fails++ }
  $rank=@($rank | Sort-Object -Property clipped_entries -Descending)
  $rank | Export-Csv -Path (Join-Path $dest 'page-ranking.csv') -NoTypeInformation -Encoding UTF8
  $cells | Export-Csv -Path (Join-Path $dest 'clipped-cells.csv') -NoTypeInformation -Encoding UTF8
  $top=@($rank | Where-Object { $_.clipped_entries -gt 0 } | Select-Object -First 12); $k=0
  foreach($t in $top){ $k++; if($t.picture){ $src=Join-Path $ld $t.picture; if(Test-Path $src){ Copy-Item $src (Join-Path $worst (('{0:00}-' -f $k) + $t.picture)) -Force } } }
  $st=@(); $stt=StateRead; if($stt -and $stt.PSObject.Properties['settle']){ $st=@($stt.settle) }
  Set-Content -Path (Join-Path $dest 'tablefit-settle.txt') -Value $st -Encoding UTF8
  Say "LAYOUTSWEEP ${tag}: [cell measure, scope=$($js.clip_scope), NOT the child walk] pages=$($js.pages_checked) pages_with_cut_text=$($js.pages_with_cut_text) scale=$($js.scale_percent) clipped_entries=$($cells.Count) clip_scope=$($js.clip_scope) tablefit_lines_in_state_file=$($st.Count) worst_pictures=$(@(Get-ChildItem $worst -Filter *.png -ErrorAction SilentlyContinue).Count) all_pictures=$(@(Get-ChildItem $allp -Filter *.png -ErrorAction SilentlyContinue).Count)"
  # l462 (Main, 2:53 PM): the child walk's own figures were only in the sweep file, so the run log showed the cell
  # measure's zero and none of the child walk's counts. A field that is absent prints NOTMEASURED, never 0.
  $cwNames=@('pages_measured','pages_capped','pages_with_child_cut','child_cut','child_scrollable','child_cut_selftest')
  $cwAbsent=@($cwNames | Where-Object { -not $js.PSObject.Properties[$_] })
  if($cwAbsent.Count -gt 0){ Say "LAYOUTSWEEP-CHILD ${tag}: [child walk, scope=child text element vs nearest clipping ancestor] NOTMEASURED fields absent from the sweep file: $($cwAbsent -join ',')" }
  else {
    $cwSt=$js.child_cut_selftest; $cwOk=$false; $cwDet=''; try{ $cwOk=[bool]$cwSt.ok; $cwDet=[string]$cwSt.detail }catch{}
    $cwP0=@($js.child_cut | Where-Object { [string]$_.page -like 'page 00*' }).Count
    Say "LAYOUTSWEEP-CHILD ${tag}: [child walk, scope=child text element vs nearest clipping ancestor, NOT the cell measure] scale=$($js.scale_percent) pages_measured=$($js.pages_measured) pages_capped=$($js.pages_capped) pages_with_child_cut=$($js.pages_with_child_cut) child_cut=$(@($js.child_cut).Count) child_scrollable=$(@($js.child_scrollable).Count) page00_child_cut=$cwP0 selftest_ok=$cwOk selftest=[$cwDet]"
    if(-not $cwOk){ Say "L451INFO LAYOUTSWEEP-CHILD ${tag}: the child walk's self-test did not pass, so its counts are not trusted" } }
  $pairs=@($rank | Where-Object { $_.clip_visible -ge 0 } | ForEach-Object { "($($_.clip_visible) visible/$($_.clip_counted) counted)" } | Sort-Object -Unique)
  Say "CLIPSCOPE ${tag}: clip_scope=$($js.clip_scope) pages=$($rank.Count) windows_seen_vs_counted_per_page=$($pairs -join ' ')"
  foreach($t in ($rank | Select-Object -First 12)){ Say "LAYOUTRANK ${tag} page $($t.page_index) [$($t.page)] clipped_entries=$($t.clipped_entries) clip_windows=$($t.clip_visible)/$($t.clip_counted) scrolling=[$($t.scrolling_tables)] picture=$($t.picture)" }
  foreach($c0 in ($cells | Select-Object -First 300)){ Say "CLIPPED ${tag} page $($c0.page_index) [$($c0.page)] grid=$($c0.grid) column=[$($c0.column)] kind=[$($c0.kind)] text=[$($c0.text)]" }
  foreach($l in ($st | Select-Object -First 300)){ Say "TABLEFIT ${tag} $l" }
  $dash=@($js.pages | Where-Object { $_.PSObject.Properties['dashboard_pages'] })
  foreach($d in $dash){
    $dw=''; try{ $dw=("window=$($d.window.w)x$($d.window.h) workarea=[$($d.window.workarea -join ',')]") }catch{ $dw='window=not recorded' }
    Say "DASHBOARD ${tag} page $($d.index) [$($d.title)] cut=$([bool]$d.cut) $dw clip_windows=$($d.clip_windows.visible)/$($d.clip_windows.counted) dashboard_pages=$(@($d.dashboard_pages).Count)"
    foreach($dp in @($d.dashboard_pages)){
      $dcl=@($dp.clipped); $dsc=@($dp.scrolling); $dpic=[string]$dp.picture; $dlf=''; if($dpic){ $dlf=Split-Path $dpic -Leaf }
      $dgr=''; try{ $dgr=[string]$dp.grid }catch{}
      $dst=@(); try{ if($dp.PSObject.Properties['settle']){ $dst=@($dp.settle) } }catch{}
      $dpass=''; try{ $dpass=[string]$dp.pass }catch{}
      $dg=$null; try{ $gv=$dp.geometry; if($gv -is [string]){ if($gv.Trim()){ $dg=$gv | ConvertFrom-Json } } elseif($gv){ $dg=$gv } }catch{}
      $gcol='?'; $gvis='?'; $gdet='?'; $gscr='?'; $gext='?'; $gvp='?'
      if($dg){ try{ $gcol=$dg.columns; $gvis=$dg.visible_columns; $gdet=$dg.row_details; $gscr=$dg.scrolls; $gext=$dg.extent; $gvp=$dg.viewport }catch{} }
      Say "DASHBOARDTAB ${tag} pass=[$dpass] tab $($dp.tab) [$($dp.title)] grid=[$dgr] columns=$gcol visible_columns=$gvis row_details=$gdet scrolls=$gscr extent=$gext viewport=$gvp clipped_entries=$($dcl.Count) sideways_scroll=[$($dsc -join ',')] settle_lines=$($dst.Count) picture=$dlf"
      if(($gcol -ne '?') -and ($gvis -ne '?') -and ([int]$gvis -lt [int]$gcol)){ Say "DASHBOARDHIDDEN ${tag} pass=[$dpass] tab $($dp.tab) [$($dp.title)] grid=[$dgr] columns=$gcol visible_columns=$gvis - columns are hidden on this dashboard page" }
      if($dst.Count -eq 0){ Say "DASHBOARDSETTLE ${tag} tab $($dp.tab) [$($dp.title)] grid=[$dgr] EMPTY - no fit line yet, hidden columns unknown" }
      foreach($sl in ($dst | Select-Object -First 40)){ Say "DASHBOARDSETTLE ${tag} tab $($dp.tab) [$($dp.title)] grid=[$dgr] $sl" }
      foreach($x in $dcl){ Say "DASHBOARDCLIP ${tag} tab $($dp.tab) [$($dp.title)] $(LD_Trunc $x 160)" }
    }
    foreach($dp in @($d.dashboard_pages)){ $dpic=[string]$dp.picture; if($dpic){ $src=Join-Path $ld (Split-Path $dpic -Leaf); if(Test-Path $src){ Copy-Item $src (Join-Path $dashp (Split-Path $dpic -Leaf)) -Force } } }
  }
  if(Test-Path $ld){ foreach($f in @(Get-ChildItem -Path $ld -Filter 'page-150-*.png' -ErrorAction SilentlyContinue)){ Copy-Item $f.FullName (Join-Path $dashp $f.Name) -Force } }
  if($dash.Count -eq 0){ Say "DASHBOARD ${tag}: no dashboard record in the sweep file" }
  $ss=@(); try{ if($js.PSObject.Properties['settle']){ $ss=@($js.settle) } }catch{}
  $ssr=@($ss | Where-Object { ([string]$_) -match '^RdbGrid_' })
  Say "SWEEPSETTLE ${tag}: sweep-level settle lines=$($ss.Count) RdbGrid_ lines=$($ssr.Count)"
  foreach($sl in ($ssr | Select-Object -First 40)){ Say "SWEEPSETTLE ${tag} $sl" }
  try{ $wl=@(); foreach($w in @(AllWinsDeep)){ try{ $wl+=("[{0}|{1}|{2},{3},{4}x{5}]" -f $w.Current.Name,$w.Current.ClassName,(SafeI $w.Current.BoundingRectangle.X),(SafeI $w.Current.BoundingRectangle.Y),(SafeI $w.Current.BoundingRectangle.Width),(SafeI $w.Current.BoundingRectangle.Height)) }catch{} }; Say "WINDOWS ${tag}: top-level windows of the app after this sweep ($($wl.Count)): $($wl -join ' ')" }catch{ Say "INFO layout-detail: window list failed: $($_.Exception.Message)" }
  try{ if($stt -and $stt.PSObject.Properties['windows']){ Say ("WINDOWSTATE ${tag}: app-reported windows " + (($stt.windows | ConvertTo-Json -Compress -Depth 4))) } }catch{}
  try{
    $fe=$null; try{ $fe=[System.Windows.Automation.AutomationElement]::FocusedElement }catch{}
    if($fe){ $fn=''; $fc=''; $fw='none'; try{ $fn=[string]$fe.Current.Name; $fc=[string]$fe.Current.ClassName }catch{}
      $wk=[System.Windows.Automation.TreeWalker]::ControlViewWalker; $qq=$fe; $hop=0
      while($qq -and $hop -lt 25){ $pa=$null; try{ $pa=$wk.GetParent($qq) }catch{}; if(-not $pa){ break }
        try{ $hnd=0; $hnd=[int]$pa.Current.NativeWindowHandle }catch{ $hnd=0 }
        try{ if($hnd -ne 0 -or $pa.Current.ControlType.ProgrammaticName -eq 'ControlType.Window'){ $fw=("[{0}|{1}]" -f $pa.Current.Name,$pa.Current.ClassName) } }catch{}
        $qq=$pa; $hop++ }
      Say "FOCUS ${tag}: focused element [$fn|$fc] top window $fw"
    } else { Say "FOCUS ${tag}: no focused element readable" }
  }catch{ Say "INFO layout-detail: focus read failed: $($_.Exception.Message)" }
  try{
    $rdb=$null; $rdbw=$null
    foreach($w in @(AllWinsDeep)){ try{ $rdb=$w.FindFirst([System.Windows.Automation.TreeScope]::Descendants,(New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::AutomationIdProperty,'RdbGrid_top'))) }catch{ $rdb=$null }; if($rdb){ $rdbw=$w; break } }
    if($rdb){ $go='?'; try{ $go=[string]$rdb.Current.IsOffscreen }catch{}
      $wn='?'; $wc='?'; $wo='?'; $wr='?'
      try{ $wn=[string]$rdbw.Current.Name; $wc=[string]$rdbw.Current.ClassName; $wo=[string]$rdbw.Current.IsOffscreen; $bb=$rdbw.Current.BoundingRectangle; $wr=("{0},{1},{2}x{3}" -f (SafeI $bb.X),(SafeI $bb.Y),(SafeI $bb.Width),(SafeI $bb.Height)) }catch{}
      Say "RDBGRID ${tag}: RdbGrid_top FOUND; grid offscreen=$go; its top window [$wn|$wc] offscreen=$wo rect=$wr" }
    else { Say "RDBGRID ${tag}: RdbGrid_top not found in any app window" }
  }catch{ Say "INFO layout-detail: RdbGrid_top probe failed: $($_.Exception.Message)" }
  return [pscustomobject]@{ cut=[int]$js.pages_with_cut_text; entries=$cells.Count; settle=$st.Count }
}
function LD_Run(){
  Say 'DIAG layout-detail: starting'
  $sf=$env:POS_UI_STATE; if(-not $sf){ Say 'FAIL layout-detail: no state file'; $script:fails++; return }
  $lf="$sf.layout.json"; Remove-Item $lf -ErrorAction SilentlyContinue
  try{ $hd2=Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL'; New-Item -ItemType Directory -Force -Path $hd2 | Out-Null; $fx=Join-Path $PSScriptRoot 'ocr-fixtures\photo-page2.png'; $pimg=Join-Path $OutDir 'sweep-photo-page2.png'; if(Test-Path $fx){ Copy-Item $fx $pimg -Force; Set-Content -Path (Join-Path $hd2 'sweep-page2-source.txt') -Value $pimg -Encoding UTF8 } }catch{}
  # l504k (Main, 2:56 AM): the floor. Every reading before this was taken at the size the app opens at (1280 wide) while the
  # app declares a 1024x700 minimum, so none of them answered a small screen. With POS_AT_FLOOR=1 the main window is driven to
  # the declared minimum in physical pixels (dispatch this at scale 100 only) and the app's own record is then required to say
  # it measured there: a resize that silently does nothing fails the block instead of producing numbers labelled "minimum"
  # that were really taken at 1280.
  if($env:POS_AT_FLOOR -eq '1'){
    Say "FLOORRUN: this run measures at the declared minimum ($($script:MinWinW)x$($script:MinWinH)); a default-size reading is not in this dispatch"
    try{
      Add-Type -Namespace OFAG -Name Win -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)] public static extern bool SetWindowPos(System.IntPtr hWnd, System.IntPtr after, int x, int y, int cx, int cy, uint flags);
[System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)] public static extern bool GetWindowRect(System.IntPtr hWnd, out RECT rect);
[System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)] public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
'@
    }catch{ Say "FAIL floor-resize: could not load the window calls: $($_.Exception.Message)"; $script:fails++ }
    # The handle has to come from the app process: on 12 December $script:mainHwnd was 0 in this scope, SetWindowPos was
    # handed a null window, and the read-back below caught it. Three sources, in order, and the log says which one answered.
    $hwv=0; $hsrc='none'
    try{ if($script:p){ $script:p.Refresh(); $h=[int64]$script:p.MainWindowHandle; if($h -ne 0){ $hwv=$h; $hsrc='process' } } }catch{}
    if($hwv -eq 0){ try{ $h2=[int64]$script:mainHwnd; if($h2 -ne 0){ $hwv=$h2; $hsrc='mainHwnd' } }catch{} }
    if($hwv -eq 0){ try{ $prc=@(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like 'OneForAllGood*' -and $_.MainWindowHandle -ne 0 }); if($prc.Count -gt 0){ $hwv=[int64]$prc[0].MainWindowHandle; $hsrc='process list' } }catch{} }
    Say "FLOORHANDLE hwnd=$hwv source=$hsrc"
    if($hwv -eq 0){ Say 'FAIL floor-resize: no main window handle from the app process, from mainHwnd or from the process list, so the window cannot be moved'; $script:fails++ }
    $hw=[System.IntPtr][int64]$hwv
    $bw=0; $bh=0
    try{ $r0=New-Object OFAG.Win+RECT; if([OFAG.Win]::GetWindowRect($hw,[ref]$r0)){ $bw=$r0.Right-$r0.Left; $bh=$r0.Bottom-$r0.Top } }catch{}
    $moved=$false
    try{ $moved=[OFAG.Win]::SetWindowPos($hw,[System.IntPtr]::Zero,0,0,[int]$script:MinWinW,[int]$script:MinWinH,0x16) }catch{ Say "FAIL floor-resize: SetWindowPos threw: $($_.Exception.Message)"; $script:fails++ }
    Start-Sleep -Milliseconds 1200
    $aw=0; $ah=0
    try{ $r1=New-Object OFAG.Win+RECT; if([OFAG.Win]::GetWindowRect($hw,[ref]$r1)){ $aw=$r1.Right-$r1.Left; $ah=$r1.Bottom-$r1.Top } }catch{}
    Say "FLOORASSERT hwnd=$($script:mainHwnd) before=${bw}x${bh} requested=$($script:MinWinW)x$($script:MinWinH) after=${aw}x${ah} setwindowpos=$moved"
    if(-not $moved){ Say 'FAIL floor-resize: SetWindowPos returned false, so the window was not moved and this run is not a floor measurement'; $script:fails++ }
    # the frame is included in the window rect and the app reports the window size it set, so allow the frame's thickness here;
    # the authoritative check is the app's own record just below, which is in DIP and must match exactly.
    if([math]::Abs($aw - [int]$script:MinWinW) -gt 16 -or [math]::Abs($ah - [int]$script:MinWinH) -gt 16){ Say "FAIL floor-resize: the window rect after the resize is ${aw}x${ah}, which is not the requested $($script:MinWinW)x$($script:MinWinH) within a frame's thickness"; $script:fails++ }
  }
  # sweep A: straight after login
  $r=StateCmd 'layout' 'sweep'; Say "INFO layout-detail: sweep A (straight after login) answered [$r]"
  $ok=$false; $end=(Get-Date).AddSeconds(600); while((Get-Date) -lt $end){ Start-Sleep -Seconds 3; try{ if(Test-Path $lf){ $j=Get-Content $lf -Raw | ConvertFrom-Json; if($j.done -eq $true){ $ok=$true; break } } }catch{} }
  if(-not $ok){ Say 'FAIL layout-detail: sweep A did not finish in 600 s'; $script:fails++; return }
  $a=LD_Collect 'A-after-login'
  # l505f: the About window is the one place the app prints the build stamp a person can read, so the run photographs it.
  # It is opened by the app's own state command after the main window is up, shot, and closed again before the rail exercise,
  # so sweep A above and sweep B below are measured on the same window they always were.
  $about=StateCmd 'about' 'open'; Start-Sleep -Milliseconds 900; Shot 'about-window'; StateCmd 'about' 'close' | Out-Null
  Say 'DIAG about-window: opened by state-cmd, shot as about-window.png, closed again before the rail exercise'
  # l505k: the About window is the only place the pinned update key's fingerprint is printed, and a build that pinned a
  # different key would pass every other check in this run - the bytes, the commit and the version would all be right, and the
  # app would still be unable to accept a manifest signed with the real key. So the fingerprint is asserted from the app's own
  # state-cmd answer, in the app's own words, and not read off the pixels of the picture.
  # Main, 15 Dec: the fingerprint changed because the update signing key was rotated on 15 December 2026. The private scalar
  # now lives in the private repository instinct-ahmed-assistant/ofag-update-signing-key and signing runs through
  # tools/sign-manifest/fetch-and-sign.sh with no vault tap; the app's pinned public key changed from DE37-3848-9966-4CFB to
  # 64AD-DB21-68A8-9B98, and no build after l507r carries the old one. Only the expected value moved: the check, its wording and
  # its failure branch are unchanged.
  Say 'DIAG about-key: the expected fingerprint is 64AD-DB21-68A8-9B98 because the update signing key was rotated on 15 Dec 2026; the new private key lives in instinct-ahmed-assistant/ofag-update-signing-key and is used by tools/sign-manifest/fetch-and-sign.sh'
  if($about -notmatch 'key=64AD-DB21-68A8-9B98'){ Say "FAIL about-key: the about state-cmd answered [$about], which does not carry key=64AD-DB21-68A8-9B98, so the key pinned in this build is not the key the release is signed with"; $script:fails++ } else { Say 'PASS about-key: the app reports the pinned update key 64AD-DB21-68A8-9B98' }
  # l506f/l506g: the signed-in window has a header of its own now, and the app says whether both buttons are really in the visible panel.
  # That is the thing that was missing on l506e, where the buttons sat in a panel the shell collapses after login, so the run reads it from
  # the app's own answer rather than from a picture.
  if($about -notmatch 'header=yes'){ Say "FAIL about-header: the about state-cmd answered [$about], which does not carry header=yes, so the signed-in header does not carry both the update check and the About button in a visible panel"; $script:fails++ } else { Say 'PASS about-header: the app reports both header buttons exist and are visible on the signed-in window' }
  Shot 'header-idle'
  # l506h: the app answers a measurement of its own header, so the run asks before pressing anything and keeps the number. A status
  # line that got less height than it asked for is the clipping the l506g picture showed, and this says it as two numbers.
  $hdrBefore=StateCmd 'header' 'open'
  Say "INFO header-idle: $hdrBefore"
  if($hdrBefore -match '^open=header=status;(?<clip>[A-Za-z_]+);desired=(?<d>-?[0-9]+);actual=(?<a>-?[0-9]+);(margin=(?<m>-?[0-9]+);)?header_h=(?<h>-?[0-9]+);chars=(?<c>[0-9]+);(sink=[^;]*;)?text='){
    if($Matches['clip'] -ne 'not_clipped'){ Say "FAIL header-fit-idle: before anything was pressed the header says its status line is CLIPPED: desired=$($Matches['d']) px actual=$($Matches['a']) px header_h=$($Matches['h']) px"; $script:fails++ }
    else { Say "PASS header-fit-idle: the header reports room for its status line before the press (desired=$($Matches['d']) px actual=$($Matches['a']) px header_h=$($Matches['h']) px)" }
  }
  else { Say "FAIL header-fit-idle: the header state-cmd answered [$hdrBefore], which is not open=header=status;<clip>;desired=;actual=;header_h=;chars=;[sink=;]text= (the sink field is optional)"; $script:fails++ }
  # l506g: there is no dialog anywhere in the update path. The answer to «تحقق من التحديث» is a status sentence in this header and an offered
  # update is a button beside it. The run presses the button, requires exactly one of the app's six sentences with the running version named
  # in the four that name it, and requires the TRIAL folder's log line to name the same decision. Nothing here can block a window: the l506e
  # box that had no live parent could neither draw nor close, and it halted the staff block behind it.
  $upTrialLog=Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL\update-check.log'
  $upRealLog=Join-Path $env:LOCALAPPDATA 'OneForAllGood\update-check.log'
  $upPre=@(); if(Test-Path $upTrialLog){ $upPre=@(Get-Content $upTrialLog) }
  Say "INFO update-startup-rule: $upTrialLog held $($upPre.Count) line(s) before the press; the app skips the startup check when POS_UI_STATE is set, so a driven run cannot exercise that half and does not grade it"
  $hdrBtn=$null; $hdrLabels=@()
  try{
    $bc=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)
    foreach($b in @($main.FindAll($TS::Descendants,$bc))){
      $lab=[string]$b.Current.Name
      try{ foreach($ch in @($b.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){ $cn=[string]$ch.Current.Name; if($cn.Trim().Length -gt 0){ $lab=$lab+' '+$cn } } }catch{}
      $flat=([string]$lab -replace '\s+','').Trim()
      if($flat.Length -gt 0){ $hdrLabels+=$flat }
      if(-not $hdrBtn -and $flat.Contains('تحققمنالتحديث')){ $hdrBtn=$b }
    }
  }catch{ Say "WARN update-header: the signed-in window's buttons could not be listed: $($_.Exception.Message)" }
  Say "INFO update-header: the signed-in window's buttons read [$((@($hdrLabels | Select-Object -Unique | Select-Object -First 20)) -join ' | ')]"
  if(-not $hdrBtn){ Say 'FAIL update-header-button: no button on the signed-in window says «تحقق من التحديث», so the header this build adds is not there; the labels that were there are printed above'; $script:fails++ }
  else {
    try{ $hdrBtn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Say 'STEP update-header-button: pressed «تحقق من التحديث» in the signed-in header' }catch{ Say "FAIL update-header-button: Invoke failed on the header button: $($_.Exception.Message)"; $script:fails++ }
    # l506r: with a manifest override in force the app's decision is a real upgrade, so the offer sentence is a seventh
    # family, and it is recognised by the version it offers rather than by words this harness would have to guess.
    $overrideActive = [bool]$env:POS_UPDATE_MANIFEST_URL
    # l507b (Main, 14 Dec): the two facts below used to be the previous test manifest's literals, so a run against a
    # different manifest could not pass them however well the app behaved. The version is now read from the app's own
    # decision line, and the record's state token follows the run shape: POS_UPDATE_STAGE_ONLY=1 records staged_noswap
    # (no swap registered), and without it the app records staged, which is the record the swap on close depends on.
    $stageState = $(if(([string]$env:POS_UPDATE_STAGE_ONLY) -eq '1'){'staged_noswap'} else {'staged'})
    $upLog=Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL\update-check.log'
    # l507c (Main, 14 Dec): reading this once at the top read the file before the app had written to it. In run 49278323942
    # the app's decision line is stamped 11:47:26.7945744 and this block ran at 11:47:26.137, so the version came back
    # empty and two gates read red for no reason. It is read where it is needed now: after the press that writes it, and
    # again at step 1, where the log verb's own answer already carries candidate=<version>.
    $readVer = { $v=''; if(Test-Path $upLog){ $m=[regex]::Match([string](Get-Content $upLog -ErrorAction SilentlyContinue | Select-Object -Last 1),'candidate=(\d+\.\d+\.\d+\.\d+)'); if($m.Success){ $v=$m.Groups[1].Value } }; return $v }
    $mv=& $readVer
    Say "INFO update-run-shape: stage_only=[$([string]$env:POS_UPDATE_STAGE_ONLY)] expected_record_state=[$stageState] version_before_the_press=[$mv]"
    $families=@(
      @{ d='same'; f='أنت على أحدث إصدار' },
      @{ d='older'; f='أقدم من النسخة التي تعمل عليها' },
      @{ d='no_manifest'; f='لا يوجد تحديث منشور بعد' },
      @{ d='unsigned'; f='غير موقّع منّا' },
      @{ d='unreadable'; f='تعذّر قراءة بيان التحديث' },
      @{ d='unreachable'; f='تعذّر الوصول إلى التحقق' }
    )
    if($overrideActive){ $families += @{ d='update'; f=$(if($mv){ $mv } else { 'يوجد تحديث جديد' }) } }
    $sent=''; $sentDec=''; $upEnd=(Get-Date).AddSeconds(180)
    do{
      Start-Sleep -Seconds 3
      $all=@(LD_TextList $main)
      foreach($f in $families){ foreach($x in $all){ if(([string]$x).Contains([string]$f.f)){ $sent=[string]$x; $sentDec=[string]$f.d; break } }; if($sent){ break } }
    }while(-not $sent -and (Get-Date) -lt $upEnd)
    Shot 'header-answered'
    # Main, 7:24 AM and l506h: the sentence has to be READABLE ON SCREEN, not only present in the tree. l506g passed everything and
    # still drew «عليها» and a dot. The gate is the app's own measurement, asked again after the answer arrived, with the element's
    # rectangle printed beside it as a second reading. Both are in the log either way.
    $hdrAfter=StateCmd 'header' 'open'
    Say "INFO header-answered: $hdrAfter"
    if($hdrAfter -match '^open=header=status;(?<clip>[A-Za-z_]+);desired=(?<d>-?[0-9]+);actual=(?<a>-?[0-9]+);(margin=(?<m>-?[0-9]+);)?header_h=(?<h>-?[0-9]+);chars=(?<c>[0-9]+);(sink=[^;]*;)?text='){
      if($Matches['clip'] -ne 'not_clipped'){ Say "FAIL header-fit: after the answer the header says its status line is CLIPPED: desired=$($Matches['d']) px actual=$($Matches['a']) px header_h=$($Matches['h']) px chars=$($Matches['c']), so a person sees part of the sentence"; $script:fails++ }
      elseif([int]$Matches['c'] -lt 10){ Say "FAIL header-fit: the header reports a status line of $($Matches['c']) character(s), which is not a sentence"; $script:fails++ }
      else { Say "PASS header-fit: the header reports the status line drawn in full (desired=$($Matches['d']) px actual=$($Matches['a']) px header_h=$($Matches['h']) px chars=$($Matches['c']))" }
    }
    else { Say "FAIL header-fit: the header state-cmd answered [$hdrAfter], which is not open=header=status;<clip>;desired=;actual=;header_h=;chars=;[sink=;]text= (the sink field is optional)"; $script:fails++ }
    if($sent){
      $sentEl=$null
      try{ foreach($e in @($main.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){
        try{ if(([string]$e.Current.Name).Trim() -eq $sent.Trim()){ $sentEl=$e; break } }catch{}
        try{ $vp2=$null; if($e.TryGetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern,[ref]$vp2)){ if(([string]$vp2.Current.Value).Trim() -eq $sent.Trim()){ $sentEl=$e; break } } }catch{}
      } }catch{}
      if(-not $sentEl){ Say 'DIAG header-fit-rect: the sentence is in the window tree but no single element carries it verbatim, so the second reading is not available this run; the app measurement above is the gate' }
      else {
        $er=$sentEl.Current.BoundingRectangle
        $par=$null; try{ $par=[System.Windows.Automation.TreeWalker]::ControlViewWalker.GetParent($sentEl) }catch{}
        if(-not $par){ Say 'FAIL header-fit: the element carrying the sentence has no parent in the tree, so nothing can be compared'; $script:fails++ }
        else {
          $pr2=$par.Current.BoundingRectangle
          Say "INFO header-fit: sentence element rect=$((SafeI $er.X)),$((SafeI $er.Y)) $((SafeI $er.Width))x$((SafeI $er.Height)); parent rect=$((SafeI $pr2.X)),$((SafeI $pr2.Y)) $((SafeI $pr2.Width))x$((SafeI $pr2.Height)) parent_type=[$([string]$par.Current.ControlType.ProgrammaticName)]"
          $clipped = ($er.Height -le 0) -or ($er.Width -le 0) -or ($er.Top -lt ($pr2.Top - 2)) -or ($er.Bottom -gt ($pr2.Bottom + 2)) -or ($er.Left -lt ($pr2.Left - 2)) -or ($er.Right -gt ($pr2.Right + 2))
          if($clipped){ Say 'DIAG header-fit-rect: the sentence element overflows its parent rectangle, which agrees with a clipped line; the app measurement above is the gate' }
          else { Say 'DIAG header-fit-rect: the sentence element sits inside its parent rectangle' }
        }
      }
    }
    $mv=& $readVer
    # Main, 6:56 AM: run 49460741694 passed while the update path was broken. The app's own log said
    # update_check decision=bad_signature why=[the signature does not verify against the pinned key over these bytes], the header
    # sentence was not one of the six families, and nothing graded it. A decision the app itself calls bad_signature is now a
    # named failure that quotes the app's why sentence, so no run can pass again while the manifest does not verify.
    $upDecLog=''; $upDec=''; $upWhy=''
    try{ if(Test-Path $upLog){ $ll=@(Get-Content $upLog | Where-Object { $_ -match 'update_check decision=' }); if($ll.Count -gt 0){ $upDecLog=[string]$ll[-1] } } }catch{}
    if($upDecLog -match 'decision=(?<d>[A-Za-z_]+)'){ $upDec=$Matches['d'] }
    if($upDecLog -match 'why=\[(?<w>.*)\]'){ $upWhy=$Matches['w'] }
    if($upDec -match '^bad_signature'){
      Say "FAIL update-signature: the app's own update log answers [$upDecLog], so the manifest in force does not verify against the key pinned in this build and the update path cannot be driven; it needs a manifest signed with the pinned key. The app's reason: [$upWhy]"
      $script:fails++
    }
    if(-not $sent -and $overrideActive){ Say 'DIAG update-answer: with the manifest override in force the header sentence is not one of the six non-offer families, so its wording is not graded here; the check verb answer below carries the decision, and header-fit still requires a sentence drawn in full' }
    elseif(-not $sent){ Say 'FAIL update-answer: pressing «تحقق من التحديث» left no status sentence in the header within 180 s, so the button still says nothing a person can see'; $script:fails++ }
    else {
      # l507k (Main, 15 Dec): the running version was a literal from the l506v candidate, so any other candidate made this gate
      # unpassable. It is read from the exe this run launched, which is the only thing that knows what is running.
      $runVer=''
      try{ $rv=[string]([System.Diagnostics.FileVersionInfo]::GetVersionInfo([string]$p.Path).ProductVersion); $runVer=($rv -split '\+')[0] }catch{}
      if(($sentDec -eq 'same' -or $sentDec -eq 'older' -or $sentDec -eq 'no_manifest' -or $sentDec -eq 'unsigned') -and $runVer -ne '' -and -not $sent.Contains($runVer)){ Say "FAIL update-answer: the header says [$sent], which does not name the running version [$runVer]"; $script:fails++ }
      elseif($sentDec -eq 'update' -and -not $mv){ Say "FAIL update-answer: the header offered an update but no version could be read from the app's own decision line in $upLog, so this run cannot say which build it was offered"; $script:fails++ }
      elseif($sentDec -eq 'update' -and -not $sent.Contains($mv)){ Say "FAIL update-answer: the header says [$sent], which does not name the version the app decided on ([$mv])"; $script:fails++ }
      else { Say "PASS update-answer: the header answered in one sentence, decision=$sentDec, text=[$sent]" }
    }
    if(-not (Test-Path $upTrialLog)){ Say "FAIL update-log: the TRIAL folder has no update-check.log at $upTrialLog, so nothing records why this build did or did not update"; $script:fails++ }
    else {
      $ul=@(Get-Content $upTrialLog); $last=[string]$ul[-1]
      Say "INFO update-check.log: $upTrialLog holds $($ul.Count) line(s), last line [$last]"
      $dm=[regex]::Match($last,'update_check decision=(?<d>[a-z_]+)')
      if($ul.Count -le $upPre.Count){ Say "FAIL update-log: the log held $($upPre.Count) line(s) before the press and $($ul.Count) after it, so the pressed check wrote nothing"; $script:fails++ }
      elseif(-not $dm.Success){ Say "FAIL update-log: the last line is [$last], which is not an update_check decision line"; $script:fails++ }
      elseif($sentDec -and $dm.Groups['d'].Value -ne $sentDec){ Say "FAIL update-log: the log's decision is $($dm.Groups['d'].Value) and the header's sentence is decision=$sentDec, so the record and the screen disagree"; $script:fails++ }
      else { Say "PASS update-log: the TRIAL folder's new line names the same decision the header showed ($($dm.Groups['d'].Value))" }
    }
    if(Test-Path $upRealLog){ Say "FAIL update-log-folder: an update-check.log is at $upRealLog, which is a real install's folder"; $script:fails++ } else { Say 'PASS update-log-folder: no update-check.log in the real install folder' }
    if(-not $overrideActive){
      Say 'NOTEXECUTED update-offer: the published manifest is older than these bytes, so the app made no offer and the offer button was never pressed; this is a fact about the channel, not a skipped step' $true
    }
    elseif($sentDec -eq 'update'){
      # l506v (Main, 7:31 PM): five steps in this order, built to expose a double download rather than hide it.
      # Pressing HeaderUpdateCheck runs the check only and must never call Install: the only two Install call sites are the
      # login-screen offer button and the header offer button. So a second log line after a check press would mean the code
      # does something neither the app's author nor this harness has found, and that is a stop-and-report, not a retry.
      # This environment carries POS_UPDATE_MANIFEST_URL (a signed TEST manifest whose download_url names the live trial zip,
      # so the bytes are genuine) and POS_UPDATE_STAGE_ONLY=1, so the app fetches, verifies, downloads and stages with no swap.
      Say "INFO update-offer-run: manifest=[$($env:POS_UPDATE_MANIFEST_URL)] stage_only=[$($env:POS_UPDATE_STAGE_ONLY)]"
      $hdrTextOf={ param($a) $m=[regex]::Match([string]$a,'text=(?<t>.*)$'); if($m.Success){ return $m.Groups['t'].Value }; return '' }
      $linesOf={ param($a) $m=[regex]::Match([string]$a,'lines=(?<n>[0-9]+)'); if($m.Success){ return [int]$m.Groups['n'].Value }; return -1 }
      $lastOf={ param($a) $m=[regex]::Match([string]$a,'last=(?<l>.*)$'); if($m.Success){ return $m.Groups['l'].Value }; return '' }
      $countStage={
        param($dir)
        $n=0; $ls=@()
        try{ foreach($f in @(Get-ChildItem -Path $dir -File -Filter '*.log' -ErrorAction SilentlyContinue)){
          foreach($ln in @(Get-Content $f.FullName -ErrorAction SilentlyContinue)){
            if(([string]$ln).Contains("state=$stageState ") -and ($mv -eq '' -or ([string]$ln).Contains($mv))){ $n++; $ls+="$($f.Name): $([string]$ln)" }
          } } }catch{}
        return [pscustomobject]@{ n=$n; lines=$ls }
      }
      # 1. the log's own count, before anything is pressed
      $log1=StateCmd 'update' 'log'
      $N=& $linesOf $log1
      Say "INFO update-step1: lines=$N [$log1]"
      if($N -lt 0){ Say "FAIL update-step1: the log verb answered [$log1], which carries no lines=<n>, so the count this whole sequence is built on cannot be read"; $script:fails++ }
      $upStageDir=''
      $mdDir=[regex]::Match([string]$log1,'dir=(?<d>[^;]+)')
      if($mdDir.Success){ $upStageDir=$mdDir.Groups['d'].Value.Trim() }
      if(-not $upStageDir){ $upStageDir=Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL' }
      $mv=& $readVer
      $stagePre=& $countStage $upStageDir
      Say "INFO update-stage-count-before: $($stagePre.n) $stageState record(s) for [$mv] in $upStageDir"
      # 2. the check button through the app's own press verb, then the offer button must exist
      $pCheck=StateCmd 'press' 'HeaderUpdateCheck' 100
      Say "INFO update-step2: [$pCheck]"
      $pressWant='press=HeaderUpdateCheck;found=yes;kind=Button;enabled=yes;invoked=yes'
      if($pCheck.Contains($pressWant)){ Say "PASS update-step2-press: $pressWant" } else { Say "FAIL update-step2-press: the press verb answered [$pCheck], which is not [$pressWant]"; $script:fails++ }
      $offerEl=$null; $ids=@(); $oEnd=(Get-Date).AddSeconds(10)
      do{
        Start-Sleep -Milliseconds 700
        $ids=@(); $offerEl=$null
        try{ foreach($e in @($main.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){
          $aid=''; try{ $aid=[string]$e.Current.AutomationId }catch{}
          if($aid){ $ids+=$aid }
          if($aid -eq 'HeaderUpdateOffer'){ $offerEl=$e }
        } }catch{}
      }while(-not $offerEl -and (Get-Date) -lt $oEnd)
      if($offerEl){
        $en=$true; try{ $en=[bool]$offerEl.Current.IsEnabled }catch{}
        Say "PASS update-step2-offer-button: HeaderUpdateOffer is in the window within 10 s of the press (enabled=$en)"
      }
      $noOffer=$false
      if(-not $offerEl){
        $noOffer=$true
        $hdrNow=StateCmd 'header' 'open' 20
        $htNow=& $hdrTextOf $hdrNow
        Say "FAIL update-offer-made: no element with AutomationId HeaderUpdateOffer appeared within 10 s of the press, so no update was offered and the update path was not exercised. The header says [$htNow]. The manifest this run was pointed at offers a version the app does not consider newer than the one running, which is a fact about the manifest, not about this build; the automation ids in the window were [$((@($ids | Select-Object -Unique)) -join ',')]"
        $script:fails++
      }
      # 3. the check press must have written exactly one line. Two means something other than the offer button staged the
      #    update: the rest of the sequence is not run, because its numbers would mean nothing.
      $stopSeq=$false
      $log3=StateCmd 'update' 'log'
      $N3=& $linesOf $log3
      Say "INFO update-step3: lines=$N3 (step 1 was $N) last=[$(& $lastOf $log3)]"
      if($N -lt 0 -or $N3 -lt 0){ Say "FAIL update-step3: a count could not be read (step1=$N step3=$N3), so the check line cannot be counted"; $script:fails++; $stopSeq=$true }
      elseif($N3 -eq ($N+1)){ Say "PASS update-step3: the check press wrote exactly one line ($N -> $N3), so the button is the only thing that acts here" }
      elseif($N3 -gt ($N+1)){ Say "FAIL update-step3: the log went from $N to $N3, which is $($N3-$N) lines for a check press that must write one; something other than the offer button is staging the update. Steps 4 and 5 were NOT run, because their counts would mean nothing"; $script:fails++; $stopSeq=$true }
      else { Say "FAIL update-step3: the log went from $N to $N3, so the check press wrote nothing at all"; $script:fails++; $stopSeq=$true }
      if($noOffer){
        Say 'NOTEXECUTED update-step4: no offer button existed, so there was nothing to press; this is the same fact as update-offer-made above and not a separate skipped step' $true
        Say 'NOTEXECUTED update-step5: no offer button existed, so the second-press gate could not be exercised; this is the same fact again and not a separate skipped step' $true
      }
      if(-not $stopSeq -and -not $noOffer){
        # 4. one offer press: the download, the finished sentence, and the staged record
        $pOffer=StateCmd 'press' 'HeaderUpdateOffer' 200
        Say "INFO update-step4-press: [$pOffer]"
        $offerWant='press=HeaderUpdateOffer;found=yes;kind=Button;enabled=yes;invoked=yes'
        if($pOffer.Contains($offerWant)){ Say "PASS update-step4-press: $offerWant" } else { Say "FAIL update-step4-press: the press verb answered [$pOffer], which is not [$offerWant]"; $script:fails++ }
        $doneSay='تم تنزيل التحديث والتحقق منه'
        $readyRe='التحديث.{0,120}جاهز ومتحقق'
        $sawWhich=''; $hdrText=''; $dEnd=(Get-Date).AddSeconds(20)
        do{
          $hdrText=StateCmd 'header' 'open' 20
          $ht=& $hdrTextOf $hdrText
          if($ht.Contains($doneSay)){ $sawWhich='downloaded-by-the-press'; break }
          if($ht -match $readyRe){ $sawWhich='already-staged-before-the-press'; break }
        }while((Get-Date) -lt $dEnd)
        Shot 'header-update-offer'
        Say "INFO update-step4-header: last header answer [$hdrText]"
        if($sawWhich -eq 'downloaded-by-the-press'){ Say "PASS update-step4-sentence: within 20 s of the press the header shows [$(& $hdrTextOf $hdrText)]" }
        elseif($sawWhich -eq 'already-staged-before-the-press'){ Say "FAIL update-step4-sentence: the header showed the already-staged sentence [$(& $hdrTextOf $hdrText)] instead of the download finishing, which means something staged the update without recording it at step 3"; $script:fails++ }
        else { Say "FAIL update-step4-sentence: within 20 s the header showed neither [$doneSay] nor the ready sentence; the last header answer was [$hdrText]"; $script:fails++ }
        $log4=StateCmd 'update' 'log'
        $N4=& $linesOf $log4
        $last4=& $lastOf $log4
        # l507d (Main, 14 Dec): the line count is the app's business, not the gate's. Run 49290884688 wrote three lines for one
        # press - the check decision, state=attempt and state=staged - and a gate expecting exactly two called a correct stage
        # red. What matters is that the press wrote something and that what it wrote is the staged record.
        Say "INFO update-step4-log: lines=$N -> $N4 last=[$last4]"
        if($N4 -gt $N -and $last4.Contains("state=$stageState ")){ Say "PASS update-step4-log: the press wrote $($N4-$N) line(s) and the last carries state=$stageState" }
        elseif($N4 -le $N){ Say "FAIL update-step4-log: the offer press wrote nothing ($N -> $N4); last line [$last4]"; $script:fails++ }
        else { Say "FAIL update-step4-log: the press wrote to $N4 but the last line does not carry state=$stageState : [$last4]"; $script:fails++ }
        # 5. a second press must answer at once and write nothing: that is the proof the hang is gone
        $pAgain=StateCmd 'press' 'HeaderUpdateOffer' 40
        Say "INFO update-step5-press: [$pAgain]"
        # l506v (Main, 9:27 PM): three answers are correct for the second press, and the run records which it saw.
        # A disabled offer button is clearer than a sentence saying the same thing and cannot be mistaken for a download
        # in progress, so enabled=no;invoked=no counts, with the log-unchanged gate below as its other half.
        $alreadyRe='جاهز ومتحقق|قيد التنزيل بالفعل'
        $sawAgain=''; $whereAgain=''; $hdr5=''; $aEnd=(Get-Date).AddSeconds(2)
        if($pAgain -match 'enabled=no;invoked=no'){ $sawAgain='enabled=no;invoked=no'; $whereAgain='the disabled offer button' }
        elseif($pAgain -match $alreadyRe){ $sawAgain=$Matches[0]; $whereAgain='the press answer' }
        else {
          do{
            $hdr5=StateCmd 'header' 'open' 20
            $ht5=& $hdrTextOf $hdr5
            if($ht5 -match $alreadyRe){ $sawAgain=$Matches[0]; $whereAgain='the header'; break }
          }while((Get-Date) -lt $aEnd)
        }
        Say "INFO update-step5-header: last header answer [$hdr5]"
        if($sawAgain){ Say "PASS update-step5-sentence: within 2 s of the second press $whereAgain answered [$sawAgain]" }
        else { Say "FAIL update-step5-sentence: within 2 s of the second press none of the three correct answers appeared - not enabled=no;invoked=no on the button, not «جاهز ومتحقق», not «قيد التنزيل بالفعل»; the press answered [$pAgain] and the last header answer was [$hdr5]"; $script:fails++ }
        $log5=StateCmd 'update' 'log'
        $N5=& $linesOf $log5
        # l507d (Main, 14 Dec): the pass is that the count did not move, whatever the absolute number is. Run 49298412350 left
        # it at 4 - the check decision, state=attempt and state=staged, plus the first press's own check line - and this gate
        # called a correct no-op red because it still compared against the stage-only shape of three.
        Say "INFO update-step5-log: lines=$N4 -> $N5 last=[$(& $lastOf $log5)]"
        if($N5 -eq $N4){ Say "PASS update-step5-log: the second press left the count at $N5, so no second download ran" }
        elseif($N5 -gt $N4){ Say "FAIL update-step5-log: the log went from $N4 to $N5 on a second press that must write nothing, so a second download ran"; $script:fails++ }
        else { Say "FAIL update-step5-log: the log reads $N5 after reading $N4, so lines disappeared between the two presses"; $script:fails++ }
        # the same fact, counted from the log files themselves rather than from the verb
        $stagePost=& $countStage $upStageDir
        $stageNew=$stagePost.n-$stagePre.n
        Say "INFO update-stage-count-after: $stageNew new $stageState record(s) for [$mv] (before=$($stagePre.n) after=$($stagePost.n)) in $upStageDir"
        foreach($sl in @($stagePost.lines)){ Say "INFO update-stage-count-after: [$sl]" }
        if($stageNew -eq 1){ Say "PASS update-stage-count: exactly one state=$stageState record for [$mv] was written by this sequence" }
        else { Say "FAIL update-stage-count: $stageNew $stageState record(s) for [$mv] were written by this sequence, and exactly one is correct"; $script:fails++ }
      }
    }
    else { Say "GATECLOSED update-offer: the check decided [$sentDec] against the manifest in force, so the app has no newer build to offer and the five offer steps cannot run in this dispatch - a fact about what was published, not a step this run skipped" }
  }
  # l505n: the two new screens - paper size and commission - are photographed and asserted in one step. The app answers
  # its own state command with what it is actually showing, so the check reads the app's words; the picture is what lets a
  # person see the rows (58/80/A4 and the commission) rather than take the sentence on trust.
  $ops=StateCmd 'ops' 'open'; Start-Sleep -Milliseconds 900; Shot 'ops-paper-commission'; StateCmd 'ops' 'close' | Out-Null
  Say "DIAG ops-paper-commission: opened by state-cmd, shot as ops-paper-commission.png, closed again before the rail exercise"
  if($ops -notmatch 'open=ops=open;paper=80;commission=none:0'){ Say "FAIL ops-paper-commission: the ops state-cmd answered [$ops], which does not carry open=ops=open;paper=80;commission=none:0"; $script:fails++ } else { Say 'PASS ops-paper-commission: the app reports paper=80 and commission=none:0' }
  # l505r: the dose sheet, and the commission report's day and offset. The commission answer is printed whole and then
  # checked against THIS machine's clock - the offset is not pinned to a number, because the number depends on where the
  # run happens; what must hold is that the app counts in the machine's own local day.
  $dose=StateCmd 'dose' 'open'; Start-Sleep -Milliseconds 900; Shot 'dose-sheet-preview'
  Say 'DIAG dose-sheet-preview: opened by state-cmd, shot as dose-sheet-preview.png'
  Say "INFO dose answer: [$dose]"
  if($dose -notmatch '^open=dose=open;sale=\S+;lines=\d+;paper=80(;button=(yes|no))?$'){ Say "FAIL dose-sheet: the dose state-cmd answered [$dose], which is not open=dose=open;sale=<id>;lines=<n>;paper=80 with an optional ;button=yes|no"; $script:fails++ } else { Say "PASS dose-sheet: the app reports [$dose]" }

  # l506d (Main, 2:27 AM): the sheet now tells two different facts apart - nobody wrote a dose, and somebody typed one that nobody
  # approved - with a sentence of its own for each. The check reads the sheet's own words out of the preview window and requires
  # exactly one of the two sentences, printed verbatim. The two literals below are read out of the app's own DoseSheet.cs when this
  # patch is written, so the comparison is against the app's bytes and not against a sentence retyped into the harness.
  $doseWin=WinByTitle 'معاينة ورقة الجرعة | لم تتم الطباعة بعد' 10
  if(-not $doseWin){ Say 'FAIL dose-state: the dose preview window was not found by its own title, so the sheet text was never read'; $script:fails++ }
  else {
    $sheet=LD_WinText $doseWin 20
    Say "INFO dose sheet text: [$(LD_Trunc $sheet 900)]"
    $noDose='لم تُكتب الجرعة — اسأل الصيدلي'
    $notReviewed='الجرعة مكتوبة ولم تُراجع — اسأل الصيدلي'
    $states=@()
    if($sheet.Contains($noDose)){ $states+='notwritten' }
    if($sheet.Contains($notReviewed)){ $states+='unreviewed' }
    if($states.Count -eq 0){ Say "FAIL dose-state: the sheet carries neither [$noDose] nor [$notReviewed], so it does not say which of the two facts it is"; $script:fails++ }
    elseif($states.Count -gt 1){ Say "FAIL dose-state: the sheet carries both sentences [$($states -join ',')], so a reader cannot tell which fact it is"; $script:fails++ }
    elseif($states[0] -eq 'unreviewed'){ Say "PASS dose-state: the sheet says [$notReviewed], which is the typed-and-never-approved sentence"; Say 'DIAG dose-state: the other sentence (nobody wrote a dose) is not on this sheet, and this fixture carries no medicine in that state, so that side of the distinction is not exercised by this run - said here rather than left to be inferred' }
    else { Say "PASS dose-state: the sheet says [$noDose], which is the nobody-wrote-a-dose sentence"; Say 'DIAG dose-state: the other sentence (a dose typed and never approved) is not on this sheet, and this fixture carries no medicine in that state, so that side of the distinction is not exercised by this run - said here rather than left to be inferred' }
  }
  StateCmd 'dose' 'close' | Out-Null
  # The commission report does not paint inside 900 ms: on the l505r run the state-cmd answered with the full line and the
  # shot showed the sale page behind it, so the picture proved nothing. It now waits for the report's own window by title
  # and only then shoots, with a fixed 3 s wait as the floor and as the fallback if the search cannot run.
  # l505y: the commission preview is drawn INSIDE the ops screen. There is no report window to look for - the l505r
  # picture proved that by showing the sale page - so the window search is gone. The proof is the app's own message line
  # plus a photograph of the ops screen with the preview on it.
  $null=StateCmd 'ops' 'open'
  $previewBtn=ById $main 'OpsCommissionPreview' 10
  if(-not $previewBtn){ Say 'FAIL commission-preview: the button OpsCommissionPreview was not on the ops screen, so the preview was never opened'; $script:fails++ }
  else {
    try{ $previewBtn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Say 'STEP commission-preview: pressed OpsCommissionPreview' }catch{ Say "FAIL commission-preview: Invoke failed on OpsCommissionPreview: $($_.Exception.Message)"; $script:fails++ }
    Start-Sleep -Milliseconds 1500
    # The line can arrive in the element's name, in its help text, in a value pattern or in a child, and which one it is
    # is not something to guess at: every one of them is checked until a line beginning commission_preview turns up.
    $detailText=''
    $endp=(Get-Date).AddSeconds(10)
    while((Get-Date) -lt $endp){
      $detail=ById $main 'OpsMessageDetail' 1
      if($detail){
        $cand=@(([string]$detail.Current.Name),([string]$detail.Current.HelpText))
        try{ $vp=$null; if($detail.TryGetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern,[ref]$vp)){ $cand+=[string]$vp.Current.Value } }catch{}
        try{ foreach($ch in @($detail.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){ $cand+=[string]$ch.Current.Name; $cand+=[string]$ch.Current.HelpText } }catch{}
        $hit=@($cand | Where-Object { $_ -match 'commission_preview' } | Select-Object -First 1)
        if($hit.Count -gt 0 -and $hit[0]){ $detailText=[string]$hit[0]; break }
      }
      Start-Sleep -Milliseconds 500
    }
    Say "INFO commission preview detail: [$detailText]"
    Start-Sleep -Milliseconds 1200
    Shot 'ops-commission-preview'
    $firstLine=([string]$detailText -split "[`r`n]+")[0]
    $nowc=Get-Date
    $localDay2=$nowc.ToString('yyyy-MM-dd')
    Say "INFO commission clock: machine local date $localDay2, offset $([int][System.TimeZoneInfo]::Local.GetUtcOffset($nowc).TotalMinutes) minutes, timezone $([System.TimeZoneInfo]::Local.Id)"
    $pm=[regex]::Match($firstLine,'^commission_preview day=(?<day>[0-9]{4}-[0-9]{2}-[0-9]{2}) rows=(?<rows>[0-9]+) total=(?<total>\S+)$')
    if(-not $pm.Success){ Say "FAIL commission-preview: the first line of OpsMessageDetail is [$firstLine], not commission_preview day=YYYY-MM-DD rows=N total=X"; $script:fails++ }
    else {
      if($pm.Groups['day'].Value -ne $localDay2){ Say "FAIL commission-day: the preview says day=$($pm.Groups['day'].Value) and this machine's local date is $localDay2"; $script:fails++ } else { Say "PASS commission-day: the preview's day is this machine's local date ($localDay2)" }
      if([int]$pm.Groups['rows'].Value -lt 1){ Say "FAIL commission-rows: the preview says rows=$($pm.Groups['rows'].Value), so no cashier is on the report"; $script:fails++ } else { Say "PASS commission-preview: rows=$($pm.Groups['rows'].Value) total=$($pm.Groups['total'].Value) day=$($pm.Groups['day'].Value)" }
    }
  }
  # l506c (Main, 2:27 AM): the preview writes the same line to %LOCALAPPDATA%\OneForAllGood-TRIAL\commission-preview.log as well as to
  # the screen, so the real button is proven by a file a later build cannot repaint. The file's first line must be the line the screen
  # showed, and the file must be in the TRIAL folder and not in a real install's.
  if($firstLine){
    $plog=Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL\commission-preview.log'
    $plogReal=Join-Path $env:LOCALAPPDATA 'OneForAllGood\commission-preview.log'
    if(-not (Test-Path $plog)){ Say "FAIL commission-log: pressing OpsCommissionPreview wrote no file at $plog"; $script:fails++ }
    else {
      $pl=@(Get-Content $plog); $pfirst=[string]$pl[0]
      Say "INFO commission log: $plog holds $($pl.Count) line(s), first line [$pfirst]"
      if($pfirst.Trim() -ne ([string]$firstLine).Trim()){ Say "FAIL commission-log: the file's first line is [$pfirst] and the preview's first line is [$firstLine], so the file is not the line the button wrote to the screen"; $script:fails++ } else { Say 'PASS commission-log: the TRIAL folder file carries the same first line the preview shows' }
    }
    if(Test-Path $plogReal){ Say "FAIL commission-log-folder: a commission-preview.log is at $plogReal, which is a real install's folder"; $script:fails++ } else { Say 'PASS commission-log-folder: no commission-preview.log in the real install folder' }
  }
  $null=StateCmd 'ops' 'close'
  # The update button check moved to login-update-check.ps1, which the driver calls on the sign-in screen before the login: the
  # button lives on that header and not on the header a signed-in person sees, so a check that ran here could never find it.
  if($env:POS_AT_FLOOR -eq '1'){
    $wa=$null; try{ $jj=Get-Content $lf -Raw | ConvertFrom-Json; if($jj.PSObject.Properties['window_assert']){ $wa=$jj.window_assert } }catch{}
    if($wa){
      $ad="$([int]$wa.declared.w)x$([int]$wa.declared.h)"; $ac="$([int]$wa.actual.w)x$([int]$wa.actual.h)"
      if($ac -ne $ad){ Say "FAIL floor-resize: the app's own record says actual=$ac declared=$ad, so these numbers are not a floor measurement"; $script:fails++ }
      else { Say "PASS floor-resize: the app's own record says the window measured at the declared floor ($ac)" }
    } else { Say 'FAIL floor-resize: the sweep record carries no window_assert, so the floor cannot be confirmed'; $script:fails++ }
  }
  # rail exercise, which ends with the app's own layout sweep (sweep B)
  Remove-Item $lf -ErrorAction SilentlyContinue
  Say 'DIAG layout-detail: running the rail exercise now (the same steps as the earlier runs), then reading its closing sweep as sweep B'
  $rc=RailOnlyRun; Say "INFO layout-detail: rail exercise returned $rc"
  $b=LD_Collect 'B-after-rail'
  if($a -and $b){ Say "LAYOUTCOMPARE straight_after_login: pages_with_cut_text=$($a.cut) clipped_entries=$($a.entries) | after_rail_exercise: pages_with_cut_text=$($b.cut) clipped_entries=$($b.entries) | same_bytes_same_process=yes" }
  $readme=@('Layout sweep detail for the released l384 bytes, 125% display, public runner, synthetic data only. One app process, two sweeps.','','A-after-login\  the app layout sweep run straight after the owner login.','B-after-rail\   the app layout sweep that closes the rail exercise (the conditions of the earlier 65 / 49 runs).','Each folder: page-ranking.csv (every page, clipped entries, picture), clipped-cells.csv (page, grid, column, kind of cut, cell text cut to 90 characters), tablefit-settle.txt (the app TableFit log, read from the app state file), layout-sweep.json (raw), worst-pages\ (the pages with most clipped entries), all-pages\ (every page picture).','','Limits: the app records column and cell text, not the row number, and keeps at most 40 distinct entries per page. Counts are distinct entries. No app code was changed.')
  Set-Content -Path (Join-Path (Join-Path $OutDir 'layout-detail') 'README.txt') -Value $readme -Encoding UTF8
}
function LayoutDetailRun(){
  try{ LD_Run }catch{ Say "FAIL layout-detail: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
  Say "RESULT $(BlockResult $script:fails $script:notexec) layout-detail fails=$($script:fails) notexecuted=$($script:notexec) gates_closed=[$((@($script:closedGates) | Select-Object -Unique) -join ', ')]"; return (Verdict)
}
