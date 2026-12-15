# l118 native fresh-default-layout probe. Derived from the l116 stocktake probe helpers (unchanged). Seeds a FRESH database with the new SeedFresh seeder (identical to the pinned SeedSr except that it does NOT switch the new layout on), launches the TRIAL exe, signs in as owner WITHOUT touching any setting, and records the default screens. SYNTHETIC data only.
# Proves (or reports FAIL/NOTEXECUTED): G1 English-header Products import, G2 Arabic-header suggestion shown in the mapping grid and imported, G3 float-artifact prices land as exact cents, G4 a second confirm of the same loaded file is refused with no DB change, G5 a file with one bad row is refused whole with no DB change, G6 Purchases import then an intentional second purchase with a new purchase_ref, G7 two price-like headers: no import without a manual choice; plus export read-back of the imported rows.
# NOT proven: arbitrary files, manual column choice in the mapping grid (EXCLUDED-SCOPE), Sales and OpeningStock modes natively, barcode text traps (OBSERVED literal behaviour offline only, an unresolved review item), English-mode UI, DPI, real data. UIA bounds are not pixel proof; screenshots are for human inspection.
param([Parameter(Mandatory=$true)][string]$Zip,[Parameter(Mandatory=$true)][string]$OutDir,[Parameter(Mandatory=$true)][string]$ExpectZipSha,[Parameter(Mandatory=$true)][string]$ExpectExeSha,[Parameter(Mandatory=$true)][string]$SeedExe,[Parameter(Mandatory=$true)][string]$ExpectSeedSha,[Parameter(Mandatory=$true)][string]$SnapExe,[Parameter(Mandatory=$true)][string]$ExpectSnapSha,[Parameter(Mandatory=$true)][string]$FixDir)
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$log=Join-Path $OutDir 'trial-flow-result.txt'
$script:XimpVersion='v4'; . (Join-Path $PSScriptRoot 'ximp-expect.ps1'); . (Join-Path $PSScriptRoot 'l116-expect.ps1'); $script:Boxes=@{}
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes,System.Windows.Forms,System.Drawing
$AE=[System.Windows.Automation.AutomationElement]; $TS=[System.Windows.Automation.TreeScope]
$script:fails=0; $script:halt=$false; $script:everHalted=$false; $script:notexec=0; $script:notexecIntended=0; $script:abort=$false; $script:closedGates=@(); $script:haltWhy=''; $script:pixelClaims=0; $script:claimedShots=@(); $script:pixelRefused=0; $script:swapDone=$false
# l429 (Main, 1:06 PM): every file this run saves carries this token, so a second run in the same evidence directory writes its own files instead of failing on the first run's names.
# The CI run id when there is one, the local clock when there is not.
$script:runTok=if($env:GITHUB_RUN_ID){ 'r'+$env:GITHUB_RUN_ID } else { (Get-Date).ToString('yyyyMMddTHHmm') }
# ---- helpers (copied verbatim from the restart-export driver by the kit build) ----
# l220: UIA reports infinite rectangles for some off-screen elements; a plain [int] cast of them throws and used to crash the run (dpi125 run). SafeI returns -1 instead.
function SafeI($v){ try{ $d=[double]$v; if([double]::IsInfinity($d) -or [double]::IsNaN($d)){ return -1 }; return [int][math]::Round($d) }catch{ return -1 } }
function Say($m,$nocount=$false){ $l=(Get-Date -Format o)+' '+$m; Add-Content -Path $log -Value $l; Write-Host $l; if(([string]$m) -like 'NOTEXECUTED*'){ if($nocount){ Write-Host ($l+' [tree fact, not a skipped step: printed and not counted against the run]') } elseif(([string]$m) -match '(?i)^NOTEXECUTED (receipt preview identity|identity settings)'){ $script:notexecIntended=[int]$script:notexecIntended+1; Write-Host ($l+' [INTENDED for l409: the identity scrub makes this check report NOTEXECUTED when no identity source exists; recorded and printed, not counted against the run]') } else { $script:notexec=[int]$script:notexec+1 } }
  # l377 (main's rule after two runs were killed at the step timeout with no summary): a running verdict every
  # 120 s, written by the logging function itself, so a timeout always leaves the state of the run in the log and
  # the verdict is read from the lines that exist rather than from a single print at the end.
  try{ if(((Get-Date)-$script:lastVerdict).TotalSeconds -ge 120){ $script:lastVerdict=Get-Date; $vl=(Get-Date -Format o)+(' RESULT-RUNNING fails={0} halt={1} everHalted={2} notexecuted={3} abort={4} elapsed={5}s pixel_claims={6} pixel_refused={7}' -f $script:fails,$script:halt,$script:everHalted,$script:notexec,$script:abort,[int]((Get-Date)-$script:t0).TotalSeconds,$script:pixelClaims,$script:pixelRefused); Add-Content -Path $log -Value $vl; Write-Host $vl } }catch{} }
# l426 (Main, 11:48): one place that reports a closed gate, so the run's last line can name every one of them without a second list
# to keep in sync with the gates themselves. The wording is the shape print-steps.ps1:340 uses: the flag and the value it read.
function GateOff($flag,$what){
  # l429 (Main, 12:52 PM): a gate this flow closes by design is not a step the block skipped, so it gets its own class and does not touch notexecuted. A block
  # with zero failures must never read FAILED because the flow never asked for a gate.
  $v=[string][Environment]::GetEnvironmentVariable($flag)
  Say "GATECLOSED ${what}: not asked for, because $flag=[$v]; a gate this flow closes by design, not a step the block skipped"
  $script:closedGates+="$flag=[$v]" }
function Neutral(){ try{ [System.Windows.Forms.Cursor]::Position=New-Object System.Drawing.Point(500,8) }catch{} }
function Shot($name){ try{ if($name -match 'inventory-default|items-sideopen|rail|layout-|default-after-login'){ try{ $rs=$main.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,'NavRailScroll'))); if($rs){ $rb2=$rs.Current.BoundingRectangle; Say "DIAG rail snap [$name]: $($rs.Current.HelpText) viewport=$((SafeI $rb2.Y))..$((SafeI ($rb2.Y+$rb2.Height)))" } }catch{} }; if($script:moreExpanded){ $script:moreExpanded=$false; try{ $mx=$main.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,'InvMoreExpander'))); if($mx){ $mx.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Collapse(); Start-Sleep -Milliseconds 500 } }catch{} }; Neutral; Start-Sleep -Milliseconds 400; $b=[System.Windows.Forms.SystemInformation]::VirtualScreen; $bmp=New-Object System.Drawing.Bitmap $b.Width,$b.Height; $g=[System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($b.Left,$b.Top,0,0,$bmp.Size); $bmp.Save((Join-Path $OutDir ($name+'.png')),[System.Drawing.Imaging.ImageFormat]::Png); Say "SCREENSHOT $name.png ($($b.Width)x$($b.Height))" }catch{ Say "WARN screenshot $name failed: $($_.Exception.Message)" } }
function TopWins($procId){ $c=New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$procId); return @($AE::RootElement.FindAll($TS::Children,$c)) }
function Dump($w,$name){ try{ $all=$w.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition); $lines=@("window: name=$($w.Current.Name) elements=$($all.Count)"); foreach($e in $all){ $lines+=("{0}|id={1}|name={2}|offscreen={3}" -f $e.Current.ControlType.ProgrammaticName,$e.Current.AutomationId,$e.Current.Name,$e.Current.IsOffscreen) }; $lines | Set-Content -Path (Join-Path $OutDir ($name+'-uia.txt')) -Encoding UTF8 }catch{ Say "WARN dump $name failed" } }
function ProcDiag($why){ try{ if(((Get-Date)-$script:lastPD).TotalSeconds -lt 30){ return }; $script:lastPD=Get-Date; foreach($pp in @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like 'OneForAllGood*' })){ Say "DIAG ProcDiag ($why): pid=$($pp.Id) responding=$($pp.Responding) cpuSec=$([int]$pp.CPU) threads=$($pp.Threads.Count) ws=$([int]($pp.WorkingSet64/1MB))MB" } }catch{} }
$script:t0=Get-Date; $script:navTries=0; $script:navSel=@(); $script:lastPD=[datetime]::MinValue; $script:moreExpanded=$false; $script:lastVerdict=Get-Date; $script:t0=Get-Date
function ById($root,$id,$sec){ $c=New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,$id); $end=(Get-Date).AddSeconds($sec); do{ try{ $e=$root.FindFirst($TS::Descendants,$c) }catch{ ProcDiag "FindFirst $id : $($_.Exception.Message)"; $e=$null }; if($e){return $e}; Start-Sleep -Milliseconds 250 }while((Get-Date) -lt $end); return $null }
function Bounds($w,$tag){ try{ $r=$w.Current.BoundingRectangle; $wa=[System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea; $bottom=$r.Y+$r.Height; Say ("BOUNDS $tag window x=$((SafeI $r.X)) y=$((SafeI $r.Y)) w=$((SafeI $r.Width)) h=$((SafeI $r.Height)) bottom=$([int]$bottom); workarea x=$($wa.X) y=$($wa.Y) w=$($wa.Width) h=$($wa.Height) bottom=$($wa.Bottom); overflow_px=$((SafeI ([math]::Max(0,$bottom-$wa.Bottom))))") }catch{ Say "WARN bounds $tag failed" } }
function Patterns($e){ try{ return (($e.GetSupportedPatterns() | ForEach-Object { $_.ProgrammaticName }) -join ',') }catch{ return '?' } }
# l274: the app writes exception details to %TEMP%\OneForAllGood-crash.log (App.cs, and Msg.cs for unexpected messages). It is read and printed at the end of every run and when the unexpected-error dialog shows, so a modal that blocks the run no longer hides its cause. Synthetic TRIAL data only.
$script:crashDumps=0
function DumpCrashLog($why){ try{ $script:crashDumps=[int]$script:crashDumps+1; $cf=Join-Path ([System.IO.Path]::GetTempPath()) 'OneForAllGood-crash.log'; if(-not (Test-Path $cf)){ Say "DIAG crash log ($why): no file at $cf"; return }; try{ $cfi=Get-Item $cf; Say "DIAG crash log ($why): the app's own crash log is $($cfi.Length) bytes, last written $($cfi.LastWriteTime.ToString('o')) (a time before this run's first log line means it is not from this run)" }catch{ Say "INFO crash log ($why): the file's size and write time could not be read: $($_.Exception.Message)" }; $ct=@(Get-Content $cf -Tail 60 -ErrorAction SilentlyContinue); Say "DIAG crash log ($why): $cf has $($ct.Count) tail lines"; foreach($cl in $ct){ $t=[string]$cl; if($t.Length -gt 300){ $t=$t.Substring(0,300) }; Say "CRASHLOG $t" }; Copy-Item $cf (Join-Path $OutDir ('crash-log-'+$script:crashDumps+'.txt')) -Force -ErrorAction SilentlyContinue }catch{ Say "INFO crash log ($why) read failed: $($_.Exception.Message)" } }
function FindModal(){ foreach($w in (TopWins $p.Id)){ if($w.Current.ClassName -eq '#32770'){ if(([string]$w.Current.Name) -like '*لم يتم الإجراء*' -and [int]$script:crashDumps -lt 3){ DumpCrashLog 'error dialog shown' }; return $w } }
  $c=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Window); foreach($m in @($main.FindAll($TS::Descendants,$c))){ $hasBtn=$false; foreach($k in @($m.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){ if(@('1','2','6','7') -contains $k.Current.AutomationId -and $k.Current.ClassName -ne 'tooltips_class32' -and ([string]$k.Current.Name) -match '^&?(Yes|No|OK|Cancel|نعم|لا|موافق|إلغاء)$'){ $hasBtn=$true } }; if($hasBtn){ return $m } }; return $null }
# l369: the sign-in refusal dialog. Runs 47484094811 and 47493781832 showed a permission dialog (لم يتم الإجراء / هذا الحساب لا يملك صلاحية هذا الإجراء) about 3 s after an Inventory sign-in, raised inside Login_Click's Run() wrapper by RefreshCore, and again after every navigation, which blocked the tail of both runs. This asserts it is absent, and it PASSES only when the app has settled: the rail must have rendered, which is an app fact rather than a sleep, and the dialog is looked for on every pass of that wait so one that appears during the settle window is caught rather than missed.
function AssertNoRefusalDialog($tag){
  $dlg=FindModal
  if($dlg){ $t=''; try{ $t=(@(WinBoxStatics $dlg) -join ' / ') }catch{}; Say "FAIL $tag a permission dialog is open (title=[$([string]$dlg.Current.Name)] text=[$t])"; Shot "dlg-$tag"; $script:fails++; return $false }
  $rail=@(); $end=(Get-Date).AddSeconds(25)
  do{
    $dlg=FindModal
    if($dlg){ $t=''; try{ $t=(@(WinBoxStatics $dlg) -join ' / ') }catch{}; Say "FAIL $tag a permission dialog opened while the page was settling (title=[$([string]$dlg.Current.Name)] text=[$t])"; Shot "dlg-$tag"; $script:fails++; return $false }
    try{ $rail=@(RailItems) }catch{ $rail=@() }
    if(@($rail).Count -gt 0){ break }
    Start-Sleep -Milliseconds 500
  }while((Get-Date) -lt $end)
  if(@($rail).Count -eq 0){ Say "FAIL $tag the rail never rendered within 25 s, so the absence of a dialog could not be established"; $script:fails++; return $false }
  $dlg=FindModal
  if($dlg){ $t=''; try{ $t=(@(WinBoxStatics $dlg) -join ' / ') }catch{}; Say "FAIL $tag a permission dialog is open after the page settled (title=[$([string]$dlg.Current.Name)] text=[$t])"; Shot "dlg-$tag"; $script:fails++; return $false }
  $wins=@(); foreach($w in @(TopWins $p.Id)){ try{ $wins += [string]$w.Current.ClassName }catch{ $wins += '?' } }
  Say "PASS $tag no permission dialog after sign-in (rail $(@($rail).Count) items, top-level windows: $($wins -join ','))"
  return $true
}

function Halt($why){ $script:everHalted=$true; if(-not $script:haltWhy){ $script:haltWhy=$why }; if(-not $script:halt){ $script:halt=$true;
  # l423b: a halt whose reason is only in a picture costs somebody a round trip. When a dialog is open its title AND
  # its body go into the log line; the caller still takes the picture exactly as before.
  $mb=""; try{ $hm=FindModal; if($hm){ $mb=" title=[$($hm.Current.Name)] text=[$((@(WinBoxStatics $hm)) -join ' / ')]" } }catch{}
  Say "HALT $why$mb; all dependent actions are skipped"; try{ DumpLockLog "halt" }catch{} } }
# one exit verdict for the whole run: any failure, any halt that ever happened (sticky, never cleared), any NOTEXECUTED step or an abort makes the exit non-zero
function Verdict(){ if($script:fails -gt 0 -or $script:halt -or $script:everHalted -or $script:abort){ return 1 }; if([int]$script:notexec -gt 0){ return 2 }; return 0 }
# l429 (Main, 12:52 PM): one word for every block result, and it has three states. FAILED only when something failed; PARTIAL when nothing failed and a step that
# should have run did not; PASSED when both are zero. A block with zero failures is never FAILED. The exit code follows the same three states: 0 passed, 2 partial,
# 1 failed, so a caller cannot collapse a partial into a failure without doing it on purpose.
# l429 (Main, 12:53 PM): NO FIXED-NAME WRITES. A file a previous pass wrote must never be read back as this pass's output, and nothing is deleted to make room for a write.
# Every artifact this run saves gets a pass number that only grows, and if the name is already taken the pass says so and stops instead of clearing the way.
$script:passNo=0
$script:verdictWritten=$false
function PassName([string]$path){
  $script:passNo++
  $leaf=Split-Path $path -Leaf; $dir=Split-Path $path -Parent
  $ext=[System.IO.Path]::GetExtension($leaf); $base=$leaf.Substring(0,$leaf.Length-$ext.Length)
  return (Join-Path $dir ("$base-$($script:runTok)-p$($script:passNo)$ext")) }
function PassFree([string]$path,[string]$what){
  if(Test-Path $path){ Say "FAIL $what the name $path is already taken before this pass writes it; a pass writes its own file and nothing is deleted to make room"; $script:fails++; return $false }
  return $true }
function BlockResult($f,$n){ if([int]$f -gt 0){ return 'FAILED' }; if([int]$n -gt 0){ return 'PARTIAL' }; return 'PASSED' }
# l429 (Main, 1:03 PM): a verdict that only exists in the exit code is a verdict the reader has to reconstruct, so the state is written down as a file in the evidence
# directory before the run exits: the word, the three numbers and the closed gates, the same numbers the block lines printed. The job conclusion is unchanged: a
# PARTIAL still fails the step, because a run that did not measure something must not look clean.
function WriteVerdict($tag){
  if($script:verdictWritten){ return }
  try{
    if($script:haltWhy){ $tag="$tag; halt: $($script:haltWhy)" }
    $gl=if(@($script:closedGates).Count -gt 0){ (@($script:closedGates) | Select-Object -Unique) -join ', ' } else { 'none' }
    # l437 (Main, 4:23 PM): a picture with no pixel claim behind it is not proof of anything, so every run names the pictures it saved and did not
    # measure. The list is read off the disk rather than off a convention: every picture in the evidence directory minus the ones a claim was made about.
    $unclaimed=@(); $claimed=@()
    try{
      $pics=@(Get-ChildItem $OutDir -File -Recurse -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in '.png','.jpg','.jpeg' } | Sort-Object Name)
      $cl=@($script:claimedShots | ForEach-Object { [string]$_ })
      foreach($pp in $pics){ if($cl -contains $pp.Name){ $claimed+=$pp.Name } else { $unclaimed+=$pp.Name } }
      Say "PIXELS CLAIMED: $($claimed.Count) picture(s) carry a pixel claim behind them: [$((@($claimed | Select-Object -First 20)) -join ', ')]"
      Say "PIXELS UNCLAIMED: $($unclaimed.Count) picture(s) were saved with no pixel claim behind them, so none of them is proof that anything was measured:"
      foreach($u in @($unclaimed | Select-Object -First 40)){ Say "PIXELS UNCLAIMED: $u" }
      if($unclaimed.Count -gt 40){ Say "PIXELS UNCLAIMED: and $($unclaimed.Count-40) more, every one named in unclaimed-pictures.txt" }
      Set-Content -Path (Join-Path $OutDir 'unclaimed-pictures.txt') -Value (@($unclaimed) -join "`n") -Encoding UTF8
    }catch{ Say "INFO pixels unclaimed: the picture list could not be built: $($_.Exception.Message)" }
    $st=BlockResult $script:fails $script:notexec
    $line="VERDICT $st fails=$($script:fails) notexecuted=$($script:notexec) gates_closed=[$gl] pixel_claims=$($script:pixelClaims) pixel_refused=$($script:pixelRefused) pixel_unclaimed=$($unclaimed.Count) unclaimed_names=[$((@($unclaimed | Select-Object -First 12)) -join ', ')] ($tag)"
    Set-Content -Path (Join-Path $OutDir 'VERDICT.txt') -Value $line -Encoding UTF8
    $script:verdictWritten=$true
    Say $line
  }catch{ Say "FAIL verdict file: $($_.Exception.Message)"; $script:fails++ }
}
# l429 (Main, 1:06 PM): the verdict file has to exist for the run that went wrong, not only for the run that went well. An uncaught terminating error used to leave the exit
# code as the only verdict; now it prints the error and the line, writes VERDICT.txt with the exception in the tag, and exits 1 exactly as the uncaught error did before.
trap {
  $m=''; try{ $m=($_.Exception.Message -replace '\s+',' ') }catch{}
  if($m.Length -gt 120){ $m=$m.Substring(0,120) }
  $ln=0; try{ $ln=$_.InvocationInfo.ScriptLineNumber }catch{}
  try{ Say "FAIL unhandled: $m (line $ln)" }catch{}
  try{ $script:fails++; WriteVerdict "exception: $m" }catch{}
  exit 1 }
# l368: a permission refusal is the app working, not an obstacle. A role without the right gets a modal titled
# لم يتم الإجراء with the body هذا الحساب لا يملك صلاحية هذا الإجراء. That is an expected state: it is
# asserted, dismissed with موافق and the run continues, so a correct refusal no longer halts every dependent action behind it.
function RefusalBody($m){ try{ foreach($t in @(WinBoxStatics $m)){ if([string]$t -like '*لا يملك صلاحية*'){ return [string]$t } } }catch{}; return '' }
function DismissRefusal($m,$tag){
  $b=RefusalBody $m
  if(-not $b){ return $false }
  Say "DIAG $tag refusal body: [$($b -replace '\s+',' ')]"
  Check ($b -like '*هذا الحساب لا يملك صلاحية هذا الإجراء*') "$tag permissions: the app refuses an action this role may not take"
  $ok=$null
  try{ foreach($k in @($m.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){ if(([string]$k.Current.Name) -match '^&?\s*موافق$'){ $ok=$k; break } } }catch{}
  if(-not $ok){ Say "WARN $tag refusal: the موافق button was not found"; return $false }
  try{ $ok.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "WARN $tag refusal: invoke موافق failed: $($_.Exception.Message)"; return $false }
  Start-Sleep -Milliseconds 900
  if(FindModal){ Say "WARN $tag refusal: a modal is still open after موافق"; return $false }
  Say "INFO $tag refusal dismissed, continuing"
  return $true
}
# l428 (Main, 12:23 and 12:25): three additions, all of them about a silence in the log rather than a defect in the app.
# (1) BlockClean is the modal precondition: a block that starts on top of a leftover dialog fails by name and says which dialog is open, instead of
#     running its checks against the wrong screen. The stuck «تأكيد البيع» cost three areas in the optional-steps run.
# (2) AuditStrip and AuditCallSites are the census. Six dead blocks were invisible today because the harness reports what it did and says nothing about
#     what it never reached: silence reads as clean. The audit names every function nothing references, and every function referenced only inside a string,
#     against two explicit allowlists that print their reason on every run and can only shrink.
function BlockClean($tag){
  $m=FindModal
  if($m){
    $t=''; try{ $t=[string]$m.Current.Name }catch{ $t='(title unreadable)' }
    $b=''; if(Get-Command WinBoxStatics -ErrorAction SilentlyContinue){ try{ $b=(@(WinBoxStatics $m) -join ' / ') }catch{ $b='(text unreadable)' } }
    Say "FAIL ${tag} block: the screen was not clean at the start of the block; a dialog was already open: title=[$t] text=[$b]"
    $script:fails++
    Shot "block-dirty-$tag"
    [void](ModalDismiss $m "block-$tag")
    Start-Sleep 1
    if(FindModal){ Say "FAIL ${tag} block: the dialog could not be closed, so the block cannot start on a clean screen"; $script:fails++; return $false }
    Say "INFO ${tag} block: the leftover dialog was closed, and the block started on a clean screen"
    return $true
  }
  Say "INFO ${tag} block: clean state confirmed before the block starts (no dialog open)"
  return $true
}
function AuditStrip([string]$t){
  # Blank comments and the literal text of quoted strings, but keep code that lives inside a double-quoted string's $( ) subexpression, because that code runs.
  # Without that, every helper called inside an interpolated log line looks dead: RectText, RailOffset, RootDesc and RO_NamesDump are all called that way, and an
  # earlier version of this function would have put four live helpers on a dead list. Character codes are used instead of quote characters so this function's own
  # text cannot confuse the pass, and an earlier draft's here-string pattern ate this file entirely.
  $sb=New-Object System.Text.StringBuilder
  $fm=New-Object System.Collections.ArrayList
  $fd=New-Object System.Collections.ArrayList
  [void]$fm.Add('code'); [void]$fd.Add(0)
  $i=0; $n=$t.Length
  while($i -lt $n){
    $c=$t[$i]; $top=$fm.Count-1; $m=$fm[$top]
    if($m -eq 'single'){
      if($c -eq [char]39){
        if(($i+1) -lt $n -and $t[$i+1] -eq [char]39){ [void]$sb.Append('  '); $i+=2; continue }
        $fm.RemoveAt($top); $fd.RemoveAt($top)
      }
      if($c -eq [char]10){ [void]$sb.Append([char]10) } else { [void]$sb.Append(' ') }
      $i++; continue
    }
    if($m -eq 'double'){
      if($c -eq [char]96){ [void]$sb.Append('  '); $i+=2; continue }
      if($c -eq [char]34){ $fm.RemoveAt($top); $fd.RemoveAt($top); [void]$sb.Append(' '); $i++; continue }
      if($c -eq [char]36 -and ($i+1) -lt $n -and $t[$i+1] -eq [char]40){ [void]$fm.Add('code'); [void]$fd.Add(1); [void]$sb.Append('('); $i+=2; continue }
      if($c -eq [char]10){ [void]$sb.Append([char]10) } else { [void]$sb.Append(' ') }
      $i++; continue
    }
    if($c -eq [char]35){ while($i -lt $n -and $t[$i] -ne [char]10){ $i++ }; continue }
    if($c -eq [char]39){ [void]$fm.Add('single'); [void]$fd.Add(0); [void]$sb.Append(' '); $i++; continue }
    if($c -eq [char]34){ [void]$fm.Add('double'); [void]$fd.Add(0); [void]$sb.Append(' '); $i++; continue }
    if($fd[$top] -gt 0){
      if($c -eq [char]40){ $fd[$top]=$fd[$top]+1 }
      elseif($c -eq [char]41){
        $fd[$top]=$fd[$top]-1
        if($fd[$top] -eq 0){ $fm.RemoveAt($top); $fd.RemoveAt($top); [void]$sb.Append(')'); $i++; continue }
      }
    }
    [void]$sb.Append($c); $i++
  }
  return $sb.ToString()
}
function AuditCallSites(){
  Say 'AUDIT purpose: the point of this audit is not that there is no dead code. It is that the dead code is known, counted and printed with its reason, and that new dead code cannot appear quietly. Anything named in the allowlist is printed on every run with its reason and does not fail the run; anything NOT in it fails by name. The allowlist can only shrink.'
  # Found on 2026-12-07 by the first run of this audit: no code reference anywhere in native-run, with comments and the literal text of quoted strings excluded.
  $allow=@{}
  foreach($n in @('BizHeaderIndex','CloseStrayDialogs','GridCount','GridRows','L116Residue','L116Rules','L116StkRules','L116StkSnapVerdict','L116Verdict','LayoutProof','MapComboCheck','Maximize','MsgText','NumEq','PressIn2','ProbeText','RefFixtureStep','RevealEl','RowByCell','RowIs','SaveViaWin32','ScrollPanel','Sel','SelectExact','SelectOne','SetBox','ShotAt','Skip','SnapGate','StatusEl','StkGone','StockShot','ValueOf','XLinkCheck','XRowRealized','XRowsWithCell')){ $allow[$n]='defined and never called: nothing in native-run references it in code; found 2026-12-07 by the first run of this audit; kept until a person rules on it' }
  $allow['Maximize']='named only inside a regular-expression character set in business-steps.ps1; the function itself is never called'
  $allow['MsgText']='named only as a label in a log line; the function itself is never called'
  $files=@(Get-ChildItem -Path $PSScriptRoot -Filter *.ps1 -File)
  if($files.Count -lt 5){ Say "FAIL audit: only $($files.Count) script files found next to the harness, so this census would prove nothing"; $script:fails++; return }
  $code=@{}
  foreach($f in $files){ $code[$f.Name]=AuditStrip ([string](Get-Content -Path $f.FullName -Raw)) }
  $defs=@{}
  foreach($f in $files){ foreach($m in [regex]::Matches($code[$f.Name],'(?m)^\s*function\s+([A-Za-z0-9_\-]+)')){ $n=$m.Groups[1].Value; if(-not $defs.ContainsKey($n)){ $defs[$n]=$f.Name } } }
  if($defs.Count -lt 50){ Say "FAIL audit: only $($defs.Count) function definitions were found, which is too few to be this harness, so the census read the wrong files"; $script:fails++; return }
  $refs=0; $dead=@()
  foreach($n in @($defs.Keys | Sort-Object)){
    $rx='(?<![\w\-])'+[regex]::Escape($n)+'(?![\w\-])'
    $defrx='^\s*function\s+'+[regex]::Escape($n)+'(\s|\(|\{|$)'
    $c=0
    foreach($f in $files){
      $txt=$code[$f.Name]
      foreach($m in [regex]::Matches($txt,$rx)){
        $ls=$txt.LastIndexOf("`n",[math]::Max(0,$m.Index-1))
        $ln=$txt.Substring($ls+1,[math]::Min(300,$txt.Length-$ls-1)).Split("`n")[0]
        if($ln -match $defrx){ continue }
        $c++
      }
    }
    $refs+=$c
    if($c -eq 0){ $dead+=$n }
  }
  Say "AUDIT census: scripts $($files.Count), functions defined $($defs.Count), references in code $refs, functions with no reference in code at all $($dead.Count)"
  $bad=@()
  foreach($n in $dead){
    if($allow.ContainsKey($n)){ Say "AUDIT dead (known): $n defined in $($defs[$n]); reason: $($allow[$n])" }
    else { $bad+=("the function [$n] in $($defs[$n]) is defined and nothing in the tree references it in code, so every check inside it is dead code that no run will ever print; add a call site, or name it in this audit's allowlist with a reason and the date") }
  }
  foreach($b in $bad){ Say "FAIL audit: $b"; $script:fails++ }
  if($bad.Count -eq 0){ Say "PASS audit: every function defined in the harness is referenced in code or named in the allowlist above with its reason ($(@($allow.Keys).Count) known dead, all printed)" }
}
function Guard($tag){ if($script:halt){ Say "SKIPPED $tag (halted)"; return $false }; $m=FindModal; if($m){ if(DismissRefusal $m $tag){ return $true }; Halt "$tag blocked: an unexpected modal is open"; Shot "dlg-unexpected-before-$tag"; return $false }; return $true }
$script:ssTries=@{}
# l144: lock diagnostics and re-login. The app writes every lock reason to %TEMP%\OneForAllGood-lock.log; print it, and if the login form is showing (account was locked) sign in again as owner, at most 3 times per run, and log it. A re-login does not restore the page that was open, so the caller still reports its own result.
# l149: restart between big sections so every Sales-dependent block starts on the FIRST page entry after a fresh login (v44-v48: after leaving Sales and re-entering it the UIA tree kept the previous page). The database persists across the restart (shift, stock and sales state continue). Not run when the run is halted; a failed relaunch or login is a FAIL and halts, never silent.
function RestartApp($tag){
  if($script:halt){ Say "NOTEXECUTED restart $tag : run halted"; return $false }
  try{ Sanitize "before-restart-$tag"; Say "DIAG RestartApp $tag : closing the app and starting a fresh instance"
    try{ $script:p.CloseMainWindow() | Out-Null; Start-Sleep 3; if(-not $script:p.HasExited){ $script:p.Kill() } }catch{}; Start-Sleep 2
    $script:mainHwnd=0; $script:lastNav=$null; $script:ssTries=@{}
    Launch "launch-$tag"; if($script:halt -or -not $main){ Say "FAIL restart $tag : app did not relaunch"; $script:fails++; Halt "restart $tag"; return $false }
    $ok=Login 'owner' $pwOwner "owner-$tag"; if(-not $ok){ Say "FAIL restart $tag : login after relaunch failed"; $script:fails++; return $false }
    Say "DIAG RestartApp $tag : fresh instance signed in"; return $true
  }catch{ Say "FAIL restart $tag : $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++; return $false } }
$script:reLogins=0
# l148: re-find the main window element from its HWND (a cached element can keep describing an earlier page). Called after every successful page switch and before the scroll fallback.
$script:mainHwnd=0
function ReanchorMain($why){
  try{ if($script:mainHwnd -eq 0 -and $main){ $script:mainHwnd=[int64]$main.Current.NativeWindowHandle }; if($script:mainHwnd -eq 0){ return }
    $e=[System.Windows.Automation.AutomationElement]::FromHandle([System.IntPtr]$script:mainHwnd); if($e){ $script:main=$e; Say "DIAG ReanchorMain ($why): main re-found from HWND $($script:mainHwnd)" }
  }catch{ Say "INFO ReanchorMain ($why) failed: $($_.Exception.Message)" } }
# l145: a real mouse click is only made when the whole element lies inside its nearest vertically scrollable ancestor (the rail viewport), below the header band (Tabs top), and not on the lock/logout button. v46 clicked a rail item that had scrolled under the header and hit the lock-account button.
function SafeRailClickOk($el,$tag){
  try{ try{ $el.GetCurrentPattern([System.Windows.Automation.ScrollItemPattern]::Pattern).ScrollIntoView(); Start-Sleep -Milliseconds 300 }catch{}
    $b=$el.Current.BoundingRectangle; if($b.IsEmpty -or $b.Width -lt 5 -or $b.Height -lt 5){ Say "DIAG $tag click guard: element has no usable bounds"; return $false }
    $cx=$b.X+$b.Width/2; $cy=$b.Y+$b.Height/2
    $w=[System.Windows.Automation.TreeWalker]::ControlViewWalker; $a=$w.GetParent($el); $cont=$null
    while($a -and -not [object]::ReferenceEquals($a,$main) -and $a.Current.ControlType -ne [System.Windows.Automation.ControlType]::Window){ $ok=$false; try{ $ok=[bool]$a.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern).Current.VerticallyScrollable }catch{}; if($ok){ $cont=$a; break }; $a=$w.GetParent($a) }
    if($cont){ $c=$cont.Current.BoundingRectangle; for($sk=0;$sk -lt 3 -and ($b.Y -lt ($c.Y+2) -or ($b.Y+$b.Height) -gt ($c.Y+$c.Height-2));$sk++){ try{ $sp=$cont.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern); $vp=$sp.Current.VerticalScrollPercent; if($b.Y -lt ($c.Y+2)){ $np=[Math]::Max(0,$vp-25) } else { $np=[Math]::Min(100,$vp+25) }; $sp.SetScrollPercent(-1,$np); Start-Sleep -Milliseconds 300; Say "DIAG $tag click guard: scrolled the container $vp% -> $np%"; $b=$el.Current.BoundingRectangle }catch{ break } }; $cy=$b.Y+$b.Height/2; if($b.Y -lt ($c.Y+2) -or ($b.Y+$b.Height) -gt ($c.Y+$c.Height-2)){ Say "DIAG $tag click guard: element y=$((SafeI $b.Y))..$((SafeI ($b.Y+$b.Height))) is not fully inside its scroll container y=$((SafeI $c.Y))..$((SafeI ($c.Y+$c.Height))); click skipped"; return $false } } else { Say "DIAG $tag click guard: no scrollable ancestor found" }
    $tb=ById $main 'Tabs' 0; if($tb){ $t=$tb.Current.BoundingRectangle; if($cy -lt $t.Y){ Say "DIAG $tag click guard: point y=$([int]$cy) is above the page area (header band, Tabs top y=$((SafeI $t.Y))); click skipped"; return $false } }
    $lo=ById $main 'LogoutButton' 0; if($lo){ $l=$lo.Current.BoundingRectangle; if(-not $l.IsEmpty -and $cx -ge ($l.X-6) -and $cx -le ($l.X+$l.Width+6) -and $cy -ge ($l.Y-6) -and $cy -le ($l.Y+$l.Height+6)){ Say "DIAG $tag click guard: point is on the lock/logout button; click skipped"; return $false } }
    return $true
  }catch{ Say "DIAG $tag click guard error (click skipped): $($_.Exception.Message)"; return $false } }
# l378: the rail is a scroll container of virtualized items. Existence is not visibility: l376 lost 89 minutes and
# l378-print lost its only chance to an item that HAD bounds (788,464 208x32) but sat outside the rail viewport, so
# Select() did nothing, Space did nothing and the click guard refused. Before any Select(), compare the item rect
# against the rail's own viewport rect and scroll unless the item is fully inside it; re-find the element after
# scrolling and re-check. Log the item rect, the viewport rect and the offset on every navigation, pass or fail.
function RailScrollContainer($el){
  try{ $w=[System.Windows.Automation.TreeWalker]::ControlViewWalker; $a=$w.GetParent($el)
    while($a -and -not [object]::ReferenceEquals($a,$main) -and $a.Current.ControlType -ne [System.Windows.Automation.ControlType]::Window){
      $ok=$false; try{ $ok=[bool]$a.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern).Current.VerticallyScrollable }catch{}
      if($ok){ return $a }; $a=$w.GetParent($a) } }catch{}
  return $null }
function RectText($r){ try{ if($null -eq $r -or $r.IsEmpty){ return 'empty' }; return ("{0},{1} {2}x{3}" -f (SafeI $r.X),(SafeI $r.Y),(SafeI $r.Width),(SafeI $r.Height)) }catch{ return 'unreadable' } }
function RailOffset($sp){ if(-not $sp){ return 'n/a' }; try{ return [string][math]::Round([double]$sp.Current.VerticalScrollPercent,1) }catch{ return 'n/a' } }
function RailInside($el,$cont){
  try{ $b=$el.Current.BoundingRectangle
    if($b.IsEmpty -or $b.Width -lt 5 -or $b.Height -lt 5){ return $false }
    if(-not $cont){ return $true }
    $c=$cont.Current.BoundingRectangle; if($c.IsEmpty){ return $true }
    return (($b.Y -ge ($c.Y+2)) -and (($b.Y+$b.Height) -le ($c.Y+$c.Height-2))) }catch{ return $false } }
function RefindRail($el,$tag,$labels){
  try{ if($el){ $bb=$el.Current.BoundingRectangle; if(-not $bb.IsEmpty -and $bb.Width -ge 5){ return $el } } }catch{}
  try{ $rr=@(RailDiag "refind-$tag"); $ii=@(RailMatch @($rr | ForEach-Object { $_.Label }) $labels); $mm=@($ii | ForEach-Object { $rr[$_] })
    if($mm.Count -eq 1){ Say "DIAG rail $tag item re-found after the tree changed"; return $mm[0].El } }catch{}
  return $null }
function EnsureRailVisible($el,$tag,$labels){
  $cont=RailScrollContainer $el; $sp=$null
  try{ if($cont){ $sp=$cont.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern) } }catch{ Say "INFO rail $tag the rail scroll pattern is not available: $($_.Exception.Message)" }
  $v=if($cont){ $cont.Current.BoundingRectangle } else { $null }
  Say "DIAG rail $tag before any scroll: item rect=$(RectText $el.Current.BoundingRectangle) viewport=$(RectText $v) offset=$(RailOffset $sp)"
  if(RailInside $el $cont){ Say "DIAG rail $tag item is fully inside the rail viewport; no scroll needed"; return $el }
  if(-not $cont){ Say "INFO rail $tag item is not visible and the rail has no scrollable ancestor"; return $null }
  try{ $el.GetCurrentPattern([System.Windows.Automation.ScrollItemPattern]::Pattern).ScrollIntoView(); Start-Sleep -Milliseconds 350 }catch{ Say "INFO rail $tag ScrollItemPattern.ScrollIntoView failed: $($_.Exception.Message)" }
  $el=RefindRail $el $tag $labels
  if($el -and (RailInside $el $cont)){ Say "DIAG rail $tag after ScrollIntoView: item rect=$(RectText $el.Current.BoundingRectangle) viewport=$(RectText $cont.Current.BoundingRectangle) offset=$(RailOffset $sp); fully inside"; return $el }
  Say "DIAG rail $tag after ScrollIntoView: item rect=$(if($el){RectText $el.Current.BoundingRectangle}else{'not found'}) viewport=$(RectText $cont.Current.BoundingRectangle) offset=$(RailOffset $sp); still not fully inside, stepping the scroll"
  if(-not $sp){ Say "INFO rail $tag the rail cannot be scrolled stepwise"; return $null }
  foreach($pct in @(0,15,30,45,60,75,90,100)){
    try{ $sp.SetScrollPercent(-1,[double]$pct); Start-Sleep -Milliseconds 400 }catch{ Say "INFO rail $tag SetScrollPercent $pct failed: $($_.Exception.Message)" }
    $el=RefindRail $el $tag $labels
    if($el -and (RailInside $el $cont)){ Say "DIAG rail $tag at offset $pct%: item rect=$(RectText $el.Current.BoundingRectangle) viewport=$(RectText $cont.Current.BoundingRectangle) offset=$(RailOffset $sp); fully inside"; return $el }
    Say "DIAG rail $tag at offset $pct%: item rect=$(if($el){RectText $el.Current.BoundingRectangle}else{'not found'}) viewport=$(RectText $cont.Current.BoundingRectangle); not fully inside" }
  Say "INFO rail $tag item never became fully visible inside the rail viewport"
  return $null }
$script:lastNav=$null; $script:inRestore=$false
function DumpLockLog($tag){ try{ $ll=Join-Path ([System.IO.Path]::GetTempPath()) 'OneForAllGood-lock.log'; if(Test-Path $ll){ $lt=Get-Content -Raw $ll; if($lt.Length -gt 4000){ $lt=$lt.Substring($lt.Length-4000) }; Say "DIAG $tag app lock log: $($lt -replace '\r?\n',' | ')" } else { Say "DIAG $tag app lock log: file not present (no lock was recorded by the app)" } }catch{ Say "INFO $tag lock log unreadable: $($_.Exception.Message)" } }
function ReLogin($why){
  try{ if($script:reLogins -ge 3){ return $false }
    $lu=ById $main 'LoginUsername' 0; if(-not $lu){ return $false }; $tb=ById $main 'Tabs' 0; if($tb -and -not $tb.Current.IsOffscreen){ return $false }
    $script:reLogins++; Say "DIAG RELOGIN the login form is showing ($why); app was locked. Re-login $($script:reLogins) of 3"; DumpLockLog 'relogin'
    $ok=Login 'owner' $pwOwner "relogin$($script:reLogins)"; Say "DIAG RELOGIN result ok=$ok"; if($ok -and $script:lastNav -and -not $script:inRestore){ $script:inRestore=$true; try{ $ln=$script:lastNav; Say "DIAG RELOGIN restoring page $($ln.tag)"; $rr=NavTo $ln.labels "restore-$($ln.tag)" $ln.pageId $ln.topId; Say "DIAG RELOGIN page restore ok=$rr" }finally{ $script:inRestore=$false } }; return [bool]$ok
  }catch{ Say "INFO ReLogin failed (script line $($_.InvocationInfo.ScriptLineNumber)): $($_.Exception.Message)"; return $false } }
# l144: when an AutomationId is not found after the normal lookup, scroll every ScrollPattern container under the main window (0%, 100%, then 25/50/75%), re-find after each container move, and log container, percent and result. Capped at 6 searches per id. Still not found stays not found (callers report NOTEXECUTED or FAIL); this never fabricates an element.
function ScrollSearch($id,$why){
  try{ $k=[string]$id; if(-not $script:ssTries.ContainsKey($k)){ $script:ssTries[$k]=0 }; $script:ssTries[$k]++; if($script:ssTries[$k] -gt 2){ return $null }
    $cs=@($main.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::IsScrollPatternAvailableProperty,$true))))
    Say "DIAG ScrollSearch $id ($why) try $($script:ssTries[$k]): $($cs.Count) scroll containers"
    foreach($sid in @('SalesScroll','SettingsScroll')){ $se=ById $main $sid 0; if($se){ try{ $sp0=$se.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern); $vp=-1; try{ $vp=$sp0.Current.VerticalScrollPercent }catch{}; $sp0.SetScrollPercent([System.Windows.Automation.ScrollPattern]::NoScroll,0); Start-Sleep -Milliseconds 300; $e0=ById $main $id 0; Say "DIAG ScrollSearch $id named scroller $sid was at $vp%, set to 0%: found=$([bool]$e0)"; if($e0){ return $e0 } }catch{ Say "DIAG ScrollSearch $id named scroller $sid not scrollable: $($_.Exception.Message)" } } }
    foreach($pct in @(0,100,50)){ $ci=0
      foreach($c in $cs){ $ci++; $sp=$null; try{ $sp=$c.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern) }catch{ continue }
        $vs=$false; try{ $vs=$sp.Current.VerticallyScrollable }catch{}; if(-not $vs){ continue }; $cn0=""; try{ $cn0=$c.Current.ClassName }catch{}; if($cn0 -eq "DataGrid"){ continue }
        $cid=''; $cls=''; try{ $cid=$c.Current.AutomationId; $cls=$c.Current.ClassName }catch{}
        try{ $sp.SetScrollPercent([System.Windows.Automation.ScrollPattern]::NoScroll,[double]$pct) }catch{ Say "DIAG ScrollSearch $id container $ci id=[$cid] class=[$cls] set $pct% failed: $($_.Exception.Message)"; continue }
        Start-Sleep -Milliseconds 300
        $e=ById $main $id 0; Say "DIAG ScrollSearch $id container $ci id=[$cid] class=[$cls] at $pct%: found=$([bool]$e)"
        if($e){ return $e } } }
    Say "DIAG ScrollSearch ${id}: not found after all containers and percents"
  }catch{ Say "INFO ScrollSearch $id failed (script line $($_.InvocationInfo.ScriptLineNumber)): $($_.Exception.Message)" }
  return $null }
# l164: Pick fallback. Controls inside the collapsed InvMoreExpander (header: المزيد من الإجراءات) or the collapsed InvSidePanel are absent from UIA (first real l162 run: ItemCardButton, LoyaltyButton, BusinessToolsButton, PriceTiersButton, DraftReceiveButton not found). Pick expands the expander and, if still not found, opens the side panel, once, then looks again. Quiet: no Halt or FAIL here; the caller reports a miss.
function ExpandMoreQuiet($id){
  try{
    $x=ById $main 'InvMoreExpander' 1
    if($x){ $ec=$x.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern); $st=[string]$ec.Current.ExpandCollapseState
      if($st -ne 'Expanded'){ $script:moreExpanded=$true; $ec.Expand(); Start-Sleep -Milliseconds 900; Say "INFO pick: InvMoreExpander expanded to look for $id" }
      $e=ById $main $id 2; if($e){ return $e } }
    # ItemCardButton, PriceTiersButton, DraftReceiveButton and the bonus fields live in InvSidePanel, which starts Collapsed (and so absent from UIA) until InvPanelToggleButton is pressed. Press it only when the panel is not showing (ProductName absent), so a second call never closes it.
    $pn=ById $main 'ProductName' 1
    if(-not $pn){ $tg=ById $main 'InvPanelToggleButton' 2
      if($tg){ $tg.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 1200; Say "INFO pick: InvPanelToggleButton pressed to open the side panel while looking for $id" } }
    return (ById $main $id 3)
  }catch{ Say "INFO pick: expander/side panel fallback failed for ${id}: $($_.Exception.Message)"; return $null } }
# l238: in-app state fallback. When UI Automation shows a stale tree (l236/l237: 77 elements, only the rail) but the app's own state file (POS_UI_STATE, rewritten every 0.7 s, written by the app from its visual tree) lists the control as visible with a screen rectangle, the driver does ONE real mouse click at the rectangle centre (after a real mouse wheel over the window when the control is off the window). This is a physical click like a user's; it is logged as "via in-app state" and is NOT UI Automation evidence.
function StateRead(){ try{ $sf=$env:POS_UI_STATE; if($sf -and (Test-Path $sf)){ return (Get-Content $sf -Raw | ConvertFrom-Json) } }catch{}; return $null }
function StateCtl($id){ $js=StateRead; if(-not $js){ return $null }; $pp=$js.controls.PSObject.Properties[$id]; if(-not $pp){ return $null }; return [pscustomobject]@{ C=$pp.Value; O=@($js.origin) } }
function StateWheel($o,$delta){ try{ [void][M.U]::SetCursorPos([int]($o[0]+$o[2]/2),[int]($o[1]+$o[3]/2)); Start-Sleep -Milliseconds 150; [M.U]::mouse_event(0x0800,0,0,$(if($delta -lt 0){ [uint32]([uint64]4294967296+$delta) }else{ [uint32]$delta }),[UIntPtr]::Zero); Start-Sleep -Milliseconds 1100 }catch{} }
function StateFind($id){ for($i=0;$i -lt 14;$i++){ $s=StateCtl $id; if(-not $s -or -not $s.C.visible -or @($s.C.screen).Count -lt 4){ return $null }; $r=@($s.C.screen); $o=@($s.O); if($o.Count -lt 4){ return $null }
    $cy=$r[1]+$r[3]/2; $cx=$r[0]+$r[2]/2
    if($cy -gt ($o[1]+$o[3]-10)){ StateWheel $o -360; continue }
    if($cy -lt ($o[1]+10)){ StateWheel $o 360; continue }
    return [pscustomobject]@{ X=[int]$cx; Y=[int]$cy; R=$r; O=$o } }
  return $null }
function StateClick($id){ $f=StateFind $id; if(-not $f){ Say "INFO state-click ${id}: not visible in the in-app state"; return $false }
  try{ [void][M.U]::SetCursorPos($f.X,$f.Y); Start-Sleep -Milliseconds 300; [M.U]::mouse_event(2,0,0,0,[UIntPtr]::Zero); [M.U]::mouse_event(4,0,0,0,[UIntPtr]::Zero); Start-Sleep -Milliseconds 1500; Say "INFO state-click ${id}: one real mouse click at ($($f.X),$($f.Y)) via in-app state (not UI Automation)"; try{ Neutral }catch{}; return $true }catch{ Say "INFO state-click ${id} failed: $($_.Exception.Message)"; return $false } }
function StateCmd($verb,$id,$iters=20){ try{ $sf=$env:POS_UI_STATE; if(-not $sf){ return '' }; $rf="$sf.cmdresult"; Remove-Item $rf -ErrorAction SilentlyContinue; Set-Content -Path "$sf.cmd" -Value "${verb}:${id}" -Encoding UTF8; for($i=0;$i -lt $iters;$i++){ Start-Sleep -Milliseconds 300; if(Test-Path $rf){ $r=(Get-Content $rf -Raw).Trim(); Say "INFO state-cmd ${verb} ${id}: in-app result [$r] (the app ran the automation pattern in-process; not out-of-process UI Automation)"; Start-Sleep -Milliseconds 1200; return $r } }; Say "INFO state-cmd ${verb} ${id}: no answer from the app in $([math]::Round($iters*0.3)) s"; return '' }catch{ return '' } }
function StateInvoke($id){ $r=StateCmd 'invoke' $id; if($r -like '*=invoked' -or $r -like '*=toggled'){ return $true }; return (StateClick $id) }
function StateShim($id){ $s=StateCtl $id; if(-not $s -or -not $s.C.visible){ return $null }
  $o=New-Object PSObject; $o | Add-Member NoteProperty Id $id; $o | Add-Member NoteProperty IsShim $true
  $o | Add-Member NoteProperty Current ([pscustomobject]@{ IsOffscreen=$false; IsEnabled=$true; Name=''; AutomationId=$id; BoundingRectangle=(New-Object System.Windows.Rect($s.C.screen[0],$s.C.screen[1],$s.C.screen[2],$s.C.screen[3])) })
  $o | Add-Member ScriptMethod SetFocus { }
  $o | Add-Member ScriptMethod GetCurrentPattern { param($pt) $sid=$this.Id; $pp=New-Object PSObject; $pp | Add-Member NoteProperty Sid $sid
    $pp | Add-Member ScriptMethod Invoke { [void](StateInvoke $this.Sid) }
    $pp | Add-Member ScriptMethod Toggle { [void](StateInvoke $this.Sid) }
    $pp | Add-Member ScriptMethod Select { [void](StateInvoke $this.Sid) }
    $pp | Add-Member ScriptMethod SetValue { param($v) $r=StateCmd 'set' ("{0}={1}" -f $this.Sid,$v); if($r -notlike '*=set'){ if(StateClick $this.Sid){ try{ [System.Windows.Forms.SendKeys]::SendWait('^a'); Start-Sleep -Milliseconds 200; $esc=[regex]::Replace([string]$v,'([+^%~(){}\[\]])','{$1}'); if($esc -eq ''){ [System.Windows.Forms.SendKeys]::SendWait('{DEL}') } else { [System.Windows.Forms.SendKeys]::SendWait($esc) }; Say "INFO state-set $($this.Sid): select all + typed via real keyboard after a rect click (driver evidence, not UIA)" }catch{ throw } } else { throw "state-set $($this.Sid) failed (control not visible in the in-app state)" } } else { Say "INFO state-set $($this.Sid): text set in the app (driver evidence via in-app command, not UIA ValuePattern)" } }
    $pp | Add-Member ScriptMethod Expand { $c=StateCtl $this.Sid; if($c -and $c.C.PSObject.Properties['expanded'] -and -not $c.C.expanded){ $r=StateCmd 'expand' $this.Sid; if($r -notlike '*=expanded'){ [void](StateClick $this.Sid) } } }
    $pp | Add-Member ScriptProperty Current { $c=StateCtl $this.Sid; $ex=$false; if($c -and $c.C.PSObject.Properties['expanded']){ $ex=[bool]$c.C.expanded }; [pscustomobject]@{ ExpandCollapseState=$(if($ex){'Expanded'}else{'Collapsed'}); ToggleState='Off'; Value=''; IsReadOnly=$false } }
    return $pp }
  Say "INFO shim for ${id}: UI Automation did not find it; the in-app state lists it at [$($s.C.screen -join ',')]"; return $o }
function StateReveal($id){
  $sh=StateShim $id; if($sh){ return $sh }
  # l241: the control lives in the collapsed side panel / More expander (hidden controls are not in the state). Open them the way a user would (toggle button, then the expander header), then look again.
  try{
    $pn=StateCtl 'ProductName'; $tg=StateCtl 'InvPanelToggleButton'
    if((-not $pn -or -not $pn.C.visible) -and $tg -and $tg.C.visible){ Say "INFO reveal ${id}: opening the side panel with InvPanelToggleButton (in-app state)"; [void](StateInvoke 'InvPanelToggleButton'); Start-Sleep -Milliseconds 1500 }
    $ex=StateCtl 'InvMoreExpander'
    if($ex -and $ex.C.visible -and $ex.C.PSObject.Properties['expanded'] -and -not $ex.C.expanded){ Say "INFO reveal ${id}: expanding InvMoreExpander (in-app state)"; [void](StateCmd 'expand' 'InvMoreExpander'); Start-Sleep -Milliseconds 1500 }
  }catch{ Say "INFO reveal ${id} failed: $($_.Exception.Message)" }
  return (StateShim $id) }
# l242: window lookup that does not depend on the process window list of UI Automation (l241: the product card window was open on screen but TopWins listed only the main window). Tries AllWinsDeep, then the desktop children by title, then the in-app state (title + native handle) with AutomationElement.FromHandle. Title match is "starts with".
function FindWinStarts($prefix,$sec){ $end=(Get-Date).AddSeconds($sec); do{
    try{ foreach($w in @(AllWinsDeep)){ try{ if([string]$w.Current.Name -like "$prefix*" -and -not [object]::ReferenceEquals($w,$main) -and [string]$w.Current.Name -cne [string]$script:main.Current.Name){ return $w } }catch{} } }catch{}
    try{ foreach($w in @($AE::RootElement.FindAll($TS::Children,[System.Windows.Automation.Condition]::TrueCondition))){ try{ if([string]$w.Current.Name -like "$prefix*" -and $w.Current.ProcessId -eq $p.Id){ Say "INFO FindWinStarts: [$prefix] found under the desktop root"; return $w } }catch{} } }catch{}
    try{ $js=StateRead; if($js -and $js.PSObject.Properties['windows']){ foreach($sw in @($js.windows)){ if(([string]$sw.title) -like "$prefix*" -and [int64]$sw.hwnd -ne 0 -and [int64]$sw.hwnd -ne [int64]$script:mainHwnd){ $el=[System.Windows.Automation.AutomationElement]::FromHandle([System.IntPtr][int64]$sw.hwnd); if($el){ Say "INFO FindWinStarts: [$prefix] attached by native handle $($sw.hwnd) from the in-app state (UIA process window list did not show it)"; return $el } } } } }catch{}
    Start-Sleep -Milliseconds 400 }while((Get-Date) -lt $end); return $null }
function Pick($id,$sec){ $e=ById $main $id $sec; if(-not $e){ if(ReLogin "Pick $id"){ $e=ById $main $id 3 } }; if(-not $e){ ReanchorMain "Pick $id"; $e=ById $main $id 1 }; if(-not $e){ $e=ExpandMoreQuiet $id }; if(-not $e){ $e=ScrollSearch $id 'Pick' }; if(-not $e){ $e=StateReveal $id }; return $e }
function Sel($id,$tag){ if(-not (Guard $tag)){ Halt "$tag failed"; return $false }; $e=Pick $id 8; if(-not $e){ Say "NOTEXECUTED tab $tag"; Halt "$tag failed"; return $false }; try{ $e.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); Start-Sleep -Milliseconds 1200; Say "TAB $tag"; return $true }catch{ Say "NOTEXECUTED tab $tag select failed"; Halt "$tag failed"; return $false } }
# l427 (Main, 12:05): a check attempted after the run halted did not execute, so it is NOTEXECUTED and never a failure. l424 reported four fails from one halt, three of
# them on steps that never ran. Anything that did not execute must not be counted as a failure, and anything that could not be evaluated must not be counted as a pass.
function Check($ok,$msg){ if($script:halt){ Say "NOTEXECUTED $msg : the run halted before this check could run, so it is not a failure"; return }; if($ok){ Say "PASS $msg" } else { Say "FAIL $msg"; $script:fails++ } }
function TxtOf($id){ $e=Pick $id 3; if($e){ return $e.Current.Name } else { return '(missing)' } }
# l446 (Main, 10:00 PM): a grid that is not in the tree returned $null, and @($null) is a one-element array whose only
# element is null, so a caller's "1 row" could mean "no grid at all". That is exactly how the credit step read the sales list
# on the sale page, where that grid is not drawn. An absent grid is an empty row list now, so a count of zero means zero.
function Rows($gridId){ $g=Pick $gridId 8; if(-not $g){ return @() }; return @($g.FindAll($TS::Children,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem)))) }
function CellNames($row){ if($null -eq $row){ return @() }; return @($row.FindAll($TS::Children,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Custom))) | ForEach-Object { $_.Current.Name }) }
function GridRows($id){ $g=Pick $id 5; if(-not $g){ return $null }; $o=@(); foreach($r in (Rows $id)){ if($null -eq $r){ continue }; $o+=,@(CellNames $r) }; return ,$o }   # leading comma keeps a single row from unrolling into its cells
# ---- end helpers ----
# ---- end helpers ----
Add-Type -Namespace M -Name U -MemberDefinition '[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool SetCursorPos(int x,int y); [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern void mouse_event(uint f,uint dx,uint dy,uint d,System.UIntPtr e);'
# Observed (r90v3 dump and log): each rail RadioButton has an empty UIA name and two child Texts: an icon glyph in the Private Use Area (e.g. U+E7BF) and then the label. Label = the child text left after removing private-use glyph characters and surrounding whitespace; it must be exactly one non-empty text, otherwise the item has NO usable label (never joined, never matched loosely). The same function feeds navigation and the Cashier checks.
function RailLabel($texts){ $c=@(@($texts) | ForEach-Object { ([regex]::Replace([string]$_,'[\uE000-\uF8FF]','')).Trim() } | Where-Object { $_ -ne '' }); if($c.Count -eq 1){ return $c[0] } else { return '' } }
# Return-shape convention for every list-returning helper here: emit the items UNROLLED (return $o); EVERY caller wraps the call in @(...) so 0, 1 and n items all give a real array with the right .Count.
# Pure: indexes of items whose normalized label equals one of the wanted labels EXACTLY (no substring; a group header or a longer label never matches).
function RailMatch($labels,$wanted){ $o=@(); for($i=0;$i -lt @($labels).Count;$i++){ if(@($wanted) -ccontains @($labels)[$i]){ $o+=$i } }; return $o }
function RailItems(){ $tc=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::RadioButton); $o=@(); $mr=$main.Current.BoundingRectangle; foreach($rb in @($main.FindAll($TS::Descendants,$tc))){ $br=$rb.Current.BoundingRectangle; if(-not $br.IsEmpty -and -not $mr.IsEmpty -and ($br.X+$br.Width/2) -lt ($mr.X+0.75*$mr.Width)){ continue }; $t=@($rb.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Text))) | ForEach-Object { $_.Current.Name }); $o+=[pscustomobject]@{ El=$rb; Label=(RailLabel $t); Raw=(($t | ForEach-Object { 'U+' + (($_.ToCharArray() | Select-Object -First 1 | ForEach-Object { '{0:X4}' -f [int]$_ }) -join '') + ':' + $_.Trim() }) -join ' / '); Off=$rb.Current.IsOffscreen } }; return $o }
function RailItemsEnglish(){ $tc=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::RadioButton); $o=@(); $mr=$main.Current.BoundingRectangle; foreach($rb in @($main.FindAll($TS::Descendants,$tc))){ $br=$rb.Current.BoundingRectangle; if(-not $br.IsEmpty -and -not $mr.IsEmpty -and ($br.X+$br.Width/2) -gt ($mr.X+0.25*$mr.Width) -and ($br.X+$br.Width/2) -lt ($mr.X+0.75*$mr.Width)){ continue }; $t=@($rb.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Text))) | ForEach-Object { $_.Current.Name }); $o+=[pscustomobject]@{ El=$rb; Label=(RailLabel $t); Raw=(($t | ForEach-Object { 'U+' + (($_.ToCharArray() | Select-Object -First 1 | ForEach-Object { '{0:X4}' -f [int]$_ }) -join '') + ':' + $_.Trim() }) -join ' / '); Off=$rb.Current.IsOffscreen } }; return $o }
function RailDiag($tag){ $tabs=@($main.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::TabItem)))); Say "DIAG $tag TabItem elements in the UIA tree: $($tabs.Count) [$(($tabs | ForEach-Object { $_.Current.AutomationId + '=' + $_.Current.Name }) -join ' | ')]"; $r=@(RailItems); Say "DIAG $tag rail RadioButtons: $($r.Count) [$(($r | ForEach-Object { $_.Label + ' {' + $_.Raw + '}' + $(if($_.Off){' (offscreen)'}) }) -join ' | ')]"; return $r }
# pure verdict (mocked): the page is "up" only when its rail item is the selected one AND, when a page-top element is named, that element exists and lies inside the window; the page's own later content may sit below the fold and is NOT required to be on screen here (ScrollPanel proves that afterwards)
function Roots(){ $o=@(); foreach($w in (TopWins $p.Id)){ if($w.Current.ClassName -ne '#32770'){ $o+=$w } }; return $o }
function RootDesc($w){ try{ return "hwnd=$($w.Current.NativeWindowHandle) name=[$($w.Current.Name)] rid=$(($w.GetRuntimeId()) -join '.')" }catch{ return 'unreadable (stale?)' } }
# find an element under the current main window; if absent, under every other top-level window of the process, then re-anchor $main on the root that has it (logged). Diagnoses a stale or replaced window root after language change / relogin.
function FindAny($id,$sec){ $e=ById $main $id $sec; if($e){ return $e }
  if(ReLogin "FindAny $id"){ $e=ById $main $id 3; if($e){ return $e } }
  $e=ScrollSearch $id 'FindAny'; if($e){ return $e }
  $rs=@(Roots); Say "DIAG FindAny $id not under main [$(RootDesc $main)]; top-level windows of the process: $($rs.Count)"; foreach($r in $rs){ Say "DIAG   root $(RootDesc $r)" }
  foreach($r in $rs){ $x=ById $r $id 2; if($x){ Say "DIAG FindAny $id FOUND under root $(RootDesc $r); re-anchoring main on it"; $script:main=$r; return $x } }
  return $null }
# diagnostic (different path from tree search): hit-test the window at a grid of screen points (ElementFromPoint) and log what UIA reports there, with the ancestor chain, to learn whether the page content is reachable at all
function PointScan($tag){ try{ $w=$main.Current.BoundingRectangle; $seen=@{}; $n=0
    foreach($y in 160,260,360,420,480,540,600,650){ foreach($x in 330,480,630,780,930){ if($x -gt $w.Right -or $y -gt $w.Bottom){ continue }; $n++
        try{ $e=[System.Windows.Automation.AutomationElement]::FromPoint((New-Object System.Windows.Point($x,$y))); if($e){ $chain=@(); $a=$e; $k=0; $wk=[System.Windows.Automation.TreeWalker]::RawViewWalker; while($a -and $k -lt 12){ $chain+=("{0}/{1}" -f $a.Current.ControlType.ProgrammaticName.Replace('ControlType.',''),$a.Current.AutomationId); $a=$wk.GetParent($a); $k++ }
          Say ("DIAG POINTSCAN {0} ({1},{2}) pid={3} name=[{4}] chain: {5}" -f $tag,$x,$y,$e.Current.ProcessId,$e.Current.Name,($chain -join ' < ')); if($e.Current.AutomationId){ $seen[$e.Current.AutomationId]=1 } } }catch{ Say "INFO POINTSCAN $x,$y failed: $($_.Exception.Message)" } } }
    Say "DIAG POINTSCAN $tag points=$n distinct automation ids hit: $((@($seen.Keys) | Sort-Object) -join ',')" }catch{ Say "INFO PointScan failed: $($_.Exception.Message)" } }
function DumpAll($tag){ $i=0; foreach($r in @(Roots)){ $i++; Dump $r "$tag-root$i" }; Dump $main "$tag-main" }
function NavVerdict($railSelected,$pageFound,$topNeeded,$topFound,$topInWindow){ if(-not $railSelected){ return $false }; if(-not $pageFound){ return $false }; if($topNeeded){ return ($topFound -and $topInWindow) }; return $true }
function InWin($e){ $r=$e.Current.BoundingRectangle; $w=$main.Current.BoundingRectangle; return ($r.Width -gt 0 -and $r.Height -gt 0 -and $r.Right -gt $w.Left -and $r.Left -lt $w.Right -and $r.Bottom -gt $w.Top -and $r.Top -lt $w.Bottom) }
function PageUp($id,$topId,$rb){ $sel=$false; try{ $sel=[bool]$rb.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Current.IsSelected }catch{}
  $e=FindAny $id 4; $t=$null; $tin=$false; if($topId){ $t=FindAny $topId 4; if($t){ $tin=(InWin $t) } }
  $ein=$false; if($e){ $ein=(InWin $e) }
  # l223: the page is up but its top element is scrolled out of view (l222 Products): bring it into view with ScrollItem, then by scrolling every scrollable ancestor to the top, and look again.
  if($t -and -not $tin -and $sel){ try{ $t.GetCurrentPattern([System.Windows.Automation.ScrollItemPattern]::Pattern).ScrollIntoView() }catch{}; Start-Sleep -Milliseconds 400; $tin=(InWin $t)
    if(-not $tin){ try{ $wk=[System.Windows.Automation.TreeWalker]::ControlViewWalker; $an=$wk.GetParent($t); $nn=0; while($an -and $nn -lt 25){ $nn++; try{ $sp=$an.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern); if($sp.Current.VerticallyScrollable){ $sp.SetScrollPercent($sp.Current.HorizontalScrollPercent,0) } }catch{}; $an=$wk.GetParent($an) }; Start-Sleep -Milliseconds 500; $tin=(InWin $t) }catch{} }
    Say "DIAG PageUp l223 top element scrolled into view: $tin" }
  Say "DIAG PageUp rail_selected=$sel page_element[$id] found=$([bool]$e) inWindow=$ein offscreenFlag=$(if($e){$e.Current.IsOffscreen}) top_element[$topId] found=$([bool]$t) inWindow=$tin"
  # l223b: print the bounds of the page and top elements; a top element that is plainly on screen proves the page is up even when the rail item's selection state cannot be read (l223: InvSearchBox was visible in the shot but the check failed four times).
  if($t){ try{ $tr0=$t.Current.BoundingRectangle; $wr0=$main.Current.BoundingRectangle; Say ("DIAG PageUp bounds top[{0}] x={1} y={2} w={3} h={4} offscreen={5} (main x={6} y={7} w={8} h={9})" -f $topId,(SafeI $tr0.X),(SafeI $tr0.Y),(SafeI $tr0.Width),(SafeI $tr0.Height),$t.Current.IsOffscreen,(SafeI $wr0.X),(SafeI $wr0.Y),(SafeI $wr0.Width),(SafeI $wr0.Height)) }catch{ Say "DIAG PageUp bounds unreadable: $($_.Exception.Message)" } }
  $v=(NavVerdict $sel ([bool]$e) ([bool]$topId) ([bool]$t) $tin)
  if(-not $v -and -not $sel -and $e -and $t -and $tin){ Say "INFO PageUp: rail selection state not readable/false but page element and top element are inside the window; accepting the page as up (fallback, logged)"; $v=$true }
  if(-not $v -and $sel -and $e -and $t -and -not $tin){ try{ $tr1=$t.Current.BoundingRectangle; $wr1=$main.Current.BoundingRectangle; if($tr1.Width -gt 0 -and $tr1.Height -gt 0 -and $tr1.Top -ge $wr1.Top -and $tr1.Bottom -le $wr1.Bottom+2 -and $tr1.Left -ge $wr1.Left-2 -and $tr1.Right -le $wr1.Right+2){ Say 'INFO PageUp: top element bounds are inside the main window rectangle; accepting'; $v=$true } }catch{} }
  if(-not $v -and $e -and $t){ try{ $tr2=$t.Current.BoundingRectangle; $sc=[System.Windows.Forms.Screen]::PrimaryScreen.Bounds; if($tr2.Width -gt 5 -and $tr2.Height -gt 5 -and $tr2.Left -ge $sc.Left -and $tr2.Right -le $sc.Right+2 -and $tr2.Top -ge $sc.Top -and $tr2.Bottom -le $sc.Bottom+2){ Say 'INFO PageUp: top element bounds are non-empty and inside the screen (the main-window rectangle was not usable as a reference); accepting (logged)'; $v=$true } }catch{} }
  return $v }

# l221: the header lock button is found by its AutomationId (LogoutButton) under the main window, then under every other top-level window of the process, then by its visible name; never by scrolling a page. Logs where it looked when it is missing.
function FindLogout($sec){
  $lo=ById $main 'LogoutButton' $sec; if($lo){ return $lo }
  try{ foreach($r in @(Roots)){ $x=ById $r 'LogoutButton' 1; if($x){ Say "DIAG FindLogout: LogoutButton found under another root $(RootDesc $r); re-anchoring main"; $script:main=$r; return $x } } }catch{ Say "INFO FindLogout roots: $($_.Exception.Message)" }
  try{ ReanchorMain 'FindLogout'; $x=ById $main 'LogoutButton' 2; if($x){ return $x } }catch{}
  try{ $c=New-Object System.Windows.Automation.AndCondition((New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,'قفل الحساب')),(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button))); $x=$main.FindFirst($TS::Descendants,$c); if($x){ Say 'DIAG FindLogout: found by visible name'; return $x } }catch{}
  try{ $bc0=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button); foreach($x in @($main.FindAll($TS::Descendants,$bc0))){ if($x.Current.AutomationId -ceq 'LogoutButton' -or $x.Current.Name -ceq 'قفل الحساب'){ Say 'DIAG FindLogout: found by scanning all buttons (FindFirst had missed it)'; return $x } } }catch{ Say "INFO FindLogout scan: $($_.Exception.Message)" }
  # l222: hit-test the header band (ElementFromPoint), independent of the tree search
  try{ $w0=$main.Current.BoundingRectangle; if(-not [double]::IsInfinity($w0.Width)){ foreach($yy in 60,90,120,150,180){ foreach($fx in 0.05,0.08,0.12,0.16,0.2,0.85,0.9,0.94){ $px=$w0.X+$w0.Width*$fx; $py=$w0.Y+$yy; try{ $he=[System.Windows.Automation.AutomationElement]::FromPoint((New-Object System.Windows.Point($px,$py))); if($he -and ($he.Current.AutomationId -ceq 'LogoutButton' -or $he.Current.Name -ceq 'قفل الحساب')){ Say "DIAG FindLogout: found by hit-test at $([int]$px),$([int]$py)"; return $he } }catch{} } } } }catch{ Say "INFO FindLogout hit-test: $($_.Exception.Message)" }
  try{ $r0=$main.Current.BoundingRectangle; $vs='?'; try{ $vs=$main.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Current.WindowVisualState }catch{}
    Say "DIAG FindLogout: not found. main=[$(RootDesc $main)] rect=$((SafeI $r0.X)),$((SafeI $r0.Y)) $((SafeI $r0.Width))x$((SafeI $r0.Height)) state=$vs modal=$([bool](FindModal)) roots=$(@(Roots).Count)"
    $bc=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button); $names=@(@($main.FindAll($TS::Descendants,$bc)) | Select-Object -First 25 | ForEach-Object { "$($_.Current.AutomationId)|$($_.Current.Name)" }); Say "DIAG FindLogout: first buttons: $($names -join ' ; ')"
    try{ Dump $main 'logout-notfound-main' }catch{}; try{ PointScan 'logout-notfound' }catch{}
    Shot 'dlg-logout-not-found' }catch{ Say "INFO FindLogout diag: $($_.Exception.Message)" }
  return $null }
function Logout(){
  # l434 (Main, 2:50 PM): a dialog left open is what swallowed a logout in the sweep: the press went to the dialog, the button lookup then failed, and the block halted on a
  # logout it had never attempted. Anything open is dismissed first and named, with the reason, so the log says which dialog stood in the way instead of reporting a button
  # that was never pressed.
  $pre=FindModal
  if($pre){ $pt=[string]$pre.Current.Name; $pb=(@(WinBoxStatics $pre) -join ' / ')
    Say "DIAG logout: a dialog was open before the sign-out, so it is dismissed first instead of being left across the logout: title=[$pt] text=[$pb]"
    Shot 'dlg-logout-before'; Dump $pre 'dlg-logout-before'
    [void](ModalDismiss 'logout-before'); Start-Sleep 1
    $still=FindModal
    if($still){ $st=[string]$still.Current.Name; Say "FAIL logout: the dialog [title [$st]] was still open after a dismiss, so the logout was not attempted"; $script:fails++; Halt 'logout blocked by a dialog that would not close'; return $false } }
  $lo=FindLogout 5
  if(-not $lo){ # l222: keyboard fallback (Ctrl+Shift+L is the app's lock shortcut); judged by the login box coming back
    Say 'INFO logout: button not reachable by UI Automation; trying the Ctrl+Shift+L lock shortcut'
    try{ [void](BringFg); Start-Sleep -Milliseconds 400; [System.Windows.Forms.SendKeys]::SendWait('^+l'); Start-Sleep 3 }catch{ Say "INFO logout shortcut: $($_.Exception.Message)" }
    $lb=ById $main 'LoginUsername' 4
    Shot 'logout-after-shortcut'
    if($lb){ Say 'PASS logout: locked with the keyboard shortcut (login box is back); the UIA lookup of the button failed, see DIAG FindLogout lines'; return $true }
    Say 'FAIL LogoutButton not found and the shortcut did not show the login box'; $script:fails++; Halt 'logout'; return $false }
  # l435 (Main, 4:06 PM): the sweep knew the app had no window after the eighth sign-out but not whether a window existed one second before the press.
  # Both sides of the press are printed now, so the log names the transition instead of the aftermath.
  try{ $b4=@(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like 'OneForAllGood*' }); $b4w=0; foreach($x in $b4){ try{ if($x.MainWindowHandle -ne 0){ $b4w++ } }catch{} }
    $b4r=$main.Current.BoundingRectangle
    Say "DIAG logout: one press before the sign-out the app has $($b4.Count) process(es), $b4w with a window handle; main window name=[$($main.Current.Name)] rect=$((SafeI $b4r.X)),$((SafeI $b4r.Y)) $((SafeI $b4r.Width))x$((SafeI $b4r.Height)); app top-level windows: $(@(TopWins $p.Id).Count)" }catch{ Say "INFO logout: the one-press-before read failed: $($_.Exception.Message)" }
  try{ $lo.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep 3; Say 'STEP logout invoked' }catch{ Say "FAIL logout invoke failed: $($_.Exception.Message)"; $script:fails++; Halt 'logout'; return $false }
  try{ $af=@(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like 'OneForAllGood*' }); $afd=''; foreach($x in $af){ try{ if($x.HasExited){ $afd+="[pid=$($x.Id) EXITED exit=$($x.ExitCode)]" } else { $afd+="[pid=$($x.Id) alive hwnd=$($x.MainWindowHandle) title=[$($x.MainWindowTitle)]]" } }catch{ $afd+='[pid unreadable]' } }
    $afw=0; try{ $afw=@(TopWins $p.Id).Count }catch{}
    Say "DIAG logout: one second after the press the app has $($af.Count) process(es): $afd ; top-level windows of the app: $afw" }catch{ Say "INFO logout: the one-second-after read failed: $($_.Exception.Message)" }
  $m=FindModal; if($m){ Say "INFO modal after logout: title=[$($m.Current.Name)] text=[$((@(WinBoxStatics $m)) -join ' / ')]"; Shot 'dlg-logout'; Halt 'unexpected modal after logout (not answered blindly)'; return $false }
  # Main, 3:36 PM: the l434 sweep lost two minutes to five "login ids not found" lines that could not say what was on screen. Every sign-out
  # now proves the login screen came back, and when it does not, the probe names the windows, reads any dialog and prints what the login fields
  # actually contain, so the next run can say whether the harness was typing into a screen that had moved or the app failed to draw it.
  $n=WaitLoginScreen 15
  if($n -ge 3){ try{ $null=LoginProbe 'after-logout' $false }catch{ Say "INFO after-logout probe failed (diagnostic only, the logout itself is unaffected): $($_.Exception.Message)" }; return $true }
  Say "INFO logout: the login screen was not complete 15 s after the sign-out ($n of 3 ids present); probing in full"
  $n2=WaitLoginScreen 6
  if($n2 -ge 3){ Say 'INFO logout: the login screen came back late, between 15 and 21 s after the sign-out; the logout is treated as done'; try{ $null=LoginProbe 'after-logout-late' $false }catch{ Say "INFO after-logout probe failed: $($_.Exception.Message)" }; return $true }
  try{ $null=LoginProbe 'after-logout-missing' $true }catch{ Say "INFO after-logout probe failed: $($_.Exception.Message)" }
  Say "FAIL logout: the login screen did not come back after the sign-out ($n2 of 3 login ids present after 21 s); reported by name here instead of leaving the next sign-in to report missing ids"
  $script:fails++; return $false }
# Scroll the page so the whole unassigned panel (title, note, total, header and ALL rows) is inside the window, proven by bounds, then capture.
function PanelFit($win){ $g=Pick 'SupUnassignedGrid' 3; if(-not $g){ return @{ ok=$false; why='grid not found' } }; $rows=@(Rows 'SupUnassignedGrid'); if($rows.Count -lt 1){ return @{ ok=$false; why='no rows' } }
  $wb=$win.Current.BoundingRectangle; $bottom=$wb.Y+$wb.Height-4; $last=$rows[$rows.Count-1].Current.BoundingRectangle; $ok=($last.Y+$last.Height -le $bottom) -and (-not $rows[$rows.Count-1].Current.IsOffscreen) -and ($last.Height -gt 0)
  return @{ ok=$ok; lastBottom=(SafeI ($last.Y+$last.Height)); winBottom=[int]$bottom; rows=$rows.Count } }
function ScrollPanel($tag,$shot){
  $w=$main; $f=PanelFit $w; Say "DIAG $tag panel fit before scroll: ok=$($f.ok) lastRowBottom=$($f.lastBottom) windowBottom=$($f.winBottom) rows=$($f.rows) $($f.why)"
  if(-not $f.ok){
    try{ $rr=@(Rows 'SupUnassignedGrid'); $rr[$rr.Count-1].GetCurrentPattern([System.Windows.Automation.ScrollItemPattern]::Pattern).ScrollIntoView(); Start-Sleep -Milliseconds 900 }catch{ Say "INFO $tag ScrollItem unavailable: $($_.Exception.Message)" }
    $f=PanelFit $w; Say "DIAG $tag panel fit after ScrollItem: ok=$($f.ok) lastRowBottom=$($f.lastBottom) windowBottom=$($f.winBottom)" }
  if(-not $f.ok){
    $g=Pick 'SupUnassignedGrid' 3; $walker=[System.Windows.Automation.TreeWalker]::ControlViewWalker; $a=$walker.GetParent($g); $tries=0; $sv=$null
    while($a -and $tries -lt 25){ $tries++; try{ $sp=$a.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern); if($sp.Current.VerticallyScrollable){ $sv=$sp; Say "INFO $tag scrollable ancestor found (up $tries levels): class=$($a.Current.ClassName) id=$($a.Current.AutomationId) vpercent=$([math]::Round($sp.Current.VerticalScrollPercent,1))"; break } }catch{}; $a=$walker.GetParent($a) }
    if($sv){ for($i=0;$i -lt 8 -and -not $f.ok;$i++){ try{ $sv.Scroll([System.Windows.Automation.ScrollAmount]::NoAmount,[System.Windows.Automation.ScrollAmount]::LargeIncrement); Start-Sleep -Milliseconds 700 }catch{ Say "INFO $tag scroll step failed: $($_.Exception.Message)"; break }; $f=PanelFit $w; Say "DIAG $tag after scroll step $($i+1): ok=$($f.ok) lastRowBottom=$($f.lastBottom) vpercent=$([math]::Round($sv.Current.VerticalScrollPercent,1))" } }
    else { Say "INFO $tag no vertically scrollable ancestor found within 25 levels" } }
  Shot $shot
  foreach($id in 'SupUnassignedTitle','SupUnassignedNote','SupUnassignedTotal','SupUnassignedGrid'){ $e=Pick $id 2; if($e){ $r=$e.Current.BoundingRectangle; Say ("BOUNDS {0} {1} x={2} y={3} w={4} h={5} offscreen={6}" -f $tag,$id,(SafeI $r.X),(SafeI $r.Y),(SafeI $r.Width),(SafeI $r.Height),$e.Current.IsOffscreen) } }
  $ri=0; foreach($row in @(Rows 'SupUnassignedGrid')){ $ri++; $r=$row.Current.BoundingRectangle; Say ("BOUNDS {0} row{1} y={2} h={3} offscreen={4}" -f $tag,$ri,(SafeI $r.Y),(SafeI $r.Height),$row.Current.IsOffscreen) }
  $gg=Pick 'SupUnassignedGrid' 2; if($gg){ $gr=$gg.Current.BoundingRectangle; $wr=$w.Current.BoundingRectangle; $hs=@($gg.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::HeaderItem)))); $bad=0; $hi=0
    foreach($h in $hs){ $hi++; $hr=$h.Current.BoundingRectangle; Say ("BOUNDS {0} header{1} [{2}] left={3} right={4} w={5} (grid left={6} right={7}, window right={8})" -f $tag,$hi,$h.Current.Name,(SafeI $hr.Left),(SafeI $hr.Right),(SafeI $hr.Width),(SafeI $gr.Left),(SafeI $gr.Right),(SafeI $wr.Right)); if($hr.Width -gt 0 -and ($hr.Right -gt $gr.Right+1 -or $hr.Left -lt $gr.Left-1 -or $hr.Right -gt $wr.Right)){ $bad++ } }
    $mins=@(90,100,90,88,92,100); $narrow=@(); for($i=0;$i -lt [math]::Min($hs.Count,6);$i++){ $hw=[int]$hs[$i].Current.BoundingRectangle.Width; if($hw -lt $mins[$i]){ $narrow+="col$($i+1)=$hw<$($mins[$i])" } }; Check ($narrow.Count -eq 0) "${tag}: every column is at least its pixel-measured minimum width (date 100, Purchases header 88, cost 92; narrow: $($narrow -join ','))"
    Check ($hs.Count -ge 6 -and $bad -eq 0) "${tag}: all $($hs.Count) column headers (including the cost column) lie inside the grid and the window, no horizontal overflow (bad=$bad)" }
  Check $f.ok "${tag}: every unassigned-panel row is inside the window after scrolling (last row bottom $($f.lastBottom) <= window bottom $($f.winBottom)); see $shot.png" }
function GridVis($g){ $w=$main.Current.BoundingRectangle; $r=$g.Current.BoundingRectangle; $top=[math]::Max($r.Top,$w.Top); $bot=[math]::Min($r.Bottom,$w.Bottom); $vis=[math]::Max(0,$bot-$top); return @{ visible=[int]$vis; x=(SafeI $r.X); y=(SafeI $r.Y); w=(SafeI $r.Width); h=(SafeI $r.Height); ok=($r.Width -gt 0 -and $vis -ge 150 -and $r.Top -lt $w.Bottom) } }
function EnsureGridVisible($g,$tag){
  $v=GridVis $g; Say "DIAG $tag StockGrid on screen: visible_px=$($v.visible) bounds x=$($v.x) y=$($v.y) w=$($v.w) h=$($v.h) offscreenFlag=$($g.Current.IsOffscreen)"
  if(-not $v.ok){
    $walker=[System.Windows.Automation.TreeWalker]::ControlViewWalker; $a=$walker.GetParent($g); $n=0
    while($a -and $n -lt 25 -and -not $v.ok){ $n++; try{ $sp=$a.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern); if($sp.Current.VerticallyScrollable){ for($i=0;$i -lt 8 -and -not $v.ok;$i++){ $sp.Scroll([System.Windows.Automation.ScrollAmount]::NoAmount,[System.Windows.Automation.ScrollAmount]::LargeIncrement); Start-Sleep -Milliseconds 600; $v=GridVis $g; Say "DIAG $tag scrolled ancestor $($a.Current.ClassName) step $($i+1): visible_px=$($v.visible) y=$($v.y)" } } }catch{}; if(-not $v.ok){ $a=$walker.GetParent($a) } }
  }
  Check $v.ok "$tag StockGrid is on screen with at least 150 px of its height inside the window (visible $($v.visible) px)"
  return $v }
# returns an explicit status: 'ok', 'visual-fail' (an isolated, non-mutating visual failure after a successful navigation; the FAIL counter was raised, no halt, process alive, no modal) or 'unsafe' (modal, dead process, failed or ambiguous navigation: the halt stays set) or 'skipped-halted'
function StockShot(){
  if($script:halt){ return 'skipped-halted' }
  if($p.HasExited){ Say 'FAIL process exited before the Sales/stock capture'; EarlyDiag 'sales-capture'; $script:fails++; $script:abort=$true; Halt 'process exited'; return 'unsafe' }
  if(FindModal){ Say 'FAIL unexpected modal before the Sales/stock capture'; $script:fails++; $script:abort=$true; Halt 'unexpected modal before the stock capture'; return 'unsafe' }
  $f0=$script:fails
  if(-not (NavTo @('البيع','Sales') 'sales-tab' 'StockGrid')){ if(-not $script:halt){ Halt 'sales navigation failed' }; $script:fails++; return 'unsafe' }
  if($script:halt){ return 'unsafe' }
  $g=Pick 'StockGrid' 6
  if($g){ [void](EnsureGridVisible $g 'sales-stock'); $rc=-1; try{ $rc=[int]$g.GetCurrentPattern([System.Windows.Automation.GridPattern]::Pattern).Current.RowCount }catch{}
    $rr=@(Rows 'StockGrid'); Say "DIAG sales page StockGrid: RowCount(GridPattern)=$rc realized rows=$($rr.Count) (the synthetic seed has 6 lots, one product)"; Shot '25-sales-stock-grid-visible'
    Check ($rc -lt 0 -or $rc -eq 6) "stock grid shows the 6 seeded lots (RowCount $rc)" } else { Say 'FAIL StockGrid not found on the Sales page'; $script:fails++ }
  if($script:fails -gt $f0){ return 'visual-fail' } else { return 'ok' } }
# l224b: last resort before a navigation FAIL. l224 pixels showed the page open while UIA under the main window had none of its controls (design-items-dark, wa-inventory, ask-nav after a theme switch). Re-acquire the root, count its descendants, look for the id from the desktop root for this process, re-select another rail item and the target again, and wait for the id to appear.
function RecoverNav($labels,$tag,$pageId,$topId){
  try{
    $oldRid=''; try{ $oldRid=($main.GetRuntimeId() -join '.') }catch{}
    try{ $p.Refresh(); $h=[int64]$p.MainWindowHandle; if($h -ne 0){ $script:mainHwnd=$h; $script:main=[System.Windows.Automation.AutomationElement]::FromHandle([System.IntPtr]$h) } }catch{ Say "INFO RecoverNav root re-acquire: $($_.Exception.Message)" }
    $cnt='not counted (l238: the full-tree count cost seconds)'
    Say "DIAG RecoverNav $tag root old_rid=[$oldRid] new=[$(RootDesc $main)] descendants=$cnt"
    $find={ param($id) $e=ById $main $id 1; if(-not $e){ try{ $cc=New-Object System.Windows.Automation.AndCondition((New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$p.Id)),(New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,$id))); $e=$AE::RootElement.FindFirst($TS::Descendants,$cc); if($e){ Say "DIAG RecoverNav $tag found $id from the desktop root only: $(RootDesc $e)" } }catch{} }; return $e }
    $e=& $find $pageId; if(-not $e -and $topId){ $e=& $find $topId }
    if(-not $e){
      # nudge: select another rail item, then the target again, then click a neutral spot to make the UIA provider refresh
      $r=@(RailDiag "$tag-recover"); $idx=@(RailMatch @($r | ForEach-Object { $_.Label }) $labels)
      if($idx.Count -eq 1 -and $r.Count -ge 2){ $other=$null; for($k=0;$k -lt $r.Count;$k++){ if($k -ne $idx[0]){ $other=$r[$k]; break } }
        if($other){ try{ $other.El.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); Start-Sleep -Milliseconds 1200 }catch{} }
        try{ $r[$idx[0]].El.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); Start-Sleep -Milliseconds 1500 }catch{}
        try{ Neutral }catch{}
        $script:main=[System.Windows.Automation.AutomationElement]::FromHandle([System.IntPtr]$script:mainHwnd)
        $e=& $find $pageId; if(-not $e -and $topId){ $e=& $find $topId } }
    }
    for($i=0;$i -lt 12 -and -not $e;$i++){ Start-Sleep -Seconds 1; $e=& $find $pageId; if(-not $e -and $topId){ $e=& $find $topId } }
    # l226: in-app state file (does not use UI Automation): when the app itself reports that the wanted control is visible on screen, the page is up even though the UIA tree is stale. Accepted only with this logged evidence.
    if(-not $e){ try{ $sf=$env:POS_UI_STATE; if($sf -and (Test-Path $sf)){ $js=Get-Content $sf -Raw | ConvertFrom-Json; $ctl=$null; foreach($want in @($topId,$pageId)){ if($want -and $js.controls.PSObject.Properties[$want]){ $ctl=$js.controls.$want; $wn=$want; break } }
        Say "DIAG RecoverNav ${tag} in-app state: tab=[$($js.tab)] dark=$($js.dark) window=[$($js.window -join ',')] control=[$wn] visible=$(if($ctl){$ctl.visible}else{'n/a'}) screen=[$(if($ctl){$ctl.screen -join ','})]"
        if($ctl -and $ctl.visible){ Say "INFO NavTo ${tag}: accepted by the in-app UI state (UIA tree stale, app reports $wn visible at screen [$($ctl.screen -join ',')]); later UIA lookups on this page may still fail"; $script:navAcceptedByState=$true; return $true } } else { Say "DIAG RecoverNav ${tag}: no in-app state file" } }catch{ Say "INFO RecoverNav in-app state read: $($_.Exception.Message)" } }
    if($e){ Say "DIAG RecoverNav ${tag}: page element found after recovery"; return $true }
    Say "DIAG RecoverNav ${tag}: still not found after recovery"; return $false
  }catch{ Say "INFO RecoverNav ${tag} threw: $($_.Exception.Message)"; return $false } }
function NavTo($labels,$tag,$pageId,$topId=$null){
  $script:ssTries=@{}  # l146: the scroll-search cap is per page visit
  if(-not $script:inRestore){ $script:lastNav=@{ labels=$labels; tag=$tag; pageId=$pageId; topId=$topId } }
  if(-not (Guard $tag)){ Halt "$tag failed"; return $false }
  $r=@(RailDiag "$tag-before"); $idx=@(RailMatch @($r | ForEach-Object { $_.Label }) $labels); $m=@($idx | ForEach-Object { $r[$_] })
  if($m.Count -ne 1){ Say "NOTEXECUTED $tag rail item with label in [$($labels -join ',')]: found $($m.Count) (need exactly 1)"; Shot "dlg-$tag-rail-not-found"; Halt "$tag rail item"; return $false }
  $rb=$m[0].El; Say "INFO $tag rail item patterns=$(Patterns $rb) offscreen=$($m[0].Off)"
  $script:navTries++
  $rb=EnsureRailVisible $rb $tag $labels
  if(-not $rb){ Say "FAIL $tag navigation not attempted: the rail item is not fully inside the rail viewport, so Select() and Space cannot reach it (see the rail $tag lines above for the item rect, the viewport rect and the offsets tried)"; $script:fails++; Halt "$tag navigation"; return $false }
  # l375 (measured): time the app's own page-open instead of inferring it. Select() is called once and the page element
  # is then polled every 100 ms with no fallback in between, so the two numbers below say (a) whether Select() alone
  # brings the page up and (b) how long the app takes once a real key press is used. l374's 36 s and 59 s figures were
  # driver dead time between Select() and the focus+Space path, not the app's time; these lines replace that guess.
  $tSel=Get-Date
  try{ $sip=$rb.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern); $sip.Select(); Say "INFO $tag SelectionItemPattern.Select() called" }catch{ Say "INFO $tag SelectionItemPattern unavailable or failed: $($_.Exception.Message)" }
  $upSel=$null
  for($pi=0;$pi -lt 12;$pi++){ Start-Sleep -Milliseconds 100; $pe=ById $main $pageId 0; if($pe -and (InWin $pe)){ $upSel=[int]((Get-Date)-$tSel).TotalMilliseconds; break } }
  if($null -ne $upSel){ Say "DIAG nav ${tag}: page element $pageId was inside the window $upSel ms after Select() (100 ms poll, no fallback)" } else { Say "DIAG nav ${tag}: page element $pageId was NOT inside the window 1200 ms after Select() (100 ms poll, no fallback); Select() alone does not bring this page up" }
  if($null -eq $upSel){ Say "FINDING $tag SelectionItemPattern.Select() did not bring page $pageId up within 1200 ms although the rail item is fully inside the rail viewport; that is app behaviour, not visibility, and it is recorded here rather than retried silently" }
  if(PageUp $pageId $topId $rb){ ReanchorMain "after $tag"; $script:navSel+=@("$tag=$([int]((Get-Date)-$tSel).TotalMilliseconds)ms"); Say "TAB $tag via SelectionItemPattern; page element $pageId visible (+$([int]((Get-Date)-$tSel).TotalMilliseconds) ms after Select)"; return $true }
  $tKey=Get-Date
  try{ $rb.SetFocus(); Start-Sleep -Milliseconds 400; [System.Windows.Forms.SendKeys]::SendWait(' '); Start-Sleep -Milliseconds 200 }catch{ Say "DIAG $tag focus refused (the app says the item cannot take focus, which is the same fact as not being visible): $($_.Exception.Message)" }
  $upKey=$null
  for($pi=0;$pi -lt 100;$pi++){ Start-Sleep -Milliseconds 100; $pe=ById $main $pageId 0; if($pe -and (InWin $pe)){ $upKey=[int]((Get-Date)-$tKey).TotalMilliseconds; break } }
  if($null -ne $upKey){ Say "DIAG nav ${tag}: after focus+Space the page element $pageId appeared $upKey ms after the key press (100 ms poll)" } else { Say "DIAG nav ${tag}: after focus+Space the page element $pageId did not appear within 10000 ms of the key press" }
  if(PageUp $pageId $topId $rb){ Say "TAB $tag via focus+Space; page element $pageId visible (+$([int]((Get-Date)-$tSel).TotalMilliseconds) ms after Select, +$([int]((Get-Date)-$tKey).TotalMilliseconds) ms after the key)"; return $true }
  Say "INFO $tag Space did not bring the page up; one real mouse click at the rail item centre"; Shot "dlg-$tag-after-space"
  $tClk=Get-Date
  $rb=RefindRail $rb $tag $labels
  if($rb){ $rb=EnsureRailVisible $rb $tag $labels }
  if(-not $rb){ Say "FAIL $tag the rail item is not visible before the click (see the rail $tag lines); the click was not attempted"; $script:fails++; Halt "$tag navigation"; return $false }
  try{ if(-not (SafeRailClickOk $rb $tag)){ throw "mouse click skipped: target not safely inside the rail viewport" }; $b=$rb.Current.BoundingRectangle; $x=(SafeI ($b.X+$b.Width/2)); $y=(SafeI ($b.Y+$b.Height/2)); [void][M.U]::SetCursorPos($x,$y); Start-Sleep -Milliseconds 300; [M.U]::mouse_event(2,0,0,0,[UIntPtr]::Zero); [M.U]::mouse_event(4,0,0,0,[UIntPtr]::Zero); Start-Sleep -Milliseconds 1800; Neutral }catch{ Say "FAIL $tag mouse click failed: $($_.Exception.Message)" }
  if(PageUp $pageId $topId $rb){ Say "TAB $tag via one mouse click; page element $pageId visible (+$([int]((Get-Date)-$tClk).TotalMilliseconds) ms after the click)"; return $true }
  for($wr=1;$wr -le 10;$wr++){ Start-Sleep -Seconds 1; ReanchorMain "wait-retry $wr $tag"; if(PageUp $pageId $topId $rb){ Say "TAB $tag page element $pageId visible after wait-retry $wr (about $wr s late)"; return $true } }
  if(RecoverNav $labels $tag $pageId $topId){ if($script:navAcceptedByState){ $script:navAcceptedByState=$false; return $true }; if(PageUp $pageId $topId $rb){ Say "TAB $tag page element $pageId visible after RecoverNav"; return $true } }
  Say "FAIL $tag page element $pageId not visible after Space and one click"; Shot "dlg-$tag-not-navigated"; DumpAll "dlg-$tag-not-navigated"; PointScan $tag; $script:fails++; Halt "$tag navigation"; return $false }

function Latin($t){ $x=[string]$t; $ar='٠١٢٣٤٥٦٧٨٩'; for($i=0;$i -lt 10;$i++){ $x=$x.Replace([string]$ar[$i],[string]$i) }; return $x.Replace('٫','.').Replace('٬','') }
function ReadXlsxSheet($path,$sheet){ $o=@{ ok=$false; why=''; rows=@() }
  try{ Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue; $zip=[System.IO.Compression.ZipFile]::OpenRead($path)
    try{ function Entry($n){ $e=$zip.GetEntry($n); if(-not $e){ return $null }; $sr=New-Object System.IO.StreamReader($e.Open(),[Text.Encoding]::UTF8); try{ return $sr.ReadToEnd() } finally{ $sr.Dispose() } }
      $wbx=Entry 'xl/workbook.xml'; $rel=Entry 'xl/_rels/workbook.xml.rels'; if(-not $wbx -or -not $rel){ $o.why='workbook parts missing'; return $o }
      $wb=[xml]$wbx; $rl=[xml]$rel; $sh=@($wb.SelectNodes("//*[local-name()='sheet']") | Where-Object { $_.GetAttribute('name') -ceq $sheet }); if($sh.Count -ne 1){ $o.why="sheet [$sheet] found $($sh.Count) times"; return $o }
      $rid=$sh[0].GetAttribute('id','http://schemas.openxmlformats.org/officeDocument/2006/relationships'); $tg=@($rl.SelectNodes("//*[local-name()='Relationship']") | Where-Object { $_.GetAttribute('Id') -ceq $rid }); if($tg.Count -ne 1){ $o.why='sheet relationship not found'; return $o }
      $t=$tg[0].GetAttribute('Target'); if($t.StartsWith('/')){ $t=$t.TrimStart('/') } else { $t='xl/'+$t }
      $ss=@(); $sst=Entry 'xl/sharedStrings.xml'; if($sst){ $sx=[xml]$sst; foreach($si in @($sx.SelectNodes("//*[local-name()='si']"))){ $ss+=((@($si.SelectNodes(".//*[local-name()='t']") | ForEach-Object { $_.InnerText }) -join '')) } }
      $sd=Entry $t; if(-not $sd){ $o.why="sheet part $t missing"; return $o }; $x=[xml]$sd; $rows=@()
      foreach($r in @($x.SelectNodes("//*[local-name()='row']"))){ $cells=@{}; $max=0
        foreach($c in @($r.SelectNodes("*[local-name()='c']"))){ $ref=$c.GetAttribute('r'); $col=0; foreach($ch in ($ref -replace '\d','').ToCharArray()){ $col=$col*26+([int][char]$ch-64) }; $ty=$c.GetAttribute('t'); $v=''
          if($ty -eq 's'){ $vn=$c.SelectSingleNode("*[local-name()='v']"); if($vn){ $v=$ss[[int]$vn.InnerText] } } elseif($ty -eq 'inlineStr'){ $v=((@($c.SelectNodes(".//*[local-name()='t']") | ForEach-Object { $_.InnerText }) -join '')) } else { $vn=$c.SelectSingleNode("*[local-name()='v']"); if($vn){ $v=$vn.InnerText } }
          $cells[$col]=$v; if($col -gt $max){ $max=$col } }
        $line=@(); for($i=1;$i -le $max;$i++){ if($cells.ContainsKey($i)){ $line+=[string]$cells[$i] } else { $line+='' } }; $rows+=,$line }
      $o.rows=$rows; $o.ok=$true; return $o } finally{ $zip.Dispose() } }catch{ $o.why=$_.Exception.Message; return $o } }

# ---- v6: conflicting-ref fixture (g8) and both-ref-columns-all-blank fixture (g9). Row-specific, wheel-bounded, DbSnap no-write. ----
function RefFixtureStep($tag,$file,$kind){
  $a=Snap "$tag-before"
  if(-not ((SetMode 'مشتريات نقدية' $tag) -and (OpenFile $file $tag))){ Excl "$tag fixture $file" 'NOTEXECUTED: the file could not be opened'; return }
  [void](SheetIs $tag 'Sheet1'); [void](ReadMap $tag)
  $refPat='^مرجع سطر شراء فريد'; $row=MapRow $tag $refPat; $wn=0; if(-not $row.found){ Shot "$tag-map-before-wheel" }
  while(-not $row.found -and $wn -lt 4){ $wn++; if(-not (WheelGrid $tag $wn)){ break }; $row=MapRow $tag $refPat }
  if($wn -gt 0){ Shot "$tag-map-after-wheel" }; Say "INFO $tag purchase_ref row lookup after $wn wheel notch(es): found=$($row.found) combo=[$($row.combo)] status=[$($row.status)] ($($row.why))"
  if($kind -ceq 'conflict'){ $vd=XRefRowVerdict $row.found $row.combo $row.status; $what='the purchase_ref row has an EMPTY chooser and its own status says more than one match' }
  else { $vd=XRefRowCanonical $row.found $row.combo $row.status '7'; $what='the purchase_ref row shows chooser [7: purchase_ref] and its own status names the canonical column' }
  if($vd -ceq 'NOTREALIZED'){ Excl "$tag row-specific check: $what" 'NOTEXECUTED: the purchase_ref row was not realized after the bounded wheel; absence is not a pass' }
  else { Check ($vd -ceq 'PASS') "$tag row-specific: $what (verdict $vd, chooser [$($row.combo)], status [$($row.status)])" }
  [void](SetConfirm $tag); $v=DoValidate $tag; Check ($v.refused -eq $true) "$tag validate refused"
  if($kind -ceq 'blank'){ Check (([string]$v.text) -match 'فارغ') "$tag the refusal names the blank required field (text [$($v.text -replace '\s+',' ')])" }
  else { Say "INFO $tag validate refusal text (not asserted beyond refused): [$($v.text -replace '\s+',' ')]" }
  $c=DoCommit $tag $false; Check ($c.refused -eq $true) "$tag commit refused"; $d=Snap "$tag-after"; CompareSnap $a $d "$tag $kind purchase_ref fixture"
}
# ---- l488 (Main, 5:39 AM): the header of every sheet the Excel export writes, in the order the file writes it, read back from the
# files the app produced at l488 (the app's own FeatureTests now fails naming any column the shared title map leaves untranslated).
# The checks below read the header by title, so these lists ARE the contract: a title change is a one-line edit here, not a hunt.
$script:XH_OpeningStock = @('الاسم','الباركود','التشغيلة','الصلاحية','الكمية','التكلفة ج.م','السعر ج.م')
$script:XH_Sales = @('رقم الفاتورة','وقت الإنشاء','الكاشير','الباركود','الاسم','التشغيلة','الكمية','السعر ج.م','إجمالي البند ج.م','المرتجع')
# the other five sheets the same export writes, beside them so the next check that reads one starts from the real header
$script:XH_Products = @('رقم الصنف','الاسم','الباركود','الوحدة','السعر ج.م','أقرب انتهاء متوفر','إصدار مخطط الملف','رابط الصورة','مسار الصورة المحلي','الوصف','المواد الفعالة','الجرعة','طريقة الاستخدام','التحذيرات','مصدر المعلومة','رابط المصدر','حالة المراجعة','راجعها','وقت المراجعة','مراجعة الملف','متوقف','غير دوائي','الرف')
$script:XH_ProductsBatches = @('رقم الصنف','الباركود','رقم التشغيلة','التشغيلة','الصلاحية','الكمية','التكلفة ج.م')
$script:XH_ProductsStock = @('الاسم','الباركود','السعر ج.م','الرصيد بالوحدات','أقرب صلاحية')
$script:XH_ProductsStockBatches = @('الاسم','الباركود','التشغيلة','الصلاحية','الكمية')
$script:XH_Purchases = @('مرجع الشراء','وقت الإنشاء','الاسم','الباركود','التشغيلة','الصلاحية','الكمية','التكلفة ج.م','المورد','رقم الشراء','مرجع المصدر')
# the titles the row checks address: XCol matches a header cell by title, so a check names the column and XSpec turns it into the
# title the file carries. One map, both sheets the slice reads, and the Arabic stays in this block.
$script:XC = @{ name='الاسم'; barcode='الباركود'; lot='التشغيلة'; expiry='الصلاحية'; quantity='الكمية'; cost='التكلفة ج.م'; price='السعر ج.م'; line='إجمالي البند ج.م'; refunded='المرتجع' }
function XSpec($h){ $o=@{}; foreach($k in @($h.Keys)){ $t=$k; if($script:XC.ContainsKey($k)){ $t=$script:XC[$k] }; $o[$t]=$h[$k] }; return $o }
# l488 (Main, 5:30 AM): a failing export check printed its own name and nothing else, so a run could report that the header was not
# the seven expected columns and never say what the file actually carried. These two helpers print the row that was read; every
# export check below prints them when it fails, and the exported workbooks are uploaded with the run so the file itself survives.
function XDumpRow($row){ return '[' + ((@($row) | ForEach-Object { [string]$_ }) -join ' | ') + ']' }
function XDumpRows($rows,$skip,$max){ $all=@($rows); $out=@(); $end=[Math]::Min($all.Count,$skip+$max); for($i=$skip;$i -lt $end;$i++){ $out+=(XDumpRow $all[$i]) }; if($all.Count -gt $end){ $out+=('... ' + ($all.Count-$end) + ' more data rows') }; return ($out -join ' ; ') }
# ---- v7: Sales + OpeningStock slice on synthetic products ZZ-OS1 / ZZ-OS2 created natively by Products import. Exact stock, line, and drawer-cash effects are read back natively (app exports and the Sales page shift label) and asserted. Expected values were settled by executing the same fixtures through the r114 Core with the SeedSr seed state (sales-opening-seq-r114-core-linux.txt). ----
function GoExcelTab(){ if(-not (NavTo @('الأصناف والمشتريات','Products & Purchasing') 'inventory-tab' 'ProductGrid')){ return $false }; if(-not (PressId $main 'InvExcelButton' 'to-excel-tab')){ return $false }; return [bool](ById $main 'ExcelMode' 10) }
function ReadShiftLabel($tag){ if(-not (NavTo @('البيع','Sales') "$tag-sales" 'StockGrid')){ return $null }; Start-Sleep -Milliseconds 600; $t=ValTxt 'ShiftStatusLabel'; Say "INFO $tag Sales page shift label: [$t]"; Shot "$tag-shift-label"; return $t }
function ImportStep($tag,$modeLabel,$file){ if(-not (GoExcelTab)){ Say "FAIL $tag could not return to the Excel tab"; $script:fails++; return $null }
  if(-not ((SetMode $modeLabel $tag) -and (OpenFile $file $tag))){ Excl "$tag $file" 'NOTEXECUTED: file could not be opened'; return $null }
  [void](SheetIs $tag 'Sheet1'); [void](ReadMap $tag); [void](SetConfirm $tag); return $true }
function RefuseStep($tag,$modeLabel,$file,$phrase){ $a=Snap "$tag-before"; $s=ImportStep $tag $modeLabel $file; if($null -eq $s){ return }
  $v=DoValidate $tag; Check ($v.refused -eq $true) "$tag validate refused"; if($phrase){ Check (([string]$v.text) -match $phrase) "$tag the refusal text names the reason (pattern [$phrase]; text [$($v.text -replace '\s+',' ')])" } else { Say "INFO $tag validate refusal text (not asserted beyond refused): [$($v.text -replace '\s+',' ')]" }
  $c=DoCommit $tag $false; Check ($c.refused -eq $true) "$tag commit refused"; $d=Snap "$tag-after"; CompareSnap $a $d "$tag refusal" }
function SliceSalesOpening(){
  # l449: $exportDir was never defined anywhere in the harness, so this line would have thrown before the first check. The slice's exports now go into
  # their own folder under OutDir, which the workflow passes as an absolute path and which is created here before the Save As dialog is typed into.
  $dir2=Join-Path $OutDir 'v7-exports'; New-Item -ItemType Directory -Force -Path $dir2 | Out-Null
  # baseline drawer cash (seed: opening 10.00 + 8 seeded cash sales of 1620.00 = 1630.00; earlier steps in this run are purchases/products only and do not touch cash)
  $t0=ReadShiftLabel 'V7-base'; Check (XShiftEq $t0 1630) "V7 baseline drawer cash is 1630.00 as the seed defines it (label [$t0])"; $base=XShiftExpected $t0
  # 1 Products
  $a=Snap 'V7-1-before'; $s=ImportStep 'V7-1' 'أصناف جديدة' 'h1-products-zz.xlsx'
  if($s){ $v=DoValidate 'V7-1'; Check ($v.refused -eq $false) 'V7-1 products preview accepted'; $c=DoCommit 'V7-1' $true; Check (($c.refused -eq $false) -and $c.confirmed) 'V7-1 products committed'; $d=Snap 'V7-1-after'
    Check ((Rc $d 'products') -eq ((Rc $a 'products')+2)) "V7-1 products +2"; Check ((Rc $d 'batches') -eq (Rc $a 'batches')) 'V7-1 batches unchanged'; Check ((Rc $d 'sales') -eq (Rc $a 'sales')) 'V7-1 sales unchanged' } else { return }
  # 2 OpeningStock commit
  $a=Snap 'V7-2-before'; $s=ImportStep 'V7-2' 'رصيد افتتاحي فقط' 'h2-opening-ok.xlsx'
  if($s){ $v=DoValidate 'V7-2'; Check ($v.refused -eq $false) 'V7-2 opening stock preview accepted'; $c=DoCommit 'V7-2' $true; Check (($c.refused -eq $false) -and $c.confirmed) 'V7-2 opening stock committed'; $d=Snap 'V7-2-after'
    Check ((Rc $d 'batches') -eq ((Rc $a 'batches')+2)) 'V7-2 batches +2'; foreach($t in 'products','sales','sale_lines','purchases'){ Check ((Rc $d $t) -eq (Rc $a $t)) "V7-2 table $t unchanged" }
    $xf=PassName (Join-Path $dir2 'v7-opening-export-1.xlsx'); if(ExportMode 'رصيد افتتاحي فقط' $xf 'V7-2-export'){ Copy-Item $xf (Join-Path $OutDir 'v7-opening-export-1.xlsx') -Force; $x=ReadXlsxSheet $xf 'Stock'; Check $x.ok "V7-2 Stock sheet readable ($($x.why))"
      if($x.ok){ $rows=@($x.rows); $hd=@($rows[0]); $hok=XHeaderIs $hd $XH_OpeningStock
        if(-not $hok){ Say "DIAG V7-2 header as exported: found=$(XDumpRow $hd) expected=[$($XH_OpeningStock -join ' | ')] columns=$(@($hd).Count)" }
        Check $hok 'V7-2 OpeningStock export header is the 7 expected columns'
        $r1=XRowCount $rows $hd (XSpec @{barcode='ZZ-OS1';lot='O1'}) (XSpec @{quantity=50;cost=7;price=10}); $r2=XRowCount $rows $hd (XSpec @{barcode='ZZ-OS1';lot='O2'}) (XSpec @{quantity=20;cost=7.5;price=10})
        if(-not ($hok -and $r1 -eq 1 -and $r2 -eq 1)){ Say "DIAG V7-2 rows as exported (first 12 data rows, header=$(XDumpRow $hd)): $(XDumpRows $rows 1 12)" }
        Check ($r1 -eq 1) 'V7-2 export: ZZ-OS1 lot O1 quantity 50 cost 7.00 price 10.00, exactly one row'
        Check ($r2 -eq 1) 'V7-2 export: ZZ-OS1 lot O2 quantity 20 cost 7.50 price 10.00, exactly one row'
        Check ((XRowCount $rows $hd (XSpec @{barcode='ZZ-OS1'}) @{}) -eq 2) 'V7-2 export: exactly two ZZ-OS1 batches'; Check ((XRowCount $rows $hd (XSpec @{barcode='ZZ-OS2'}) @{}) -eq 0) 'V7-2 export: ZZ-OS2 has no batch'
        $ex=@($rows | Select-Object -Skip 1 | Where-Object { (XCell $_ (XCol $hd $XC.barcode)) -ceq 'ZZ-OS1' } | ForEach-Object { 'lot='+(XCell $_ (XCol $hd $XC.lot))+' expiryCell=['+(XCell $_ (XCol $hd $XC.expiry))+']' }); Say "INFO V7-2 expiry cells as exported (format not asserted): $($ex -join '; ')" } } } else { return }
  $t1=ReadShiftLabel 'V7-2-shift'; Check (XShiftEq $t1 $base) "V7-2 opening stock does not change drawer cash (label [$t1])"
  # 3 to 5 refusals
  RefuseStep 'V7-3' 'رصيد افتتاحي فقط' 'h2-opening-ok.xlsx' 'مسجل من قبل'
  RefuseStep 'V7-4' 'رصيد افتتاحي فقط' 'h3-opening-existing-batches.xlsx' 'تشغيلات سابقة'
  RefuseStep 'V7-5' 'رصيد افتتاحي فقط' 'h4-opening-expired.xlsx' 'منتهي الصلاحية'
  # 6 Sales commit
  $a=Snap 'V7-6-before'; $s=ImportStep 'V7-6' 'ترحيل مبيعات نقدية الآن' 'h5-sales-ok.xlsx'
  if($s){ $v=DoValidate 'V7-6'; Check ($v.refused -eq $false) 'V7-6 sales preview accepted'; Say "INFO V7-6 sales preview text: [$($v.text -replace '\s+',' ')]"; $b=Snap 'V7-6-after-validate'; CompareSnap $a $b 'V7-6 validate'
    $c=DoCommit 'V7-6' $true; Check (($c.refused -eq $false) -and $c.confirmed) 'V7-6 sales committed'; $d=Snap 'V7-6-after'
    Check ((Rc $d 'sales') -eq ((Rc $a 'sales')+2)) "V7-6 sales +2 ($((Rc $a 'sales')) -> $((Rc $d 'sales')))"; Check ((Rc $d 'sale_lines') -eq ((Rc $a 'sale_lines')+2)) 'V7-6 sale_lines +2'; Check ((Rc $d 'batches') -eq (Rc $a 'batches')) 'V7-6 batches row count unchanged (quantities change inside rows)'; Check ((Rc $d 'products') -eq (Rc $a 'products')) 'V7-6 products unchanged'
    $xf=PassName (Join-Path $dir2 'v7-opening-export-2.xlsx'); if(ExportMode 'رصيد افتتاحي فقط' $xf 'V7-6-stock-export'){ Copy-Item $xf (Join-Path $OutDir 'v7-opening-export-2.xlsx') -Force; $x=ReadXlsxSheet $xf 'Stock'; Check $x.ok 'V7-6 Stock sheet readable'
      if($x.ok){ $rows=@($x.rows); $hd=@($rows[0]); $s1=XRowCount $rows $hd (XSpec @{barcode='ZZ-OS1';lot='O1'}) (XSpec @{quantity=47;cost=7}); $s2=XRowCount $rows $hd (XSpec @{barcode='ZZ-OS1';lot='O2'}) (XSpec @{quantity=18;cost=7.5})
        if(-not ($s1 -eq 1 -and $s2 -eq 1)){ Say "DIAG V7-6 stock rows as exported (first 12 data rows, header=$(XDumpRow $hd)): $(XDumpRows $rows 1 12)" }
        Check ($s1 -eq 1) 'V7-6 stock export: lot O1 is now exactly 47 (50 - 3), cost unchanged 7.00'; Check ($s2 -eq 1) 'V7-6 stock export: lot O2 is now exactly 18 (20 - 2), cost unchanged 7.50' } }
    $xf=PassName (Join-Path $dir2 'v7-sales-export-1.xlsx'); if(ExportMode 'ترحيل مبيعات نقدية الآن' $xf 'V7-6-sales-export'){ Copy-Item $xf (Join-Path $OutDir 'v7-sales-export-1.xlsx') -Force; $x=ReadXlsxSheet $xf 'Sales'; Check $x.ok 'V7-6 Sales sheet readable'
      if($x.ok){ $rows=@($x.rows); $hd=@($rows[0]); $hok=XHeaderIs $hd $XH_Sales
        if(-not $hok){ Say "DIAG V7-6 sales header as exported: found=$(XDumpRow $hd) expected=[$($XH_Sales -join ' | ')] columns=$(@($hd).Count)" }
        Check $hok 'V7-6 Sales export header is the 10 expected columns'
        $q1=XRowCount $rows $hd (XSpec @{barcode='ZZ-OS1';lot='O1'}) (XSpec @{quantity=3;price=10;line=30;refunded=0}); $q2=XRowCount $rows $hd (XSpec @{barcode='ZZ-OS1';lot='O2'}) (XSpec @{quantity=2;price=10;line=20;refunded=0})
        if(-not ($hok -and $q1 -eq 1 -and $q2 -eq 1)){ Say "DIAG V7-6 sales rows as exported (first 12 data rows, header=$(XDumpRow $hd)): $(XDumpRows $rows 1 12)" }
        Check ($q1 -eq 1) 'V7-6 sales export: one line ZZ-OS1 lot O1 quantity 3 at 10.00, line total 30.00, not refunded'
        Check ($q2 -eq 1) 'V7-6 sales export: one line ZZ-OS1 lot O2 quantity 2 at 10.00, line total 20.00, not refunded'
        Check ((XRowCount $rows $hd (XSpec @{barcode='ZZ-OS1'}) @{}) -eq 2) 'V7-6 sales export: exactly two ZZ-OS1 lines'; Check (($rows.Count-1) -eq (Rc $d 'sale_lines')) "V7-6 sales export data rows $($rows.Count-1) equal the sale_lines table rows $(Rc $d 'sale_lines')" } } } else { return }
  $t2=ReadShiftLabel 'V7-6-shift'; Check (XShiftEq $t2 ($base+50)) "V7-6 drawer cash is exactly baseline + 50.00 = $($base+50) (30.00 + 20.00 cash sales; label [$t2])"; Check (XShiftEq $t2 1680) 'V7-6 drawer cash is exactly 1680.00 (Core-settled expectation)'
  # 7 refusals
  RefuseStep 'V7-7a' 'ترحيل مبيعات نقدية الآن' 'h5-sales-ok.xlsx' 'مسجل من قبل'
  RefuseStep 'V7-7b' 'ترحيل مبيعات نقدية الآن' 'h6-sales-reused-id-different-content.xlsx' 'مستورد من قبل'
  RefuseStep 'V7-7c' 'ترحيل مبيعات نقدية الآن' 'h7-sales-price-mismatch.xlsx' 'لا يطابق'
  RefuseStep 'V7-7d' 'ترحيل مبيعات نقدية الآن' 'h8-sales-second-invoice-exceeds-stock.xlsx' $null
  RefuseStep 'V7-7e' 'ترحيل مبيعات نقدية الآن' 'h9-sales-refunded-row.xlsx' 'مرتجعة'
  # 8 preview only
  $a=Snap 'V7-8-before'; $s=ImportStep 'V7-8' 'ترحيل مبيعات نقدية الآن' 'h10-sales-preview-only.xlsx'
  if($s){ $v=DoValidate 'V7-8'; Check ($v.refused -eq $false) 'V7-8 valid new invoice preview accepted'; $b=Snap 'V7-8-after'; CompareSnap $a $b 'V7-8 preview only (not committed)' }
  # 9 final
  $t3=ReadShiftLabel 'V7-9-shift'; Check (XShiftEq $t3 1680) "V7-9 after all refusals and the preview the drawer cash is still exactly 1680.00 (label [$t3])"
  $xf=PassName (Join-Path $dir2 'v7-sales-export-2.xlsx'); if((GoExcelTab) -and (ExportMode 'ترحيل مبيعات نقدية الآن' $xf 'V7-9-sales-export')){ Copy-Item $xf (Join-Path $OutDir 'v7-sales-export-2.xlsx') -Force; $x=ReadXlsxSheet $xf 'Sales'; if($x.ok){ $rows=@($x.rows); $hd=@($rows[0]); Check ((XRowCount $rows $hd (XSpec @{barcode='ZZ-OS1'}) @{}) -eq 2) 'V7-9 final sales export still has exactly two ZZ-OS1 lines'; Check ((XRowCount $rows $hd @{} (XSpec @{refunded=1})) -eq 0) 'V7-9 no refunded line exists' } else { Say 'FAIL V7-9 final Sales sheet unreadable'; $script:fails++ } }
  Excl 'Sales import without an open shift natively' 'EXCLUDED-SCOPE: the seeded database always has an open shift; the no-shift refusal (Open your shift before selling) was observed offline only, in the Core log'
}
# ---- startup: hashes, seed (pinned SeedSr: 7 synthetic products incl. SR-FAST, used only as a stocked product for Purchases) ----
Say "INFO artifacts: this run's token is [$($script:runTok)]; every file this run saves carries it before its pass number, so a second run in the same directory never reads the first run's output (receipt-210-$($script:runTok)-p1.xps)"
$zh=(Get-FileHash -Algorithm SHA256 $Zip).Hash.ToLower(); if($zh -ne $ExpectZipSha){ Say "FAIL zip hash $zh"; $script:fails++; WriteVerdict 'preflight-zip'; exit 1 }; Say 'PASS zip sha256 matches expected'
$dir=Join-Path $env:RUNNER_TEMP 'trial'; Expand-Archive -Path $Zip -DestinationPath $dir -Force
$exe=Join-Path $dir 'OneForAllGood.Pharmacy.TRIAL.exe'
$eh=(Get-FileHash -Algorithm SHA256 $exe).Hash.ToLower(); if($eh -ne $ExpectExeSha){ Say "FAIL exe hash $eh"; $script:fails++; WriteVerdict 'preflight-exe'; exit 1 }; Say 'PASS exe sha256 matches expected'
  # l428 (Main, 12:23): the census runs before the app is launched, so the log says what the run cannot reach before it starts reaching for it.
  AuditCallSites
# l449 (Main, 3:13 AM): the V7 slice is wired, so the standing NOTEXECUTED line that used to sit here is gone with the reason it gave. It is selected by
# POS_SLICE_V7=1 and runs on a fresh launch and a freshly seeded database (see the dispatch below the journeys-only gate), because its first check is that the
# drawer reads the seed's own 1630.00 and its later ones read 1680.00 after its two cash sales; any step that sells first moves that number.
# The audit allowlist no longer names it: it has a call site now, so the census finds it and a run prints its checks.
$FixDir=(Resolve-Path -LiteralPath $FixDir).ProviderPath; if(-not [System.IO.Path]::IsPathRooted($FixDir)){ Say "FAIL fixture dir not absolute: $FixDir"; $script:fails++; WriteVerdict 'preflight-fixture'; exit 1 }; Say "INFO fixture dir resolved to the absolute path $FixDir (v2 kit change: the Open dialog resolves a relative typed path against Documents)"
$fxSums=Join-Path $FixDir 'FIXTURE-SHA256SUMS.txt'; $fxBad=0; foreach($l in @(Get-Content $fxSums)){ if($l -match '^([0-9a-f]{64})\s+\*?(\S+)$'){ $h=(Get-FileHash -Algorithm SHA256 (Join-Path $FixDir $Matches[2])).Hash.ToLower(); if($h -ne $Matches[1]){ Say "FAIL fixture hash mismatch $($Matches[2])"; $fxBad++ } else { Say "PASS fixture sha256 $($Matches[2]) $h" } } }; if($fxBad -gt 0){ $script:fails+=$fxBad; WriteVerdict 'preflight-fixture-hash'; exit 1 }
$chars='abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789'
$pwOwner=-join (1..16 | ForEach-Object { $chars[(Get-Random -Maximum $chars.Length)] })
$pwCash=-join (1..16 | ForEach-Object { $chars[(Get-Random -Maximum $chars.Length)] })   # l148: defined once up front (v48: it was set only inside the roles block, so the network block typed a null password when roles did not run)
$env:POS_SEED_OWNER_PW=$pwOwner
foreach($t in @(@($SeedExe,$ExpectSeedSha,'seeder'),@($SnapExe,$ExpectSnapSha,'snapshot tool'))){ if(-not (Test-Path $t[0])){ Say "FAIL $($t[2]) missing: $($t[0])"; $script:fails++; WriteVerdict 'preflight-tool'; exit 6 }; $h=(Get-FileHash -Algorithm SHA256 $t[0]).Hash.ToLower(); if($h -ne $t[1]){ Say "FAIL $($t[2]) hash $h"; $script:fails++; WriteVerdict 'preflight-tool'; exit 6 }; Say "PASS $($t[2]) sha256 matches the pinned prebuilt ($h)" }
$seedOut=& $SeedExe 2>&1 | Out-String; Set-Content -Path (Join-Path $OutDir "seed-output-raw.txt") -Value $seedOut -Encoding UTF8; Say "INFO seeder exit code $LASTEXITCODE"
Remove-Item Env:POS_SEED_OWNER_PW -ErrorAction SilentlyContinue
if($seedOut -notmatch 'seeded synthetic stock-rate trial database'){ Say "FAIL seeding did not complete: $(($seedOut -split "`n" | Select-Object -Last 3) -join ' | ')"; $script:fails++; WriteVerdict 'seed'; exit 6 }
Set-Content -Path (Join-Path $OutDir 'seed-output.txt') -Value $seedOut -Encoding UTF8
Say 'PASS synthetic database seeded (SR-FAST present as the stocked product for Purchases)'
$vs=[System.Windows.Forms.SystemInformation]::VirtualScreen; Say "INFO screen $($vs.Width)x$($vs.Height)"

function EarlyDiag($tag){
  try{ $pp=$script:p; $alive=$false; $ec='n/a'; if($pp){ try{ $pp.Refresh(); $alive=-not $pp.HasExited; if($pp.HasExited){ $ec=$pp.ExitCode } }catch{} }
    Say "DIAG $tag process id=$(if($pp){$pp.Id}) alive=$alive exitcode=$ec"
    $n=0; foreach($w in @(TopWins $pp.Id)){ $n++; try{ $r=$w.Current.BoundingRectangle; Say "DIAG $tag process window class=[$($w.Current.ClassName)] name=[$($w.Current.Name)] hwnd=$($w.Current.NativeWindowHandle) x=$((SafeI $r.X)) y=$((SafeI $r.Y)) w=$((SafeI $r.Width)) h=$((SafeI $r.Height)) offscreen=$($w.Current.IsOffscreen) modal=$($w.Current.ClassName -eq '#32770')" }catch{ Say "DIAG $tag process window unreadable" } }
    Say "DIAG $tag top-level windows of the process: $n"
    $k=0; foreach($w in @($AE::RootElement.FindAll($TS::Children,[System.Windows.Automation.Condition]::TrueCondition))){ $k++; if($k -le 25){ try{ Say "DIAG $tag desktop window pid=$($w.Current.ProcessId) class=[$($w.Current.ClassName)] name=[$($w.Current.Name)]" }catch{} } }
    Shot "dlg-$tag-early-exit"
    $i=0; foreach($w in @(TopWins $pp.Id)){ $i++; Dump $w "dlg-$tag-early-root$i" }
    try{ $ev=@(Get-WinEvent -FilterHashtable @{LogName='Application'; StartTime=(Get-Date).AddMinutes(-6)} -ErrorAction Stop | Where-Object { $_.Message -match 'OneForAllGood|Pharmacy|\.NET Runtime|Application Error|WPF|XamlParse' } | Select-Object -First 4); foreach($x in $ev){ $m=([string]$x.Message); if($m.Length -gt 1800){ $m=$m.Substring(0,1800) }; Say "DIAG $tag eventlog id=$($x.Id) provider=$($x.ProviderName) time=$($x.TimeCreated.ToString('o')) message=$($m -replace '\r?\n',' | ')" }; if($ev.Count -eq 0){ Say "DIAG $tag eventlog: no matching Application events in the last 6 minutes" } }catch{ Say "INFO $tag eventlog unreadable: $($_.Exception.Message)" }
    try{ $cl=Join-Path ([System.IO.Path]::GetTempPath()) 'OneForAllGood-crash.log'; if(Test-Path $cl){ $ct=Get-Content -Raw $cl; if($ct.Length -gt 6000){ $ct=$ct.Substring(0,6000) }; Say "DIAG $tag app crash log: $($ct -replace '\r?\n',' | ')"; Copy-Item $cl (Join-Path $OutDir 'OneForAllGood-crash.log') -Force } else { Say "DIAG $tag app crash log: file not present (the process died before or without the managed handlers)" } }catch{ Say "INFO $tag crash log unreadable: $($_.Exception.Message)" }
    $d=Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL'; if(Test-Path $d){ foreach($f in @(Get-ChildItem $d -Recurse -File -ErrorAction SilentlyContinue | Select-Object -First 20)){ Say "DIAG $tag trial data file $($f.FullName) bytes=$($f.Length)" } } else { Say "DIAG $tag trial data folder does not exist" }
  }catch{ Say "INFO EarlyDiag $tag failed: $($_.Exception.Message)" } }
# l244: close stray native dialogs WITHOUT UI Automation (l243: FindAll hung on a stuck file dialog). Win32 only: enumerate #32770 windows of the app process and post WM_CLOSE, then verify by enumeration. Every step is bounded.
Add-Type -Namespace W32 -Name D -MemberDefinition '[System.Runtime.InteropServices.DllImport("user32.dll",CharSet=System.Runtime.InteropServices.CharSet.Unicode)] public static extern System.IntPtr FindWindowEx(System.IntPtr p,System.IntPtr a,string cls,string title); [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(System.IntPtr h,out uint pid); [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool PostMessage(System.IntPtr h,uint m,System.IntPtr w,System.IntPtr l); [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool IsWindowVisible(System.IntPtr h);'
function Win32Dialogs(){ $o=@(); $h=[System.IntPtr]::Zero; for($i=0;$i -lt 30;$i++){ $h=[W32.D]::FindWindowEx([System.IntPtr]::Zero,$h,'#32770',$null); if($h -eq [System.IntPtr]::Zero){ break }; $pid2=[uint32]0; [void][W32.D]::GetWindowThreadProcessId($h,[ref]$pid2); if($pid2 -eq [uint32]$script:p.Id -and [W32.D]::IsWindowVisible($h)){ $o+=$h } }; return $o }
function Win32CloseDialogs($tag){ try{ $n0=@(Win32Dialogs).Count; for($k=0;$k -lt 5;$k++){ $d=@(Win32Dialogs); if($d.Count -eq 0){ break }; foreach($h in $d){ [void][W32.D]::PostMessage($h,0x0010,[System.IntPtr]::Zero,[System.IntPtr]::Zero) }; Start-Sleep -Milliseconds 700 }
    $left=@(Win32Dialogs).Count; if($left -gt 0){ Say "FAIL stray native dialog still open after WM_CLOSE ($tag; before=$n0 after=$left)"; $script:fails++ } else { Say "INFO win32 dialog cleanup ($tag): dialogs before=$n0, none left" } }catch{ Say "INFO Win32CloseDialogs ${tag}: $($_.Exception.Message)" } }
# l486 (Main, 2:18 AM, approved): the start surface moved under this gate. From l473 the TRIAL banner is skipped when
# POS_UI_STATE is set (src/Pharmacy.Desktop/DataStartup.cs), so a driven run now shows no #32770 dialog at all; the old
# gate read that as "no start warning" and stopped the run before anything was measured (run 48437739789: FAIL launch1
# no start warning, all three blocks, no sweep line). The decision now accepts either surface - the pre-l473 dialog, or a
# real application window that has a title - and neither one is still a FAIL with the same words. LaunchGateSelfTest
# proves the decision on the shapes that must fail (nothing on screen, a window with no title) before it is used on a
# real build, and a wrong self-test stops the run instead of letting an unfailable gate stand.
function LaunchSurface($wins){
  $list=@($wins)
  foreach($w in $list){ if([string]$w.class -eq '#32770'){ return 'dialog' } }
  foreach($w in $list){ if([string]$w.class -ne '#32770' -and [string]$w.name){ return 'main' } }
  return 'none' }
function LaunchGateSelfTest(){
  $cases=@(
    @{ n='pre-l473 dialog only'; want='dialog'; w=@(@{class='#32770';name='TRIAL'}) },
    @{ n='l473+ real window only'; want='main'; w=@(@{class='HwndWrapper[OneForAllGood.exe;;abc]';name='[TRIAL DATA] One For All Good | Pharmacy Pilot'}) },
    @{ n='nothing on screen (the known-bad case)'; want='none'; w=@() },
    @{ n='a window with no title'; want='none'; w=@(@{class='HwndWrapper[OneForAllGood.exe;;abc]';name=''}) },
    @{ n='dialog and real window together'; want='dialog'; w=@(@{class='HwndWrapper[OneForAllGood.exe;;abc]';name='Main'},@{class='#32770';name='TRIAL'}) }
  )
  $bad=0
  foreach($c in $cases){ $got=LaunchSurface $c.w; if($got -eq $c.want){ Say "PASS launch gate self-test: $($c.n) -> $got (expected $($c.want))" } else { Say "FAIL launch gate self-test: $($c.n) -> $got (expected $($c.want))"; $bad++ } }
  if($bad -gt 0){ Say "FAIL launch gate self-test: $bad of $($cases.Count) cases wrong, so this gate cannot be trusted and the run stops here"; $script:fails+=$bad; WriteVerdict 'launch-gate-selftest'; exit 7 }
  Say "PASS launch gate self-test: $($cases.Count)/$($cases.Count) cases, and the empty-screen case still takes the FAIL branch" }

function Launch($tag){
  # l504k (Main, 4:34 AM): honour a POS_UI_STATE handed in by the step that runs this script. It used to be forced to
  # $env:TEMP, which on the runner is not runner.temp, so the record gate in the next step looked at a path this process never
  # wrote and reported "no record" on every run. One path, decided once, and printed so the next miss is obvious.
  if(-not $env:POS_UI_STATE){ $env:POS_UI_STATE=(Join-Path $env:TEMP 'pos-ui-state.json') }
  Say "UISTATE path=$($env:POS_UI_STATE) record=$($env:POS_UI_STATE).layout.json"
  Remove-Item $env:POS_UI_STATE -ErrorAction SilentlyContinue
  $env:POS_TEST_PICK_IMAGE=(Join-Path $OutDir 'synthetic-item.png')  # l244: the app skips the native file dialog for this synthetic file (test hook)
  $script:p=Start-Process -FilePath $exe -PassThru
  $mb=$null; $mw=$null; $surf='none'; $end=(Get-Date).AddSeconds(150); do{
    $mb=$null; $mw=$null
    foreach($w in (TopWins $script:p.Id)){ if([string]$w.Current.ClassName -eq '#32770'){ $mb=$w } elseif([string]$w.Current.Name){ $mw=$w } }
    if($script:p.HasExited){ Say "FAIL $tag exited early"; $script:fails++; EarlyDiag $tag; WriteVerdict 'app-exited'; exit 2 }
    $ds=@(); if($mb){ $ds+=@{class='#32770';name=[string]$mb.Current.Name} }; if($mw){ $ds+=@{class=[string]$mw.Current.ClassName;name=[string]$mw.Current.Name} }
    $surf=LaunchSurface $ds
    if($surf -eq 'none'){ Start-Sleep -Milliseconds 400 } }while($surf -eq 'none' -and (Get-Date) -lt $end)
  if($surf -eq 'dialog'){ Say "PASS $tag start warning found"; try{$mb.SetFocus()}catch{}; Start-Sleep -Milliseconds 500; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep 3 }
  elseif($surf -eq 'main'){ Say "INFO $tag no start banner: this build skips it when POS_UI_STATE is set (l473+), and a real application window is up (class=[$([string]$mw.Current.ClassName)] name=[$([string]$mw.Current.Name)])" }
  else { Say "FAIL $tag no start warning"; $script:fails++; EarlyDiag $tag; WriteVerdict 'start-warning'; exit 3 }
  $script:main=$null; $end=(Get-Date).AddSeconds(150); do{ foreach($w in (TopWins $script:p.Id)){ if($w.Current.ClassName -ne '#32770' -and $w.Current.Name){ $script:main=$w } }; if(-not $script:main){ Start-Sleep -Milliseconds 400 } }while(-not $script:main -and (Get-Date) -lt $end)
  if(-not $script:main){ Say "FAIL $tag no main window"; $script:fails++; EarlyDiag $tag; WriteVerdict 'no-main-window'; exit 4 }
  Say "PASS $tag main window: $($script:main.Current.Name)"; Start-Sleep 2 }
try{ $preSnapText=& $SnapExe 2>&1 | Out-String; Set-Content -Path (Join-Path $OutDir 'snap-prelaunch.txt') -Value $preSnapText -Encoding UTF8; Say "INFO prelaunch snapshot taken before the app starts (observation only; saved as snap-prelaunch.txt)" }catch{ $preSnapText=$null; Say "INFO prelaunch snapshot failed: $($_.Exception.Message)" }
LaunchGateSelfTest
Launch 'launch1'; Bounds $main 'first-window'; Shot '10-first-window'
Add-Type -Namespace M -Name W -MemberDefinition '[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern System.IntPtr GetForegroundWindow(); [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(System.IntPtr h,out uint pid); [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool SetForegroundWindow(System.IntPtr h); [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern short GetKeyState(int k);'
# foreground window of THIS run's process? (keystrokes go to the foreground window, so every typed character is gated on it)
function FgOurs(){ try{ $h=[M.W]::GetForegroundWindow(); [uint32]$fp=0; [void][M.W]::GetWindowThreadProcessId($h,[ref]$fp); return ($fp -eq [uint32]$script:p.Id) }catch{ return $false } }
function BringFg(){ try{ $h=[System.IntPtr]([int]$main.Current.NativeWindowHandle); [void][M.W]::SetForegroundWindow($h); $main.SetFocus() }catch{}; Start-Sleep -Milliseconds 400; return (FgOurs) }
function EscKey($c){ if('+^%~(){}[]'.Contains([string]$c)){ return '{' + $c + '}' } return [string]$c }
# types $text one character at a time through $send, checking before EVERY character that our window is still the foreground window; returns counts only (the value is never logged)
function TypeSecret($text,$fgCheck,$send){ if([string]::IsNullOrEmpty([string]$text)){ Say 'FAIL TypeSecret called with an empty or null text (driver data bug, nothing typed)'; return @{ typed=0; expected=0; lost=$false; ok=$false } }; $n=0; $lost=$false; foreach($c in $text.ToCharArray()){ if(-not (& $fgCheck)){ $lost=$true; break }; & $send (EscKey $c); $n++; Start-Sleep -Milliseconds 25 }; return @{ typed=$n; expected=$text.Length; lost=$lost; ok=((-not $lost) -and $n -eq $text.Length) } }
# pure decision after one login attempt (mocked): retry ONLY when typing was disrupted; a fully typed, uninterrupted entry that is rejected is reported as a credential rejection, never retried blindly
function LoginPlan($typedOk,$tabsVisible,$modalUp,$attempt){ if($tabsVisible){ return 'pass' }; if(-not $typedOk){ if($attempt -lt 2){ return 'retry' } else { return 'fail-typing' } }; if($modalUp){ return 'credential-rejected' }; return 'fail-no-tabs' }
function Login($user,$pw,$tag){
  $u=ById $main 'LoginUsername' 20; $pb=ById $main 'LoginPassword' 5; $lb=ById $main 'LoginButton' 5
  if(-not ($u -and $pb -and $lb)){ try{ $null=LoginProbe "$tag-login-miss" $true }catch{ Say "INFO $tag login probe failed: $($_.Exception.Message)" }; Say "FAIL $tag login ids not found"; $script:fails++; Halt "$tag login"; return $false }
  for($attempt=1;$attempt -le 2;$attempt++){
    $fg0=BringFg; $caps=(([M.W]::GetKeyState(0x14) -band 1) -eq 1); if($caps){ [System.Windows.Forms.SendKeys]::SendWait('{CAPSLOCK}'); Start-Sleep -Milliseconds 200 }
    $u.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($user)
    $pb.SetFocus(); Start-Sleep -Milliseconds 400; $hf0=$false; try{ $hf0=[bool]$pb.Current.HasKeyboardFocus }catch{}
    [System.Windows.Forms.SendKeys]::SendWait('^a'); Start-Sleep -Milliseconds 100; [System.Windows.Forms.SendKeys]::SendWait('{BACKSPACE}'); Start-Sleep -Milliseconds 150
    $tr=TypeSecret $pw { FgOurs } { param($k) [System.Windows.Forms.SendKeys]::SendWait($k) }
    $hf1=$false; try{ $hf1=[bool]$pb.Current.HasKeyboardFocus }catch{}
    Say "DIAG $tag login attempt $attempt input: foreground_ours_before=$fg0 capslock_was_on=$caps password_box_focus_before=$hf0 typed=$($tr.typed)/$($tr.expected) foreground_lost_midway=$($tr.lost) password_box_focus_after=$hf1 modal_open=$([bool](FindModal))"
    $lb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep 4
    $t=ById $main 'Tabs' 20; $tabs=($t -and -not $t.Current.IsOffscreen); $md=FindModal
    $plan=LoginPlan ($tr.ok -and $hf1) $tabs ([bool]$md) $attempt
    if($plan -eq 'pass'){ Say "PASS $tag logged in, Tabs visible (attempt $attempt)"; return $true }
    Shot "dlg-$tag-login-attempt$attempt"; Say "DIAG $tag login attempt $attempt result=$plan"; if($md){ try{ Say "DIAG $tag login modal text: [$((@(WinBoxStatics $md)) -join ' / ')]" }catch{} }
    if($md){ try{ $md.SetFocus() }catch{}; Start-Sleep -Milliseconds 400; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep -Milliseconds 800 }
    if($plan -ne 'retry'){ break } }
  Say "FAIL $tag login did not succeed ($plan); credential value, hash and read-back are never logged"; $script:fails++; Halt "$tag login"; return $false }
Add-Type -Namespace W -Name S -MemberDefinition '[System.Runtime.InteropServices.DllImport("user32.dll",CharSet=System.Runtime.InteropServices.CharSet.Unicode)] public static extern int GetClassName(System.IntPtr h,System.Text.StringBuilder b,int n); [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern int GetDlgCtrlID(System.IntPtr h); [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern System.IntPtr GetParent(System.IntPtr h); [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(System.IntPtr h,out uint pid); public delegate bool EnumProc(System.IntPtr h,System.IntPtr l); [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool EnumChildWindows(System.IntPtr p,EnumProc cb,System.IntPtr l); [System.Runtime.InteropServices.DllImport("user32.dll",EntryPoint="SendMessageW",CharSet=System.Runtime.InteropServices.CharSet.Unicode)] public static extern System.IntPtr SendMsgStr(System.IntPtr h,int m,System.IntPtr w,string l); [System.Runtime.InteropServices.DllImport("user32.dll",EntryPoint="SendMessageW",CharSet=System.Runtime.InteropServices.CharSet.Unicode)] public static extern System.IntPtr SendMsgSb(System.IntPtr h,int m,System.IntPtr w,System.Text.StringBuilder l); [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern System.IntPtr SendMessage(System.IntPtr h,int m,System.IntPtr w,System.IntPtr l);'
function RealOps(){ return @{ AppPid=[uint32]$p.Id
  Cls={ param($h) $b=New-Object System.Text.StringBuilder 256; [void][W.S]::GetClassName([IntPtr]$h,$b,256); $b.ToString() }
  Id={ param($h) [W.S]::GetDlgCtrlID([IntPtr]$h) }
  Pid={ param($h) $o=[uint32]0; [void][W.S]::GetWindowThreadProcessId([IntPtr]$h,[ref]$o); $o }
  Txt={ param($h) $b=New-Object System.Text.StringBuilder 2048; [void][W.S]::SendMsgSb([IntPtr]$h,0x000D,[IntPtr]2048,$b); $b.ToString() }
  Kids={ param($h) $l=New-Object System.Collections.ArrayList; $cb=[W.S+EnumProc]{ param($c,$x) [void]$l.Add($c); $true }; [void][W.S]::EnumChildWindows([IntPtr]$h,$cb,[IntPtr]::Zero); $o=@(); foreach($c in $l){ $cb2=New-Object System.Text.StringBuilder 256; [void][W.S]::GetClassName($c,$cb2,256); $t=New-Object System.Text.StringBuilder 256; [void][W.S]::SendMsgSb($c,0x000D,[IntPtr]256,$t); $o+=[pscustomobject]@{ H=[int64]$c; Par=[int64][W.S]::GetParent($c); Id=[W.S]::GetDlgCtrlID($c); Cls=$cb2.ToString(); Txt=$t.ToString() } }; $o }
  SetText={ param($h,$t) [W.S]::SendMsgStr([IntPtr]$h,0x000C,[IntPtr]::Zero,$t) }
  Click={ param($h) [W.S]::SendMessage([IntPtr]$h,0x00F5,[IntPtr]::Zero,[IntPtr]::Zero) } } }
# pure (mocked): the file-name Edit of a common file dialog from ALL descendant windows (each: H, Par, Id, Cls). Rule A (Save As, natively proven): exactly one Edit with ctrl id 1001. Rule B (Open dialog, observed natively: the name box is a ComboBoxEx32 id 1148 > ComboBox > Edit, there is NO id-1001 Edit): Edits whose ancestor chain contains a ComboBoxEx32 with id 1148. Search box, address band and list-view edits never qualify. Returns the matches (the caller needs exactly 1).
function ResolveNameEdit($kids){ $k=@($kids); $a=@($k | Where-Object { $_.Id -eq 1001 -and $_.Cls -eq 'Edit' }); if($a.Count -ge 1){ return $a }
  $o=@(); foreach($e in @($k | Where-Object { $_.Cls -eq 'Edit' })){ $par=$e.Par; $hit=$false; for($d=0;$d -lt 8 -and $par -ne 0;$d++){ $n=@($k | Where-Object { $_.H -eq $par }); if($n.Count -ne 1){ break }; if($n[0].Cls -eq 'ComboBoxEx32' -and $n[0].Id -eq 1148){ $hit=$true; break }; $par=$n[0].Par }; if($hit){ $o+=$e } }
  return $o }
# pure (mocked): parse the read-only snapshot tool output into table -> "rows|hash"; $null when the output is not a complete snapshot
function ParseSnap($text){ $h=@{}; $done=$false; foreach($l in @(([string]$text) -split "`r?`n")){ if($l -match '^TABLE (\S+) rows=(\d+) hash=(\S+)$'){ $h[$Matches[1]]=$Matches[2]+'|'+$Matches[3] } elseif($l -match '^SNAPDONE tables=(\d+)$'){ $done=($h.Count -eq [int]$Matches[1]) } }; if(-not $done -or $h.Count -eq 0){ return $null }; return $h }
# pure (mocked): names of tables whose rows or hash differ, or that exist on only one side (sorted)
function SnapDiff($a,$b){ $o=@(); foreach($k in @(@($a.Keys)+@($b.Keys) | Sort-Object -Unique)){ if(-not $a.ContainsKey($k) -or -not $b.ContainsKey($k) -or $a[$k] -ne $b[$k]){ $o+=$k } }; return $o }
function Snap($tag){ try{ $t=& $SnapExe 2>&1 | Out-String; $script:lastCfg=@(([string]$t -split "`r?`n") | Where-Object { $_ -like 'SYNCCFG *' } | ForEach-Object { $_.Substring(8).Trim() }); $m=ParseSnap $t; if($null -eq $m){ Say "FAIL snapshot $tag incomplete: $((($t -split "`n") | Select-Object -Last 2) -join ' | ')"; $script:fails++; return $null }; Say "INFO snapshot $tag tables=$($m.Count) rows: $((@($m.Keys | Sort-Object | Where-Object { $m[$_] -notlike '0|*' } | ForEach-Object { $_+'='+($m[$_] -split '\|')[0] }) -join ' '))"; return $m }catch{ Say "FAIL snapshot $tag failed: $($_.Exception.Message)"; $script:fails++; return $null } }
function CompareSnap($a,$b,$tag){ if($null -eq $a -or $null -eq $b){ Say "FAIL $tag snapshot comparison impossible (a snapshot is missing)"; $script:fails++; return }; $d=@(SnapDiff $a $b); Check ($d.Count -eq 0) "$tag no database table changed (row counts and content hashes of every table equal; users counted only)$(if($d.Count){ ': changed=' + ($d -join ',') })"; if($d.Count){ foreach($k in $d){ Say "INFO $tag changed table $k before=[$($a[$k])] after=[$($b[$k])]" } } }
function ByName($name,$ctl){ $c=New-Object System.Windows.Automation.AndCondition((New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,$name)),(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,$ctl))); return @($main.FindAll($TS::Descendants,$c)) }
function PressByName($name,$tag){ if(-not (Guard $tag)){ return $false }; $b=ByName $name ([System.Windows.Automation.ControlType]::Button); if($b.Count -ne 1){ Say "FAIL $tag button '$name' found $($b.Count) times (need exactly 1)"; $script:fails++; Halt "$tag button"; return $false }
  try{ $b[0].GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Say "STEP $tag pressed '$name'"; return $true }catch{ Say "FAIL $tag Invoke failed on '$name': $($_.Exception.Message) patterns=$(Patterns $b[0])"; $script:fails++; Halt "$tag invoke"; return $false } }
function ValueOf($id){ $e=Pick $id 3; if(-not $e){ return $null }; try{ return $e.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{ return $e.Current.Name } }
$StkTables=@('audit','batches','movements','outbox','stocktake_count_events','stocktake_lines','stocktakes')
function Skip($what,$why){ Say "NOTEXECUTED $what ($why)" }
function Excl($what,$why){ Say "EXCLUDED-SCOPE $what ($why)" }
function Gate($ok,$msg){ Check $ok $msg; if(-not $ok){ Halt "gate failed: $msg" }; return $ok }
Add-Type -Namespace M -Name K -MemberDefinition '[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern void keybd_event(byte vk,byte scan,uint flags,System.UIntPtr extra);'
# Source: StocktakeWindow is created with Owner=this (MainWindow.Next.cs Stocktake_Click) and the review dialog with Owner=this window. WPF owned windows are not guaranteed to be direct children of the desktop in UIA, so search the process top-level windows AND every Window element beneath them; match by exact title, or (for the stocktake window) structurally by containing the StocktakeBatches grid.
function AllWinsDeep(){ $o=@(); $seen=@{}; foreach($w in @(TopWins $p.Id)){ $k=''; try{ $k=[string]$w.Current.NativeWindowHandle }catch{}; if(-not $seen.ContainsKey($k)){ $seen[$k]=1; $o+=$w }
    try{ foreach($x in @($w.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Window))))){ $k2=''; try{ $k2=[string]$x.Current.NativeWindowHandle }catch{}; if($k2 -eq '' -or -not $seen.ContainsKey($k2)){ if($k2 -ne ''){ $seen[$k2]=1 }; $o+=$x } } }catch{} }; return $o }
function WinByTitle($title,$sec){ $end=(Get-Date).AddSeconds($sec); do{ foreach($w in @(AllWinsDeep)){ try{ if($w.Current.ClassName -eq '#32770'){ continue }; if([string]$w.Current.Name -ceq $title){ return $w }
        if($title -ceq $script:WinTitle){ if(ById $w 'StocktakeBatches' 0){ if(-not [object]::ReferenceEquals($w,$main) -and [string]$w.Current.Name -cne [string]$script:main.Current.Name){ return $w } } } }catch{} }; Start-Sleep -Milliseconds 300 }while((Get-Date) -lt $end); return $null }
function WinList($tag){ $n=0; foreach($w in @(AllWinsDeep)){ $n++; try{ $r=$w.Current.BoundingRectangle; Say "DIAG $tag window#$n class=[$($w.Current.ClassName)] name=[$($w.Current.Name)] hwnd=$($w.Current.NativeWindowHandle) x=$((SafeI $r.X)) y=$((SafeI $r.Y)) w=$((SafeI $r.Width)) h=$((SafeI $r.Height)) offscreen=$($w.Current.IsOffscreen)" }catch{ Say "DIAG $tag window#$n unreadable" } }
  $c=0; foreach($w in @($AE::RootElement.FindAll($TS::Children,[System.Windows.Automation.Condition]::TrueCondition))){ $c++; if($c -le 30){ try{ Say "DIAG $tag desktop pid=$($w.Current.ProcessId) class=[$($w.Current.ClassName)] name=[$($w.Current.Name)]" }catch{} } } }
# mandatory on every failure that involves a window: full-screen shot, window list, UIA dump of every window of the process, any message-box statics
function FailDiag($tag){ try{ Shot "FAILDIAG-$tag" }catch{}; try{ WinList $tag }catch{}; try{ $i=0; foreach($w in @(AllWinsDeep)){ $i++; Dump $w "FAILDIAG-$tag-win$i" } }catch{}; try{ foreach($w in @(AllWinsDeep)){ if($w.Current.ClassName -eq '#32770'){ Say "DIAG $tag message box [$($w.Current.Name)] texts: $((@(WinBoxStatics $w)) -join ' | ')" } } }catch{} }
# Main, 3:36 PM: a sign-in that cannot find the login ids has to say what is actually on screen. The l434 sweep spent two minutes on
# five "login ids not found" lines with no picture and no window dump, so nobody could tell whether the harness was typing into a screen
# that had moved or the app had failed. This probe names the app's top-level windows, reads any dialog with its title and body, prints what
# the login screen's own fields contain (the password as a length only, never a value), and says by name when the cached main window element
# has gone stale, because every id lookup in this driver goes through it.
function LoginProbe($tag,$full){
  try{ $ws=@(TopWins $p.Id); $names=@(); foreach($w in $ws){ try{ $names+="[$($w.Current.Name)|$($w.Current.ClassName)]" }catch{ $names+='[unreadable]' } }
    Say "DIAG $tag windows: $(@($ws).Count) top-level window(s) of the app: $($names -join ' ')" }catch{ Say "DIAG $tag windows: enumeration failed: $($_.Exception.Message)" }
  # l435 (Main, 4:06 PM): zero windows has two very different causes, a window that went away under a live process and a process that is gone.
  # The l434 sweep could not tell them apart, so the probe prints the process itself: whether one exists at all, whether it has exited and with
  # what code, whether it answers, and what window handle Windows still associates with it.
  try{ $pp=@(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like 'OneForAllGood*' })
    if($pp.Count -eq 0){ Say "DIAG $tag process: NO OneForAllGood process is running at all, so the app is gone rather than a window that moved" }
    else { foreach($x in $pp){ $pst='alive'; $phw=0; $ptt=''; $prs='?'; $pth=0; $pcpu=0; $pws=0
        try{ if($x.HasExited){ $pst='EXITED exit=' + $x.ExitCode } }catch{ $pst='exit state unreadable: ' + $_.Exception.Message }
        try{ $phw=$x.MainWindowHandle; $ptt=[string]$x.MainWindowTitle }catch{}
        try{ $prs=[string]$x.Responding }catch{}
        try{ $pth=$x.Threads.Count }catch{}
        try{ $pcpu=[int]$x.CPU; $pws=[int]($x.WorkingSet64/1MB) }catch{}
        Say "DIAG $tag process: pid=$($x.Id) $pst responding=$prs hwnd=$phw title=[$ptt] cpuSec=$pcpu threads=$pth ws=${pws}MB" } } }catch{ Say "INFO $tag process read failed: $($_.Exception.Message)" }
  $md=FindModal
  if($md){ try{ Say "DIAG $tag dialog open: title=[$($md.Current.Name)] text=[$((@(WinBoxStatics $md)) -join ' / ')]" }catch{ Say "DIAG $tag dialog open and unreadable: $($_.Exception.Message)" } }
  else { Say "DIAG $tag no #32770 dialog is open" }
  $seen=0
  foreach($id in 'LoginUsername','LoginPassword','LoginButton'){
    $e=ById $main $id 2
    if(-not $e){ Say "DIAG $tag field $id is NOT in the main window tree"; continue }
    $seen++
    try{
      $r=$e.Current.BoundingRectangle; $v=''
      try{ $v=[string]$e.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{}
      if($id -eq 'LoginPassword'){ $shown="value_length=$($v.Length)" } else { $shown="value=[$v]" }
      Say ("DIAG {0} field {1}: x={2} y={3} w={4} h={5} offscreen={6} enabled={7} {8}" -f $tag,$id,(SafeI $r.X),(SafeI $r.Y),(SafeI $r.Width),(SafeI $r.Height),$e.Current.IsOffscreen,$e.Current.IsEnabled,$shown) }
    catch{ Say "DIAG $tag field $id was found and then could not be read: $($_.Exception.Message)" } }
  Say "DIAG $tag login screen: $seen of 3 ids present (LoginUsername, LoginPassword, LoginButton)"
  try{ $mr=$main.Current.BoundingRectangle; Say "DIAG $tag cached main window readable: name=[$($main.Current.Name)] rect=$((SafeI $mr.X)),$((SafeI $mr.Y)) $((SafeI $mr.Width))x$((SafeI $mr.Height))" }
  catch{ Say "DIAG $tag cached main window element is STALE (reading it threw), so every id lookup through it is blind: $($_.Exception.Message)" }
  # l435 (Main, 4:06 PM): when the login ids are not there, the app's own two logs are read at that instant, not only at the end of the run, so the
  # crash or the lock reason is printed next to the state it explains.
  if($seen -lt 3){ try{ DumpCrashLog "$tag" }catch{ Say "INFO $tag crash log read failed: $($_.Exception.Message)" }; try{ DumpLockLog "$tag" }catch{ Say "INFO $tag lock log read failed: $($_.Exception.Message)" } }
  if($full){ try{ FailDiag "$tag-login" }catch{ Say "INFO $tag FailDiag failed: $($_.Exception.Message)" } }
  return $seen }
# how many of the three login ids are in the main window right now, waiting up to $sec for all three
function WaitLoginScreen($sec){ $end=(Get-Date).AddSeconds($sec); $n=0
  do{ $n=0; foreach($id in 'LoginUsername','LoginPassword','LoginButton'){ if(ById $main $id 0){ $n++ } }
      if($n -ge 3){ return $n }; Start-Sleep -Milliseconds 400 }while((Get-Date) -lt $end)
  return $n }
function WinBoxStatics($w){ $o=@(); try{
    # l431 (Main, 1:25 PM and 1:45 PM): a system MessageBox body is not a Text control - the controls line of every run read Pane:65535 with the body in its name - so a
    # Text-only read was blind to every MessageBox body in every run of every build. Both control types are read now, Text first, and every value is carried as a string.
    foreach($ct in @([System.Windows.Automation.ControlType]::Text,[System.Windows.Automation.ControlType]::Pane)){
      $cond=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,$ct)
      foreach($t in @($w.FindAll($TS::Descendants,$cond))){ $n=[string]$t.Current.Name; if($n.Length -gt 0){ $o+=[string]$n } } } }catch{}
  return $o }
function GridCount($root,$id){ $g=ById $root $id 5; if(-not $g){ return -1 }; $rc=-1; try{ $rc=[int]$g.GetCurrentPattern([System.Windows.Automation.GridPattern]::Pattern).Current.RowCount }catch{}; $real=@(RowsIn $root $id).Count; if($rc -ge 0){ return $rc } else { return $real } }
function WinGone($title,$sec){ $end=(Get-Date).AddSeconds($sec); do{ if(-not (WinByTitle $title 0)){ return $true }; Start-Sleep -Milliseconds 300 }while((Get-Date) -lt $end); return $false }
function NormTxt($t){ $x=[regex]::Replace([string]$t,'[\u200E\u200F\u202A-\u202E\u2066-\u2069]',''); $x=(Latin $x).Replace([string][char]0x2212,'-').Trim(); return $x }
# l446 (Main, 10:00 PM): same trap as Rows above, and this is the one the credit step walked into: no grid in the tree,
# $null back, @($null) counted as one row, and the check reported a row whose cells were empty instead of a grid that was absent.
function RowsIn($root,$gridId){ $g=ById $root $gridId 8; if(-not $g){ return @() }; return @($g.FindAll($TS::Children,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem)))) }
function RowCells($row){ return @(CellNames $row | ForEach-Object { NormTxt $_ }) }
# l443 (Main, 7:52 PM): a row that exists with zero cells read is a fault in this reader, not a fact about the app, so
# the reader has to show what it actually saw before anything is concluded from the empty list. This prints the row's
# own name and id, then every child it has with its control type and name, and a count of everything under it by
# control type, so an empty cell list can be read against the tree that produced it.
function RowRawDump($row){
  if($null -eq $row){ return 'the row is null' }
  $own=''; $aid=''
  try{ $own=[string]$row.Current.Name }catch{}
  try{ $aid=[string]$row.Current.AutomationId }catch{}
  $kids=@(); $kidWhy=''
  try{ $kids=@($row.FindAll([System.Windows.Automation.TreeScope]::Children,[System.Windows.Automation.Condition]::TrueCondition)) }catch{ $kidWhy=$_.Exception.Message }
  $parts=@()
  foreach($k in $kids){
    $t=''; $n=''; $i=''
    try{ $t=[string]$k.Current.ControlType.ProgrammaticName }catch{}
    try{ $n=[string]$k.Current.Name }catch{}
    try{ $i=[string]$k.Current.AutomationId }catch{}
    $parts += ('{0}|{1}|{2}' -f $t,$n,$i)
  }
  $desc=''
  try{
    $all=@($row.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition))
    $byType=@()
    foreach($g in @($all | Group-Object { try{ [string]$_.Current.ControlType.ProgrammaticName }catch{ 'unknown' } })){ $byType += ('{0}={1}' -f $g.Name,$g.Count) }
    $desc=('descendants {0} [{1}]' -f $all.Count, ($byType -join ' '))
  }catch{ $desc='descendants could not be read' }
  return ('row name=[{0}] id=[{1}] children={2}{3} [{4}] {5}' -f $own,$aid,$kids.Count,$(if($kidWhy){" could not be read: $kidWhy"}else{''}),($parts -join ' ; '),$desc)
}
# identity of a batch row = its barcode cell AND its lot cell (exact cell texts, column-order independent)
function RowIs($cells,$bc,$lot){ return (@($cells) -ccontains $bc -and @($cells) -ccontains $lot) }
function FindRow($root,$gridId,$lot,$bc){ $m=@(); foreach($r in @(RowsIn $root $gridId)){ $c=@(RowCells $r); if(@($c) -ccontains $lot -and ($bc -eq '' -or @($c) -ccontains $bc)){ $m+=$r } }; if($m.Count -eq 1){ return $m[0] }; return $null }
function IsSel($row){ try{ return [bool]$row.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Current.IsSelected }catch{ return $null } }
function NormDigits($t){ $sb=New-Object System.Text.StringBuilder; foreach($ch in $t.ToCharArray()){ $n=[int]$ch; if($n -ge 1632 -and $n -le 1641){ [void]$sb.Append([char](48+$n-1632)) } elseif($n -eq 1643 -or $n -eq 1644){ [void]$sb.Append('.') } else { [void]$sb.Append($ch) } }; return $sb.ToString() }
function StockRowByCode($code){
  # l259: the sale-page stock list at 125% hides the barcode column (it moves to the details line), and the table can sit below the fold. Scroll it to the top of the view, wait up to 8 s for rows, look for the code in the visible cells; if absent, select the row in the app by its full values (hidden columns included) and return a stand-in row whose Select does nothing because the row is already selected. Logged.
  [void](StateCmd 'gridtop' 'StockGrid'); Start-Sleep -Milliseconds 700
  for($t=0;$t -lt 8;$t++){ $sr=@(RowsIn $main 'StockGrid'); if($sr.Count -gt 0){ foreach($r in $sr){ if(@(RowCells $r) -ccontains $code){ return $r } }; break }; Start-Sleep 1 }
  $res=StateCmd 'selectrow' ("StockGrid={0}" -f $code); Say "DIAG stock lookup [$code]: not among the visible cells ($(@(RowsIn $main 'StockGrid').Count) rows read); in-app select result [$res]"
  if($res -like '*=selected'){ $o=New-Object PSObject; $o | Add-Member NoteProperty InApp $true; $o | Add-Member ScriptMethod GetCurrentPattern { param($pt) $p=New-Object PSObject; $p | Add-Member ScriptMethod Select { }; return $p }; return $o }
  return $null }
function GridDump($root,$gridId,$tag){ $o=@(); foreach($r in @(RowsIn $root $gridId)){ $o+=('['+((RowCells $r) -join ' | ')+'] sel='+(IsSel $r)) }; Say "GRID $tag $gridId rows=$($o.Count): $($o -join ' ;; ')" }
function Sanitize($tag){ # stray runner dialogs and Task View must not steal focus or keys (v15 evidence)
  try{ $c=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Window); foreach($w in @($AE::RootElement.FindAll($TS::Children,$c))){ $n=[string]$w.Current.Name; if([int]$w.Current.ProcessId -ne [int]$p.Id -and ($n -eq 'System Properties' -or $n -eq 'Task View')){ $spn=""; try{ $spn=(Get-Process -Id ([int]$w.Current.ProcessId) -ErrorAction Stop).ProcessName }catch{}; Say "DIAG Sanitize $tag stray window [$n] class=[$($w.Current.ClassName)] pid=$($w.Current.ProcessId) process=[$spn] (l334 diag: which process owns it)"; if($n -eq 'System Properties'){ try{ $bc=New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,'OK'); $ok=$w.FindFirst($TS::Descendants,$bc); if($ok){ $ok.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Say "DIAG Sanitize $tag clicked OK" } }catch{ Say "DIAG Sanitize $tag OK failed: $($_.Exception.Message)" } } else { [System.Windows.Forms.SendKeys]::SendWait('{ESC}'); Say "DIAG Sanitize $tag sent Escape for Task View" } } } }catch{ Say "DIAG Sanitize $tag error: $($_.Exception.Message)" }
  try{ [void](BringFg) }catch{} }
function ClickRow($row,$ctrl){ try{ $si=$row.GetCurrentPattern([System.Windows.Automation.ScrollItemPattern]::Pattern); $si.ScrollIntoView(); Start-Sleep -Milliseconds 300 }catch{}; $b=$row.Current.BoundingRectangle; if($b.IsEmpty -or $b.Width -lt 5 -or $b.Height -lt 5){ return $false }; $x=(SafeI ($b.X+$b.Width/2)); $y=(SafeI ($b.Y+$b.Height/2)); $vs=[System.Windows.Forms.SystemInformation]::VirtualScreen; if($y -ge ($vs.Bottom-60) -or $y -lt $vs.Top -or $x -lt $vs.Left -or $x -ge $vs.Right){ Say "DIAG ClickRow refused: point $x,$y is outside the safe screen area (taskbar or off screen)"; return $false }; [void][M.U]::SetCursorPos($x,$y); Start-Sleep -Milliseconds 250
  if($ctrl){ [M.K]::keybd_event(0x11,0,0,[UIntPtr]::Zero) }; [M.U]::mouse_event(2,0,0,0,[UIntPtr]::Zero); [M.U]::mouse_event(4,0,0,0,[UIntPtr]::Zero); if($ctrl){ [M.K]::keybd_event(0x11,0,2,[UIntPtr]::Zero) }; Start-Sleep -Milliseconds 400; Neutral; return $true }
# Select exactly the wanted (barcode,lot) rows of a multi-select grid; verify by IsSelected readback that the selected set equals the wanted set. Pattern route first; if it throws or the readback differs, observed-row-bounds ctrl-click route; verify again.
function SelectExact($root,$gridId,$want,$tag){
  $all=@(RowsIn $root $gridId); $wantCells=@(); $ok=$true
  $first=$true; foreach($w in $want){ $r=FindRow $root $gridId $w[1] $w[0]; if(-not $r){ Say "FAIL $tag row $($w[0])/$($w[1]) not found exactly once"; return $false }
    try{ $sp=$r.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern); if($first){ $sp.Select() } else { $sp.AddToSelection() }; $first=$false }catch{ Say "INFO $tag pattern select failed for $($w[1]): $($_.Exception.Message)"; $ok=$false } }
  Start-Sleep -Milliseconds 500
  $v=SelVerdict $root $gridId $want; Say "INFO $tag pattern route: ok=$ok readback_ok=$($v.ok) selected=[$($v.sel -join ',')] wrong=[$($v.wrong -join ',')]"
  if($v.ok){ return $true }
  Say "INFO $tag falling back to ctrl-click at the CURRENT observed row bounds (identity re-read for every row)"
  $first=$true; foreach($w in $want){ $r=FindRow $root $gridId $w[1] $w[0]; if(-not $r){ Say "FAIL $tag fallback: row $($w[1]) vanished"; return $false }; if(-not (ClickRow $r (-not $first))){ Say "FAIL $tag fallback: row $($w[1]) has no usable bounds"; return $false }; $first=$false }
  $v=SelVerdict $root $gridId $want; Say "INFO $tag fallback readback_ok=$($v.ok) selected=[$($v.sel -join ',')] wrong=[$($v.wrong -join ',')]"; return $v.ok }
function SelVerdict($root,$gridId,$want){ $sel=@(); $wrong=@(); $wl=@($want | ForEach-Object { $_[1] })
  foreach($r in @(RowsIn $root $gridId)){ $c=@(RowCells $r); $lot=''; foreach($l in $script:StkLots){ if(@($c) -ccontains $l){ $lot=$l } }; $s=IsSel $r; if($s -eq $true){ $sel+=$lot; if($wl -cnotcontains $lot){ $wrong+=$lot } } elseif($wl -ccontains $lot){ $wrong+="unselected:$lot" } }
  return @{ ok=($wrong.Count -eq 0 -and $sel.Count -eq $wl.Count); sel=$sel; wrong=$wrong } }
# single line/run selection by lot (pattern, then bounds click), verified: that row selected and no other
function SelectOne($root,$gridId,$lot,$tag){ $r=FindRow $root $gridId $lot ''; if(-not $r){ Say "FAIL $tag line $lot not found exactly once"; return $false }
  try{ $r.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ Say "INFO $tag pattern select failed: $($_.Exception.Message)" }; Start-Sleep -Milliseconds 500
  $v=SelVerdict $root $gridId @(,@('',$lot)); if($v.ok){ return $true }
  Say "INFO $tag fallback click at current bounds"; $r=FindRow $root $gridId $lot ''; if($r -and (ClickRow $r $false)){ $v=SelVerdict $root $gridId @(,@('',$lot)); return $v.ok }; return $false }
function SetBox($root,$id,$val,$tag){ $e=ById $root $id 5; if(-not $e){ Say "FAIL $tag box $id not found"; return $false }
  try{ $e.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue([string]$val); Start-Sleep -Milliseconds 300; $b=$e.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value; if($b -ceq [string]$val){ return $true }; Say "FAIL $tag box $id read back [$b], wanted [$val]"; return $false }catch{ Say "FAIL $tag box $id set failed: $($_.Exception.Message)"; return $false } }
function PressIn2($root,$name,$tag){ if(-not (Guard $tag)){ return $false }
  $c=New-Object System.Windows.Automation.AndCondition((New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,$name)),(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)))
  $b=@($root.FindAll($TS::Descendants,$c)); if($b.Count -ne 1){ Say "FAIL $tag button '$name' found $($b.Count) times (need exactly 1)"; $script:fails++; Halt "$tag button"; return $false }
  if(-not $b[0].Current.IsEnabled){ Say "FAIL $tag button '$name' is disabled"; $script:fails++; Halt "$tag button disabled"; return $false }
  try{ $b[0].GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Say "STEP $tag pressed '$name'"; Start-Sleep -Milliseconds 1200; return $true }catch{ Say "FAIL $tag Invoke failed on '$name': $($_.Exception.Message)"; $script:fails++; Halt "$tag invoke"; return $false } }
# the single status TextBlock of the window: exactly one Text whose name starts with one of the known prefixes
function MsgText($root){ $pfx=@('بدأت مسودة فقط','حُفظ العدّ','اعتمد الجرد','لم يكتمل الإجراء'); $m=@(); foreach($t in @($root.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Text))))){ $n=[string]$t.Current.Name; foreach($x in $pfx){ if($n.StartsWith($x)){ $m+=$n } } }
  if($m.Count -ne 1){ Say "INFO MsgText: $($m.Count) status texts matched"; return $null }; return $m[0] }
function Reveal($root,$id,$tag){ $e=ById $root $id 4; if(-not $e){ Say "INFO $tag reveal: $id not found"; return }
  $rw=$root.Current.BoundingRectangle; function Frac($x){ $r=$x.Current.BoundingRectangle; if($r.Height -le 0){ return 0.0 }; return [math]::Max(0,[math]::Min($r.Bottom,$rw.Bottom)-[math]::Max($r.Top,$rw.Top))/$r.Height }
  $f=Frac $e; $walker=[System.Windows.Automation.TreeWalker]::ControlViewWalker; $a=$walker.GetParent($e); $n=0
  while($a -and $n -lt 25 -and $f -lt 0.97){ $n++; try{ $sp=$a.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern); if($sp.Current.VerticallyScrollable){ for($i=0;$i -lt 12 -and $f -lt 0.97;$i++){ $below=($e.Current.BoundingRectangle.Bottom -gt $rw.Bottom); $sp.Scroll([System.Windows.Automation.ScrollAmount]::NoAmount,$(if($below){[System.Windows.Automation.ScrollAmount]::SmallIncrement}else{[System.Windows.Automation.ScrollAmount]::SmallDecrement})); Start-Sleep -Milliseconds 250; $f=Frac $e } } }catch{}; $a=$walker.GetParent($a) }
  Say "INFO $tag reveal $id visible_fraction_by_UIA=$([math]::Round($f,2)) (UIA bounds only, not pixel proof; inspect the screenshot)" }
function ShotAt($root,$id,$name){ try{ [void](BringFg) }catch{}; Reveal $root $id $name; Shot $name }
function Maximize($w,$tag){ try{ $w.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).SetWindowVisualState([System.Windows.Automation.WindowVisualState]::Maximized); Start-Sleep -Milliseconds 800; Say "INFO $tag window maximized"; $r=$w.Current.BoundingRectangle; Say "BOUNDS $tag x=$((SafeI $r.X)) y=$((SafeI $r.Y)) w=$((SafeI $r.Width)) h=$((SafeI $r.Height))" }catch{ Say "INFO $tag maximize unavailable: $($_.Exception.Message)" } }
function ProbeText(){ try{ return (& $ProbeExe 2>&1 | Out-String) }catch{ return '' } }
function WorkArea(){ return [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea }
function InsideRect($r,$o,$tol){ return ($r.Width -gt 0 -and $r.Height -gt 0 -and $r.Left -ge $o.Left-$tol -and $r.Top -ge $o.Top-$tol -and $r.Right -le $o.Right+$tol -and $r.Bottom -le $o.Bottom+$tol) }
# window inside the work area (initial, un-maximized state is what a user gets); logs the numbers, raises a FAIL when any edge is outside (tolerance 10 px for the invisible resize border)
function LayoutProof($w,$tag,$buttons){ $wa=WorkArea; $r=$w.Current.BoundingRectangle
  Say ("BOUNDS $tag window x=$((SafeI $r.X)) y=$((SafeI $r.Y)) w=$((SafeI $r.Width)) h=$((SafeI $r.Height)) right=$((SafeI $r.Right)) bottom=$((SafeI $r.Bottom)); workarea x=$($wa.X) y=$($wa.Y) w=$($wa.Width) h=$($wa.Height) right=$($wa.Right) bottom=$($wa.Bottom)")
  $ok=(InsideRect $r $wa 10); Check $ok "$tag window lies inside the work area by UIA bounds (initial state, not maximized by the driver)"
  foreach($bn in @($buttons)){ $b=@(ByNameIn $w $bn); if($b.Count -ne 1){ Check $false "$tag button '$bn' found exactly once (actual $($b.Count))"; continue }; $br=$b[0].Current.BoundingRectangle; Say ("BOUNDS $tag button [$bn] x=$((SafeI $br.X)) y=$((SafeI $br.Y)) w=$((SafeI $br.Width)) h=$((SafeI $br.Height)) offscreen=$($b[0].Current.IsOffscreen)"); Check ((InsideRect $br $wa 2) -and (InsideRect $br $r 2) -and -not $b[0].Current.IsOffscreen) "$tag button '$bn' is inside the window and the work area by UIA bounds" }
  return $ok }
function ByNameIn($root,$name){ $c=New-Object System.Windows.Automation.AndCondition((New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,$name)),(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button))); return @($root.FindAll($TS::Descendants,$c)) }
function ValueIn($root,$id){ $e=ById $root $id 3; if(-not $e){ return $null }; try{ return [string]$e.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{ return (NormTxt $e.Current.Name) } }
function GridHeads($g){ return @($g.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::HeaderItem)))) }
function SnapGate($a,$b,$allowed,$tag){ if($null -eq $a -or $null -eq $b){ [void](Gate $false "$tag snapshot pair complete"); return }; $d=@(SnapDiff $a $b | Sort-Object); $e=@($allowed | Sort-Object); $same=((($d -join ',') -ceq ($e -join ','))); foreach($k in $d){ Say "INFO $tag changed table $k" }; [void](Gate $same "$tag whole-database diff is exactly [$($e -join ',')] (actual [$($d -join ',')])") }
# ======== stock-rate drill (synthetic TRIAL data only) ========
function AllWins(){ $o=@(); foreach($w in @(TopWins $p.Id)){ $o+=$w; try{ $o+=@($w.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Window)))) }catch{} }; return $o }
function WaitOpenDialog($sec,$tag,$titles){ $end=(Get-Date).AddSeconds($sec); $ro=RealOps; $found=@()
  do{ Start-Sleep -Milliseconds 500; $found=@(); foreach($w in @(AllWins)){ try{ if(@($titles) -ccontains [string]$w.Current.Name -and [string]$w.Current.ClassName -eq '#32770'){ $h=[int64]$w.Current.NativeWindowHandle; if($h -ne 0 -and [uint32](& $ro.Pid $h) -eq [uint32]$p.Id -and @(ResolveNameEdit @(& $ro.Kids $h)).Count -eq 1){ $found+=$w } } }catch{} } }while($found.Count -eq 0 -and (Get-Date) -lt $end)
  if($found.Count -ne 1){ Say "INFO $tag file dialogs found process-wide: $($found.Count)"; FailDiag "$tag-nodialog" }
  return $found }
function SaveViaWin32($dlg,$path,$ops,$btn){
  $h=$dlg.Hwnd
  $cls=[string](@($ops.Cls.Invoke($h))[0]); if($cls -ne '#32770'){ return @{ ok=$false; why="Save As window class is '$cls', not #32770" } }
  if([uint32](@($ops.Pid.Invoke($h))[0]) -ne [uint32]$ops.AppPid){ return @{ ok=$false; why='Save As window belongs to another process' } }
  $kids=@($ops.Kids.Invoke($h))
  $ed=@(ResolveNameEdit $kids); $sv=@($kids | Where-Object { $_.Id -eq 1 -and $_.Cls -eq 'Button' -and (($_.Txt -replace '&','') -eq $btn) })
  if($ed.Count -ne 1){ return @{ ok=$false; why="file name Edit candidates: $($ed.Count) (need exactly 1); descendants=$(@($kids).Count)" } }
  if($sv.Count -ne 1){ return @{ ok=$false; why="child windows with ctrl id 1 class Button text $btn`: $($sv.Count) (need exactly 1)" } }
  [void]$ops.SetText.Invoke($ed[0].H,$path)
  $back=[string](@($ops.Txt.Invoke($ed[0].H))[0]); if($back -ne $path){ return @{ ok=$false; why="file name box read back '$back', not the requested path"; typed=$false } }
  [void]$ops.Click.Invoke($sv[0].H)
  return @{ ok=$true; why=''; typed=$true } }
# Source: MainWindow.xaml: StockRateButton (x:Name, so AutomationId) sits in the collapsed InvMoreExpander; collapsed content is absent from UIA, so expand first (same lesson as the stocktake run 45734349877).
function ExpandMore2($tag){ $x=ById $main 'InvMoreExpander' 4
  # l227b: the expander sits in the side panel, which is Collapsed (absent from UIA) until its toggle is pressed; l227 dpi125 did not find it. Open the panel once when it is closed, then look again.
  if(-not $x){ try{ $pn=ById $main 'ProductName' 1; if(-not $pn){ $tg=ById $main 'InvPanelToggleButton' 3; if($tg){ $tg.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 1200; Say "INFO $tag InvPanelToggleButton pressed: the side panel was closed" } else { Say "INFO $tag InvPanelToggleButton not found" } } else { Say "INFO $tag side panel already open (ProductName found) but the expander was not" }; $x=ById $main 'InvMoreExpander' 6 }catch{ Say "INFO $tag side panel open failed: $($_.Exception.Message)" } }
  # l232: last resort: the expander may sit below the fold of the side panel; scroll-search for it, then re-anchor on the Products tab once.
  if(-not $x){ try{ $x=ScrollSearch 'InvMoreExpander' 'ExpandMore2' }catch{}; if($x){ Say "INFO $tag InvMoreExpander found by scroll search" } }
  if(-not $x){ try{ ReanchorMain "ExpandMore2 $tag"; $x=ById $main 'InvMoreExpander' 3; if($x){ Say "INFO $tag InvMoreExpander found after re-anchor" } }catch{} }
  if(-not $x){ $x=StateShim 'InvMoreExpander'; if($x){ Say "INFO $tag InvMoreExpander used via in-app state (UI Automation did not find it)" } }
  if(-not $x){ Say "FAIL $tag InvMoreExpander not found"; $script:fails++; Halt "$tag expander"; return $false }
  try{ $ec=$x.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern); $st=[string]$ec.Current.ExpandCollapseState; Say "INFO $tag expander state before: $st"; if($st -ne 'Expanded'){ $ec.Expand(); Start-Sleep -Milliseconds 800 }; $st=[string]$ec.Current.ExpandCollapseState; Say "INFO $tag expander state after: $st" }catch{ Say "FAIL $tag expander pattern failed: $($_.Exception.Message) patterns=$(Patterns $x)"; $script:fails++; Halt "$tag expander"; return $false }
  if($st -ne 'Expanded'){ Say "FAIL $tag expander not expanded ($st)"; $script:fails++; Halt "$tag expander"; return $false }; return $true }
function PressId($win,$id,$tag){ if(-not (Guard $tag)){ return $false }; $e=ById $win $id 5; if(-not $e){ $e=StateShim $id }; if(-not $e){ Say "FAIL $tag button $id not found"; $script:fails++; Halt "$tag button"; return $false }
  if(-not $e.Current.IsEnabled){ Say "FAIL $tag button $id disabled"; $script:fails++; Halt "$tag disabled"; return $false }
  try{ $e.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Say "STEP $tag pressed $id"; Start-Sleep -Milliseconds 1500; return $true }catch{ Say "FAIL $tag Invoke failed on $id`: $($_.Exception.Message)"; $script:fails++; Halt "$tag invoke"; return $false } }
function SelectCombo($win,$id,$pred,$tag){ $c=ById $win $id 5; if(-not $c){ Say "FAIL $tag combo $id not found"; return $false }
  try{ $ec=$c.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern); $ec.Expand(); Start-Sleep -Milliseconds 800
    $lc=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::ListItem)
    $items=@($c.FindAll($TS::Descendants,$lc)); if($items.Count -eq 0){ $pc=New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$p.Id); $items=@($AE::RootElement.FindAll($TS::Descendants,(New-Object System.Windows.Automation.AndCondition($lc,$pc)))) }
    $names=@($items | ForEach-Object { NormTxt $_.Current.Name }); Say "INFO $tag $id items: $($names -join ' | ')"
    $hit=@(); foreach($it in $items){ if(& $pred (NormTxt $it.Current.Name)){ $hit+=$it } }
    if($hit.Count -ne 1){ Say "FAIL $tag $id matching items: $($hit.Count) (need exactly 1)"; Shot "dlg-$tag-combo"; try{ $ec.Collapse() }catch{}; return $false }
    $hit[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); Start-Sleep -Milliseconds 700; try{ $ec.Collapse() }catch{}; Start-Sleep -Milliseconds 400
    $sel=@($c.GetCurrentPattern([System.Windows.Automation.SelectionPattern]::Pattern).Current.GetSelection()); $nm=''; if($sel.Count -eq 1){ $nm=NormTxt $sel[0].Current.Name }
    $ok=($sel.Count -eq 1 -and [bool](& $pred $nm)); Say "INFO $tag $id selection read back: [$nm] ok=$ok"; return $ok }catch{ Say "FAIL $tag combo $id failed: $($_.Exception.Message) patterns=$(Patterns $c)"; return $false } }
function ComboNow($win,$id){ $c=ById $win $id 5; if(-not $c){ return $null }; try{ $sel=@($c.GetCurrentPattern([System.Windows.Automation.SelectionPattern]::Pattern).Current.GetSelection()); if($sel.Count -eq 1){ return (NormTxt $sel[0].Current.Name) } }catch{}; return $null }

# ---- r112 import drill helpers ----
function NumEq($cell,$dec){ $x=NormTxt $cell; $d=[decimal]0; if([decimal]::TryParse($x,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$d)){ return ($d -eq [decimal]$dec) }; return $false }
function Rc($snap,$t){ if($null -eq $snap -or -not $snap.ContainsKey($t)){ return -1 }; return [int](($snap[$t] -split '\|')[0]) }
function Fx($n){ if([System.IO.Path]::IsPathRooted($n)){ return $n }; return (Join-Path $FixDir $n) }
function Btn($name,$tag){ $b=@(ByName $name ([System.Windows.Automation.ControlType]::Button)); if($b.Count -ne 1){ Say "FAIL $tag button '$name' found $($b.Count) times (need 1)"; $script:fails++; Halt "$tag button"; return $null }; return $b[0] }
function ValTxt($id){ $v=ValueIn $main $id; if($null -eq $v){ return '(missing)' }; return [string]$v }
function MapDump($tag){ $g=ById $main 'MappingGrid' 6; if(-not $g){ Say "FAIL $tag MappingGrid not found"; $script:fails++; return '' }; $o=@(); foreach($e in @($g.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){ $n=[string]$e.Current.Name; $v=''; try{ $v=[string]$e.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{}; if($n -and $n -notlike 'Pharmacy.*' -and $n -notlike 'System.*'){ $o+=$n }; if($v){ $o+=('value:'+$v) } }; $t=(@($o | Select-Object -Unique) -join ' | '); Say "MAPPING $tag : $t"; try{ ($o | Select-Object -Unique) | Set-Content -Path (Join-Path $OutDir ("mapping-$tag.txt")) -Encoding UTF8 }catch{}; return $t }
function ModalDismiss($tag){ $m=FindModal; if(-not $m){ return $null }; $script:curModal=$m; $txt=(@(WinBoxStatics $m) -join ' / '); Say "MODAL $tag title=[$($m.Current.Name)] text=[$txt]"; Shot "modal-$tag"; Dump $m "modal-$tag"
  # v4: dismiss only by a physical click on an identified OK button (UIA dump logged); no Enter/keyboard fallback. An unidentified dialog halts the run.
  $descs=ModalDescs $m; Say "INFO $tag dismiss controls: $((@($descs | ForEach-Object { $_.type.Replace('ControlType.','')+':'+$_.id+':'+$_.name }) -join ' ; '))"
  # l427 (Main, 12:05): a dialog with a yes and a no is not an unidentifiable dialog. l424 halted with "no identifiable single OK button" on the till's own
  # save-cash-sale confirmation, which carries نعم and لا and no OK. A single OK is still preferred and pressed first; a yes and a no pair is answered by pressing Yes,
  # and the line says which button it pressed and which it did not.
  $ok=XPickButton $descs 'ok'
  if($ok){ [void](PressDesc $ok $tag 'OK'); Start-Sleep -Milliseconds 500; Say "DISMISS $tag pressed [OK] id=[$($ok.id)] name=[$($ok.name)]"; return $txt }
  $yes=XPickButton $descs 'yes'; $no=XPickButton $descs 'no'
  if($yes -and $no){ [void](PressDesc $yes $tag 'Yes'); Start-Sleep -Milliseconds 500; Say "DISMISS $tag pressed [Yes] id=[$($yes.id)] name=[$($yes.name)] out of a yes-and-no pair, leaving [$($no.name)] unpressed"; return $txt }
  Say "FAIL $tag the dialog has neither a single OK nor a yes-and-no pair; nothing pressed (controls: $((@($descs | ForEach-Object { $_.type.Replace('ControlType.','')+':'+$_.id+':'+$_.name }) -join ' ; ')))"; $script:fails++; Halt "$tag dismiss"; return $txt }
function WaitModal($sec){ $end=(Get-Date).AddSeconds($sec); do{ $m=FindModal; if($m){ return $m }; Start-Sleep -Milliseconds 300 }while((Get-Date) -lt $end); return $null }
# v5c: find a mapping-grid row by its FIELD LABEL (never by count or position). Returns found, the row's chooser selection and the row's own text. The grid is virtualized: unrealized rows are simply absent.
function MapRow($tag,$labelPat){ $r=@{ found=$false; combo=''; status=''; why='' }; $g=ById $main 'MappingGrid' 6; if(-not $g){ $r.why='grid missing'; return $r }
  $cc=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::ComboBox); $tcn=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Text); $w=[System.Windows.Automation.TreeWalker]::ControlViewWalker
  foreach($e in @($g.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){ $n=[string]$e.Current.Name; if($n -notmatch $labelPat){ continue }
    $a=$e; for($k=0;$k -lt 6 -and $a;$k++){ $a=$w.GetParent($a); if(-not $a){ break }; $cb=@($a.FindAll($TS::Descendants,$cc)); if($cb.Count -gt 1){ $r.why='climbed past the row (more than one chooser)'; return $r }
      if($cb.Count -eq 1){ $c=$cb[0]; $t1=''; try{ $sel=@($c.GetCurrentPattern([System.Windows.Automation.SelectionPattern]::Pattern).Current.GetSelection()); if($sel.Count -ge 1){ $t1=[string]$sel[0].Current.Name } }catch{}
        if(-not $t1){ try{ $t1=[string]$c.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{} }
        $tx=@(); foreach($x in @($a.FindAll($TS::Descendants,$tcn))){ $nn=[string]$x.Current.Name; if($nn -and $nn -ne $n){ $tx+=$nn } }
        $r.found=$true; $r.combo=(NormTxt $t1); $r.status=(NormTxt (($tx | Select-Object -Unique) -join ' ')); $r.why="row label [$(NormTxt $n)]"; return $r } }
    $r.why="label [$(NormTxt $n)] found but no single-chooser row ancestor"; return $r }
  $r.why='label not realized in the grid'; return $r }
# v5c: bounded physical wheel over the grid: grid bounds non-empty and inside our main window, our window in the foreground, one logged notch. No keyboard.
function WheelGrid($tag,$notch){ $g=ById $main 'MappingGrid' 6; if(-not $g){ Say "INFO $tag wheel: grid missing"; return $false }
  try{ $gb=$g.Current.BoundingRectangle; $mb=$main.Current.BoundingRectangle }catch{ Say "INFO $tag wheel: bounds unreadable"; return $false }
  if($gb.IsEmpty -or $gb.Width -lt 50 -or $gb.Height -lt 50 -or $gb.Left -lt $mb.Left -or $gb.Right -gt ($mb.Right+2) -or $gb.Top -lt $mb.Top -or $gb.Top -gt $mb.Bottom){ Say "INFO $tag wheel: grid bounds not usable grid=($((SafeI $gb.X)),$((SafeI $gb.Y)),$((SafeI $gb.Width)),$((SafeI $gb.Height))) window=($((SafeI $mb.X)),$((SafeI $mb.Y)),$((SafeI $mb.Width)),$((SafeI $mb.Height))); nothing done"; return $false }
  if(-not (FgOurs)){ Say "INFO $tag wheel: app not foreground; nothing done"; return $false }
  $cx=(SafeI ($gb.X+$gb.Width/2)); $cy=(SafeI ([math]::Min($gb.Y+$gb.Height/2,$mb.Bottom-5))); $d=[BitConverter]::ToUInt32([BitConverter]::GetBytes([int](-120)),0)
  Say "INFO $tag wheel notch $notch at ($cx,$cy) over the mapping grid"; [void][M.U]::SetCursorPos($cx,$cy); Start-Sleep -Milliseconds 300; [M.U]::mouse_event(0x0800,0,0,$d,[UIntPtr]::Zero); Start-Sleep -Milliseconds 700; return $true }
function SheetIs($tag,$want){ $sn=ComboNow $main 'ExcelSheet'; $ok=($null -ne $sn -and $sn -ceq $want); Check $ok "$tag the import tab's selected sheet (ExcelSheet selection read back) is [$want] (actual [$sn])"; return $ok }
function OpenFile($name,$tag){ if(-not (Guard $tag)){ return $false }; $b=Btn 'اختيار ملف XLSX' $tag; if(-not $b){ return $false }
  try{ $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL $tag open button invoke failed: $($_.Exception.Message)"; $script:fails++; Halt "$tag open"; return $false }
  $dl=@(WaitOpenDialog 15 $tag @('Open','فتح')); if($dl.Count -ne 1){ Say "FAIL $tag Open dialogs: $($dl.Count)"; $script:fails++; Halt "$tag open dialog"; return $false }
  $h=[int64]$dl[0].Current.NativeWindowHandle; $fg=FgOurs; if(-not $fg){ try{ [void][M.W]::SetForegroundWindow([System.IntPtr]$h); Start-Sleep -Milliseconds 500 }catch{}; $fg=FgOurs }
  if(-not $fg){ Say "FAIL $tag app not foreground; nothing typed"; $script:fails++; Halt "$tag keyboard"; return $false }
  $path=Fx $name; [System.Windows.Forms.SendKeys]::SendWait('^a'); Start-Sleep -Milliseconds 300
  foreach($ch in $path.ToCharArray()){ if(-not (FgOurs)){ Say "FAIL $tag foreground lost while typing"; $script:fails++; Halt "$tag typing"; return $false }; [System.Windows.Forms.SendKeys]::SendWait((EscKey $ch)); Start-Sleep -Milliseconds 15 }
  Start-Sleep -Milliseconds 500; Shot "dlg-$tag-open-typed"; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep -Milliseconds 2500
  $lbl=NormTxt (TxtOf 'ExcelFileLabel'); $leaf=[System.IO.Path]::GetFileName($name); $ok=($lbl -ceq $leaf); Check $ok "$tag the file label shows the chosen file [$leaf] (actual [$lbl])"; if(-not $ok){ FailDiag "$tag-open"; Halt "$tag file not chosen" }; return $ok }
function SetMode($label,$tag){ $ok=SelectCombo $main 'ExcelMode' { param($n) $n -ceq (NormTxt $label) } "$tag-mode"; Check $ok "$tag mode set to [$label] and read back"; if(-not $ok){ Halt "$tag mode" }; return $ok }
function ReadMap($tag){ if(-not (Guard $tag)){ return $null }; if(-not (PressByName 'قراءة واقتراح الربط' "$tag-read")){ return $null }; Start-Sleep -Milliseconds 2500; $v=NormTxt (ValTxt 'ExcelValidation'); Say "INFO $tag validation box after read: [$($v -replace '\s+',' ')]"
  $mt=MapDump $tag; Reveal $main 'MappingGrid' $tag; Shot "$tag-mapping"; Reveal $main 'ExcelPreviewGrid' $tag; Shot "$tag-preview"; return $mt }
function SetConfirm($tag){ $c=ById $main 'ExcelConfirm' 5; if(-not $c){ Say "FAIL $tag ExcelConfirm not found"; $script:fails++; Halt "$tag confirm"; return $false }
  try{ $tp=$c.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern); if([string]$tp.Current.ToggleState -ne 'On'){ $tp.Toggle(); Start-Sleep -Milliseconds 500 }; $st=[string]$tp.Current.ToggleState; Check ($st -eq 'On') "$tag the review checkbox is on (state $st)"; return ($st -eq 'On') }catch{ Say "FAIL $tag confirm toggle failed: $($_.Exception.Message)"; $script:fails++; return $false } }
# Validate: returns @{ refused=bool; text=... }. A refusal is a modal error and/or a validation box starting with the refusal word.
function DoValidate($tag){ if(-not (PressByName 'تحقق دون حفظ' "$tag-validate")){ return @{ refused=$null; text='(not pressed)' } }; $m=WaitModal 6; $mt=$null; if($m){ $mt=ModalDismiss "$tag-validate" }; Start-Sleep -Milliseconds 800; $v=NormTxt (ValTxt 'ExcelValidation'); $ref=($null -ne $mt) -or ($v -like 'مرفوض*'); Say "INFO $tag validate: refused=$ref modal=[$mt] box=[$($v -replace '\s+',' ')]"; Reveal $main 'ExcelValidation' $tag; Shot "$tag-validate"; $script:Boxes["$tag|validate"]="$mt || $v"; return @{ refused=$ref; text=("$mt || $v") } }
# Commit (v3): the confirmation dialog is recognised by its title and its Yes/No buttons are chosen by name or id from a logged UIA dump; Yes is invoked on purpose (never Enter on a default button). An unexpected confirm is answered No and recorded as FAIL. A refusal dialog (no confirm title) is dismissed with its OK button.
function ModalDescs($m){ $o=@(); foreach($e in @($m.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){ $o+=@{ type=[string]$e.Current.ControlType.ProgrammaticName; id=[string]$e.Current.AutomationId; name=[string]$e.Current.Name; el=$e } }; return ,$o }
function PressDesc($d,$tag,$label){ $el=$d.el; $m=$script:curModal
  # l434 (Main, 2:52 PM): the handle the caller read the dialog's controls from is not always the handle this press gets. In the sweep the first press failed with
  # "no modal handle" while the next line read that same dialog in full and the press after it worked, so the dialog is re-found here when the stored handle is gone,
  # and the button is re-read by its own id when its element is gone. The log says which of the two was re-found instead of reporting a press that never happened.
  if(-not $m){ $m=FindModal; if($m){ $script:curModal=$m; Say "INFO $tag the modal handle was missing when [$label] was pressed; re-found the dialog title=[$([string]$m.Current.Name)] and pressed that" } }
  if($m -and -not $el){ try{ $re=@(ModalDescs $m | Where-Object { [string]$_.id -eq [string]$d.id })[0]; if($re){ $el=$re.el; Say "INFO $tag the button handle for [$label] was missing; re-read it from the dialog by id [$($d.id)]" } }catch{} }
  # v4: physical mouse click on the observed button bounds. Checks: modal exists and is our process's top-level #32770, button bounds non-empty and inside the modal bounds, modal is foreground (one SetForegroundWindow attempt, then re-check). No keyboard fallback.
  if(-not $m){ Say "FAIL $tag no modal handle for pressing [$label]"; $script:fails++; return $false }
  try{ $mb=$m.Current.BoundingRectangle; $bb=$el.Current.BoundingRectangle; $mh=[int64]$m.Current.NativeWindowHandle }catch{ Say "FAIL $tag could not read modal/button bounds for [$label]: $($_.Exception.Message)"; $script:fails++; return $false }
  Say "INFO $tag press-plan [$label] control type=$($d.type) id=[$($d.id)] name=[$($d.name)] buttonRect=($($bb.X),$($bb.Y),$($bb.Width),$($bb.Height)) modalRect=($($mb.X),$($mb.Y),$($mb.Width),$($mb.Height)) modalClass=[$($m.Current.ClassName)] modalHwnd=$mh"
  if($bb.IsEmpty -or $bb.Width -lt 20 -or $bb.Height -lt 10){ Say "FAIL $tag button bounds empty or too small; nothing clicked"; $script:fails++; return $false }
  $cx=(SafeI ($bb.X+$bb.Width/2)); $cy=(SafeI ($bb.Y+$bb.Height/2))
  if(-not (XPtInRect $cx $cy $mb.X $mb.Y $mb.Width $mb.Height)){ Say "FAIL $tag click point ($cx,$cy) is outside the modal bounds; nothing clicked"; $script:fails++; return $false }
  $fgh=[int64][M.W]::GetForegroundWindow(); if($fgh -ne $mh){ try{ [void][M.W]::SetForegroundWindow([System.IntPtr]$mh); Start-Sleep -Milliseconds 500 }catch{}; $fgh=[int64][M.W]::GetForegroundWindow() }
  Say "INFO $tag foreground window handle=$fgh modal handle=$mh ours=$(FgOurs)"
  if($fgh -ne $mh){ Say "FAIL $tag the modal is not the foreground window; nothing clicked"; $script:fails++; return $false }
  $cur=FindModal; if(-not $cur -or ([int64]$cur.Current.NativeWindowHandle) -ne $mh){ Say "FAIL $tag the modal changed before the click; nothing clicked"; $script:fails++; return $false }
  [void][M.U]::SetCursorPos($cx,$cy); Start-Sleep -Milliseconds 400; [M.U]::mouse_event(2,0,0,0,[UIntPtr]::Zero); Start-Sleep -Milliseconds 120; [M.U]::mouse_event(4,0,0,0,[UIntPtr]::Zero)
  Say "CONFIRM-CLICK $tag physical left click on [$label] at ($cx,$cy) inside modal hwnd=$mh (button id=[$($d.id)] name=[$($d.name)])"
  Start-Sleep -Milliseconds 1200; $after=FindModal; $gone=($null -eq $after -or ([int64]$after.Current.NativeWindowHandle) -ne $mh)
  Say "INFO $tag click outcome: modal $(if($gone){'closed'}else{'STILL OPEN'})"; if(-not $gone){ Say "FAIL $tag the modal is still open after the click on [$label]"; $script:fails++; return $false }
  return $true }
function DoCommit($tag,$expectConfirm){ if(-not (PressByName 'تأكيد وتطبيق بالكامل' "$tag-commit")){ return @{ refused=$null; confirmed=$false; text='(not pressed)' } }
  $m=WaitModal 10; $confirmed=$false; $txt=''; $ref=$false
  if($m){ $script:curModal=$m; $title=[string]$m.Current.Name; $txt=(@(WinBoxStatics $m) -join ' / '); Dump $m "modal-$tag"; $descs=ModalDescs $m; Say "INFO $tag modal title=[$title] controls: $((@($descs | ForEach-Object { $_.type.Replace('ControlType.','')+':'+$_.id+':'+$_.name }) -join ' ; '))"
    $yes=XPickButton $descs 'yes'; $no=XPickButton $descs 'no'
    if(XIsConfirmTitle $title){ Shot "modal-$tag-confirm"
      if(-not $yes -or -not $no){ Say "FAIL $tag the confirmation dialog has no identifiable single Yes and No button; nothing pressed (no Enter fallback)"; $script:fails++; Halt "$tag confirm buttons"; return @{ refused=$null; confirmed=$false; text='(confirm buttons unidentified)' } }
      if($expectConfirm){ if(PressDesc $yes $tag 'Yes'){ $confirmed=$true; Start-Sleep -Milliseconds 2500 } }
      else { Say "FAIL $tag the app asked for a confirmation although the import should have been refused before it; answering No"; $script:fails++; [void](PressDesc $no $tag 'No'); $ref=$true; Start-Sleep -Milliseconds 800 } }
    else { Say "INFO $tag the dialog is not the confirmation (title [$title]); dismissing it as a refusal"; $txt=ModalDismiss "$tag-commit-refusal"; $ref=$true } }
  Start-Sleep -Milliseconds 800; $v=NormTxt (ValTxt 'ExcelValidation'); if($v -like 'مرفوض*'){ $ref=$true }
  Say "INFO $tag commit: refused=$ref confirmed=$confirmed modal=[$txt] box=[$($v -replace '\s+',' ')]"; Reveal $main 'ExcelValidation' $tag; Shot "$tag-after-commit"; $script:Boxes["$tag|commit"]="$txt || $v"; return @{ refused=$ref; confirmed=$confirmed; text="$txt || $v" } }
# Mapping choosers (v3): the selected source column of each mapping row, read from the ComboBox elements (selection, value, or inner text), logged and written to a file.
function MapCombos($tag){ $g=ById $main 'MappingGrid' 6; $res=@(); if(-not $g){ Say "FAIL $tag MappingGrid not found for combos"; $script:fails++; return $res }
  $cc=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::ComboBox); $i=0
  foreach($c in @($g.FindAll($TS::Descendants,$cc))){ $t=''
    try{ $sel=@($c.GetCurrentPattern([System.Windows.Automation.SelectionPattern]::Pattern).Current.GetSelection()); if($sel.Count -ge 1){ $t=[string]$sel[0].Current.Name } }catch{}
    if(-not $t){ try{ $t=[string]$c.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{} }
    if(-not $t){ $tx=@(); foreach($e in @($c.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Text))))){ $n=[string]$e.Current.Name; if($n){ $tx+=$n } }; $t=($tx -join ' ') }
    $i++; $res+=(NormTxt $t); Say "MAPCOMBO $tag row#$i selected=[$(NormTxt $t)] offscreen=$($c.Current.IsOffscreen)" }
  try{ $res | Set-Content -Path (Join-Path $OutDir "mapcombos-$tag.txt") -Encoding UTF8 }catch{}; return $res }
function MapComboCheck($tag,$pats,$what){ $cb=@(MapCombos $tag); $ok=(XComboOk $cb $pats)
  Check $ok "$tag the mapping choosers show $what (read from the ComboBox elements; $($cb.Count) choosers read: [$($cb -join ' | ')])" }
function ExportMode($label,$file,$tag){ if(-not (SetMode $label "$tag")){ return $false }; if(-not (PassFree $file $tag)){ return $false }
  if(-not (PressByName 'تصدير الوضع المحدد' "$tag-export")){ return $false }
  $dl=@(WaitOpenDialog 15 $tag @('Save As')); if($dl.Count -ne 1){ Say "FAIL $tag Save As dialogs: $($dl.Count)"; $script:fails++; Halt "$tag save dialog"; return $false }
  $h=[int64]$dl[0].Current.NativeWindowHandle; $fg=FgOurs; if(-not $fg){ try{ [void][M.W]::SetForegroundWindow([System.IntPtr]$h); Start-Sleep -Milliseconds 500 }catch{}; $fg=FgOurs }
  if(-not $fg){ Say "FAIL $tag app not foreground"; $script:fails++; Halt "$tag keyboard"; return $false }
  [System.Windows.Forms.SendKeys]::SendWait('^a'); Start-Sleep -Milliseconds 300; foreach($ch in $file.ToCharArray()){ if(-not (FgOurs)){ Say "FAIL $tag foreground lost"; $script:fails++; Halt "$tag typing"; return $false }; [System.Windows.Forms.SendKeys]::SendWait((EscKey $ch)); Start-Sleep -Milliseconds 15 }
  Start-Sleep -Milliseconds 500; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); $end=(Get-Date).AddSeconds(25); do{ Start-Sleep -Milliseconds 700 }while(-not (Test-Path $file) -and (Get-Date) -lt $end); Start-Sleep 2
  $ex=Test-Path $file; Check $ex "$tag export file exists at the typed path"; if($ex){ Say "INFO $tag export bytes=$((Get-Item $file).Length) sha256=$((Get-FileHash -Algorithm SHA256 $file).Hash.ToLower())" }; return $ex }
function RowByCell($rows,$val){ $m=@(); foreach($r in @($rows)){ if(@($r) -ccontains $val){ $m+=,@($r) } }; return ,$m }

# ---- the drill ----
# ---- l116 Stocktake refusal probe (replaces the import drill): open the Stocktake window, press Begin with NO batch selected, read the status line ----
function RevealEl($root,$e,$tag){ $wa=[System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea; $wr=$root.Current.BoundingRectangle
  $top=[math]::Max($wr.Top,$wa.Top); $bot=[math]::Min($wr.Bottom,$wa.Bottom)
  function FracS($x){ $r=$x.Current.BoundingRectangle; if($r.Height -le 0){ return 0.0 }; return [math]::Max(0,[math]::Min($r.Bottom,$bot)-[math]::Max($r.Top,$top))/$r.Height }
  $f=FracS $e; $walker=[System.Windows.Automation.TreeWalker]::ControlViewWalker; $a=$walker.GetParent($e); $n=0
  while($a -and $n -lt 25 -and $f -lt 0.97){ $n++; try{ $sp=$a.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern); if($sp.Current.VerticallyScrollable){ for($i=0;$i -lt 14 -and $f -lt 0.97;$i++){ $below=($e.Current.BoundingRectangle.Bottom -gt $bot); $sp.Scroll([System.Windows.Automation.ScrollAmount]::NoAmount,$(if($below){[System.Windows.Automation.ScrollAmount]::LargeIncrement}else{[System.Windows.Automation.ScrollAmount]::SmallDecrement})); Start-Sleep -Milliseconds 300; $f=FracS $e } } }catch{}; $a=$walker.GetParent($a) }
  Say "INFO $tag reveal status text: visible_fraction_inside_window_and_screen_by_UIA=$([math]::Round($f,2)) (UIA bounds only, not pixel proof; inspect the screenshot)"; return $f }
function StatusEl($root,$prefix){ $m=@(); foreach($x in @($root.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Text))))){ if(([string]$x.Current.Name).StartsWith($prefix)){ $m+=$x } }; if($m.Count -eq 1){ return $m[0] }; return $null }
$script:StkWin='الجرد الفعلي المحلي'
function FindStkWin($sec){ $end=(Get-Date).AddSeconds($sec); do{ foreach($w in @(AllWinsDeep)){ try{ if([string]$w.Current.Name -ceq $script:StkWin -and $w.Current.ClassName -ne '#32770' -and (ById $w 'StocktakeBatches' 0)){ return $w } }catch{} }; Start-Sleep -Milliseconds 400 }while((Get-Date) -lt $end); return $null }
function StkGone($sec){ $end=(Get-Date).AddSeconds($sec); do{ if(-not (FindStkWin 0)){ return $true }; Start-Sleep -Milliseconds 400 }while((Get-Date) -lt $end); return $false }
# l242: cell text clipping check from the app's own measurement (in-app state "clipped": cell text wider than its cell, inside the visible part of a table). It is app-reported evidence, not UI Automation and not pixels; the screenshot decides. Needs the state file (the app rewrites it every 0.7 s).
function ClipCheck($gridId,$tag){ try{ Start-Sleep -Milliseconds 1300; $js=$null; for($try=0;$try -lt 8;$try++){ $js=StateRead; if($js -and $js.PSObject.Properties['clipped']){ break }; $js=$null; Start-Sleep -Milliseconds 700 }
    if(-not $js){ Check $false "clip: the in-app clipped-cell data could not be read after 8 tries, so table $gridId ($tag) was NOT measured (l297: this used to be only an INFO line)"; return }
    $mine=@(@($js.clipped) | Where-Object { $_ -like "$gridId|*" })
    if($mine.Count -gt 0 -and $js.PSObject.Properties['settle']){ foreach($sl in @($js.settle | Where-Object { $_ -like "$gridId *" } | Select-Object -Last 4)){ Say "DIAG settle: $sl" }; if(-not @($js.settle | Where-Object { $_ -like "$gridId *" })){ Say "DIAG settle: no Settle round logged for $gridId (the feedback pass did not run or the log is empty)" } }
    Check ($mine.Count -eq 0) "clip: no cell text is cut inside table $gridId ($tag; in-app measurement, not pixels)$(if($mine.Count){': ' + (($mine | Select-Object -First 6) -join ' ;; ')})" }catch{ Say "INFO clip ${tag} failed: $($_.Exception.Message)" } }
function HdrCheck($gridId,$tag){
  $g=Pick $gridId 4; if(-not $g){ Say "INFO $tag grid $gridId not present on this page"; return }
  ClipCheck $gridId $tag
  $gr=$g.Current.BoundingRectangle
  $hs=@($g.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::HeaderItem))))
  $sbs=@($g.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::ScrollBar)))) | Where-Object { $o=$_.Current.Orientation; -not $_.Current.IsOffscreen -and $_.Current.BoundingRectangle.Width -gt 0 -and "$o" -eq 'Vertical' }
  Say "DIAG $tag grid x=$((SafeI $gr.X)) w=$((SafeI $gr.Width)) header items=$($hs.Count) vertical scrollbars=$(@($sbs).Count)"
  foreach($h in $hs){ $r=$h.Current.BoundingRectangle; if($r.Width -le 0){ continue }; $inside=($r.Left -ge ($gr.Left-2) -and $r.Right -le ($gr.Right+2)); $hit=$false; foreach($sb in @($sbs)){ $q=$sb.Current.BoundingRectangle; $ov=[math]::Min($r.Right,$q.Right)-[math]::Max($r.Left,$q.Left); if($ov -gt 2){ $hit=$true } }
    Say "DIAG $tag header [$($h.Current.Name)] x=$((SafeI $r.X)) w=$((SafeI $r.Width)) h=$((SafeI $r.Height)) insideGrid=$inside overlapsScrollbar=$hit"
    if(-not $inside -or $hit){ Say "FAIL $tag header [$($h.Current.Name)] is cut off (outside the grid edge or under the scrollbar; UIA bounds, confirm in the screenshot)"; $script:fails++ } }
}
# l248: fast layout sweep. The app opens every page itself and reports the cut text of each page plus a window picture (in-app measurement; the pictures decide). With POS_LAYOUT_ONLY=1 the run ends right after the sweep, so a layout cycle takes minutes.
# l297: real export buttons of the loyalty, price-tier, register and stocktake windows, pressed through UI Automation, with the REAL Save As dialog (file name typed the same way the Excel-page export is, the proven route), then the file checked. The windows are opened by the in-app hook on a temporary synthetic database. File-level evidence only: headers present and numeric cells counted from the xlsx XML.
function XlsxFacts($file,$headers){ $r=@{ ok=$false; headers=0; numeric=0; why='' }
  try{ Add-Type -AssemblyName System.IO.Compression.FileSystem; $z=[System.IO.Compression.ZipFile]::OpenRead($file); $all=''; $sheets=@()
    foreach($en in $z.Entries){ if($en.FullName -eq 'xl/sharedStrings.xml' -or $en.FullName -like 'xl/worksheets/*.xml'){ $sr=New-Object System.IO.StreamReader($en.Open()); $t=$sr.ReadToEnd(); $sr.Dispose(); $all+=$t; if($en.FullName -like 'xl/worksheets/*.xml'){ $sheets+=$t } } }
    $z.Dispose(); foreach($h in $headers){ if($all.Contains($h)){ $r.headers++ } }
    foreach($sh in $sheets){ foreach($m in [regex]::Matches($sh,'<(?:\w+:)?c ([^>]*)>\s*<(?:\w+:)?v>')){ if($m.Groups[1].Value -notmatch ' t="'){ $r.numeric++ } } }
    $r.ok=$true }catch{ $r.why=$_.Exception.Message }
  return $r }
function NativeSaveFlow($file,$headers,$minNumeric,$tag){
  $dl=@(WaitOpenDialog 15 $tag @('Save As')); if($dl.Count -ne 1){ Check $false "$tag exactly one Save As dialog opened (found $($dl.Count))"; [void](StateCmd 'exportwin' 'close'); return }
  Check $true "$tag the real Save As dialog opened from the real button"
  $h=[int64]$dl[0].Current.NativeWindowHandle; $fg=FgOurs; if(-not $fg){ try{ [void][M.W]::SetForegroundWindow([System.IntPtr]$h); Start-Sleep -Milliseconds 500 }catch{}; $fg=FgOurs }
  if(-not $fg){ Check $false "$tag app not foreground for typing the file name"; return }
  [System.Windows.Forms.SendKeys]::SendWait('^a'); Start-Sleep -Milliseconds 300; foreach($ch in $file.ToCharArray()){ if(-not (FgOurs)){ Check $false "$tag foreground lost while typing"; return }; [System.Windows.Forms.SendKeys]::SendWait((EscKey $ch)); Start-Sleep -Milliseconds 15 }
  Start-Sleep -Milliseconds 500; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); $end=(Get-Date).AddSeconds(25); do{ Start-Sleep -Milliseconds 700 }while(-not (Test-Path $file) -and (Get-Date) -lt $end); Start-Sleep 2
  $ex=Test-Path $file; if(-not $ex){ Say "FAIL $tag no file at the typed path [$file] after the real save dialog; the pass has no output to read" }; Check $ex "$tag the file exists at the typed path after the real save dialog"
  if(FindModal){ [void](ModalDismiss "$tag-done") }
  if($ex){ $f=XlsxFacts $file $headers; Say "INFO $tag bytes=$((Get-Item $file).Length) headers=$($f.headers)/$($headers.Count) numeric_cells=$($f.numeric) read_error=[$($f.why)]"
    Check ($f.ok -and $f.headers -eq $headers.Count) "$tag the saved file opens as xlsx and has all $($headers.Count) Arabic headers (read from the file)"
    Check ($f.ok -and $f.numeric -ge $minNumeric) "$tag the saved file has at least $minNumeric real number cells (found $($f.numeric); counted from the xlsx XML)" }
  Shot "$tag-after" }
function NativeExportClick($key,$btnId,$file,$headers,$minNumeric,$tag){
  if(-not (Guard $tag)){ return }
  if(-not (PassFree $file $tag)){ return }
  $res=StateCmd 'exportwin' $key; if($res -notlike "exportwin=opened*"){ Say "INFO $tag the first exportwin answer was [$res]; closing any half-open window and retrying once with a 15 s wait (l361; the hook timed out at 6 s in the l359 flow run)"; [void](StateCmd 'exportwin' 'close'); Start-Sleep 2; $res=StateCmd 'exportwin' $key 50 }; if($res -notlike "exportwin=opened*"){ Check $false "$tag the in-app hook did not open the $key window (answer [$res])"; return }
  Say "INFO $tag hook answer [$res]"
  if($key -eq "stocktake"){ Check (($res -match "draft=\S+;selected=\S+") -and ($res -notmatch "selected=$")) "$tag a stocktake draft was begun and selected in the window before the button was pressed (hook answer [$res])"; if($res -notmatch "selected=\S+"){ [void](StateCmd "exportwin" "close"); return } }
  if($key -eq 'dayreview'){
    # l313: WPF builds only the selected tab, so DrExport (on the expiry tab) does not exist until that tab is selected. Select DrTabExpiry through UI Automation first (l312 run 46825354262: no Button controls at all with DrTabToday selected).
    $tabSel=$false; $tabEnd=(Get-Date).AddSeconds(12)
    do{ foreach($w in @(AllWinsDeep)){ try{ $tb=ById $w 'DrTabExpiry' 0; if($tb){ try{ $tb.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $tabSel=$true; Say "STEP $tag selected the expiry tab DrTabExpiry" }catch{ Say "INFO $tag select on DrTabExpiry failed: $($_.Exception.Message)" }; break } }catch{} }; if(-not $tabSel){ Start-Sleep -Milliseconds 500 } }while(-not $tabSel -and (Get-Date) -lt $tabEnd)
    Check $tabSel "$tag the expiry tab DrTabExpiry was found and selected before looking for DrExport"
    Start-Sleep -Milliseconds 1200 }
  $btn=$null; $end=(Get-Date).AddSeconds(12); do{ foreach($w in @(AllWinsDeep)){ try{ $b=ById $w $btnId 0; if($b){ $btn=$b; break } }catch{} }; if(-not $btn){ Start-Sleep -Milliseconds 500 } }while(-not $btn -and (Get-Date) -lt $end)
  if(-not $btn){ Check $false "$tag the export button $btnId was not found in the open window"; FailDiag "$tag-nobutton"; [void](StateCmd 'exportwin' 'close'); return }
  try{ $btn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Say "STEP $tag pressed $btnId" }catch{ Check $false "$tag Invoke failed on $btnId : $($_.Exception.Message)"; [void](StateCmd 'exportwin' 'close'); return }
  NativeSaveFlow $file $headers $minNumeric $tag
  [void](StateCmd 'exportwin' 'close') }
function NativeSalesExportClick(){
  $tag='native-export-sales'; $file=PassName (Join-Path $OutDir 'native-sales.xlsx'); if(-not (PassFree $file $tag)){ return }
  if(-not (NavTo @('المبيعات والورديات','Sales and shifts') $tag 'SalesGrid')){ return }
  $btn=ById $main 'SalesExportButton' 8; if(-not $btn){ Check $false "$tag the sales export button SalesExportButton was not found on the sales page"; FailDiag "$tag-nobutton"; return }
  try{ $btn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Say "STEP $tag pressed SalesExportButton" }catch{ Check $false "$tag Invoke failed: $($_.Exception.Message)"; return }
  NativeSaveFlow $file @('رقم البيع','الإجمالي ج.م','رقم الوردية','المعدود ج.م') 0 $tag }
function NativePartyExportClick($labels,$pageId,$gridId,$btnId,$file,$headers,$tag){
  if(-not (PassFree $file $tag)){ return }
  if(-not (NavTo $labels $tag $gridId)){ return }
  $btn=ById $main $btnId 8; if(-not $btn){ Check $false "$tag the export button $btnId was not found on the page"; FailDiag "$tag-nobutton"; return }
  try{ $btn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Say "STEP $tag pressed $btnId" }catch{ Check $false "$tag Invoke failed: $($_.Exception.Message)"; return }
  NativeSaveFlow $file $headers 0 $tag }
function NativeExportClicks(){
  NativePartyExportClick @('الفريق والحضور','Team and attendance') 'team' 'EmployeeName' 'AttendanceExportButton' (PassName (Join-Path $OutDir 'native-attendance.xlsx')) @('الموظف','الدخول (UTC)','الخروج (UTC)') 'native-export-attendance'
  NativePartyExportClick @('مسودة الرواتب','Payroll draft') 'payroll' 'PayrollMonth' 'PayrollExportButton' (PassName (Join-Path $OutDir 'native-payroll.xlsx')) @('الموظف','الشهر','الصافي ج.م') 'native-export-payroll'
  NativePartyExportClick @('الجدولة والإجازات','Scheduling & Leave') 'hrplan' 'PlanStart' 'PlanningExportButton' (PassName (Join-Path $OutDir 'native-planning.xlsx')) @('الموظف','الحالة') 'native-export-planning'
  NativePartyExportClick @('العملاء','Customers') 'customers' 'CustomersGrid' 'CustExportButton' (PassName (Join-Path $OutDir 'native-customers.xlsx')) @('العميل','حد الائتمان ج.م','الحالة') 'native-export-customers'
  NativePartyExportClick @('الموردون','Suppliers') 'suppliers' 'SuppliersGrid' 'SupExportButton' (PassName (Join-Path $OutDir 'native-suppliers.xlsx')) @('المورد','المشتريات ج.م','الرصيد المستحق ج.م') 'native-export-suppliers'
  NativeSalesExportClick
  NativeExportClick 'loyalty' 'LoyaltyExport' (PassName (Join-Path $OutDir 'native-loyalty.xlsx')) @('العميل','النقاط','القيمة ج.م') 4 'native-export-loyalty'
  NativeExportClick 'tiers' 'PriceTiersExport' (PassName (Join-Path $OutDir 'native-tiers.xlsx')) @('الصنف','الشريحة','السعر ج.م') 2 'native-export-tiers'
  NativeExportClick 'register' 'CtrlRegExport' (PassName (Join-Path $OutDir 'native-register.xlsx')) @('الدواء','الكمية','الهوية') 1 'native-export-register'
  NativeExportClick 'stocktake' 'StocktakeExport' (PassName (Join-Path $OutDir 'native-stocktake.xlsx')) @('الصنف','المتوقع','المعدود') 4 'native-export-stocktake'
  NativeExportClick 'heldpurchases' 'HpExport' (PassName (Join-Path $OutDir 'native-heldpurchases.xlsx')) @('رقم الفاتورة','المورد','التكلفة ج.م') 4 'native-export-heldpurchases'
  NativeExportClick 'dayreview' 'DrExport' (PassName (Join-Path $OutDir 'native-dayreview.xlsx')) @('الدواء','المورد','الحالة') 3 'native-export-dayreview'
  # l302: the customers, suppliers and sales exports navigate away from the sale page; the fast-sale step after this block reads ScanCode and StockGrid WITHOUT navigating (it relied on the app still being on the sale page, as after login). Go back to the sale page on purpose and say so; a failed return is a FAIL from NavTo itself.
  Say 'INFO native-export-return: returning to the sale page (BEFORE this was missing: l300 dpi125 failed with StockGrid not found)'
  if(NavTo @('البيع','Sales') 'native-export-return-to-sale' 'StockGrid'){ Check ($null -ne (Pick 'ScanCode' 6)) 'native exports: the sale page is showing again (ScanCode present) before the fast-sale step' } }
# l504m (Main, 10:47 AM): one reader and one verdict for the staff accounts window's own reading, shared by the layout sweep
# and by the staff block further down, so both fail the run on the same condition instead of one of them only checking that
# the file exists. A reading that says fails true is a window the app itself measured as cut at its own panel edge, and that
# fails this run. Absent, unreadable, empty, not JSON and no fails field all fail too: a reader that cannot say "not there"
# or "does not say" lets a missing or silent measurement pass as a sound one. The verdict is its own scriptblock so the
# selftests further down run the same code the real check runs, rather than a copy of it.
$wRead = {
  param($path)
  if(-not $path){ return @{ ok=$false; why='POS_UI_STATE is not set, so the reading has no path'; text=''; fails=$null } }
  if(-not (Test-Path -LiteralPath $path)){ return @{ ok=$false; why="no file at $path"; text=''; fails=$null } }
  $t=''; try{ $t=((Get-Content -LiteralPath $path -Raw) -replace '\s+',' ').Trim() }catch{ return @{ ok=$false; why="present but unreadable: $($_.Exception.Message)"; text=''; fails=$null } }
  if($t.Length -le 2){ return @{ ok=$false; why="present but empty ($($t.Length) characters)"; text=$t; fails=$null } }
  $j=$null; try{ $j=$t | ConvertFrom-Json }catch{ return @{ ok=$false; why="present but not JSON: $($_.Exception.Message)"; text=$t; fails=$null } }
  if(-not $j.PSObject.Properties['fails']){ return @{ ok=$false; why="present but it carries no fails field, so the window's own verdict cannot be read"; text=$t; fails=$null } }
  return @{ ok=$true; why='present'; text=$t; fails=[bool]$j.fails }
}
$wVerdict = {
  param($r)
  if(-not $r.ok){ return @{ pass=$false; why="the reading is not readable, so the staff accounts window's own measurement is not in this run [$($r.why)]" } }
  if($r.fails){ return @{ pass=$false; why="the staff accounts window's own reading says fails true, so the window is cut at its own panel edge and this run must not pass [$($r.text)]" } }
  return @{ pass=$true; why="the window reports no failure [$($r.text)]" }
}
function LayoutSweep($lt){
  try{
    $sf=$env:POS_UI_STATE; if(-not $sf){ Say "INFO layout sweep ${lt}: no state file"; return }
    $lf="$sf.layout.json"; Remove-Item $lf -ErrorAction SilentlyContinue
    # l254: a real photo page for the draft window. Drawn with System.Drawing exactly like the OCR selftest image that Windows OCR reads (Arial 26, white), with NEW item names so added rows are visible, plus one Arabic line. SYNTHETIC text. The OCR language list of the runner is logged.
    try{
      Add-Type -AssemblyName System.Drawing
      $hd2=Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL'; New-Item -ItemType Directory -Force -Path $hd2 | Out-Null
      $pimg=Join-Path $OutDir 'sweep-photo-page2.png'
      $fx=Join-Path $PSScriptRoot 'ocr-fixtures\photo-page2.png'
      if(Test-Path $fx){ Copy-Item $fx $pimg -Force; Say "DIAG layout ${lt}: photo page is the fixed fixture file (same bytes at every scale), sha256 $((Get-FileHash $pimg -Algorithm SHA256).Hash.ToLower().Substring(0,12))" } else {
      $bm=New-Object System.Drawing.Bitmap 1500,620; $gg=[System.Drawing.Graphics]::FromImage($bm); $gg.Clear([System.Drawing.Color]::White); $gg.TextRenderingHint=[System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
      $ff=New-Object System.Drawing.Font('Arial',26); $bb=[System.Drawing.Brushes]::Black
      $hx=@(40,470,600,740,860,1010,1190); $hh=@('Item','Qty','Price','Disc','Net','Lot','Expiry'); for($i=0;$i -lt 7;$i++){ $gg.DrawString($hh[$i],$ff,$bb,$hx[$i],40) }
      $rw2=@( @('Panadol Cold','12','18.00','0','216.00','GH3456','08/2028'), @('Vita C','8','22.50','5','171.00','JK7890','02/2029'), @('Amoxil 500','6','55.00','0','330.00','LM1122','12/2028') )
      $yy=105; foreach($rw in $rw2){ for($i=0;$i -lt 7;$i++){ $gg.DrawString($rw[$i],$ff,$bb,$hx[$i],$yy) }; $yy+=60 }
      $sfm=New-Object System.Drawing.StringFormat; $sfm.FormatFlags=[System.Drawing.StringFormatFlags]::DirectionRightToLeft
      $gg.DrawString([string]::Join('',[char[]](0x0641,0x0627,0x062A,0x0648,0x0631,0x0629,0x20,0x0645,0x0634,0x062A,0x0631,0x064A,0x0627,0x062A,0x20,0x0635,0x064A,0x062F,0x0644,0x064A,0x0629)),$ff,$bb,(New-Object System.Drawing.RectangleF(40,400,1420,60)),$sfm)
      $gg.Dispose(); $bm.Save($pimg,[System.Drawing.Imaging.ImageFormat]::Png); $bm.Dispose()
      }
      Set-Content -Path (Join-Path $hd2 'sweep-page2-source.txt') -Value $pimg -Encoding UTF8
      $langs=''; try{ [void][Windows.Media.Ocr.OcrEngine,Windows.Foundation,ContentType=WindowsRuntime]; $langs=(@([Windows.Media.Ocr.OcrEngine]::AvailableRecognizerLanguages | ForEach-Object { $_.LanguageTag }) -join ',') }catch{ $langs='query failed: '+$_.Exception.Message }
      Say "DIAG layout ${lt}: Windows OCR recognizer languages on this runner: [$langs]"
    }catch{ Say "INFO layout ${lt}: could not prepare the photo page image: $($_.Exception.Message)" }
    $r=StateCmd 'layout' 'sweep'
    $end=(Get-Date).AddSeconds(300); while(-not (Test-Path $lf) -and (Get-Date) -lt $end){ Start-Sleep -Milliseconds 700 }
    if(-not (Test-Path $lf)){ Say "NOTEXECUTED layout sweep ${lt}: the app wrote no sweep result in 300 s"; return }
    $js=Get-Content $lf -Raw | ConvertFrom-Json
    if($js.PSObject.Properties['json_invalid']){ Check $false "layout ${lt}: the app wrote a sweep file that is not valid JSON: $($js.json_invalid)" }
    Check ([int]$js.pages_checked -ge 25) "layout ${lt}: the sweep measured at least 25 pages (measured $($js.pages_checked)); fewer means the sweep was dropped"
    if($js.PSObject.Properties['sales_stock'] -and $js.sales_stock){ $ss=$js.sales_stock; Say "DIAG layout ${lt}: sale page stock list: top $($ss.top) px, view height $($ss.viewport) px, visible $($ss.visible_px) px of $($ss.grid_height) without scrolling"; Check ([int]$ss.visible_px -ge 100) "layout ${lt}: the sale page shows at least 100 px of the stock list without scrolling (in-app measure; page-sales-stock-visible picture decides)" } else { Say "NOTEXECUTED layout ${lt}: sale page stock visibility not measured" }
    if($js.PSObject.Properties['payroll_seed']){ Say "DIAG layout ${lt}: synthetic payroll seed [$($js.payroll_seed)]" }
    $dest=Join-Path $OutDir "layout-$lt"; New-Item -ItemType Directory -Force -Path $dest | Out-Null
    Copy-Item -Path "$sf.layout\*.png" -Destination $dest -ErrorAction SilentlyContinue
    Copy-Item -Path "$sf.layout\*.xlsx" -Destination $dest -ErrorAction SilentlyContinue
    Copy-Item -Path $lf -Destination (Join-Path $dest 'layout-sweep.json') -ErrorAction SilentlyContinue
    # l504i (Main, 12:48 AM): the staff accounts window writes its own reading when it opens, at <POS_UI_STATE>.staff.json.
    # It lands in the artifact as window-readings.json and its content is printed here, so the window's own measurement is
    # readable without opening the file. The app's own record is NOT rewritten: the verdict reads it, and a PowerShell
    # round-trip through the app's JSON would be a change to the record nobody asked for.
    $wrf="$($env:POS_UI_STATE).staff.json"
    if($env:POS_UI_STATE -and (Test-Path $wrf)){
      Copy-Item -Path $wrf -Destination (Join-Path $dest 'window-readings.json') -ErrorAction SilentlyContinue
      $wres=& $wRead $wrf
      Say "DIAG layout ${lt}: staff window reading (window-readings.json): $($wres.text)"
      $wv=& $wVerdict $wres
      Check $wv.pass "layout ${lt}: the staff accounts window's own reading reports no failure and is in the artifact as window-readings.json [$($wv.why)]"
    } else { Say "NOTEXECUTED layout ${lt}: the staff accounts window wrote no reading at $wrf, so the window's own measurement is not in this run" }
    Say "DIAG layout sweep ${lt}: pages=$($js.pages_checked) pages_with_cut_text=$($js.pages_with_cut_text) scale=$($js.scale_percent)"
    # l406 (Main, 5:28 AM): the cell numbers are read back out of the record, and a read that failed says so here instead of leaving zeros that read like a clean page. A table whose
    # panel reported no numbers is counted as unmeasured and is never added to the count of tables that cannot be reached.
    if($js.PSObject.Properties['cells_known']){ Say "DIAG layout ${lt}: reach summary known=$($js.cells_known) tables_read=$($js.tables_read_for_cells) pages_read=$($js.pages_read_for_cells) cells_outside=$($js.cells_outside_viewport) cells_unreachable=$($js.cells_unreachable) tables_unmeasured=$($js.tables_unmeasured) tables_clamped=$($js.tables_clamped) cell_error=[$($js.cell_error)]"; Say "DIAG layout ${lt}: unmeasured tables: [$((@($js.unmeasured_tables)) -join ' | ')]"; Say "DIAG layout ${lt}: entries whose numbers the clamp moved: [$((@($js.clamped_tables)) -join ' | ')]"; Check ([bool]$js.cells_known) "layout ${lt}: the cell numbers were read out of the record rather than zeroed by a failed read (cells_known $($js.cells_known), error [$($js.cell_error)], tables read $($js.tables_read_for_cells), pages read $($js.pages_read_for_cells))" }
    # l318: staff accounts pages must show every permission row with the role column filled, and the picked person must show exactly one personal override.
    foreach($sp in @(@($js.pages) | Where-Object { $_.index -eq 131 -or $_.index -eq 132 })){ $st=$sp.staff; Check (($st -ne $null) -and ([int]$st.users -ge 3) -and ([int]$st.area_rows -eq 15) -and ([int]$st.empty_role_cells -eq 0)) "layout ${lt}: staff accounts page $($sp.index) lists the accounts and 15 permission rows (14 until l338, which added the alternatives area) with the role column filled (users $($st.users), rows $($st.area_rows), empty $($st.empty_role_cells))" }
    $sp2=@(@($js.pages) | Where-Object { $_.index -eq 132 } | Select-Object -First 1); if($sp2.Count -eq 1){ Check (([int]$sp2[0].staff.person_overrides -eq 1) -and ([string]$sp2[0].staff.mode -eq 'edit')) "layout ${lt}: with the first cashier picked the window is in edit mode with exactly one personal override (items) (overrides $($sp2[0].staff.person_overrides), mode $($sp2[0].staff.mode))" }
    # l310: the Reports window pages 122 to 128 (refill and six report tables) must all be present in the sweep, so a missing page is a FAIL, not silence. ReportGrid is now a main table for the sideways-scroll rule (policy tightening, disclosed: before l310 a sideways scroll there was only an INFO line).
    $rp=@(@($js.pages) | Where-Object { $_.index -ge 122 -and $_.index -le 134 }); Check ($rp.Count -ge 13) "layout ${lt}: the Reports window pages 122 to 134 (reports, day review, staff accounts, password) are all in the sweep (found $($rp.Count) of 13)"
    $np=@(@($js.pages) | Where-Object { $_.index -ge 140 -and $_.index -le 143 }); Check ($np.Count -eq 4) "layout ${lt}: the four l335 report tables (profit per shift, unusual sales, payment reminders, chronic file, pages 140 to 143) are in the sweep (found $($np.Count) of 4)"; foreach($n1 in $np){ Say "DIAG layout ${lt}: page $($n1.index) $($n1.title) clipped=$((@($n1.clipped)).Count) error=[$($n1.error)]" }
    foreach($pg in @($js.pages)){
      $c=@($pg.clipped)
      $cols=@(); if($pg.PSObject.Properties['scrolling']){ $cols=@(@($pg.scrolling) | Where-Object { $null -ne $_ -and '' -ne [string]$_ }) }
      $sc=@($cols)
      $colTxt=$(if($sc.Count -eq 0){ 'empty' } else { ($sc -join ' | ') })
      Say ("SWEEP {0}: page [{1}] columns_read={2} list=[{3}]" -f $lt,$pg.title,$sc.Count,$colTxt)
      # l428 (Main, 12:28): a page whose column list came back empty is a page where this check could not be evaluated. Not clean, not dirty, not measured. It is
      # NOTEXECUTED, so the count in the log is honest: these pages were not measured, and the reader is the reason. A zero relabelled as a pass is the same defect
      # as a gate that closes without a line.
      if($sc.Count -eq 0){ Say "NOTEXECUTED layout ${lt}: page [$($pg.title)] the sideways check could not be evaluated, because the column list came back empty (columns read: empty); the reader is the reason, so this page is not measured, not clean" }
      else { Check ($sc.Count -eq 0) "layout ${lt}: page [$($pg.title)] no table scrolls sideways (columns read: $colTxt)" }
      if($pg.PSObject.Properties['steps']){ foreach($stp in @($pg.steps)){ Say "DIAG layout ${lt}: draft button step [$($stp.step)] rows=$($stp.rows) message=[$($stp.message)]" }; $stp2=@($pg.steps); Check (@($stp2 | Where-Object { $_.step -eq 'import csv' -and [int]$_.rows -ge 2 }).Count -eq 1 -and @($stp2 | Where-Object { $_.step -eq 'open draft from file' -and [int]$_.rows -ge 2 }).Count -eq 1) "layout ${lt}: draft buttons: csv import gave rows and the draft file round trip gave the rows back (in-app, pictures page-draft-1/2)"; Check (@($stp2 | Where-Object { $_.step -eq 'import xlsx' -and [int]$_.rows -ge 2 }).Count -eq 1) "layout ${lt}: draft button: Excel (.xlsx) import gave rows (in-app, generated workbook through the hook file; the Windows file dialog is not driven)"; Check (@($stp2 | Where-Object { $_.step -eq 'saved drafts list' -and [int]$_.rows -ge 1 }).Count -eq 1) "layout ${lt}: saved drafts list holds the draft saved a step earlier (count only; the list window itself is not opened)"; if($pg.PSObject.Properties['top_note']){ $tn=$pg.top_note; if($tn.found){ Check ([bool]$tn.ok) "layout ${lt}: draft window red top note is not clipped (height ok=$($tn.ok_height) position ok=$($tn.ok_pos) [right $($tn.right) of client $($tn.client_w), bottom $($tn.bottom) of $($tn.client_h)]; top $($tn.top), height $($tn.height) of $($tn.needed) needed, left $($tn.left), width $($tn.width) in a $($tn.window) wide window; in-app measure, the page-draft picture decides)" } else { Say "NOTEXECUTED layout ${lt}: draft top note not found" } }; Check (@($stp2 | Where-Object { $_.step -like 'photo ocr same page twice SAME*' }).Count -eq 1) "layout ${lt}: the same photo page read twice gives the same rows (in-app determinism check, English table text)"; $ph=@($stp2 | Where-Object { $_.step -like 'add photo page*' }); if($ph.Count -gt 0){ $mb=[regex]::Match([string]$ph[0].step,'rows before (\d+)'); if($mb.Success){ Say "DIAG layout ${lt}: second photo page rows $($mb.Groups[1].Value) -> $($ph[0].rows) (OCR variance is recorded, not failed; a failure is a crash, a cut or a different result on the same page twice)"; if([int]$ph[0].rows -le [int]$mb.Groups[1].Value){ Say "INFO layout ${lt}: OCR added no rows to the draft on this run (Windows OCR variance)" } }; Say "INFO layout ${lt}: second photo page step [$($ph[0].step)] rows after=$($ph[0].rows) (Windows OCR on a generated image; rows after greater than before means words were read, otherwise the message line says why)" } else { Say "NOTEXECUTED layout ${lt}: second photo page step missing" }; if($pg.PSObject.Properties['clipped_after_buttons']){ Check (@($pg.clipped_after_buttons).Count -eq 0) "layout ${lt}: draft window after the buttons: no cut text$(if(@($pg.clipped_after_buttons).Count){': ' + ((@($pg.clipped_after_buttons) | Select-Object -First 5) -join ' ;; ')})" } }
      if($pg.PSObject.Properties['scrolling'] -and @($pg.scrolling).Count -gt 0){ Say "INFO layout ${lt}: page [$($pg.title)] tables that scroll sideways at this width (not cut, but not fully in view): $((@($pg.scrolling)) -join ', ')" }
      if($pg.PSObject.Properties['inv_more'] -and $pg.inv_more){ $im=$pg.inv_more; Say "DIAG layout ${lt}: inventory card open: table height $($im.grid_height) px, card top at $($im.card_top_in_grid) px inside the table, overlap $($im.overlap_px) px, rows fully above the card $($im.rows_fully_above_card), card height $($im.card_height) px (in-app; pictures page-inventory-more-open-a-table and -b-bottom decide)"; $ce=''; if($im.PSObject.Properties['capture_exception']){ $ce=[string]$im.capture_exception }; $bb=-9; if($im.PSObject.Properties['b_bytes']){ $bb=[int64]$im.b_bytes }; $ab=-9; if($im.PSObject.Properties['a_bytes']){ $ab=[int64]$im.a_bytes }; Say "DIAG layout ${lt}: card-open captures: a bytes=$ab err=[$($im.a_err)], b bytes=$bb err=[$($im.b_err)], page scroll after=$($im.scroll_offset_after) of $($im.scroll_max), exception=[$ce]"; Check ($ab -gt 1000) "layout ${lt}: picture page-inventory-more-open-a-table.png was written ($ab bytes; reason if not: [$($im.a_err)] [$ce])"; Check ($bb -gt 1000) "layout ${lt}: picture page-inventory-more-open-b-bottom.png was written ($bb bytes; reason if not: [$($im.b_err)] [$ce])"; Check ([int]$im.rows_fully_above_card -ge 4) "layout ${lt}: with the actions card open at least 4 product rows stay fully visible above it (in-app, rows=$($im.rows_fully_above_card))" }
      if($pg.PSObject.Properties['health'] -and $pg.health){ $hh=$pg.health; Say "DIAG layout ${lt}: page [$($pg.title)] health text_blocks=$($hh.text_blocks) grids=[$((@($hh.grids) | ForEach-Object { $_.grid + ':cols=' + $_.cols + ',rows=' + $_.rows + ',text_cells=' + $_.text_cells }) -join ' ; ')]"; if($pg.index -ne 99){ Check ([int]$hh.text_blocks -ge 3) "layout ${lt}: page [$($pg.title)] shows text (in-app count of visible non-empty text blocks, $($hh.text_blocks); a blank page fails)" }; foreach($hg in @($hh.grids)){ if([int]$hg.rows -gt 0){ Check ([int]$hg.text_cells -ge 1) "layout ${lt}: page [$($pg.title)] table $($hg.grid) has cells with text (rows=$($hg.rows), cells with text=$($hg.text_cells); blank cells fail)"; if($hg.grid -eq 'ProductGrid'){ Check ([int]$hg.cols -ge 4) "layout ${lt}: page [$($pg.title)] table ProductGrid shows at least 4 columns (visible $($hg.cols))" }; if($hg.grid -eq 'PayrollGrid'){ Check ([int]$hg.cols -ge 7) "layout ${lt}: PayrollGrid shows all 7 columns (visible $($hg.cols))" } } }; if($pg.title -like '*الرواتب*' -or $pg.title -like '*Payroll*'){ Check ([int]$hh.payroll_title -ge 1) "layout ${lt}: Payroll page shows its title مسودة الراتب الشهري (in-app: visible text block with that text, count $($hh.payroll_title))" } }
      if($pg.PSObject.Properties['abc'] -and $pg.abc){ $ab=$pg.abc; $xh=@($ab.export_headers); Say "DIAG layout ${lt}: abc report first rows drawn [$($ab.first_rows)]"; $emptyCells=@(([string]$ab.first_rows -split ' ; | \|\| ') | Where-Object { $_ -match '=$' }); $notDrawn=@(([string]$ab.first_rows -split ' ; | \|\| ') | Where-Object { $_ -match '=\?$' }); $filled=@(([string]$ab.first_rows -split ' ; | \|\| ') | Where-Object { $_ -match '=.*[^?\s]' -and $_ -notmatch '=\?$' }); Say "DIAG layout ${lt}: abc first rows: $($filled.Count) cells filled, $($notDrawn.Count) not drawn as a cell (hidden columns are shown in the line under the row), $($emptyCells.Count) blank"; Check ($emptyCells.Count -eq 0 -and $filled.Count -ge 12) "layout ${lt}: the ABC table cells that are drawn in the first 3 rows are filled (no blank cell; at least 4 filled cells per row; hidden columns appear in the details line and are not read here)"; Say "DIAG layout ${lt}: abc report rows=$($ab.rows) error=[$($ab.error)] export=[$($ab.export_note)] headers=[$($xh -join ' | ')]"; Check (($ab.rows -gt 0) -and (-not $ab.error)) "layout ${lt}: the ABC report opens and shows rows (synthetic sales on a temporary database)"; Check (($xh.Count -ge 7) -and (@($xh | Where-Object { $_ -match '[A-Za-z]' }).Count -eq 0)) "layout ${lt}: the ABC Excel export has all 7 headers and every header is Arabic (no Latin letters)" }
      if($pg.PSObject.Properties['ctrl'] -and $pg.ctrl){ $cc=$pg.ctrl; $ch=@($cc.headers); Say "DIAG layout ${lt}: controlled register export error=[$($cc.error)] note=[$($cc.note)] headers=[$($ch -join ' | ')]"; Check ((-not $cc.error) -and $ch.Count -eq 10) "layout ${lt}: the controlled-drug register exports to Excel with all 10 Arabic headers found as text cells in the file (row content not measured, the register is empty on the trial database)" }
      if($pg.PSObject.Properties['hdrs'] -and $pg.hdrs){ $hd=$pg.hdrs; $hf=@($hd.found); Say "DIAG layout ${lt}: [$($pg.title)] expected=$($hd.expected) found=$($hf.Count) error=[$($hd.error)] headers=[$($hf -join ' | ')]"; Check ((-not $hd.error) -and $hf.Count -eq [int]$hd.expected) "layout ${lt}: [$($pg.title)] all $($hd.expected) Arabic headers are text cells of the written file (no data rows; the button click is not driven)" }
      if($pg.PSObject.Properties['stk'] -and $pg.stk){ $sk=$pg.stk; Say "DIAG layout ${lt}: stocktake export click clicked=$($sk.clicked) button_visible=$($sk.button_visible) top=$($sk.button_top) height=$($sk.button_height) window=$($sk.window_height) message=[$($sk.message)] rows=$($sk.rows) error=[$($sk.error)] headers=[$($sk.headers)] values=[$($sk.values)]"
        Check (($sk.clicked -eq $true) -and (-not $sk.error)) "layout ${lt}: the stocktake export button was clicked in the running app and the file was written ($($sk.message))"
        Check (($sk.button_visible -eq $true) -and ([double]$sk.button_top -ge 0) -and (([double]$sk.button_top + [double]$sk.button_height) -le [double]$sk.window_height)) "layout ${lt}: the stocktake export button is inside the visible window without scrolling (top $($sk.button_top) px, height $($sk.button_height) px, window $($sk.window_height) px; the picture decides)"
        Check (([int]$sk.rows -eq 3) -and (([string]$sk.values) -match 'Alpha') -and (([string]$sk.values) -match 'Gamma') -and (([string]$sk.values) -match '-2')) "layout ${lt}: the exported stocktake file has the 3 synthetic rows, with the counted difference -2 on the first (read back from the file)"
        Check ((([string]$sk.cell_types) -match 'المتوقع=Number') -and (([string]$sk.cell_types) -match 'المعدود=Number') -and (([string]$sk.cell_types) -match 'الفرق=Number')) "layout ${lt}: in the exported stocktake file the expected, counted and difference cells are real numbers (cell types read back: $($sk.cell_types))"
        Check (([string]$sk.cell_types) -match 'الباركود=Text') "layout ${lt}: the barcode cell stays text on purpose (cell types read back)"
        Check ((([string]$sk.notes_title).Length -gt 0) -and (([string]$sk.notes_title) -notmatch 'ONE FOR ALL GOOD')) "layout ${lt}: the notes sheet title is Arabic, without the English brand line (read back: $($sk.notes_title))"
        Check ((@('الصنف','الباركود','التشغيلة','الصلاحية','المتوقع','المعدود','الفرق','العدّاد','السبب') | Where-Object { ([string]$sk.headers) -notmatch [regex]::Escape($_) }).Count -eq 0) "layout ${lt}: the exported stocktake file has all 9 Arabic headers (read back with the importer reader)" }
      if($pg.PSObject.Properties['seeded'] -and $pg.seeded){ $sd=$pg.seeded; $ty=[string]$sd.cell_types; Say "DIAG layout ${lt}: seeded export [$($sd.key)] rows=$($sd.rows) error=[$($sd.error)] cell_types=[$ty] notes=[$($sd.notes_title)]"
        Check ((-not $sd.error) -and ([int]$sd.rows -ge 1)) "layout ${lt}: the seeded $($sd.key) export was written with real rows and read back (rows $($sd.rows))"
        Check (([string]$sd.audit) -eq 'none') "layout ${lt}: the seeded $($sd.key) export has Arabic sheet names and headers, right-to-left sheets and a notes sheet (audit: $($sd.audit))"
        Check (([string]$sd.notes_title).Length -gt 0 -and ([string]$sd.notes_title) -notmatch 'ONE FOR ALL GOOD') "layout ${lt}: the seeded $($sd.key) export has the Arabic notes title"
        if($sd.key -eq 'loyalty'){ Check (($ty -match 'النقاط=Number( |$)') -and ($ty -match ([regex]::Escape('القيمة ج.م')+'=Number( |$)'))) "layout ${lt}: loyalty export: points and value cells are real numbers (types read back)" }
        if($sd.key -eq 'sales and shifts'){ Check (([int]$sd.rows -ge 2) -and ($ty -match ([regex]::Escape('الإجمالي ج.م')+'=Number ')) -and ($ty -match 'رقم البيع=Text ') -and ($ty -match ([regex]::Escape('المبيعات ج.م')+'=Number')) -and ($ty -match ([regex]::Escape('رصيد الافتتاح ج.م')+'=Number')) -and ($ty -match 'رقم الوردية=Text') -and ($ty -match ([regex]::Escape('المعدود ج.م')+'=empty')) -and ($ty -match 'الإغلاق=empty')) "layout ${lt}: sales and shifts export: totals, opening and sales amounts are real numbers, sale and shift ids stay text, the open shift's counted and closing cells are truly blank (types read back from both sheets; empty = no cell written)" }
        if($sd.key -eq 'customers'){ Check (([int]$sd.rows -ge 1) -and ($ty -match ([regex]::Escape('حد الائتمان ج.م')+'=Number')) -and ($ty -match ([regex]::Escape('عليه ج.م')+'=Number')) -and ($ty -match 'الهاتف=Text') -and ($ty -match 'العميل=Text')) "layout ${lt}: customers export: limit and owed amounts are real numbers, phone and name stay text (types read back)" }
        if($sd.key -eq 'suppliers'){ Check (([int]$sd.rows -ge 1) -and ($ty -match 'الهاتف=Text') -and ($ty -match 'المورد=Text')) "layout ${lt}: suppliers export: phone and name stay text, at least one supplier row (types read back: $ty)" }
        if($sd.key -eq 'attendance'){ Check (([int]$sd.rows -ge 2) -and ($ty -match 'الموظف=Text') -and ($ty -match ([regex]::Escape('الدخول (UTC)')+'=Text')) -and ($ty -match ([regex]::Escape('الخروج (UTC)')+'=Text'))) "layout ${lt}: attendance export: employee and UTC times are text, rows present, the open clock-in has a blank clock-out cell only where it is open (types read back: $ty)" }
        if($sd.key -eq 'payroll'){ Check (([int]$sd.rows -ge 1) -and ($ty -match ([regex]::Escape('الأساسي ج.م')+'=Number')) -and ($ty -match ([regex]::Escape('الصافي ج.م')+'=Number')) -and ($ty -match 'الشهر=Text') -and ($ty -match 'الموظف=Text')) "layout ${lt}: payroll export: base, bonus, deduction and net are real numbers, month and employee stay text (types read back: $ty)" }
        if($sd.key -eq 'shifts and leave'){ Check (([int]$sd.rows -ge 1) -and ($ty -match 'الموظف=Text') -and ($ty -match 'الحالة=Text') -and ($ty -match ([regex]::Escape('من (UTC)')+'=Text'))) "layout ${lt}: shifts and leave export: employee, status and dates are text, at least one shift row, the leave sheet is read back too (types read back: $ty)" }
        if($sd.key -eq 'held purchases'){ Check (([int]$sd.rows -ge 1) -and ($ty -match ([regex]::Escape('التكلفة ج.م')+'=Number')) -and ($ty -match ([regex]::Escape('عدد الأصناف')+'=Number')) -and ($ty -match 'رقم الفاتورة=Text') -and ($ty -match 'المورد=Text') -and ($ty -match 'الكمية=Number') -and ($ty -match ([regex]::Escape('الإجمالي ج.م')+'=Number')) -and ($ty -match 'التشغيلة=Text')) "layout ${lt}: held purchases export: costs, line count, quantity and line totals are real numbers, invoice number, supplier and lot stay text (types read back: $ty)" }
        if($sd.key -eq 'expiry return and below cost'){ Check (([int]$sd.rows -ge 1) -and ($ty -match 'الدواء=Text') -and ($ty -match 'المورد=Text') -and ($ty -match 'التشغيلة=Text') -and ($ty -match ([regex]::Escape('الكمية')+'=Number')) -and ($ty -match ([regex]::Escape('القيمة بالتكلفة ج.م')+'=Number')) -and ($ty -match ([regex]::Escape('سعر البيع ج.م')+'=Number')) -and ($ty -match ([regex]::Escape('الخسارة للوحدة ج.م')+'=Number'))) "layout ${lt}: expiry return and below cost export: names and lots text, quantity, value, price and loss real numbers, both sheets read back (types: $ty)" }
        if($sd.key -eq 'price tiers'){ Check (([int]$sd.rows -ge 2) -and ($ty -match ([regex]::Escape('السعر ج.م')+'=Number( |$)')) -and ($ty -match 'الباركود=Text( |$)')) "layout ${lt}: price tier export: price cells are real numbers, barcode text (types read back)" }
        if($sd.key -eq 'controlled register'){ Check (($ty -match 'الكمية=Number( |$)') -and ($ty -match 'الهوية=Text( |$)') -and ($ty -match 'الروشتة=Text( |$)')) "layout ${lt}: controlled register export: quantity cells are real numbers, patient ID and prescription number stay text (types read back)" } }
      if($pg.PSObject.Properties['refill'] -and $pg.refill){ $rf=$pg.refill; $rty=[string]$rf.cell_types; Say "DIAG layout ${lt}: refill reminders rows=$($rf.rows) error=[$($rf.error)] cell_types=[$rty] picture=$($pg.picture)"
        Check ((-not $rf.error) -and ([int]$rf.rows -ge 1)) "layout ${lt}: the refill reminder screen shows at least one due customer (rows $($rf.rows), error [$($rf.error)])"
        Check (($rty -match 'العميل=Text') -and ($rty -match 'الهاتف=Text') -and ($rty -match ([regex]::Escape('عدد مرات الشراء')+'=Number')) -and ($rty -match ([regex]::Escape('التأخير (يوم)')+'=Number'))) "layout ${lt}: refill export: customer and phone stay text, purchase count and days late are real numbers (types read back: $rty)" }
      if($pg.PSObject.Properties['error'] -and $pg.error){ Check $false "layout ${lt}: page [$($pg.title)] could not be opened or measured: $($pg.error)" }
      Check ($c.Count -eq 0) "layout ${lt}: page [$($pg.title)] no cut text (in-app measurement; picture $($pg.picture))$(if($c.Count){': ' + (($c | Select-Object -First 5) -join ' ;; ')})"
    }
    if($js.PSObject.Properties['settle']){ }
    $st=StateRead
    if($st -and $st.PSObject.Properties['settle']){ foreach($sl in @($st.settle | Select-Object -Last 25)){ Say "DIAG tablefit: $sl" } }
  }catch{ Check $false "layout sweep ${lt} could not be read or evaluated (a sweep that fails is a FAIL, never INFO): $($_.Exception.Message)" }
}
# l280: duplicate-name refusals in the running app. The app adds a synthetic record to each unique-name table through the same Core calls the add buttons use, adds the same again, and writes the message plus the Arabic text the dialog would show (in-app evidence of the text, not a picture of the dialog).
function DupCheck($lt){
  try{
    $sf=$env:POS_UI_STATE; if(-not $sf){ Say "NOTEXECUTED dup check ${lt}: no state file"; return }
    $df="$sf.dups.json"; Remove-Item $df -ErrorAction SilentlyContinue
    $r=StateCmd 'dups' 'run'
    $end=(Get-Date).AddSeconds(90); while(-not (Test-Path $df) -and (Get-Date) -lt $end){ Start-Sleep -Milliseconds 700 }
    if(-not (Test-Path $df)){ Say "NOTEXECUTED dup check ${lt}: the app wrote no result in 90 s"; return }
    Start-Sleep -Milliseconds 500
    $js=Get-Content $df -Raw | ConvertFrom-Json
    Copy-Item -Path $df -Destination (Join-Path $OutDir "dups-$lt.json") -ErrorAction SilentlyContinue
    foreach($it in @($js.items)){
      Say "DIAG dup check ${lt}: [$($it.path)] exception=$($it.exception) core=[$($it.core_message)] shown=[$($it.shown)] arabic=[$($it.arabic_text)] ui_arabic=$($it.ui_language_arabic)"
      Check (($it.exception -eq 'InvalidOperationException') -and $it.message_matches) "dup check ${lt}: [$($it.path)] the second add is refused with the clear message (not a raw database error)"
      Check ([bool]$it.arabic_ok) "dup check ${lt}: [$($it.path)] the message has an Arabic text for the dialog"
    }
  }catch{ Say "INFO dup check ${lt} failed: $($_.Exception.Message)" }
}
if(Login 'owner' $pwOwner 'owner'){
  Start-Sleep 2
  if($env:POS_PRINT_ONLY -eq '1'){ . (Join-Path $PSScriptRoot 'print-only.ps1'); $po=PrintOnlyRun; try{ Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }catch{}; WriteVerdict 'print-only'; exit $po } else { GateOff 'POS_PRINT_ONLY' 'the print-only single-step run' }
  if($env:POS_CART_PROBE -eq '1'){ . (Join-Path $PSScriptRoot 'cart-probe.ps1'); $cp=CartProbeRun; try{ Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }catch{}; WriteVerdict 'cart-probe'; exit $cp } else { GateOff 'POS_CART_PROBE' 'the cart probe run' }
  # l429 (Main, 1:21 PM): the cashier journey sat at 1817, behind the staff block that halted l428 on the items-deny sale, so no run has ever reached it and the BlockClean guard
  # has never executed. This early block runs the journey on a fresh launch, before print, staff and credit, so one dispatch gives us the shift evidence and proves the guard itself.
  # It is additive: nothing else in the script changes, no block is reordered, and the journey itself is untouched. It needs only what the two blocks above it need: the owner login
  # this point already holds, the seeded database from startup, and $pwCash. It creates its own users and, when the roles section did not run, creates cashier1 itself.
  if($env:POS_JOURNEYS_ONLY -eq '1'){ . (Join-Path $PSScriptRoot 'journeys-steps.ps1'); [void](JourneySteps); try{ Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }catch{}; Say "RESULT $(BlockResult $script:fails $script:notexec) journeys-only fails=$($script:fails) notexecuted=$($script:notexec) gates_closed=[$((@($script:closedGates) | Select-Object -Unique) -join ', ')] pixel_claims=$($script:pixelClaims) pixel_refused=$($script:pixelRefused)"; WriteVerdict 'journeys-only'; exit (Verdict) } else { GateOff 'POS_JOURNEYS_ONLY' 'the journeys-only single-step run' }
  # l449 (Main, 3:13 AM): the V7 slice, wired. SliceSalesOpening sat in the tree with no call site since l426, so its 1630.00 and 1680.00 drawer expectations
  # had never been evaluated by any run. It runs here, on a fresh launch and a freshly seeded database, before print, staff and credit, because it asserts the
  # seed's own drawer figure before it sells anything and baseline+50 after its two cash sales; any step that sells first moves both numbers. One dispatch,
  # one RESULT line, and the flow exits at the end of this block.
  if($env:POS_SLICE_V7 -eq '1'){
    $sf0=$script:fails; $sn0=$script:notexec
    try{ SliceSalesOpening }catch{ Say "FAIL V7 slice: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
    $sdf=$script:fails-$sf0; $sdn=$script:notexec-$sn0
    Say "RESULT $(BlockResult $sdf $sdn) slice-v7 fails=$sdf notexecuted=$sdn gates_closed=[$((@($script:closedGates) | Select-Object -Unique) -join ', ')]"
    try{ Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }catch{}
    WriteVerdict 'slice-v7'; exit (Verdict)
  } else { GateOff 'POS_SLICE_V7' 'the V7 sales and opening-stock slice' }

  # l451 (Main, 5:12 AM, approved 5:12 AM): the forced-failure step. It forces each of the eight failures l451
  # shapes, reads the sentence the cashier actually sees, and checks whether any technical text is left on screen.
  # REPORT ONLY: the step keeps its own counters and never touches $script:fails or $script:notexec, so this block
  # cannot move the run's verdict; the L451RESULT line carries the evidence. Two gates, because the automatic
  # backup only arrives on the app's own five-minute tick and wants its own launch.
  if($env:POS_SLICE_L451 -eq '1'){
    foreach($l451f in @('l451-failures.ps1','business-steps.ps1','journeys-steps.ps1')){
      try{ . (Join-Path $PSScriptRoot $l451f) }catch{ Say "INFO l451: could not load $l451f : $($_.Exception.Message)" }
    }
    try{ SliceForcedFailures }catch{ Say "FAIL l451 forced failures: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
    try{ Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }catch{}
    Say "RESULT $(BlockResult $script:fails $script:notexec) slice-l451 fails=$($script:fails) notexecuted=$($script:notexec) gates_closed=[$((@($script:closedGates) | Select-Object -Unique) -join ', ')]"
    WriteVerdict 'slice-l451'; exit (Verdict)
  } else { GateOff 'POS_SLICE_L451' 'the l451 forced-failure step' }
  if($env:POS_SLICE_L451_BACKUP -eq '1'){
    try{ . (Join-Path $PSScriptRoot 'l451-failures.ps1') }catch{ Say "INFO l451: could not load l451-failures.ps1 : $($_.Exception.Message)" }
    try{ SliceForcedBackup }catch{ Say "FAIL l451 forced backup: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
    try{ Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }catch{}
    Say "RESULT $(BlockResult $script:fails $script:notexec) slice-l451-backup fails=$($script:fails) notexecuted=$($script:notexec) gates_closed=[$((@($script:closedGates) | Select-Object -Unique) -join ', ')]"
    WriteVerdict 'slice-l451-backup'; exit (Verdict)
  } else { GateOff 'POS_SLICE_L451_BACKUP' 'the l451 forced-failure step for the automatic backup' }
  if($env:POS_LAYOUT_DETAIL -eq '1'){ . (Join-Path $PSScriptRoot 'layout-detail.ps1'); $ldr=LayoutDetailRun; # l400: the paper step runs in this flow too. It used to sit later in the script, which the layout-detail flow exits before, so the printed paper was never captured. The app is still running here.
  if($env:OFAG_PRINT -ne '0'){ $pf0=$script:fails; $pn0=$script:notexec; $pap0=@(Get-ChildItem $OutDir -Filter 'paper-*.png' -File -ErrorAction SilentlyContinue).Count; try{ $pr=Join-Path $PSScriptRoot 'print-steps.ps1'; if(Test-Path $pr){ . $pr; PrintSteps; # l435 (Main, 4:06 PM): a print block that passes with no page behind it is the same defect as a check that cannot see its subject, so the pages
    # this block wrote are counted here and a block that wrote none fails by name instead of leaving an upload step to warn about an empty path.
    $pap=@(Get-ChildItem $OutDir -Filter 'paper-*.png' -File -ErrorAction SilentlyContinue); $papn=$pap.Count-$pap0
    if($papn -lt 1){ Say "FAIL print evidence: the print block finished but wrote no page picture into the evidence directory ($papn new paper-*.png against $pap0 there before it), so every paper claim above has no page behind it"; $script:fails++ }
    else { Say "PASS print evidence: the print block wrote $papn new page picture(s) into the evidence directory: $((@($pap | Select-Object -First 12 | ForEach-Object { $_.Name + ' ' + $_.Length + 'B' })) -join ', ')" }; $pdf=$script:fails-$pf0; $pdn=$script:notexec-$pn0; Say "RESULT $(BlockResult $pdf $pdn) print fails=$pdf notexecuted=$pdn gates_closed=[$((@($script:closedGates) | Select-Object -Unique) -join ', ')]" } else { Say 'NOTEXECUTED print: print-steps.ps1 not found' } }catch{ Say "FAIL print steps: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ } } else { Say 'NOTEXECUTED print: the paper step was switched off with OFAG_PRINT=0' }
  if($env:OFAG_STAFF -ne '0'){ $sf0=$script:fails; $sn0=$script:notexec; try{ $stf=Join-Path $PSScriptRoot 'staff-steps.ps1'; if(Test-Path $stf){ $mw0=WaitModal 1; if($mw0){ [void](ModalDismiss 'pre-staff') }; . $stf; StaffSteps } else { Say 'NOTEXECUTED staff: staff-steps.ps1 not found' } }catch{ Say "FAIL staff steps: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ } $sdf=$script:fails-$sf0; $sdn=$script:notexec-$sn0; Say "RESULT $(if($sdf -gt 0 -or $sdn -gt 0){'FAILED'}else{'PASSED'}) staff fails=$sdf notexecuted=$sdn" } else { Say 'NOTEXECUTED staff: the staff step was switched off with OFAG_STAFF=0' }
  # l504k (Main, 2:06 AM): the staff accounts window writes its own reading at <POS_UI_STATE>.staff.json, and the only code
  # that copied it sat in LayoutSweep, which a layout-detail dispatch exits before, so the artifact could not tell "not taken"
  # from "taken and not copied" and nothing failed either way. The reading is copied here, where the staff block just ran.
  # l504m (Main, 10:47 AM): until now the only reader of this reading asserted that the file exists, so a window the app
  # itself marked failing passed as a reading. Run 48949069318 carried exactly that: window-readings.json said fails true,
  # edge_state row_cut_at_panel_edge, last row bottom 365 against a panel bottom of 364, and the verdict counted zero
  # failures. The reader and the verdict now live above LayoutSweep ($wRead, $wVerdict) so both call sites share them, the
  # check passes only when the reading exists and reports no failure, and the four selftests below run that same verdict over
  # a failing reading, a clean reading, a path that does not exist, and a reading that carries no fails field at all. The red
  # is proved on a case known to be bad before any run depends on it; the green is proved on a case known to be sound.
  $wSel = Join-Path $env:TEMP ('window-reading-selftest-' + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Force -Path $wSel | Out-Null
  $wCaseFail = Join-Path $wSel 'failing.json'
  Set-Content -LiteralPath $wCaseFail -Value '{"window":"StaffAccountsWindow","rows":7,"rows_visible":7,"row_height":38,"can_scroll_vertical":false,"panel_bottom":364,"last_row_bottom":365,"edge_state":"row_cut_at_panel_edge","fails":true}' -Encoding UTF8
  $wCaseClean = Join-Path $wSel 'clean.json'
  Set-Content -LiteralPath $wCaseClean -Value '{"window":"StaffAccountsWindow","rows":7,"rows_visible":7,"row_height":38,"can_scroll_vertical":false,"panel_bottom":364,"last_row_bottom":364,"edge_state":"inside","fails":false}' -Encoding UTF8
  $wCaseNoField = Join-Path $wSel 'no-fails-field.json'
  Set-Content -LiteralPath $wCaseNoField -Value '{"window":"StaffAccountsWindow","rows":7}' -Encoding UTF8
  $wCaseAbsent = Join-Path $wSel 'absent.json'
  $wTestFail = & $wVerdict (& $wRead $wCaseFail)
  if($wTestFail.pass){ Say 'FAIL window-reading selftest: a reading that says fails true passed the verdict, so a cut window would still pass this run'; $script:fails++ }
  else { Say "PASS window-reading selftest: the verdict fails a reading that says fails true [$($wTestFail.why)]" }
  $wTestClean = & $wVerdict (& $wRead $wCaseClean)
  if($wTestClean.pass){ Say 'PASS window-reading selftest: the verdict passes a reading that exists and reports no failure' }
  else { Say "FAIL window-reading selftest: a clean reading failed the verdict, so the check cannot tell a sound window from a cut one [$($wTestClean.why)]"; $script:fails++ }
  $wTestAbsent = & $wVerdict (& $wRead $wCaseAbsent)
  if($wTestAbsent.pass){ Say 'FAIL window-reading selftest: a path that does not exist passed the verdict, so a missing reading would pass as a reading'; $script:fails++ }
  else { Say "PASS window-reading selftest: the verdict fails a path that does not exist [$($wTestAbsent.why)]" }
  $wTestNoField = & $wVerdict (& $wRead $wCaseNoField)
  if($wTestNoField.pass){ Say 'FAIL window-reading selftest: a reading with no fails field passed the verdict, so a reading that does not report its window cannot be told from a sound one'; $script:fails++ }
  else { Say "PASS window-reading selftest: the verdict fails a reading that carries no fails field [$($wTestNoField.why)]" }
  Remove-Item -LiteralPath $wSel -Recurse -Force -ErrorAction SilentlyContinue
  if($env:OFAG_STAFF -ne '0'){
    $wrf = if($env:POS_UI_STATE){ "$($env:POS_UI_STATE).staff.json" } else { '' }
    $wr = & $wRead $wrf
    $wv = & $wVerdict $wr
    if($wr.ok){
      try{ Copy-Item -LiteralPath $wrf -Destination (Join-Path $OutDir 'window-readings.json') -Force }catch{ Say "FAIL window-reading: could not copy the reading into the evidence directory: $($_.Exception.Message)"; $script:fails++ }
      if(-not (Test-Path -LiteralPath (Join-Path $OutDir 'window-readings.json'))){ Say "FAIL window-reading: the reading exists at $wrf but is not in the evidence directory"; $script:fails++ }
    }
    if($wv.pass){ Say "PASS window-reading: the staff accounts window's own reading reports no failure and is in the artifact as window-readings.json [$($wv.why)]" }
    else { Say "FAIL window-reading: $($wv.why)"; $script:fails++ }
  } else { Say 'NOTEXECUTED window-reading: the staff step was switched off with OFAG_STAFF=0, so no reading was written' }
  if($env:OFAG_CREDIT -eq '1'){ $cf0=$script:fails; $cn0=$script:notexec; try{
    # l417: the credit sale at the till, the customer statement and the drawer proof. This block sits here rather than in the optional business list because the layout-detail
    # flow exits before that list is reached, which is the l414 defect: a step placed after this exit prints nothing and its absence reads as a pass. The staff step above signs
    # out, so the owner is signed back in here, and a shift is opened only when none is open, because the step reads the shift line before the sale and again after it.
    $cb=Join-Path $PSScriptRoot 'business-steps.ps1'
    if(-not (Test-Path $cb)){ Say 'NOTEXECUTED credit-run: business-steps.ps1 not found' } else {
      . $cb
      # l438 (Main, 5:10 PM): the staff block now ends with the owner signed in, so this Login found no login screen and
      # halted the credit block on run 47844514586. The precondition this block needs is a signed-out app, so it is
      # established here rather than assumed: sign out only when the app is not already on the login screen, then sign in.
      try{
        if(ById $main 'LoginUsername' 3){ Say 'INFO credit-run: the app is already on the login screen, so there is nothing to sign out' }
        else {
          $cui=[string](StateCmd 'uistate' 'x'); if($cui){ Say "INFO credit-run: the app is signed in at the end of the staff block [$cui]; signing out so the owner signs in from the login screen" }
          [void](Logout)
        }
      }catch{ Say "INFO credit-run: the sign-out before the owner failed: $($_.Exception.Message); the sign-in below reports what it finds" }
      if(Login 'owner' $pwOwner 'credit-owner'){ Start-Sleep 2
        $csh=[string](ValTxt 'ShiftStatusLabel'); Say "INFO credit-run: shift line at sign-in [$csh]"
        if($csh -like '*لا توجد وردية*'){
          $oc=ById $main 'OpeningCash' 4; if($oc){ try{ $oc.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('0') }catch{} }
          $ob=ById $main 'OpenShiftButton' 4
          if($ob){ try{ $ob.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL credit-run: open shift invoke: $($_.Exception.Message)"; $script:fails++ }; Start-Sleep 2
            $om=FindModal; if($om){ Say "INFO credit-run: dialog after opening a shift [$((@(WinBoxStatics $om)) -join ' / ')]"; [void](BizYes 'credit-openshift') }
            Say "INFO credit-run: shift line after opening [$(ValTxt 'ShiftStatusLabel')]" }
          else { Say 'NOTEXECUTED credit-run: no OpenShiftButton in the tree, so the credit step has no shift to sell in' }
        } else { Say "INFO credit-run: a shift is already open [$csh]" }
        [void](BizEnsureCreditCustomer)
        BizCreditSale
        BizCreditStatement
        BizCreditTillFlow
        $script:creditRan=$true
      } else { Say 'NOTEXECUTED credit-run: the owner could not sign back in after the staff step' }
    }
  }catch{ Say "FAIL credit-run: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
  $cdf=$script:fails-$cf0; $cdn=$script:notexec-$cn0; Say "RESULT $(BlockResult $cdf $cdn) credit fails=$cdf notexecuted=$cdn (own line: a credit fail counts into the run verdict, a credit skip does not, because a skip is a fact about the surface and a fail is a fact about the product)" ; $script:notexec=$cn0 } else { GateOff 'OFAG_CREDIT' 'the credit sale, its statement and the drawer proof' }
  # l425: this block ends with an exit, so every step below it is unreachable in a layout-detail dispatch. Each gated one says so here,
  # by its own flag and the value it read, instead of leaving an absence that later reads as a pass.
  if($env:OFAG_LOYALTY -ne '1'){ GateOff 'OFAG_LOYALTY' 'the loyalty step (its call sits past this block exit)' }
  if($env:OFAG_BUSINESS -ne '1'){ GateOff 'OFAG_BUSINESS' 'the business step list (its call sits past this block exit)' }
  if($env:OFAG_ASK -ne '1'){ GateOff 'OFAG_ASK' 'the ask step (its call sits past this block exit)' }
  # l434 (Main, 2:17 PM: keep the closed-gate lines in every config): the journey block is the one gated step past this exit that had no line here, so in a
  # layout-detail dispatch its absence printed nothing. It says so now, by its own flag, and stays a closed gate rather than a skipped step.
  if($env:OFAG_JOURNEYS -ne '1'){ GateOff 'OFAG_JOURNEYS' 'the journey step (its call sits past this block exit)' }
  # ---- l507m (Main, 15 Dec): payroll, drawer and handover, driven through the app's own command channel ----
  # A run cannot read a promise off a picture, so each of the three verbs the app added answers numbers and each gate below
  # prints the numbers it got. A red line here says whether the app answered wrongly or the harness could not read the answer:
  # an unparsable answer, an error answer and a wrong number are three different lines.
  # The answer shapes are taken from the app's own code at 9f500b1 (src/Pharmacy.Desktop/MainWindow.Narrow.cs), not guessed:
  #   payroll  -> payroll=employee=<id>;month=<yyyy-MM>;base=<n>;commission=<n>;net=<n>;written_bonus=<n>;match=yes|no
  #   drawer   -> drawer=shift=<id>;opened=yes|no;before=<n>;expense=<n>;after=<n>;delta=<n>;expenses=<n>;ok=yes|no
  #   handover -> handover=shift=<id>;cashier=<name>;open=yes|no;expected=<n>;expenses=<n>;notes=<n>;w58=<n>;w80=<n>;w210=<n>;
  #               reason_on_paper=yes|no;note_on_paper=yes|no;signed=yes
  function UpBody($answer,$prefix){
    $s=[string]$answer
    $i=$s.IndexOf($prefix)
    if($i -lt 0){ return $null }
    return $s.Substring($i) }
  function UpKV($answer,$prefix){
    $h=@{}
    $s=[string]$answer
    if($s.StartsWith($prefix)){ $s=$s.Substring($prefix.Length) }
    foreach($kv in ($s -split ';')){
      $m=[regex]::Match([string]$kv,'^(?<k>[a-z0-9_]+)=(?<v>.*)$')
      if($m.Success){ $h[$m.Groups['k'].Value]=$m.Groups['v'].Value }
    }
    return $h }
  function UpNum($h,$k){ $v=[string]$h[$k]; if($v -match '^-?[0-9]+(\.[0-9]+)?$'){ return [double]$v }; return $null }
  # 1. payroll: the number it previews is the number it writes.
  # l507o (Main, 3:12 AM): a month chosen by the harness gave commission=0.00 and written_bonus=0.00, and zero agreeing with zero
  # cannot tell a written bonus from a default. The verb now takes "seed", picks an employee and a month whose commission is real,
  # and says so: seed=yes;rule=<kind>;rule_changed=yes|no;seed_commission=<x.xx>. A month is never passed here, because that is
  # the path that made the assertion hollow.
  $pay=StateCmd 'payroll' 'seed' 300
  Say "INFO payroll answer (seed): [$pay]"
  $payBody=UpBody $pay 'payroll='
  $pWritten=$null; $pMonth=''
  if($null -eq $payBody){ Say "FAIL payroll-seed: the verb answered [$pay], which carries no payroll= result, so the screen cannot be graded from this run"; $script:fails++ }
  else{
    $pv=UpKV $payBody 'payroll='
    Say "DIAG payroll-seed: seed=[$($pv['seed'])] rule=[$($pv['rule'])] rule_changed=[$($pv['rule_changed'])] seed_commission=[$($pv['seed_commission'])] employee=[$($pv['employee'])] existing=[$($pv['existing'])] month=[$($pv['month'])] nonzero=[$($pv['nonzero'])] base=[$($pv['base'])] commission=[$($pv['commission'])] net=[$($pv['net'])] written_bonus=[$($pv['written_bonus'])] match=[$($pv['match'])]"
    if([string]$pv['seed'] -eq 'refused'){
      # l507p: a seed that cannot find a month worth proving now answers with a reason field instead of an exception. That is an
      # answer and it is graded as one, but it is still a red run: without a seeded month there is no non-zero commission and the
      # assertion this step exists for cannot be made.
      Say "FAIL payroll-seed: the seed refused as an answer rather than throwing, reason=[$($pv['reason'])] detail=[$($pv['detail'])] (no month with a real commission was found, so the written-bonus comparison cannot be made this run)"
      $script:fails++
    }
    elseif($pv.ContainsKey('error')){ Say "FAIL payroll-seed: the app answered an error instead of a seed answer: [$pay]"; $script:fails++ }
    else{
      Check ([string]$pv['seed'] -eq 'yes') "payroll-seed: the verb seeded a month instead of being handed one (seed=[$($pv['seed'])] rule=[$($pv['rule'])] rule_changed=[$($pv['rule_changed'])])"
      Check ([string]$pv['existing'] -eq 'no') "payroll-seed: the seeded month was not already drafted, and this field is now computed after the seed resolves the month rather than against the word seed (existing=[$($pv['existing'])] month=[$($pv['month'])])"

      $pSeedComm=UpNum $pv 'seed_commission'; $pComm=UpNum $pv 'commission'; $pBase=UpNum $pv 'base'; $pNet=UpNum $pv 'net'; $pWritten=UpNum $pv 'written_bonus'
      Check ([string]$pv['nonzero'] -eq 'yes') "payroll-seed: the seeded month carries a commission that is not zero (nonzero=[$($pv['nonzero'])] seed_commission=[$($pv['seed_commission'])] commission=[$($pv['commission'])])"
      if($null -eq $pSeedComm -or $null -eq $pComm -or $null -eq $pBase -or $null -eq $pNet -or $null -eq $pWritten){ Say "FAIL payroll-seed: the answer carries a number this run cannot read (seed_commission=[$($pv['seed_commission'])] commission=[$($pv['commission'])] base=[$($pv['base'])] net=[$($pv['net'])] written_bonus=[$($pv['written_bonus'])])"; $script:fails++ }
      else{
        Check ($pSeedComm -gt 0) "payroll-seed: the seed's own commission is above zero, so the comparison below has something to compare (seed_commission=$pSeedComm)"
        Check ($pComm -gt 0) "payroll-seed: the preview saw the same non-zero commission (commission=$pComm seed_commission=$pSeedComm)"
        Check ($pWritten -gt 0) "payroll-seed: the bonus it wrote is above zero, so a written zero cannot pass this (written_bonus=$pWritten commission=$pComm)"
        Check ([string]$pv['match'] -eq 'yes') "payroll-seed: the bonus it wrote is the bonus it previewed on a month with a real commission (base=$pBase commission=$pComm net=$pNet written_bonus=$pWritten match=[$($pv['match'])])"
        Check ($pNet -ge $pBase) "payroll-seed: net is at least the base it started from (base=$pBase net=$pNet)"
        Check ([string]$pv['month'] -match '^[0-9]{4}-[0-9]{2}$') "payroll-seed: the answer names the month it drafted into (month=[$($pv['month']))"
        Check ([string]$pv['employee'] -ne '') "payroll-seed: the answer names the employee it drafted for (employee=[$($pv['employee'])])"
        $pMonth=[string]$pv['month']
      }
    }
  }
  # 1b. the same seeded month again, by name: it is now already drafted, so the verb must report existing=yes, must not draft a
  # second row, and must report the same stored bonus the first call wrote. existing on the seed call itself is not graded,
  # because there the verb compared the literal word "seed" against the payroll table and the answer means nothing.
  if($pMonth -match '^[0-9]{4}-[0-9]{2}$'){
    $pay2=StateCmd 'payroll' $pMonth 300
    Say "INFO payroll answer (second call, already-drafted month $pMonth): [$pay2]"
    $pay2Body=UpBody $pay2 'payroll='
    if($null -eq $pay2Body){ Say "FAIL payroll-existing: the second call answered [$pay2], which carries no payroll= result, so the already-drafted path cannot be graded"; $script:fails++ }
    else{
      $pv2=UpKV $pay2Body 'payroll='
      Say "DIAG payroll-existing: employee=[$($pv2['employee'])] existing=[$($pv2['existing'])] month=[$($pv2['month'])] nonzero=[$($pv2['nonzero'])] base=[$($pv2['base'])] commission=[$($pv2['commission'])] net=[$($pv2['net'])] written_bonus=[$($pv2['written_bonus'])] match=[$($pv2['match'])]"
      if($pv2.ContainsKey('error')){ Say "FAIL payroll-existing: the app answered an error on a month it had already drafted: [$pay2]"; $script:fails++ }
      else{
        Check ([string]$pv2['existing'] -eq 'yes') "payroll-existing: a month that is already drafted is reported as existing rather than thrown on (existing=[$($pv2['existing'])] month=[$($pv2['month']))"
        $pWritten2=UpNum $pv2 'written_bonus'
        if($null -eq $pWritten2){ Say "FAIL payroll-existing: the answer carries no written_bonus this run can read (written_bonus=[$($pv2['written_bonus'])])"; $script:fails++ }
        else{
          Check ([Math]::Abs($pWritten2-$pWritten) -le 0.01) "payroll-existing: it reports the bonus already stored, unchanged by the second call (first=$pWritten second=$pWritten2)"
          Check ($pWritten2 -gt 0) "payroll-existing: the stored bonus it reports is still above zero, so this case is not a zero agreeing with a zero (written_bonus=$pWritten2)"
        }
      }
    }
  }
  else{ Say "FAIL payroll-existing: the seed answer named no usable month, so the already-drafted case could not be driven at all (month=[$pMonth])"; $script:fails++ }
  # 2. drawer: money out of the drawer, and the expectation has to fall by exactly that.
  # l507m gives closure a write side, so this run sets the drawer's starting state instead of inheriting it: close whatever is
  # open, prove nothing is open, then let the drawer verb itself open the shift (its open path), then expense again on that
  # open shift (its existing-shift path), then close and read the reconciliation back after the handover. Every line names the
  # path it came from, so a green run cannot hide one path behind the other.
  # Main, 5:06 AM: a cleanup must not leave invented variance behind. Closing an inherited shift with counted=0 wrote a
  # -1631.00 shortfall into the trial database that nobody asked for, so the run now reads what the shift expects and closes it
  # on exactly that number, which leaves a variance of zero. It proves the drawer is clean with a read, and with a close that
  # the app refuses (a refusal writes nothing), not with a close that records a shortfall.
  $clRead0=StateCmd 'closure' 'read' 60
  Say "INFO drawer path: the drawer before clearing -> [$clRead0]"
  if([string]$clRead0 -match 'state=open'){
    $exp0=[regex]::Match([string]$clRead0,'expected=(?<v>-?[0-9]+)').Groups['v'].Value
    if($exp0 -match '^-?[0-9]+$'){
      $clClear=StateCmd 'closure' ("close=$exp0") 180
      Say "INFO drawer path: closing the inherited shift on its own expected amount ($exp0 minor) so no invented variance is recorded -> [$clClear]"
      Check ([string]$clClear -match 'variance=0') "drawer-state: clearing the inherited shift left no shortfall behind (answer [$clClear])"
    }
    else{ Say "INFO drawer path: the read gave no expected amount [$clRead0], so the run closes nothing and reports whatever state it finds" }
  }
  else{ Say "INFO drawer path: no shift was open, so there is nothing to clear [$clRead0]" }
  $cl1=StateCmd 'closure' 'read' 60
  Say "INFO drawer path: the state after clearing -> [$cl1]"
  Check ([string]$cl1 -match 'closure=none|closure=closed') "drawer-state: the drawer holds no open shift before the run opens its own, so the next call cannot inherit one ([$cl1])"
  $clRefuse=StateCmd 'closure' 'close=0' 120
  Say "INFO drawer path: a close on the clean drawer -> [$clRefuse]"
  Check ([string]$clRefuse -match 'reason=no_open_shift') "drawer-state: a close on a clean drawer is refused rather than closing anything, and a refusal writes no record ([$clRefuse])"
  $clOpen2=StateCmd 'closure' 'open=20000' 120
  Say "INFO drawer-state: opening a shift with 200.00 in it -> [$clOpen2]"
  Check ([string]$clOpen2 -match 'closure=open=opened') "drawer-state: closure opens a shift on a clean drawer (answer [$clOpen2])"
  $oOpening=[regex]::Match([string]$clOpen2,'opening=(?<v>-?[0-9]+)').Groups['v'].Value
  $oExpected=[regex]::Match([string]$clOpen2,'expected=(?<v>-?[0-9]+)').Groups['v'].Value
  $oShift=[regex]::Match([string]$clOpen2,'shift=(?<v>[^;]+)').Groups['v'].Value
  Check ([string]$oOpening -eq '20000' -and [string]$oExpected -eq '20000') "drawer-state: the shift it opened carries the float it was given (opening=[$oOpening] expected=[$oExpected] shift=[$oShift])"
  $script:dShift1=[string]$oShift
  $drw=StateCmd 'drawer' '2500' 300
  Say "INFO drawer answer: [$drw]"
  $drwBody=UpBody $drw 'drawer='
  if($null -eq $drwBody){ Say "FAIL drawer: the verb answered [$drw], which carries no drawer= result, so the expense cannot be graded from this run"; $script:fails++ }
  else{
    $dv=UpKV $drwBody 'drawer='
    Say "DIAG drawer: shift=[$($dv['shift'])] opened=[$($dv['opened'])] before=[$($dv['before'])] expense=[$($dv['expense'])] after=[$($dv['after'])] delta=[$($dv['delta'])] expenses=[$($dv['expenses'])] ok=[$($dv['ok'])]"
    if($dv.ContainsKey('error')){ Say "FAIL drawer: the app answered an error instead of numbers: [$drw]"; $script:fails++ }
    else{
      $dBefore=UpNum $dv 'before'; $dExpense=UpNum $dv 'expense'; $dAfter=UpNum $dv 'after'; $dDelta=UpNum $dv 'delta'
      if($null -eq $dBefore -or $null -eq $dExpense -or $null -eq $dAfter -or $null -eq $dDelta){ Say "FAIL drawer: the answer carries a number this run cannot read (before=[$($dv['before'])] expense=[$($dv['expense'])] after=[$($dv['after'])] delta=[$($dv['delta'])])"; $script:fails++ }
      else{
        Check ([string]$dv['opened'] -eq 'no') "drawer-existing: with a shift the run opened, the drawer verb uses it rather than opening another (opened=[$($dv['opened'])] shift=[$($dv['shift'])] run-opened=[$script:dShift1])"
        Check ([string]$dv['shift'] -eq [string]$script:dShift1) "drawer-existing: it is the shift the run opened (verb shift=[$($dv['shift'])] run shift=[$script:dShift1])"
        Check ([Math]::Abs($dBefore-200.00) -le 0.01) "drawer-existing: the expectation started at the float the run opened with (before=$dBefore expected-from-open=[$oExpected])"
        Check ([string]$dv['ok'] -eq 'yes') "drawer-existing: the expectation fell by exactly the expense (path=existing-shift before=$dBefore expense=$dExpense after=$dAfter delta=$dDelta ok=$($dv['ok']))"
        Check ([Math]::Abs(($dAfter-$dBefore)+$dExpense) -le 0.01) "drawer-existing: before minus after is the expense (before=$dBefore after=$dAfter expense=$dExpense computed=$([Math]::Round($dBefore-$dAfter,2)))"
        Check ([Math]::Abs($dDelta+$dExpense) -le 0.01) "drawer-existing: the delta it reports is the negative of the expense (delta=$dDelta expense=$dExpense)"
        Check ([string]$dv['expenses'] -match '^[0-9]+$' -and [int]$dv['expenses'] -ge 1) "drawer-existing: the expense is on the shift's record (expenses=[$($dv['expenses'])])"
      }
    }
  }
  # 2b. the same verb again on a shift that is already open: the first call has just left one open, so this call can only be
  # the existing-shift path, and it is asserted separately rather than folded into the first.
  $drw2=StateCmd 'drawer' '1500' 300
  Say "INFO drawer answer (second call, same shift): [$drw2]"
  $drw2Body=UpBody $drw2 'drawer='
  if($null -eq $drw2Body){ Say "FAIL drawer-existing-2: the second call answered [$drw2], which carries no drawer= result, so the existing-shift path cannot be graded"; $script:fails++ }
  else{
    $dv2=UpKV $drw2Body 'drawer='
    Say "DIAG drawer-existing-2: shift=[$($dv2['shift'])] opened=[$($dv2['opened'])] before=[$($dv2['before'])] expense=[$($dv2['expense'])] after=[$($dv2['after'])] delta=[$($dv2['delta'])] expenses=[$($dv2['expenses'])] ok=[$($dv2['ok'])]"
    if($dv2.ContainsKey('error')){ Say "FAIL drawer-existing-2: the app answered an error instead of numbers: [$drw2]"; $script:fails++ }
    else{
      Check ([string]$dv2['opened'] -eq 'no') "drawer-existing-2: the second call used the shift that was already open rather than opening another (opened=[$($dv2['opened'])] shift=[$($dv2['shift'])] first-call shift=[$script:dShift1])"
      Check ([string]$dv2['shift'] -eq [string]$script:dShift1) "drawer-existing-2: it is the same shift the first call used, not a second one (second=[$($dv2['shift'])] first=[$script:dShift1])"
      Check ($null -ne (UpNum $dv2 'before') -and $null -ne (UpNum $dv 'after') -and [Math]::Abs((UpNum $dv2 'before')-(UpNum $dv 'after')) -le 0.01) "drawer-existing-2: the second call started from where the first left the expectation (first after=$(UpNum $dv 'after') second before=$(UpNum $dv2 'before'))"
      Check ([string]$dv2['ok'] -eq 'yes') "drawer-existing-2: on an open shift the expectation again fell by exactly the expense (before=[$($dv2['before'])] expense=[$($dv2['expense'])] after=[$($dv2['after'])] delta=[$($dv2['delta'])] ok=[$($dv2['ok'])])"
      Check ([string]$dv2['expenses'] -match '^[0-9]+$' -and [int]$dv2['expenses'] -ge 2) "drawer-existing-2: the shift now carries both expenses (expenses=[$($dv2['expenses'])])"
    }
  }
  # 2c. closure's open= refusal while a shift is open: the refusal is an answer, and it must not disturb the shift the drawer
  # verb opened. The shift stays open through the handover step and is closed after it, so the handover still has its expenses.
  $clOpen=StateCmd 'closure' 'open=10000' 120
  Say "INFO closure open= while a shift is open -> [$clOpen]"
  Check ([string]$clOpen -match 'closure=open=refused;reason=already_open') "closure-open: opening a second shift while one is open is refused as an answer rather than thrown, and the open shift is untouched ([$clOpen])"
  $clRead=StateCmd 'closure' 'read' 60
  Say "INFO closure read after the refusal -> [$clRead]"
  Check ([string]$clRead -match 'closure=open state=open') "closure-open: after the refused open the drawer still holds the open shift ([$clRead])"
  # 3. handover: the sheet's lines at all three paper widths, and whether the reason and the note reached the paper
  $hnd=StateCmd 'handover' 'x' 300
  Say "INFO handover answer: [$hnd]"
  $hndBody=UpBody $hnd 'handover='
  if($null -eq $hndBody){ Say "FAIL handover: the verb answered [$hnd], which carries no handover= result, so the sheet cannot be graded from this run"; $script:fails++ }
  else{
    $hv=UpKV $hndBody 'handover='
    Say "DIAG handover: shift=[$($hv['shift'])] cashier=[$($hv['cashier'])] open=[$($hv['open'])] expected=[$($hv['expected'])] expenses=[$($hv['expenses'])] notes=[$($hv['notes'])] w58=[$($hv['w58'])] w80=[$($hv['w80'])] w210=[$($hv['w210'])] reason_on_paper=[$($hv['reason_on_paper'])] note_on_paper=[$($hv['note_on_paper'])] signed=[$($hv['signed'])]"
    if($hv.ContainsKey('error')){ Say "FAIL handover: the app answered an error instead of numbers: [$hnd]"; $script:fails++ }
    else{
      $h58=UpNum $hv 'w58'; $h80=UpNum $hv 'w80'; $h210=UpNum $hv 'w210'; $hExp=UpNum $hv 'expenses'; $hNote=UpNum $hv 'notes'
      if($null -eq $h58 -or $null -eq $h80 -or $null -eq $h210 -or $null -eq $hExp -or $null -eq $hNote){ Say "FAIL handover: the answer carries a count this run cannot read (w58=[$($hv['w58'])] w80=[$($hv['w80'])] w210=[$($hv['w210'])] expenses=[$($hv['expenses'])] notes=[$($hv['notes'])])"; $script:fails++ }
      else{
        Check ($h58 -gt 0 -and $h80 -gt 0 -and $h210 -gt 0) "handover: the sheet has lines at every paper width (w58=$h58 w80=$h80 w210=$h210 expenses=$hExp notes=$hNote)"
        Check ([string]$hv['open'] -eq 'yes') "handover: the sheet belongs to an open shift (open=[$($hv['open'])] expected=[$($hv['expected'])])"
        Check ([string]$hv['signed'] -eq 'yes') "handover: the sheet is marked signed (signed=[$($hv['signed'])])"
        if($hExp -ge 1){ Check ([string]$hv['reason_on_paper'] -eq 'yes') "handover: the expense reason reached the paper (expenses=$hExp reason_on_paper=[$($hv['reason_on_paper'])])" }
        else { Say 'DIAG handover: this run recorded no expense on the shift, so reason_on_paper is not graded' }
        if($hNote -ge 1){ Check ([string]$hv['note_on_paper'] -eq 'yes') "handover: the shift note reached the paper (notes=$hNote note_on_paper=[$($hv['note_on_paper'])])" }
        else { Say 'DIAG handover: this run left no shift note, so note_on_paper is not graded - the note button is exercised by its own step, not by this one' }
      }
    }
  }
  Say "RESULT-DONE l507n: payroll, drawer (state set by the run, existing-shift path, close and record, open path) and handover driven through the command channel (see the DIAG lines for the numbers)"


  # 3b. close the shift the drawer verb opened, with the counted amount equal to what the app itself says is expected, and read
  # the reconciliation back. This is the path a cashier takes at the end of a shift, and it is the last of the drawer steps
  # because the handover sheet above needs the shift still open and its expenses still on it.
  $hExpMinor=$null
  if($null -ne $hndBody){ $hExpMinor=UpNum (UpKV $hndBody 'handover=') 'expected' }
  if($null -eq $hExpMinor){ Say "FAIL drawer-close: the handover answer carries no expected amount this run can read, so the close has no counted figure to assert against"; $script:fails++ }
  else{
    # the close verb takes counted cash in minor units, and the handover sheet reports major units, so the run converts
    # instead of handing 160.00 to a parameter that means 160 minor. That mistake was in the first version of this step: it
    # closed on 1.60 against an expected 160.00 and the app wrote a closure with a variance of -15840.
    $counted=[long][Math]::Round($hExpMinor*100.0)
    $clClose=StateCmd 'closure' ("close=$counted") 180
    Say "INFO drawer-close path: closing with counted=$counted -> [$clClose]"
    if([string]$clClose -notmatch 'closure=close=closed'){
      Say "FAIL drawer-close: the app did not close the shift, it answered [$clClose]"; $script:fails++ }
    else{
      $cExp=[regex]::Match([string]$clClose,'expected=(?<v>-?[0-9]+)').Groups['v'].Value
      $cCounted=[regex]::Match([string]$clClose,'counted=(?<v>-?[0-9]+)').Groups['v'].Value
      $cVar=[regex]::Match([string]$clClose,'variance=(?<v>-?[0-9]+)').Groups['v'].Value
      $cMode=[regex]::Match([string]$clClose,'mode=(?<v>[^;]+)').Groups['v'].Value
      $cShift=[regex]::Match([string]$clClose,'shift=(?<v>[^;]+)').Groups['v'].Value
      Check ([string]$cShift -eq [string]$script:dShift1) "drawer-close: the shift it closed is the one the drawer verb opened (closed=[$cShift] opened=[$script:dShift1])"
      Check ([string]$cExp -eq [string]$counted) "drawer-close: the expected it closed on is the amount the handover sheet reported, in the same minor units (closed expected=[$cExp] handover expected=[$($hExpMinor)] major = [$counted] minor)"
      Check ([string]$cCounted -eq [string]$counted) "drawer-close: it closed on the counted amount this run gave it (counted=[$cCounted] given=[$counted])"
      Check ([string]$cVar -eq '0') "drawer-close: counting the expected amount leaves a variance of zero (variance=[$cVar])"
      Check ([string]$cMode -ne '') "drawer-close: the reconciliation names the mode it was closed in (mode=[$cMode])"
    }
    $clAfter=StateCmd 'closure' 'read' 60
    Say "INFO drawer-close path: the record after the close -> [$clAfter]"
    Check ([string]$clAfter -match 'closure=closed') "drawer-close: the drawer now holds a closed shift rather than an open one ([$clAfter])"
    Check ([string]$clAfter -match 'state=RECORDED_V1') "drawer-close: the closed record is in its immutable state (state read as [$clAfter])"
    Check ([string]$clAfter -match 'immutable=1') "drawer-close: the record reports itself immutable after the close ([$clAfter])"
    $clAgain=StateCmd 'closure' 'close=0' 120
    Say "INFO drawer-close path: closing again once closed -> [$clAgain]"
    Check ([string]$clAgain -match 'reason=no_open_shift') "drawer-close: with the shift closed, a further close is refused as no_open_shift rather than closing anything twice ([$clAgain])"
  }

  # 3c. the short close: a till counted short of its expectation, closed, and read back. This is the defect Ahmed reported
  # himself, and it has only ever been unit-tested - a genuine shortfall could not be recorded at all, because the read hook
  # treated a non-zero variance as a corrupt snapshot. So the run drives the real path: open with 100.00, take 20.00 out,
  # count 70.00 against an expected 80.00, close, assert the variance the app itself reports, then read the record back and
  # require the same numbers in an immutable snapshot. A shortfall is the one case where zero variance is the wrong answer.
  $clOpen3=StateCmd 'closure' 'open=10000' 120
  Say "INFO drawer-short: opening a shift with 100.00 for the short-close case -> [$clOpen3]"
  Check ([string]$clOpen3 -match 'closure=open=opened') "drawer-short: a clean drawer opens a shift for the short-close case ([$clOpen3])"
  $drwS=StateCmd 'drawer' '2000' 300
  Say "INFO drawer-short: the expense that makes the count short -> [$drwS]"
  $drwSBody=UpBody $drwS 'drawer='
  $afterS=$null
  if($null -ne $drwSBody){ $afterS=UpNum (UpKV $drwSBody 'drawer=') 'after' }
  if($null -eq $afterS){ Say "FAIL drawer-short: the expense answer carries no after amount this run can read, so there is no expected to be short of (answer [$drwS])"; $script:fails++ }
  else{
    $expS=[long][Math]::Round($afterS*100.0)
    $cntS=$expS-1000
    Check ($expS -eq 8000) "drawer-short: the shift expects 80.00 after the 20.00 expense, so the short count is 10.00 (expected=[$expS] minor from after=[$afterS])"
    $clShort=StateCmd 'closure' ("close=$cntS") 180
    Say "INFO drawer-short: closing on $cntS minor ($([Math]::Round($cntS/100.0,2))) against an expected $expS minor -> [$clShort]"
    if([string]$clShort -notmatch 'closure=close=closed'){
      Say "FAIL drawer-short: the app did not close the short till, it answered [$clShort]"; $script:fails++ }
    else{
      $sExp=[regex]::Match([string]$clShort,'expected=(?<v>-?[0-9]+)').Groups['v'].Value
      $sCnt=[regex]::Match([string]$clShort,'counted=(?<v>-?[0-9]+)').Groups['v'].Value
      $sVar=[regex]::Match([string]$clShort,'variance=(?<v>-?[0-9]+)').Groups['v'].Value
      $sMode=[regex]::Match([string]$clShort,'mode=(?<v>[^;]+)').Groups['v'].Value
      Check ([string]$sExp -eq [string]$expS) "drawer-short: the close reports the expected it was short of (expected=[$sExp] run expected=[$expS])"
      Check ([string]$sCnt -eq [string]$cntS) "drawer-short: the close reports the counted amount the cashier gave it (counted=[$sCnt] given=[$cntS])"
      Check ([string]$sVar -eq '-1000') "drawer-short: the close records the shortfall as a negative variance of exactly 10.00 (variance=[$sVar] mode=[$sMode])"
      $clShortRead=StateCmd 'closure' 'read' 60
      Say "INFO drawer-short: the short close read back -> [$clShortRead]"
      Check ([string]$clShortRead -match 'closure=closed') "drawer-short: a till closed short reads back as a closed shift rather than as corruption ([$clShortRead])"
      Check ([string]$clShortRead -match 'state=RECORDED_V1') "drawer-short: the short close is stored in the immutable record state (state read as [$clShortRead])"
      Check ([string]$clShortRead -match 'variance=-1000') "drawer-short: the record still carries the shortfall it was closed on ([$clShortRead])"
      Check ([string]$clShortRead -match 'expected=8000' -and [string]$clShortRead -match 'counted=7000') "drawer-short: the record carries the same expected and counted the close reported ([$clShortRead])"
      Check ([string]$clShortRead -match 'immutable=1') "drawer-short: the record reports itself immutable ([$clShortRead])"
    }
  }
  # 3d. the drawer verb's own open path, now that the close above left the drawer clean. This is the one path the first run
  # could not reach, because it inherited whatever the credit block left open: with nothing open the verb must open the shift
  # itself. It runs last and its shift is left open on purpose, so no negative counted amount is ever handed to the close.
  $clClean=StateCmd 'closure' 'read' 60
  Say "INFO drawer-open path: the drawer before the open -> [$clClean]"
  Check ([string]$clClean -match 'closure=none|closure=closed') "drawer-open: the drawer holds no open shift before this step, so the open path is not being hidden by an inherited one ([$clClean])"
  $drw3=StateCmd 'drawer' '2000' 300
  Say "INFO drawer answer (third call, drawer opens the shift itself): [$drw3]"
  $drw3Body=UpBody $drw3 'drawer='
  if($null -eq $drw3Body){ Say "FAIL drawer-open: the call answered [$drw3], which carries no drawer= result, so the open path cannot be graded"; $script:fails++ }
  else{
    $dv3=UpKV $drw3Body 'drawer='
    Say "DIAG drawer-open: shift=[$($dv3['shift'])] opened=[$($dv3['opened'])] before=[$($dv3['before'])] expense=[$($dv3['expense'])] after=[$($dv3['after'])] delta=[$($dv3['delta'])] expenses=[$($dv3['expenses'])] ok=[$($dv3['ok'])]"
    if($dv3.ContainsKey('error')){ Say "FAIL drawer-open: the app answered an error instead of numbers: [$drw3]"; $script:fails++ }
    else{
      Check ([string]$dv3['opened'] -eq 'yes') "drawer-open: with nothing open the verb opened the shift itself (opened=[$($dv3['opened'])] shift=[$($dv3['shift'])])"
      Check ([string]$dv3['ok'] -eq 'yes') "drawer-open: the expectation fell by exactly the expense on a shift it opened (before=[$($dv3['before'])] expense=[$($dv3['expense'])] after=[$($dv3['after'])] delta=[$($dv3['delta'])] ok=[$($dv3['ok'])])"
      Check ([string]$dv3['expenses'] -match '^[0-9]+$' -and [int]$dv3['expenses'] -eq 1) "drawer-open: the new shift carries this one expense and none of the closed shift's (expenses=[$($dv3['expenses'])])"
      Check ([string]$dv3['shift'] -ne [string]$script:dShift1) "drawer-open: it is a new shift, not the one the run closed ([$($dv3['shift'])] vs closed [$script:dShift1])"
    }
  }
  # 3e. the five command-channel verbs that had only ever been unit-tested, driven in a row and graded on the numbers each
  # one answers. Main, 7:19 AM, gave the protocol and the assertions: the driver writes "<verb>:<name>" into POS_UI_STATE.cmd,
  # the app deletes it and answers in .cmdresult, and the name may be empty. payslip needs the payroll row the seed above
  # drafted, so it comes after it.
  $psA=StateCmd 'payslip' '' 300
  Say "INFO payslip answer: [$psA]"
  $psB=UpBody $psA 'payslip='
  if($null -eq $psB){ Say "FAIL payslip: the verb answered [$psA], which carries no payslip= result, so the slip cannot be graded"; $script:fails++ }
  else{
    $ps=UpKV $psB 'payslip='
    Say "DIAG payslip: payroll=[$($ps['payroll'])] employee=[$($ps['employee'])] month=[$($ps['month'])] base=[$($ps['base'])] commission=[$($ps['commission'])] deduction=[$($ps['deduction'])] net=[$($ps['net'])] adds_up=[$($ps['adds_up'])] rule=[$($ps['rule'])] w58=[$($ps['w58'])] w80=[$($ps['w80'])] w210=[$($ps['w210'])]"
    if($ps.ContainsKey('error')){ Say "FAIL payslip: the app answered an error instead of a slip: [$psA]"; $script:fails++ }
    else{
      Check ([string]$ps['adds_up'] -eq 'yes') "payslip: the slip's own lines add up to its net (adds_up=[$($ps['adds_up'])] base=[$($ps['base'])] commission=[$($ps['commission'])] deduction=[$($ps['deduction'])] net=[$($ps['net'])])"
      $w58=UpNum $ps 'w58'; $w80=UpNum $ps 'w80'; $w210=UpNum $ps 'w210'
      if($null -eq $w58 -or $null -eq $w80 -or $null -eq $w210){ Say "FAIL payslip: the slip carries no line count for every paper width (w58=[$($ps['w58'])] w80=[$($ps['w80'])] w210=[$($ps['w210'])])"; $script:fails++ }
      else{
        # Main, 8:28 AM: the premise was backwards. A reflowing slip wraps less text on wider paper, so it has FEWER lines,
        # which is what the app answered (22 / 21 / 20). Three identical counts would be what clipping looks like, so the
        # assertion now requires that the numbers differ and that they do not grow with the width.
        Check (($w58 -ne $w80) -or ($w80 -ne $w210)) "payslip: the slip reflows across the three paper widths rather than printing one line count at all of them (w58=$w58 w80=$w80 w210=$w210)"
        Check ($w58 -ge $w80 -and $w80 -ge $w210) "payslip: wider paper gives fewer lines rather than more, which is reflow and not growth (w58=$w58 w80=$w80 w210=$w210)"
      }
    }
  }
  $puA=StateCmd 'purchase' '' 300
  Say "INFO purchase answer: [$puA]"
  $puB=UpBody $puA 'purchase='
  if($null -eq $puB){ Say "FAIL purchase: the verb answered [$puA], which carries no purchase= result, so the order cannot be graded"; $script:fails++ }
  else{
    $pu=UpKV $puB 'purchase='
    Say "DIAG purchase: po=[$($pu['po'])] supplier=[$($pu['supplier'])] product=[$($pu['product'])] ordered=[$($pu['ordered'])] received=[$($pu['received'])] outstanding=[$($pu['outstanding'])] state=[$($pu['state'])] replay=[$($pu['replay'])] stock=[$($pu['stock'])] cost=[$($pu['cost'])]"
    if($pu.ContainsKey('error')){ Say "FAIL purchase: the app answered an error instead of an order: [$puA]"; $script:fails++ }
    else{
      Check ([string]$pu['received'] -eq '12') "purchase: the order came back with twelve received (received=[$($pu['received'])] ordered=[$($pu['ordered'])])"
      Check ([string]$pu['outstanding'] -eq '0') "purchase: nothing is left outstanding on it (outstanding=[$($pu['outstanding'])])"
      $puM=[regex]::Match([string]$pu['stock'],'^(?<a>-?[0-9]+)->(?<b>-?[0-9]+)$')
      if(-not $puM.Success){ Say "FAIL purchase: the answer carries no stock before-and-after this run can read (stock=[$($pu['stock'])])"; $script:fails++ }
      else{
        $puDelta=[double]$puM.Groups['b'].Value-[double]$puM.Groups['a'].Value
        Check ([Math]::Abs($puDelta-12) -le 0.01) "purchase: stock rose by exactly the twelve it received (stock=[$($pu['stock'])] delta=$puDelta)"
      }
    }
  }
  $rvA=StateCmd 'receive' '' 300
  Say "INFO receive answer: [$rvA]"
  $rvB=UpBody $rvA 'receive='
  if($null -eq $rvB){ Say "FAIL receive: the verb answered [$rvA], which carries no receive= result, so the receipt cannot be graded"; $script:fails++ }
  else{
    $rv=UpKV $rvB 'receive='
    Say "DIAG receive: product=[$($rv['product'])] units=[$($rv['units'])] stock=[$($rv['stock'])] delta=[$($rv['delta'])] cost=[$($rv['cost'])]"
    if($rv.ContainsKey('error')){ Say "FAIL receive: the app answered an error instead of a receipt: [$rvA]"; $script:fails++ }
    else{ Check ([string]$rv['delta'] -eq '10') "receive: the receipt moved stock by exactly the ten units it received (delta=[$($rv['delta'])] units=[$($rv['units'])] stock=[$($rv['stock'])])" }
  }
  $rdA=StateCmd 'receivedraft' '' 300
  Say "INFO receivedraft answer: [$rdA]"
  $rdB=UpBody $rdA 'receivedraft='
  if($null -eq $rdB){ Say "FAIL receivedraft: the verb answered [$rdA], which carries no receivedraft= result, so the draft cannot be graded"; $script:fails++ }
  else{
    $rd=UpKV $rdB 'receivedraft='
    Say "DIAG receivedraft: supplier=[$($rd['supplier'])] product=[$($rd['product'])] lines=[$($rd['lines'])] units=[$($rd['units'])] stock=[$($rd['stock'])] delta=[$($rd['delta'])]"
    if($rd.ContainsKey('error')){ Say "FAIL receivedraft: the app answered an error instead of a draft: [$rdA]"; $script:fails++ }
    else{ Check ([string]$rd['delta'] -eq '7') "receivedraft: the draft moved stock by exactly the seven units it asks for (delta=[$($rd['delta'])] lines=[$($rd['lines'])] stock=[$($rd['stock'])])" }
  }
  $rxA=StateCmd 'reportexport' 'salesshifts' 300
  Say "INFO reportexport answer: [$rxA]"
  $rxB=UpBody $rxA 'reportexport='
  if($null -eq $rxB){ Say "FAIL reportexport: the verb answered [$rxA], which carries no reportexport= result, so the workbook cannot be graded"; $script:fails++ }
  else{
    $rx=UpKV $rxB 'reportexport='
    Say "DIAG reportexport: report=[$($rx['report'])] file=[$($rx['file'])] sheets=[$($rx['sheets'])] sheet=[$($rx['sheet'])] rows=[$($rx['rows'])] cols=[$($rx['cols'])] bytes=[$($rx['bytes'])] header=[$($rx['header'])]"
    if($rx.ContainsKey('error')){ Say "FAIL reportexport: the app answered an error instead of a workbook: [$rxA]"; $script:fails++ }
    else{
      $rxRows=UpNum $rx 'rows'; $rxCols=UpNum $rx 'cols'; $rxBytes=UpNum $rx 'bytes'
      if($null -eq $rxRows -or $null -eq $rxCols -or $null -eq $rxBytes){ Say "FAIL reportexport: the answer carries a count this run cannot read (rows=[$($rx['rows'])] cols=[$($rx['cols'])] bytes=[$($rx['bytes'])])"; $script:fails++ }
      else{
        Check ($rxRows -gt 0) "reportexport: the workbook holds rows (rows=$rxRows sheet=[$($rx['sheet'])])"
        Check ($rxCols -gt 0) "reportexport: the workbook holds columns (cols=$rxCols)"
        Check ($rxBytes -gt 0) "reportexport: the workbook was written to disk with a real size (bytes=$rxBytes file=[$($rx['file'])])"
      }
    }
  }
  # an unknown report name must refuse rather than write an empty workbook that reads like a pass
  $rxBad=StateCmd 'reportexport' 'notareport' 300
  Say "INFO reportexport answer (unknown name): [$rxBad]"
  Check ([string]$rxBad -match 'error:|unknown|غير معروف|refused') "reportexport-unknown: an unknown report name is refused rather than exported as an empty workbook ([$rxBad])"

  # ---- l507r (Main, 15 Dec): the shift bar, photographed, and the picture itself checked ----
  # The bar is SalesShiftPanel on the sale tab, and its ids are the app's own, read out of MainWindow.xaml at this pin.
  # Three harness errors are fixed here and all three were mine. The first version named ShiftLabel, ShiftExpected and ShiftEq,
  # which the app has never had. The second looked for a control called SalesTab, which does not exist either, so it never
  # brought the sale page up and found 0 of 11. The third is the one that matters most: it would have called the bar present
  # while it sat at y=1212 on a 1080 screen, because presence in the tree is not visibility on screen. So this step now
  # (a) brings the sale page up through the rail the way the V7 steps do, (b) requires each of the four controls the bar
  # cannot do without to be inside the window's own rectangle, and (c) after the picture is taken, reads the picture back and
  # requires ink inside the bar's own box. A picture of a blank area fails, which is the whole point of taking it.
  $sbIds=@('ShiftTitle','ShiftStatusLabel','OpenShiftButton','OpeningCash','CountedCash','CloseShiftButton','ShiftHandoverButton','ShiftNoteButton','DrawerExpenseAmount','DrawerExpenseReason','DrawerExpenseButton')
  $sbRequired=@('ShiftStatusLabel','CloseShiftButton','ShiftNoteButton','DrawerExpenseButton')
  $sbScale=[string]$env:POS_DISPLAY_SCALE
  $sbFound=@(); $sbRects=@(); $sbMissing=@($sbRequired)
  foreach($sbTry in 1,2){
    $sbFound=@(); $sbRects=@()
    foreach($sbId in $sbIds){
      $sbEl=$null; try{ $sbEl=ById $main $sbId 3 }catch{}
      if($sbEl){ $sbFound+=$sbId; $r=$sbEl.Current.BoundingRectangle; $sbRects+="$sbId=$((SafeI $r.X)),$((SafeI $r.Y)) $((SafeI $r.Width))x$((SafeI $r.Height))" }
    }
    Say "DIAG shiftbar: attempt $sbTry at scale [$sbScale] found $($sbFound.Count) of $($sbIds.Count) controls [$($sbFound -join ', ')]"
    Say "DIAG shiftbar: attempt $sbTry rects [$($sbRects -join ' | ')]"
    $sbMissing=@($sbRequired | Where-Object { $sbFound -notcontains $_ })
    if($sbMissing.Count -eq 0){ break }
    if($sbTry -eq 1){
      Say "INFO shiftbar: the bar is not in the tree, so the sale page is not up; bringing it up through the rail the way the V7 steps do and looking again"
      $sbNav=$false; try{ $sbNav=NavTo @('البيع','Sales') 'shiftbar' 'StockGrid' }catch{ Say "INFO shiftbar: the navigation threw [$($_.Exception.Message)]" }
      Say "INFO shiftbar: the sale page navigation answered [$sbNav]"
    }
  }
  if($sbMissing.Count -gt 0){
    Say "FAIL shiftbar-picture: after bringing the sale page up, $($sbMissing.Count) of the four controls the bar cannot do without are still not in the window tree [$($sbMissing -join ', ')] (found $($sbFound.Count) of $($sbIds.Count): [$($sbFound -join ', ')]), so the bar was not photographed and the overlap claim stays measured rather than seen"
    $script:fails++
  }
  else{
    $wr=$main.Current.BoundingRectangle
    Say "DIAG shiftbar: window x=$((SafeI $wr.X)) y=$((SafeI $wr.Y)) w=$((SafeI $wr.Width)) h=$((SafeI $wr.Height))"
    $sbOutside=@(); $sbBoxL=[double]::MaxValue; $sbBoxT=[double]::MaxValue; $sbBoxR=[double]::MinValue; $sbBoxB=[double]::MinValue
    foreach($sbId in $sbRequired){
      $e=$null; try{ $e=ById $main $sbId 3 }catch{}
      if(-not $e){ $sbOutside+=$sbId; Say "DIAG shiftbar: $sbId vanished between the scan and the visibility check"; continue }
      $r=$e.Current.BoundingRectangle
      $inWin=($r.Width -gt 0 -and $r.Height -gt 0 -and $r.X -ge $wr.X -and $r.Y -ge $wr.Y -and ($r.X+$r.Width) -le ($wr.X+$wr.Width) -and ($r.Y+$r.Height) -le ($wr.Y+$wr.Height))
      Say "DIAG shiftbar: $sbId at $((SafeI $r.X)),$((SafeI $r.Y)) $((SafeI $r.Width))x$((SafeI $r.Height)) inside-window=[$(if($inWin){'yes'}else{'no'})]"
      if(-not $inWin){ $sbOutside+=$sbId }
      if($r.X -lt $sbBoxL){ $sbBoxL=$r.X }; if($r.Y -lt $sbBoxT){ $sbBoxT=$r.Y }
      if(($r.X+$r.Width) -gt $sbBoxR){ $sbBoxR=$r.X+$r.Width }; if(($r.Y+$r.Height) -gt $sbBoxB){ $sbBoxB=$r.Y+$r.Height }
    }
    Say "DIAG shiftbar: the bar's own box is x=[$([int]$sbBoxL)] y=[$([int]$sbBoxT)] to x=[$([int]$sbBoxR)] y=[$([int]$sbBoxB)]"
    if($sbOutside.Count -gt 0){
      Say "FAIL shiftbar-visible: $($sbOutside.Count) of the four controls are in the tree but not inside the window's rectangle [$($sbOutside -join ', ')], so a picture of the window cannot show them and presence was being read as visibility"
      $script:fails++
    }
    else{
      # Main, 7:11 AM: the row count has to be read on a freshly opened page with no scrolling, so the step no longer
      # scrolls anything into view. The bar is docked in the sale tab's own row now, so it is on screen without help.
      Start-Sleep -Milliseconds 800
      Shot 'shiftbar'
      $sbPng=Join-Path $OutDir 'shiftbar.png'
      if(-not (Test-Path $sbPng)){ Say "FAIL shiftbar-picture: the screenshot step wrote no file at [$sbPng], so there is no picture to look at"; $script:fails++ }
      else{
        try{
          Add-Type -AssemblyName System.Drawing -ErrorAction SilentlyContinue
          $vs=[System.Windows.Forms.SystemInformation]::VirtualScreen
          $img=[System.Drawing.Image]::FromFile($sbPng)
          $bmp2=New-Object System.Drawing.Bitmap $img
          $sample={
            param($L,$T,$R,$B)
            $bx=[int]([Math]::Max(0,$L-$vs.Left)); $by=[int]([Math]::Max(0,$T-$vs.Top))
            $bw=[int]([Math]::Min($img.Width-$bx,$R-$L)); $bh=[int]([Math]::Min($img.Height-$by,$B-$T))
            $seen=@{}; $tot=0
            if($bw -gt 4 -and $bh -gt 4){
              for($py=$by; $py -lt ($by+$bh); $py+=3){ for($px=$bx; $px -lt ($bx+$bw); $px+=3){ $c=$bmp2.GetPixel($px,$py); $k="$($c.R),$($c.G),$($c.B)"; $seen[$k]=1; $tot++ } }
            }
            return @{ bx=$bx; by=$by; bw=$bw; bh=$bh; distinct=$seen.Count; total=$tot }
          }
          Say "DIAG shiftbar: picture [$sbPng] is $($img.Width)x$($img.Height)"
          $bar=& $sample $sbBoxL $sbBoxT $sbBoxR $sbBoxB
          Say "DIAG shiftbar: the bar's box in the picture is x=[$($bar.bx)] y=[$($bar.by)] w=[$($bar.bw)] h=[$($bar.bh)]; $($bar.distinct) distinct colours over $($bar.total) sampled pixels"
          if($bar.bw -le 4 -or $bar.bh -le 4 -or $bar.distinct -lt 6){
            Say "FAIL shiftbar-picture: the bar's own box in the picture is x=[$($bar.bx)] y=[$($bar.by)] w=[$($bar.bw)] h=[$($bar.bh)] with $($bar.distinct) distinct colours, which is a blank area and not the bar, so the overlap claim is still unseen"
            $script:fails++
          }
          else{
            # Main, 6:08 AM: the picture has to show the stock grid as well, because the two-row bar exists so that the grid is
            # visible again on the sale tab. A bar photographed over an empty page would pass a bar-only check and still lose the
            # thing the change was made for, so the grid gets the same treatment: inside the window, and ink inside its own box.
            $gEl=$null; try{ $gEl=ById $main 'StockGrid' 4 }catch{}
            if(-not $gEl){
              Say 'FAIL shiftbar-picture: the stock grid (StockGrid) is not in the window tree at all, so the picture cannot show that the sale page still lists stock'
              $script:fails++
            }
            else{
              $gr=$gEl.Current.BoundingRectangle
              $gIn=($gr.Width -gt 0 -and $gr.Height -gt 0 -and $gr.Y -ge $wr.Y -and ($gr.Y+$gr.Height) -le ($wr.Y+$wr.Height) -and ($gr.X+$gr.Width) -le ($wr.X+$wr.Width))
              Say "DIAG shiftbar: StockGrid at $((SafeI $gr.X)),$((SafeI $gr.Y)) $((SafeI $gr.Width))x$((SafeI $gr.Height)) inside-window=[$(if($gIn){'yes'}else{'no'})]"
              $grd=& $sample $gr.X $gr.Y ($gr.X+$gr.Width) ($gr.Y+$gr.Height)
              Say "DIAG shiftbar: the grid's box in the picture is x=[$($grd.bx)] y=[$($grd.by)] w=[$($grd.bw)] h=[$($grd.bh)]; $($grd.distinct) distinct colours over $($grd.total) sampled pixels"
              if(-not $gIn){ Say 'FAIL shiftbar-picture: the stock grid is in the tree but not inside the window rectangle, so a picture of the window cannot show it'; $script:fails++ }
              elseif($grd.distinct -lt 6){ Say "FAIL shiftbar-picture: the grid's box in the picture holds $($grd.distinct) distinct colours, so the page above the bar is blank and the stock list is not on screen"; $script:fails++ }
              else{
                Say "PASS shiftbar-picture: at scale [$sbScale] the bar is in the picture with $($bar.distinct) distinct colours in its own box and the stock grid above it with $($grd.distinct), $($sbFound.Count) of $($sbIds.Count) controls present and all four required controls inside the window"
                # Main, 7:11 AM: two product rows have to be on screen above the bar at 100 scale, on a freshly opened page with no
                # scrolling. Presence of the grid is not enough - the rows are the thing a cashier reads.
                $rowEls=@(); try{ $rowCond=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem); $rowEls=@($gEl.FindAll($TS::Descendants,$rowCond)) }catch{ Say "INFO shiftbar: reading the grid's rows threw [$($_.Exception.Message)]" }
                $visRows=@()
                foreach($re in $rowEls){
                  try{ $rr=$re.Current.BoundingRectangle }catch{ continue }
                  if($rr.Height -gt 4 -and $rr.Width -gt 4 -and $rr.Y -ge $wr.Y -and ($rr.Y+$rr.Height) -le ($wr.Y+$wr.Height) -and ($rr.Y+$rr.Height) -le ($sbBoxT+2)){ $visRows+="$((SafeI $rr.X)),$((SafeI $rr.Y)) $((SafeI $rr.Width))x$((SafeI $rr.Height))" }
                }
                Say "DIAG shiftbar: the grid holds $($rowEls.Count) row element(s); $($visRows.Count) of them are on screen above the bar [$($visRows -join ' | ')]"
                $needRows=1; if([string]$sbScale -eq '100'){ $needRows=2 }
                if($visRows.Count -lt $needRows){ Say "FAIL shiftbar-rows: $($visRows.Count) product row(s) are on screen above the bar at scale [$sbScale] and this run needs $needRows; the grid is present but a cashier cannot read the stock from it"; $script:fails++ }
                else{ Say "PASS shiftbar-rows: $($visRows.Count) product row(s) are on screen above the bar at scale [$sbScale] on a freshly opened page with no scrolling (needed $needRows)" }
              }
            }
          }
          $bmp2.Dispose(); $img.Dispose()
        }catch{ Say "FAIL shiftbar-picture: the picture could not be read back to check it for ink: [$($_.Exception.Message)]"; $script:fails++ }
      }
    }
  }

  # ---- l508d (Main, 7:19 AM): the update path driven end to end against the probe, opt-in with POS_UPDATE_PROBE_TEST=1 ----
  # The app closes itself on apply and on rollback, so every step that follows one has to relaunch the same exe path and wait for
  # a window before it sends the next verb. A step that did not would write into a command file nobody is reading and then grade
  # a stale answer, which is the shape of failure this whole night has been about.
  if(([string]$env:POS_UPDATE_PROBE_TEST) -eq '1'){
    # l508g (Main, 8:41 AM, 15 December): the build this probe run started is read off the exe it launches instead of being written
    # into three checks. The three checks below named 1.0.147.8478, the l508d candidate, so any later pin would have failed all three
    # on a build that was right - the same fault the pin block was fixed for, a gate that names one build's literal.
    $probeCand=''
    try{ $probeCand=[string]([System.Diagnostics.FileVersionInfo]::GetVersionInfo($exe)).ProductVersion }catch{ $probeCand='' }
    if($probeCand -match '^\d+\.\d+\.\d+\.\d+'){ $probeCand=$Matches[0] }
    if($probeCand.Length -eq 0){ Say "FAIL update-probe: the exe at [$exe] reported no ProductVersion, so this block has no build of its own to assert the round trip against and every version check below would be graded against nothing"; $script:fails++ }
    else{ Say "DIAG update-probe: the build this run started reads [$probeCand] from its own ProductVersion, and the probe manifest is expected to offer 9.9.9.0"; }
    function RelaunchProbe($tag){
      $exited=$false; try{ $exited=$script:p.WaitForExit(90000) }catch{}
      if(-not $exited -and -not $script:p.HasExited){ Say "FAIL ${tag}: the app did not leave the file within 90 s, so the swap cannot complete"; $script:fails++; return $false }
      Say "PASS ${tag}: the app exited on its own (exit code $($script:p.ExitCode))"
      # the manifest variable is cleared BEFORE the relaunch so the new build starts without an update check in force; the
      # first version cleared it after, which meant the relaunched app checked for an update at startup during the very step
      # that is supposed to be testing the swapped build.
      if($tag -eq 'update-apply'){ $env:POS_UPDATE_MANIFEST_URL='' }
      Start-Sleep -Seconds 3
      $script:p=Start-Process -FilePath $exe -PassThru
      $script:main=$null; $end=(Get-Date).AddSeconds(240)
      do{ foreach($w in (TopWins $script:p.Id)){ if($w.Current.ClassName -ne '#32770' -and $w.Current.Name){ $script:main=$w } }; if(-not $script:main){ Start-Sleep -Milliseconds 400 } }while(-not $script:main -and (Get-Date) -lt $end)
      if(-not $script:main){
        $seen=@(); try{ foreach($w in (TopWins $script:p.Id)){ $seen+="class=[$([string]$w.Current.ClassName)] name=[$([string]$w.Current.Name)]" } }catch{}
        $exitedNow='no'; try{ $exitedNow=[string]$script:p.HasExited }catch{}
        Say "DIAG ${tag}: after the relaunch the process exited=[$exitedNow] and the top-level windows were [$($seen -join ' | ')]"
        Say "FAIL ${tag}: no window came up after relaunching [$exe]"; $script:fails++; return $false }
      Say "PASS ${tag}: relaunched from [$exe] and the window is up [$($script:main.Current.Name)]"
      Start-Sleep -Seconds 2
      return $true
    }
    # l508h (Main, 8:47 AM, 15 December): the payload is 64 MB now and the app streams it to disk, so the three update verbs get
    # 600 s instead of 90 s. StateCmd's third argument counts 0.3 s polls, so 300 was 90 s: enough for the 5 MB framework-dependent
    # zip, not enough for a self-contained one on a shared runner, and a staging timeout would have read as a build fault.
    $ustA=StateCmd 'updatestage' '' 2000
    Say "INFO updatestage answer: [$ustA]"
    $ustB=UpBody $ustA 'updatestage='
    if($null -eq $ustB){ Say "FAIL updatestage: the verb answered [$ustA], which carries no updatestage= result"; $script:fails++ }
    else{
      $ust=UpKV $ustB 'updatestage='
      Say "DIAG updatestage: decision=[$($ust['decision'])] manifest_version=[$($ust['manifest_version'])] running=[$($ust['running'])] key=[$($ust['key'])] state=[$($ust['state'])] why=[$($ust['why'])]"
      Check ([string]$ust['decision'] -eq 'update') "updatestage: the probe manifest is offered as an update (decision=[$($ust['decision'])] why=[$($ust['why'])])"
      Check ([string]$ust['manifest_version'] -eq '9.9.9.0') "updatestage: it names the probe's version (manifest_version=[$($ust['manifest_version'])])"
      Check ([string]$ust['running'] -eq $probeCand) "updatestage: it names the build that is running (running=[$($ust['running'])] expected=[$probeCand])"
      Check ([string]$ust['key'] -eq '64AD-DB21-68A8-9B98') "updatestage: the key it verified against is the pinned one (key=[$($ust['key'])])"
    }
    $uapA=StateCmd 'updateapply' '' 2000
    Say "INFO updateapply answer: [$uapA]"
    $uapB=UpBody $uapA 'updateapply='
    if($null -eq $uapB){ Say "FAIL updateapply: the verb answered [$uapA], which carries no updateapply= result"; $script:fails++ }
    else{
      $uap=UpKV $uapB 'updateapply='
      Say "DIAG updateapply: state=[$($uap['state'])] running_before=[$($uap['running_before'])] why=[$($uap['why'])] path=[$($uap['path'])]"
      Check ([string]$uap['state'] -eq 'swapped') "updateapply: the swap reported itself done (state=[$($uap['state'])] why=[$($uap['why'])])"
      Check ([string]$uap['running_before'] -eq $probeCand) "updateapply: it swapped away from the build this run started (running_before=[$($uap['running_before'])] expected=[$probeCand])"
    }
    if(RelaunchProbe 'update-apply'){
      $env:POS_UPDATE_MANIFEST_URL=''
      $ab1=StateCmd 'about' '' 300
      Say "INFO about answer after apply: [$ab1]"
      $ab1B=UpBody $ab1 'about='
      $ab1V=''; if($null -ne $ab1B){ $ab1V=[string](UpKV $ab1B 'about=')['version'] }
      Say "DIAG about after apply: version=[$ab1V]"
      Check ($ab1V -eq '9.9.9.0') "update-apply: the running build after the swap is the probe's 9.9.9.0 (version=[$ab1V])"
      $urbA=StateCmd 'updaterollback' '' 2000
      Say "INFO updaterollback answer: [$urbA]"
      $urbB=UpBody $urbA 'updaterollback='
      if($null -eq $urbB){ Say "FAIL updaterollback: the verb answered [$urbA], which carries no updaterollback= result"; $script:fails++ }
      else{
        $urb=UpKV $urbB 'updaterollback='
        Say "DIAG updaterollback: state=[$($urb['state'])] running_before=[$($urb['running_before'])] why=[$($urb['why'])] path=[$($urb['path'])] key=[$($urb['key'])]"
        Check ([string]$urb['state'] -eq 'swapped') "updaterollback: the rollback reported itself done (state=[$($urb['state'])] why=[$($urb['why'])])"
        Check ([string]$urb['running_before'] -eq '9.9.9.0') "updaterollback: it rolled back from the probe build (running_before=[$($urb['running_before'])])"
        # l508i (Main, 9:47 AM, 15 December): the rollback is its own operation now, so its answer carries kept= and the disk carries the
        # three files the operation is about. Asserting only the version would leave the shape of the swap unproved.
        Check ([string]$urb['kept'] -eq 'yes') "updaterollback: it reports the replaced build kept (kept=[$($urb['kept'])])"
      }
      if(RelaunchProbe 'update-rollback'){
        # the three files, read off the disk rather than taken from the answer: the build that was replaced sits beside the exe as
        # .rejected, the backup was consumed by the rollback so .old is gone, and the exe in place is the candidate again.
        $rejPath=$exe + '.rejected'; $oldPath=$exe + '.old'
        $rejOk=Test-Path -LiteralPath $rejPath
        $rejVer=''
        if($rejOk){ try{ $rejVer=[string]([System.Diagnostics.FileVersionInfo]::GetVersionInfo($rejPath)).ProductVersion }catch{ $rejVer='' }; if($rejVer -match '^\d+\.\d+\.\d+\.\d+'){ $rejVer=$Matches[0] } }
        $oldLeft=Test-Path -LiteralPath $oldPath
        Say "DIAG update-rollback on disk: rejected=[$rejOk] rejected_version=[$rejVer] old_left=[$oldLeft] exe=[$exe]"
        Check $rejOk "update-rollback: the replaced build was kept beside the exe as .rejected"
        Check ($rejVer -eq '9.9.9.0') "update-rollback: the file kept as .rejected is the probe build (rejected_version=[$rejVer])"
        Check (-not $oldLeft) "update-rollback: .old is gone, so the backup was consumed by the rollback instead of being left behind"
        $ab2=StateCmd 'about' '' 300
        Say "INFO about answer after rollback: [$ab2]"
        $ab2B=UpBody $ab2 'about='
        $ab2V=''; $ab2K=''
        if($null -ne $ab2B){ $ab2KV=UpKV $ab2B 'about='; $ab2V=[string]$ab2KV['version']; $ab2K=[string]$ab2KV['key'] }
        Say "DIAG about after rollback: version=[$ab2V] key=[$ab2K]"
        Check ($ab2V -eq $probeCand) "update-rollback: the running build is the candidate again (version=[$ab2V] expected=[$probeCand])"
        Check ($ab2K -eq '64AD-DB21-68A8-9B98') "update-rollback: the pinned key is unchanged after the round trip (key=[$ab2K])"
      }
    }
  }

  # ---- l506w/l507a: the swap on close, on a real Windows machine (opt-in: POS_UPDATE_SWAP_TEST=1) ----
  # Everything above proves the download, the signature and the staging. None of it proves the step a pharmacist feels: the program closing, the new exe
  # taking the old one's place, and the new build starting by itself. That used to need a person at a keyboard; it does not. It lives here, inside the
  # layout-detail flow and before its exit, because that is the flow a swap run is dispatched in: past the exit nothing runs, so a block down there would
  # have left a green run that proved nothing.
  if(([string]$env:POS_UPDATE_SWAP_TEST) -eq '1'){
    try{
      $exe=([string]$p.Path); $pname=[System.IO.Path]::GetFileNameWithoutExtension($exe)
      $vBefore=([string]([System.Diagnostics.FileVersionInfo]::GetVersionInfo($exe).ProductVersion))
      $logU=Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL\update-check.log'
      Say "DIAG swap: exe [$exe] version before [$vBefore]; log [$logU]"
      $staged=@()
      # a staged build counts whether the first press recorded it (state=staged) or the ready branch resumed it (state=staged_resumed):
      # the second case means the first press threw and a later press completed it, which still leaves a build ready to install.
      if(Test-Path $logU){ $staged=@(Get-Content $logU | Where-Object { $_ -like '*update_install state=staged *' -or $_ -like '*update_install state=staged_resumed *' }) }
      $want=''; $sent=''
      if($staged.Count -ge 1){
        # The five-step gates earlier in this same flow already pressed the offer and staged the build. Pressing again would hit a disabled button and fail
        # the Invoke for the wrong reason, so this step starts from the record instead of repeating a press that already happened.
        Say 'swap: the build was already staged by the earlier steps, so this block does not press the offer again'
        # read the header here too, so the ready sentence this block relies on is the one on screen now and not a variable left
        # over from the five-step gates twenty minutes earlier
        $h=StateCmd 'header' 'open'; $mh=[regex]::Match([string]$h,'text=(?<t>.*)$'); if($mh.Success){ $sent=$mh.Groups['t'].Value }
        Say "DIAG swap: header at the skip path reads [$sent]"
      } else {
        # l507b (Main, 14 Dec): this branch used to reach for FindWinWith, a helper defined at line 2409, below the layout-detail
        # flow's own exit, so inside the flow this block lives in it did not exist and the block died on its second statement.
        # The presses go through the app's own verb instead, the same one the five-step gates above use, which needs no window handle.
        $pC=StateCmd 'press' 'HeaderUpdateCheck' 100
        Say "DIAG swap: check press answered [$pC]"
        Check ($pC.Contains('press=HeaderUpdateCheck;found=yes;kind=Button;enabled=yes;invoked=yes')) "swap: the check button answered the press verb [$pC]"
        Start-Sleep -Seconds 2
        # one press, not a loop: StateCmd re-issues the command each call, so a loop here would press repeatedly
        $pO=StateCmd 'press' 'HeaderUpdateOffer' 200
        Say "DIAG swap: offer press answered [$pO]"
        if(-not $pO.Contains('found=yes')){ Say 'NOTEXECUTED swap: no offer button appeared, so the published manifest does not offer a newer build than this one' }
        else{
          Check ($pO.Contains('enabled=yes;invoked=yes')) "swap: the offer button took the press [$pO]"
          $sent=''
          for($k=0;$k -lt 90;$k++){ Start-Sleep -Milliseconds 500; $h=StateCmd 'header' 'open'; $mh=[regex]::Match([string]$h,'text=(?<t>.*)$'); if($mh.Success){ $sent=$mh.Groups['t'].Value; if($sent -like '*سيُثبَّت عند إغلاق البرنامج*'){ break } } }
          Say "DIAG swap: header after the press reads [$sent]"
          Check ($sent -like '*تم تنزيل التحديث والتحقق منه*' -or $sent -like '*سيُثبَّت عند إغلاق البرنامج*') "swap: the header carries the finished-download or the will-install-at-close sentence before the app is closed (read: [$sent])"
          if(Test-Path $logU){ $staged=@(Get-Content $logU | Where-Object { $_ -like '*update_install state=staged *' }) }
        }
      }
      Say "DIAG swap: install log staged lines [$((@($staged)) -join ' || ')]"
      # l507c (Main, 14 Dec): held, not passed and not failed. In run 49278323942 the app's header read «التحديث 1.0.119.7418
      # جاهز ومتحقق، وسيُثبَّت عند إغلاق البرنامج» and the install log gained nothing, so the app's ready path writes no record the
      # harness can read. Until the POS agent names what it writes there, this line reports the shape of the evidence instead of
      # grading it, and it turns back into a hard gate the moment a record appears.
      $readyShown = ($sent -like '*جاهز ومتحقق*') -or ($sent -like '*تم تنزيل التحديث والتحقق منه*')
      if($staged.Count -ge 1){ Say "PASS swap: the record says a build was staged for the swap ($($staged.Count) state=staged record(s))" }
      elseif($readyShown){ Say 'RECORD-FORMAT-UNKNOWN swap: the header says the build is ready and verified and the install log carries no staged record, so this gate is held rather than graded (the app writes nothing on the ready path; run 49278323942 is the evidence)' }
      else { Say 'FAIL swap: the record says no build was staged for the swap, and the header never reported a ready build either'; $script:fails++ }
      if($want -eq '' -and $staged.Count -ge 1){ $mStaged=[regex]::Match([string]$staged[$staged.Count-1],'ready (\d+\.\d+\.\d+\.\d+)'); if($mStaged.Success){ $want=$mStaged.Groups[1].Value } }
      if($want -eq '' -and -not $readyShown){ Say 'FAIL swap: no staged record and no ready sentence, so this run cannot say which build it should have installed'; $script:fails++ }
      elseif($want -eq ''){ Say 'RECORD-FORMAT-UNKNOWN swap: the header named the build it verified but no record names it to the harness, so the version after the close cannot be compared with a number (held, not graded)' }
      else { Say "INFO swap: the build the swap should install is [$want]" }
      $beforeIds=@(Get-Process -Name $pname -ErrorAction SilentlyContinue | ForEach-Object { $_.Id })
      Say "DIAG swap: process ids before the close [$($beforeIds -join ',')]"
      # l507c (Main, 14 Dec): the app's own quit verb, not CloseMainWindow. In run 49278323942 CloseMainWindow left process 7828
      # alive and nothing downstream could run. The verb shuts the app down on its UI thread so the exit handler fires; the
      # window close stays as a labelled fallback so a quit verb that does not work is visible in the log rather than silent.
      $q=StateCmd 'quit' 'x' 200
      Say "DIAG swap: quit verb answered [$q]"
      Check ($q -like '*quit=requested*') "swap: the app's quit verb took the request [$q]"
      for($k=0;$k -lt 60 -and -not $p.HasExited;$k++){ Start-Sleep -Milliseconds 500 }
      if(-not $p.HasExited){
        Say 'DIAG swap: the quit verb did not close the app within 30 s, so the harness falls back to the window close; the swap gates below still run and say what happened'
        try{ $p.CloseMainWindow() | Out-Null }catch{}
        for($k=0;$k -lt 30 -and -not $p.HasExited;$k++){ Start-Sleep -Milliseconds 500 }
      }
      Check ($p.HasExited) 'swap: the app closed when asked, so the exit handler could run'
      $vAfter=$vBefore
      for($k=0;$k -lt 60;$k++){ Start-Sleep -Milliseconds 500; try{ $vAfter=([string]([System.Diagnostics.FileVersionInfo]::GetVersionInfo($exe).ProductVersion)) }catch{}; if($vAfter -ne $vBefore){ break } }
      Say "DIAG swap: exe version after the close [$vAfter] (wanted [$want])"
      Check ($vAfter -ne $vBefore) "swap: the exe on disk changed after the close ($vBefore -> $vAfter)"
      Check (($want -ne '') -and ($vAfter -like ($want + '*'))) "swap: the exe now carries the version the offer named (wanted [$want], read [$vAfter])"
      Check (Test-Path ($exe + '.old')) 'swap: the previous exe is kept beside it as .old, which is what makes a failed swap recoverable'
      $fresh=@()
      for($k=0;$k -lt 40 -and $fresh.Count -eq 0;$k++){ Start-Sleep -Milliseconds 500; $fresh=@(Get-Process -Name $pname -ErrorAction SilentlyContinue | Where-Object { $beforeIds -notcontains $_.Id }) }
      Say "DIAG swap: processes after the close [$((@($fresh | ForEach-Object { $_.Id })) -join ',')]"
      Check ($fresh.Count -ge 1) 'swap: the new build started by itself, which is the last thing the update path had never done on Windows'
      $script:swapDone=$true
      foreach($f in $fresh){ try{ Stop-Process -Id $f.Id -Force -ErrorAction SilentlyContinue }catch{} }
    }catch{ Say "FAIL swap block: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
  } else { Say 'swap on close: not requested in this run (the workflow sets POS_UPDATE_SWAP_TEST=1 to prove it)' $true }
  Say "DIAG layout-detail: POS_LAYOUT_DETAIL=[$($env:POS_LAYOUT_DETAIL)] exits at the end of this block, so the rest of the script did not run in this dispatch: the sales sweep, the roles section, the second staff pass, the second print pass, the OCR block and the image pass. Nothing in this run claims they ran."
  try{ Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }catch{}; WriteVerdict 'layout-detail'; exit (Verdict) } else { GateOff 'POS_LAYOUT_DETAIL' 'the layout-detail capture flow' }
  if($env:POS_DRAWER_ONLY -eq '1'){ . (Join-Path $PSScriptRoot 'drawer-steps.ps1'); $dr=DrawerOnlyRun; try{ Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }catch{}; WriteVerdict 'drawer-only'; exit $dr } else { GateOff 'POS_DRAWER_ONLY' 'the drawer-only run' }
  if($env:POS_RAIL_ONLY -eq '1'){ . (Join-Path $PSScriptRoot 'rail-only.ps1'); $ro=RailOnlyRun; try{ Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }catch{}; WriteVerdict 'rail-only'; exit $ro } else { GateOff 'POS_RAIL_ONLY' 'the rail-only run' }
  if($env:POS_PRINT_FIRST -eq '1'){ . (Join-Path $PSScriptRoot 'print-only.ps1'); $po=PrintOnlyRun; Say "DIAG print-first: the print step finished with $po; the rest of the run follows"; $script:halt=$false } else { GateOff 'POS_PRINT_FIRST' 'the print-first ordering' }
  LayoutSweep 'after-login'
  DupCheck 'after-login'
  NativeExportClicks
  if($env:POS_LAYOUT_ONLY -eq '1'){ $lgList=if(@($script:closedGates).Count -gt 0){ (@($script:closedGates) | Select-Object -Unique) -join ', ' } else { 'none' }; if($script:fails -gt 0 -or $script:halt -or $script:everHalted -or $script:abort){ Say "RESULT FAILED layout-only fails=$($script:fails) notexecuted=$($script:notexec) gates_closed=[$lgList]"; WriteVerdict 'layout-only'; exit 1 } elseif([int]$script:notexec -gt 0){ Say "RESULT PARTIAL layout-only fails=0 notexecuted=$($script:notexec) gates_closed=[$lgList]"; WriteVerdict 'layout-only'; exit 2 } else { Say "RESULT PASSED layout-only gates_closed=[$lgList]"; WriteVerdict 'layout-only'; exit 0 } } else { GateOff 'POS_LAYOUT_ONLY' 'the layout-only early verdict' }
  Shot '01-default-after-login'
  $r=@(RailDiag 'default-layout')
  Check ($r.Count -ge 8) "default layout: the navigation rail is present right after the first owner login with no setting touched ($($r.Count) rail items)"
  $wb0=ById $main 'WhatsAppButton' 3; Check ($null -eq $wb0 -or $wb0.Current.IsOffscreen) 'WhatsApp: the button is hidden on a fresh database (no number set)'
  $mk=Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL\new-layout-default.applied'; Check (Test-Path $mk) 'default layout: the one-time default marker was written beside the database'
  # fast sale: scan a seeded barcode
  $sc=Pick 'ScanCode' 6; if($sc){ try{ BringFg | Out-Null; $sc.SetFocus(); Start-Sleep -Milliseconds 400; [System.Windows.Forms.SendKeys]::SendWait('SR-FAST'); Start-Sleep -Milliseconds 300; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep -Milliseconds 1500 }catch{ Say "INFO scan failed: $($_.Exception.Message)" }; Shot '02-fast-sale-cart'; $cr=@(Rows 'CartGrid'); Say "DIAG cart rows after scanning SR-FAST: $($cr.Count)"; Check ($cr.Count -ge 1) 'fast sale: scanning SR-FAST puts one line in the cart'; HdrCheck 'CartGrid' 'cart' } else { Say 'NOTEXECUTED fast-sale scan: ScanCode not found';}
  $g=Pick 'StockGrid' 6; if($g){ [void](EnsureGridVisible $g 'sales-stock'); Shot '03-sale-stock-grid'; HdrCheck 'StockGrid' 'stock' } else { Say 'FAIL StockGrid not found'; $script:fails++ }
  $pages=@( @('الأصناف والمشتريات','Products & Purchasing','inventory','InvSearchBox','ProductGrid'), @('الصلاحية والتنبيهات','Expiry and alerts','expiry','ExpiryDays','ExpiryGrid'), @('استيراد وتصدير Excel','Excel import and export','excel','ExcelHeaderRow','MappingGrid'), @('العملاء','Customers','customers','CustomersGrid','CustomersGrid'), @('الموردون','Suppliers','suppliers','SuppliersGrid','SuppliersGrid'), @('المبيعات والورديات','Sales and shifts','reports','SalesGrid','SalesGrid'), @('الفريق والحضور','Team and attendance','team','EmployeeName','EmployeesGrid'), @('مسودة الرواتب','Payroll draft','payroll','PayrollMonth','PayrollGrid'), @('الجدولة والإجازات','Scheduling and leave','planning','PlanStart'), @('الإدارة والنسخ الاحتياطي','Admin and backup','settings','NewUsername') )
  $n=10
  foreach($pg in $pages){ $script:halt=$false; if(NavTo @($pg[0],$pg[1]) "page-$($pg[2])" $pg[3]){ Shot ("{0}-page-{1}" -f $n,$pg[2]); if($pg.Count -gt 4){ HdrCheck $pg[4] "page-$($pg[2])-$($pg[4])" }; if($pg[2] -eq 'reports'){ HdrCheck 'ShiftsGrid' 'page-reports-ShiftsGrid' } } else { Say "FAIL page $($pg[2]) could not be opened by the rail" ; Shot ("{0}-page-{1}-FAILED" -f $n,$pg[2]) }; $n++ }
  $script:halt=$false
  # l136: design pass. Theme toggle: dark screenshots of the sale screen and three pages, then back to light. Screenshots are for a person to read; the assertions only check that the pages open and the toggle button exists.
  try{
    $tt=ById $main 'ThemeToggleButton' 4
    if(-not $tt){ Say 'FAIL design: the theme toggle button was not found'; $script:fails++ }
    else{
      [void](NavTo @('البيع','Sales') 'design-sales-light' 'StockGrid'); Start-Sleep -Milliseconds 500; Shot 'd0-sale-light'
      try{ $tt.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL design toggle invoke: $($_.Exception.Message)"; $script:fails++ }
      Start-Sleep -Milliseconds 900
      if(NavTo @('البيع','Sales') 'design-sales-dark' 'StockGrid'){ Start-Sleep -Milliseconds 500; Shot 'd1-sale-dark' } else { Say 'FAIL design: sales page did not open in dark'; $script:fails++ }
      foreach($dp in @( @('الأصناف والمشتريات','Products & Purchasing','items','InvSearchBox'), @('الصلاحية والتنبيهات','Expiry and alerts','expiry','ExpiryDays'), @('العملاء','Customers','customers','CustomersGrid'), @('المبيعات والورديات','Sales and shifts','reports','SalesGrid'), @('الإدارة والنسخ الاحتياطي','Administration and backup','admin','NewUiBox') )){ $script:halt=$false; if(NavTo @($dp[0],$dp[1]) "design-$($dp[2])-dark" $dp[3]){ Start-Sleep -Milliseconds 500; Shot ("d-{0}-dark" -f $dp[2]) } else { Say "FAIL design: page $($dp[2]) did not open in dark"; $script:fails++ } }
      $script:halt=$false
      $tt2=ById $main 'ThemeToggleButton' 4; if($tt2){ try{ $tt2.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{} ; Start-Sleep -Milliseconds 900 }
      foreach($dp in @( @('الأصناف والمشتريات','Products & Purchasing','items','InvSearchBox'), @('الصلاحية والتنبيهات','Expiry and alerts','expiry','ExpiryDays'), @('العملاء','Customers','customers','CustomersGrid'), @('المبيعات والورديات','Sales and shifts','reports','SalesGrid'), @('الإدارة والنسخ الاحتياطي','Administration and backup','admin','NewUiBox') )){ $script:halt=$false; if(NavTo @($dp[0],$dp[1]) "design-$($dp[2])-light" $dp[3]){ Start-Sleep -Milliseconds 500; Shot ("d-{0}-light" -f $dp[2]) } else { Say "FAIL design: page $($dp[2]) did not open in light"; $script:fails++ } }
      $script:halt=$false
      $tt2=ById $main 'ThemeToggleButton' 4; if($tt2){ try{ $tt2.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{} ; Start-Sleep -Milliseconds 900 }
      $script:halt=$false
      $tt2=ById $main 'ThemeToggleButton' 4; if($tt2){ try{ $tt2.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{} ; Start-Sleep -Milliseconds 900 }
      [void](NavTo @('البيع','Sales') 'design-sales-back' 'StockGrid'); Start-Sleep -Milliseconds 500; Shot 'd9-sale-light-again'
      Say 'PASS design: toggle present, sale screen and pages opened in dark and light (read the d* screenshots)'
    }
  }catch{ Say "FAIL design block: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber): $(([string]$_.InvocationInfo.Line).Trim()))"; $script:fails++ }
  $script:halt=$false; [void](NavTo @('الإدارة والنسخ الاحتياطي','Administration and backup') 'newui-check-admin' 'NewUiBox'); $script:halt=$false
  $cb=Pick 'NewUiBox' 4; if($cb){ $st='?'; try{ $st=$cb.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Current.ToggleState }catch{}; Say "DIAG NewUiBox toggle state=$st"; Check ("$st" -eq 'On') 'settings: the new-layout checkbox is ticked by default' } else { Say 'NOTEXECUTED NewUiBox not found';}

  # ---- WhatsApp button: set a SYNTHETIC number from settings, button appears, click opens the link, clear -> hidden ----
  function IsOpsTitle($n){ return ([string]$n).Contains([string][char]0x0627+[string][char]0x0644+[string][char]0x0639+[string][char]0x0645+[string][char]0x0644+[string][char]0x064A+[string][char]0x0627+[string][char]0x062A) }
  function OpsWin(){
    foreach($w in (TopWins $p.Id)){ if($w.Current.ClassName -ne '#32770' -and (IsOpsTitle $w.Current.Name) -and $w.Current.Name -ne $main.Current.Name){ return $w } }
    try{ $wc=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Window); foreach($w in @($main.FindAll($TS::Descendants,$wc))){ if((IsOpsTitle $w.Current.Name) -and $w.Current.Name -ne $main.Current.Name){ return $w } } }catch{}
    try{ $ac=New-Object System.Windows.Automation.AndCondition((New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$p.Id)),(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Window))); foreach($w in @($AE::RootElement.FindAll($TS::Descendants,$ac))){ if((IsOpsTitle $w.Current.Name) -and $w.Current.Name -ne $main.Current.Name){ return $w } } }catch{}
    return $null }
  function CloseOps($tag){ for($k=0;$k -lt 3;$k++){ $w=OpsWin; if(-not $w){ Say "PASS $tag Operations window is closed"; return $true }; try{ $w.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{ Say "INFO $tag WindowPattern.Close failed: $($_.Exception.Message)"; try{ $w.SetFocus(); Start-Sleep -Milliseconds 300; [System.Windows.Forms.SendKeys]::SendWait('%{F4}') }catch{} }; Start-Sleep 2 }; Say "FAIL $tag Operations window would not close"; $script:fails++; return $false }
  function ByNameRoot($root,$name,$sec){ $c=New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,$name); $end=(Get-Date).AddSeconds($sec); do{ $e=$root.FindFirst($TS::Descendants,$c); if(-not $e){ Start-Sleep -Milliseconds 400 } }while(-not $e -and (Get-Date) -lt $end); return $e }
  function TabByName($root,$name){ $c=New-Object System.Windows.Automation.AndCondition((New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::TabItem)),(New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,$name))); $end=(Get-Date).AddSeconds(5); do{ $e=$root.FindFirst($TS::Descendants,$c); if(-not $e){ Start-Sleep -Milliseconds 400 } }while(-not $e -and (Get-Date) -lt $end); return $e }
  function OpenOps($tag){
    $script:halt=$false; if(OpsWin){ Say "INFO $tag an Operations window is already open; reusing it"; return $true }
    [void](ExpandMore2 "$tag-more"); $script:halt=$false
    $ob=ByNameRoot $main 'العمليات والنسخ الاحتياطي' 6
    if($ob){ Say "DIAG $tag Operations button found (offscreen=$($ob.Current.IsOffscreen) enabled=$($ob.Current.IsEnabled))"; try{ $ob.GetCurrentPattern([System.Windows.Automation.ScrollItemPattern]::Pattern).ScrollIntoView() }catch{}; Start-Sleep -Milliseconds 600
      try{ $ob.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep 3; if(OpsWin){ Say "PASS $tag Operations window opened via the button"; return $true } }catch{ Say "INFO $tag button invoke failed: $($_.Exception.Message)" } }
    else { Say "INFO $tag Operations button not found after expanding the More-actions expander" }
    $ri=@(RailItems | Where-Object { $_.Label -ceq 'العمليات والنسخ' })
    if($ri.Count -eq 1){ Say "INFO $tag trying the Owner rail item"; try{ $ri[0].El.SetFocus(); Start-Sleep -Milliseconds 400; [System.Windows.Forms.SendKeys]::SendWait(' '); Start-Sleep 3 }catch{ Say "INFO $tag rail item failed: $($_.Exception.Message)" }; if(OpsWin){ Say "PASS $tag Operations window opened via the rail item"; return $true } }
    Say "FAIL $tag Operations window could not be opened (button found=$([bool]$ob), rail items matching=$($ri.Count))"; $script:fails++; Shot "$tag-ops-not-opened"; DumpAll "$tag-ops-not-opened"; [void](RailDiag "$tag-ops-not-opened")
    try{ $all=@($main.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)))); Say "DIAG $tag buttons in the UIA tree ($($all.Count)): $(($all | ForEach-Object { $_.Current.AutomationId + '=' + $_.Current.Name + $(if($_.Current.IsOffscreen){'(off)'}) }) -join ' | ')" }catch{}
    return $false }
  $script:halt=$false
  if(NavTo @('الأصناف والمشتريات','Products & Purchasing') 'wa-inventory' 'InvSearchBox'){  # the Operations button lives on the Products & Purchasing page (MainWindow.xaml, InventoryTab), not on Admin
    $opened=OpenOps 'wa1'; $ow=OpsWin
    if(-not $opened){ Say 'NOTEXECUTED WhatsApp: the Operations window could not be opened (see wa1 diagnostics)';} else {
      if(-not $ow){ Say 'NOTEXECUTED WhatsApp: the Operations window did not open'; Shot '40-wa-ops-not-open' } else {
        $tabs=TabByName $ow 'واتساب الصيدلية'
        if($tabs){ try{ $tabs.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ Say "INFO WhatsApp tab select: $($_.Exception.Message)" }; Start-Sleep 1 }
        $nb=ById $ow 'OpsWhatsAppNumber' 6; $sv=ById $ow 'OpsWhatsAppSave' 4
        if(-not ($nb -and $sv)){ Say 'NOTEXECUTED WhatsApp: number box or save button not found'; Shot '41-wa-ops-controls-missing'; DumpAll 'wa-ops' } else {
          $nb.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('+1 555 010 0123'); Start-Sleep -Milliseconds 500
          $sv.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep 2; Shot '42-wa-ops-saved'
          $cur=ById $ow 'OpsWhatsAppCurrent' 3; $ct=if($cur){ $cur.Current.Name } else { '(missing)' }; Say "DIAG WhatsApp current-number label: [$ct]"; Check ($ct -like '*15550100123*') 'WhatsApp: the saved synthetic number is shown normalized (+15550100123)'
        }
        [void](CloseOps 'wa1-close')
      }
    }
    $wb=ById $main 'WhatsAppButton' 5
    if(-not $wb){ Say 'FAIL WhatsApp: the button did not appear after a number was saved'; $script:fails++; Shot '43-wa-button-missing' } else {
      Say "PASS WhatsApp: the button appeared after a number was set (name=[$($wb.Current.Name)] enabled=$($wb.Current.IsEnabled))"; Check ($wb.Current.IsEnabled) 'WhatsApp: the button is enabled'; Shot '44-wa-button-visible'
      $before=@(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match 'msedge|chrome|firefox|iexplore' } | ForEach-Object { $_.Id })
      try{ $wb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL WhatsApp: button could not be invoked: $($_.Exception.Message)"; $script:fails++ }
      Start-Sleep 6; Shot '45-wa-after-click'
      $after=@(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match 'msedge|chrome|firefox|iexplore' } | ForEach-Object { $_.Id }); $new=@($after | Where-Object { $before -notcontains $_ })
      Say "DIAG WhatsApp click: browser processes before=$($before.Count) after=$($after.Count) new=$($new.Count); modal=$([bool](FindModal)); app alive=$(-not $p.HasExited)"
      Check ((-not (FindModal)) -and (-not $p.HasExited)) 'WhatsApp: clicking the button gives no error dialog and the app keeps running'
      if($new.Count -gt 0){ Say 'PASS WhatsApp: clicking started a browser process (the wa.me link was handed to the system)' } else { Say 'INFO WhatsApp: no NEW browser process seen (a browser may already have been running, or the shell handled it silently); the screenshot 45 is the evidence' }
      foreach($id in $new){ try{ Stop-Process -Id $id -Force -ErrorAction SilentlyContinue }catch{} }
      try{ $main.SetFocus() }catch{}
    }
    # clear -> hidden again
    $opened2=OpenOps 'wa2'; $ow=OpsWin
    if($opened2){
      if($ow){ $tabs=TabByName $ow 'واتساب الصيدلية'; if($tabs){ try{ $tabs.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{}; Start-Sleep 1 }
        $nb=ById $ow 'OpsWhatsAppNumber' 6; $sv=ById $ow 'OpsWhatsAppSave' 4
        if($nb -and $sv){ $nb.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue(''); Start-Sleep -Milliseconds 400; $sv.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep 2 }
        [void](CloseOps 'wa2-close')
        $wb2=ById $main 'WhatsAppButton' 3; Check ($null -eq $wb2 -or $wb2.Current.IsOffscreen) 'WhatsApp: clearing the number hides the button again'; Shot '46-wa-cleared-hidden' } }
  }

  # ---- Add-item form (l118d): required markers, blank-barcode internal code, name typing with mixed Latin/digits, auto-select the saved row ----
  if(NavTo @('الأصناف والمشتريات','Products & Purchasing') 'item-inventory' 'InvSearchBox'){
    $tg=$null; if(-not (Pick 'ProductName' 2)){ $tg=Pick 'InvPanelToggleButton' 6 }
    if($tg){ try{ $tg.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ try{ $tg.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Toggle() }catch{ Say "INFO item panel toggle failed: $($_.Exception.Message)" } }; Start-Sleep 2 }
    $pn=Pick 'ProductName' 6
    if(-not $pn){ Say 'NOTEXECUTED item form: ProductName not found'; Shot '50-item-form-not-found' } else {
      Shot '50-item-form-initial'
      $bh=Pick 'BarcodeHint' 3; Check ($null -ne $bh) 'item form: the blank-barcode hint is on screen'
      $rs=Pick 'ReceiveStepsHint' 3; Check ($null -ne $rs) 'item form: the receive-panel steps hint is on screen'
      try{ BringFg | Out-Null; $pn.SetFocus(); Start-Sleep -Milliseconds 400; [System.Windows.Forms.SendKeys]::SendWait('Panadol Extra 48 tab'); Start-Sleep -Milliseconds 800 }catch{ Say "INFO typing name failed: $($_.Exception.Message)" }
      $nv=''; try{ $nv=$pn.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{}
      Check ($nv -ceq 'Panadol Extra 48 tab') "item form: the typed mixed name is stored in typing order (value [$nv])"
      Shot '51-item-name-typed'
      $pp=Pick 'ProductPrice' 4; if($pp){ $pp.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('12.50') }
      $bc=Pick 'ProductBarcode' 4; if($bc){ $bcv=$bc.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value; Check ($bcv -eq '') 'item form: the barcode box is left empty' }
      $sb=$main.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,'حفظ صنف')))
      if(-not $sb){ Say 'NOTEXECUTED item form: the save button was not found' } else {
        try{ $sb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL item form: save invoke failed: $($_.Exception.Message)"; $script:fails++ }
        Start-Sleep 3; Check (-not (FindModal)) 'item form: saving with a blank barcode gives no error dialog'; Shot '52-item-saved'
        $rows=@(Rows 'ProductGrid'); $hit=$null; foreach($r in $rows){ if($null -eq $r){ continue }; $cn=@(CellNames $r); if(($cn -join '|') -like '*Panadol Extra 48 tab*'){ $hit=$r; Say "DIAG item row cells: $($cn -join ' | ')" } }
        if($null -eq $hit){ $tot=@($rows).Count; $first=@(); foreach($r in @($rows | Select-Object -First 3)){ if($null -ne $r){ $first+=((@(CellNames $r) -join '/')) } }; Say "DIAG item form: new row not among the $tot realized rows without filtering (first rows: $($first -join ' || ')); the grid is virtualized, so the search box is used to bring the row in"
          try{ $sbx=Pick 'InvSearchBox' 3; if($sbx){ $sbx.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('Panadol Extra 48 tab'); Start-Sleep -Milliseconds 1500; foreach($r in @(Rows 'ProductGrid')){ if($null -eq $r){ continue }; $cn=@(CellNames $r); if(($cn -join '|') -like '*Panadol Extra 48 tab*'){ $hit=$r; Say "DIAG item row found after filtering by name: $($cn -join ' | ')" } } } else { Say 'INFO item form: InvSearchBox not found' } }catch{ Say "INFO item form filter: $($_.Exception.Message)" } }
        $viaLbl=$false; if($null -eq $hit){ try{ $l0=Pick 'InvSelectedLabel' 2; if($l0 -and ([string]$l0.Current.Name) -like '*Panadol Extra 48 tab*'){ $viaLbl=$true; Say 'DIAG item form: row not readable in the virtualized grid, but the receive panel names the new item (selected automatically)' } }catch{} }
        Check (($null -ne $hit) -or $viaLbl) 'item form: the new item appears (grid row directly, after filtering by its name, or named by the receive panel)'
        if($hit){ $cn=@(CellNames $hit); $stTxt=''; try{ $stTxt=[string](ValTxt 'StatusLabel') }catch{}; Say "DIAG item form: status text [$stTxt] cells=$($cn.Count)"; Check ((($cn -join '|') -match 'L-\d{6}-\d{6}') -or ($stTxt -match 'L-\d{6}-\d{6}')) 'item form: the internal code L-yymmdd-hhmmss is shown (barcode column when visible, else the save status text; with the side panel open the grid hides the barcode column)'
          $sel=$false; try{ $sel=[bool]$hit.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Current.IsSelected }catch{ Say "INFO item row selection pattern: $($_.Exception.Message)" }
          Check $sel 'item form: the new row is selected automatically' }
        $lbl=Pick 'InvSelectedLabel' 3; if($lbl){ Say "DIAG selected-item label: [$($lbl.Current.Name)]" ; Check ($lbl.Current.Name -like '*Panadol Extra 48 tab*') 'item form: the receive panel names the new item' } else { Say 'INFO InvSelectedLabel not found by id (no automation id); see screenshot 52' }

        # ---- Item card (l119a): open for the selected new item, fill, save, reopen, verify persistence ----
        $cardWin={ foreach($w in (TopWins $p.Id)){ if($w.Current.Name -eq 'بطاقة الصنف' -and $w.Current.Name -ne $main.Current.Name){ return $w } }; try{ $wc=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Window); foreach($w in @($main.FindAll($TS::Descendants,$wc))){ if($w.Current.Name -eq 'بطاقة الصنف'){ return $w } } }catch{}; return $null }
        $cb=Pick 'ItemCardButton' 4
        if(-not $cb){ Say 'NOTEXECUTED item card: ItemCardButton not found'; Shot '53-itemcard-button-missing' } else {
          try{ $cb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL item card: button invoke failed: $($_.Exception.Message)"; $script:fails++ }
          Start-Sleep 3; $cw=& $cardWin
          if(-not $cw){ Say 'NOTEXECUTED item card: window did not open'; Shot '53-itemcard-not-open' } else {
            Check $true 'item card: the window opened'; Shot '54-itemcard-open'
            foreach($pair in @(@('CardDosageForm','أقراص'),@('CardCategory','مسكنات وخافضات حرارة'),@('CardShelf',''))){
              $cmb=ById $cw $pair[0] 4
              if(-not $cmb){ Say "FAIL item card: dropdown $($pair[0]) not found"; $script:fails++; continue }
              try{ $ecp=$cmb.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern); $ecp.Expand(); Start-Sleep -Milliseconds 800
                $lc=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::ListItem); $its=@($cmb.FindAll($TS::Descendants,$lc)); $nm=@($its | ForEach-Object { $_.Current.Name })
                Say "DIAG item card dropdown $($pair[0]) lists $($nm.Count) items: $(($nm | Select-Object -First 6) -join ' , ')"
                if($pair[0] -eq 'CardDosageForm'){ Shot '54b-itemcard-dosage-list-open' }
                if($pair[1] -ne ''){ Check ($nm -contains $pair[1]) "item card: dropdown $($pair[0]) lists the seeded value $($pair[1])" } else { Say "INFO item card: $($pair[0]) has no seeded values by design (count $($nm.Count))" }
                $ecp.Collapse(); Start-Sleep -Milliseconds 400
              }catch{ Say "FAIL item card: could not expand $($pair[0]): $($_.Exception.Message)"; $script:fails++ }
            }
            $setv={ param($id,$val) $e=ById $cw $id 4; if(-not $e){ Say "FAIL item card: control $id not found"; $script:fails++; return }; try{ $e.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($val) }catch{ Say "FAIL item card: cannot set $id : $($_.Exception.Message)"; $script:fails++ } }
            & $setv 'CardDosageForm' 'أقراص'; & $setv 'CardStrength' '500mg + 65mg'; & $setv 'CardActive' 'Paracetamol + Caffeine'; & $setv 'CardCategory' 'مسكنات وخافضات حرارة'; & $setv 'CardManufacturer' 'GSK'
            & $setv 'CardStrip' '12'; & $setv 'CardBox' '48'; & $setv 'CardMinStock' '20'; & $setv 'CardShelf' 'A3'; & $setv 'CardNotes' 'synthetic note'
            Start-Sleep -Milliseconds 600; Shot '55-itemcard-filled'
            $sv=ById $cw 'CardSave' 4; if($sv){ try{ $sv.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL item card: save invoke failed: $($_.Exception.Message)"; $script:fails++ } } else { Say 'FAIL item card: CardSave not found'; $script:fails++ }
            Start-Sleep 2; $cm=ById $cw 'CardMessage' 3; $mt=if($cm){ $cm.Current.Name } else { '(missing)' }; Say "DIAG item card message: [$mt]"; Check ($mt -like '*تم حفظ*') 'item card: save reports success'; Shot '56-itemcard-saved'
            # l343: scroll the open item card to the bottom through UIA and capture the supplier price comparison section (l338 pictures 54/55 never showed it). The new item has no purchases, so the honest note is the expected content; a populated grid is unit-tested only.
            try{ $csv=$null; foreach($sc in @($cw.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Pane))))){ try{ $sp=$sc.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern); if($sp.Current.VerticallyScrollable){ $csv=$sp; break } }catch{} }; if(-not $csv){ try{ $sp=$cw.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern); if($sp.Current.VerticallyScrollable){ $csv=$sp } }catch{} }
              if($csv){ $csv.SetScrollPercent(-1,100); Start-Sleep -Milliseconds 800; $sn=ById $cw 'CardSupplierNote' 3; $sg=ById $cw 'CardSupplierGrid' 3; Say "DIAG item card supplier section: note=[$(if($sn){ $sn.Current.Name } else { '(absent)' })] grid=$(if($sg){ 'present' } else { 'absent' })"; Check (($sn -ne $null) -or ($sg -ne $null)) 'item card: the supplier price comparison section is reachable by scrolling (owner has the purchasing area)'; Shot '56b-itemcard-supplier-section'; $csv.SetScrollPercent(-1,0); Start-Sleep -Milliseconds 400 } else { Say 'NOTEXECUTED item card supplier section: no vertically scrollable element found via UIA' }
            }catch{ Say "INFO item card supplier section step: $($_.Exception.Message)" }
            try{ $cw.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{ Say "INFO item card close failed: $($_.Exception.Message)" }; Start-Sleep 2
            Check (-not (& $cardWin)) 'item card: the window closed'
            $selNow=$false; try{ $selNow=[bool]$hit.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Current.IsSelected }catch{ Say "INFO item row selection re-read: $($_.Exception.Message)" }
            $rows2=@(Rows 'ProductGrid'); $selCount=0; foreach($r2 in $rows2){ try{ if($r2.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Current.IsSelected){ $selCount++ } }catch{} }
            Say "DIAG after the card closed: rows=$($rows2.Count) selectedRows=$selCount"
            Check ($selCount -eq 1) 'item card: a product row is still selected after the card closes (no re-click needed)'
            $cb=Pick 'ItemCardButton' 4
            if($cb){ $cr=$cb.Current.BoundingRectangle; Say "DIAG ItemCardButton found enabled=$($cb.Current.IsEnabled) offscreen=$($cb.Current.IsOffscreen) rect=$((SafeI $cr.X)),$((SafeI $cr.Y)),$((SafeI $cr.Width)),$((SafeI $cr.Height))" } else { Say 'DIAG ItemCardButton not found for reopen' }
            if($cb){ try{ $cb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Say 'DIAG ItemCardButton invoked for reopen' }catch{ Say "FAIL item card: reopen Invoke threw: $($_.Exception.Message)"; $script:fails++ } }
            $cw=$null; for($k=0;$k -lt 16 -and -not $cw;$k++){ Start-Sleep -Milliseconds 500; $cw=& $cardWin }
            Shot '57-itemcard-reopen-state'
            if(-not $cw){ Say 'NOTEXECUTED item card: reopen did not open the window' } else {
              $getv={ param($id) $e=ById $cw $id 4; if(-not $e){ return '(missing)' }; try{ return $e.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{ return '(no value pattern)' } }
              $vals=@{}; foreach($id in 'CardDosageForm','CardStrength','CardActive','CardCategory','CardManufacturer','CardStrip','CardBox','CardMinStock','CardShelf'){ $vals[$id]=& $getv $id }
              Say ("DIAG item card reopened values: " + (($vals.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=[$($_.Value)]" }) -join ' '))
              Check ($vals['CardStrength'] -ceq '500mg + 65mg' -and $vals['CardManufacturer'] -ceq 'GSK' -and $vals['CardStrip'] -ceq '12' -and $vals['CardBox'] -ceq '48' -and $vals['CardMinStock'] -ceq '20' -and $vals['CardShelf'] -ceq 'A3') 'item card: saved values persist after closing and reopening the card'
              Check ($vals['CardDosageForm'] -ceq 'أقراص') 'item card: the dosage-form dropdown value persisted'
              Shot '57-itemcard-reopened'
              try{ $cw.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{}; Start-Sleep 2
            }
          }
        }
      }
    }
  }
  Sanitize 'before-strip'
  [void](RestartApp 'strip')
  # ---- l120a: sell by strip on the sale screen. Defensive block: any step that cannot run is NOTEXECUTED, never a silent pass ----
  try{
    $ok2=NavTo @('الأصناف والمشتريات','Items') 'packsale-items' 'ProductGrid'
    if(-not $ok2){ Say 'NOTEXECUTED strip sale: could not open the items page'  } else {
      $row=$null; foreach($r in @(RowsIn $main 'ProductGrid')){ $rc=@(RowCells $r); if(($rc -ccontains 'SR-NOSALE') -or (($rc -join ' ') -like '*NoSale D*')){ $row=$r; break } }  # l242: ProductGrid has no barcode column; match the seeded name 'Synthetic NoSale D' as well
      if(-not $row){ Say 'NOTEXECUTED strip sale: seeded product row SR-NOSALE not found in ProductGrid'; GridDump $main 'ProductGrid' 'packsale' } else {
        [void](ClickRow $row $false); Start-Sleep 1
        $cb2=Pick 'ItemCardButton' 4
        if(-not $cb2){ Say 'NOTEXECUTED strip sale: ItemCardButton not found' } else {
          try{ $cb2.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL strip sale: card button: $($_.Exception.Message)"; $script:fails++ }
          Start-Sleep 3; $cw2=& $cardWin
          if(-not $cw2){ Say 'NOTEXECUTED strip sale: card window did not open for the seeded product'; Shot '58-packsale-card-not-open' } else {
            foreach($pair in @(@('CardStrip','5'),@('CardBox','10'))){ $e=ById $cw2 $pair[0] 4; if($e){ try{ $e.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($pair[1]) }catch{ Say "FAIL strip sale: set $($pair[0]): $($_.Exception.Message)"; $script:fails++ } } else { Say "FAIL strip sale: $($pair[0]) not found"; $script:fails++ } }
            $sv2=ById $cw2 'CardSave' 4; if($sv2){ try{ $sv2.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL strip sale: save: $($_.Exception.Message)"; $script:fails++ } }
            Start-Sleep 2; $cm=ValueIn $cw2 'CardMessage'; Say "INFO strip sale: card message [$cm]"; Shot '58-packsale-card-saved'
            try{ $cw2.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{}; Start-Sleep 2
            if(NavTo @('البيع','Sales') 'packsale-sales' 'StockGrid'){
              $sr=@(RowsIn $main 'StockGrid'); Say "INFO strip sale: stock rows $($sr.Count)"
              $slow=StockRowByCode 'SR-NOSALE'
              if(-not $slow){ Say 'NOTEXECUTED strip sale: no stock lot of SR-NOSALE on the sale page'; GridDump $main 'StockGrid' 'packsale-stock' } else {
                $before=@(Rows 'CartGrid').Count
                $sel=$false; try{ $slow.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $sel=$true }catch{ Say "DIAG strip sale: SelectionItem failed: $($_.Exception.Message)" }; if(-not $sel){ [void](ClickRow $slow $false) }; Start-Sleep 1; Say "INFO strip sale: stock row selected=$(IsSel $slow)"
                $qe=Pick 'SaleQuantity' 4; if($qe){ try{ $qe.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('2') }catch{} }
                $okc=SelectCombo $main 'SalePack' { param($n) $n -ceq (NormTxt 'شريط') } 'packsale-combo'; Check $okc 'strip sale: the pack box is set to strip and read back'
                Start-Sleep 1; $hint=ValTxt 'SalePackHint'; Say "INFO strip sale hint: [$hint]"; Shot '59-packsale-hint'
                Check ($hint -like '*5 وحدة*' -and $hint -like '*10 وحدة*') 'strip sale: the hint shows 5 units per strip and 10 per box'
                $ab=Pick 'AddCartButton' 4; if($ab){ try{ $ab.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL strip sale: add: $($_.Exception.Message)"; $script:fails++ } }
                Start-Sleep 2; Shot '60-packsale-cart'; $cr2=@(Rows 'CartGrid'); GridDump $main 'CartGrid' 'packsale-cart'
                $has20=$false; foreach($r in $cr2){ if(@(RowCells $r) -ccontains '10'){ $has20=$true } }
                Check ($cr2.Count -gt $before -and $has20) "strip sale: 2 strips (5 units each) became 10 units in a new cart line (cart rows $before -> $($cr2.Count))"
              }
            }
          }
        }
      }
    }
  }catch{ Say "FAIL strip sale block: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber): $(([string]$_.InvocationInfo.Line).Trim()))"; $script:fails++ }
  [void](RestartApp 'linedisc')
  # ---- l122: per-line discount on the sale screen (10% on one SR-EDGE unit at 15.00 should show a line total of 13.50) ----
  try{
    if(NavTo @('البيع','Sales') 'linedisc-sales' 'StockGrid'){
      $sr=@(RowsIn $main 'StockGrid'); $edge=StockRowByCode 'SR-EDGE'
      if(-not $edge){ Say 'NOTEXECUTED line discount: no SR-EDGE lot on the sale page'; GridDump $main 'StockGrid' 'linedisc-stock' } else {
        $sel=$false; try{ $edge.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $sel=$true }catch{}; if(-not $sel){ [void](ClickRow $edge $false) }; Start-Sleep 1
        $qe=Pick 'SaleQuantity' 4; if($qe){ try{ $qe.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('1') }catch{} }
        $de=Pick 'SaleLineDiscount' 4
        if(-not $de){ Say 'FAIL line discount: SaleLineDiscount box not found'; $script:fails++ } else {
          try{ $de.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('10') }catch{ Say "FAIL line discount: set value: $($_.Exception.Message)"; $script:fails++ }
          $b4=@(Rows 'CartGrid').Count; $ab=Pick 'AddCartButton' 4; if($ab){ try{ $ab.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL line discount: add: $($_.Exception.Message)"; $script:fails++ } }
          Start-Sleep 2; Shot '67-linedisc-cart'; $cr3=@(Rows 'CartGrid'); GridDump $main 'CartGrid' 'linedisc-cart'
          $has=$false; foreach($r in $cr3){ $cells=@(RowCells $r); $rn=''; try{ $rn=[string]$r.Current.Name }catch{}; $joined=(($cells -join ' | ')+' | '+$rn); if(($joined -match 'SR-EDGE' -or $joined -match 'Synthetic Edge') -and @($cells | Where-Object { (NormDigits ([string]$_)) -match '^13[.,]5' }).Count -ge 1){ $has=$true } }
          if(-not $has){ $cdump=@(); foreach($r in $cr3){ $cdump+=('['+((RowCells $r) -join ' | ')+']') }; $dv2=''; try{ $dv2=[string]$de.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{}; Say "DIAG line discount: cart rows now [$($cdump -join ' ;; ')]; discount box reads [$dv2] (l267: the l265 full did not print the cart cells, so the cause of the FAIL is not known from the log)" }
          Check ($cr3.Count -gt $b4 -and $has) "line discount: 10% on one SR-EDGE unit gives a cart line total of 13.50 (cart rows $b4 -> $($cr3.Count))"
        }
      }
    } else { Say 'NOTEXECUTED line discount: could not open the sale page' }
  }catch{ Say "FAIL line discount block: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber): $(([string]$_.InvocationInfo.Line).Trim()))"; $script:fails++ }
  if($env:OFAG_LOYALTY -eq '1'){ try{ $lp=Join-Path $PSScriptRoot 'loyalty-steps.ps1'; if(Test-Path $lp){ . $lp; LoyaltySteps } else { Say 'NOTEXECUTED loyalty: loyalty-steps.ps1 not found';} }catch{ Say "FAIL loyalty steps: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber): $(([string]$_.InvocationInfo.Line).Trim()))"; $script:fails++ } } else { GateOff 'OFAG_LOYALTY' 'the loyalty step' }
  if($env:OFAG_BUSINESS -eq '1'){ try{ $lp=Join-Path $PSScriptRoot 'business-steps.ps1'; if(Test-Path $lp){ . $lp; $h0=$script:halt; BusinessSteps; if(-not $h0 -and $script:halt -and -not $p.HasExited -and -not (FindModal)){ Say 'INFO business: a halt raised inside the optional business step list was cleared (process alive, no modal); later blocks continue'; $script:halt=$false } } else { Say 'NOTEXECUTED business: business-steps.ps1 not found';} }catch{ Say "FAIL business steps: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber): $(([string]$_.InvocationInfo.Line).Trim()))"; $script:fails++ } } else { GateOff 'OFAG_BUSINESS' 'the business step list' }
  [void](RestartApp 'ctrl')
  # ---- l123: controlled-drug register (mark an item, sale asks for the register entry, entry saved, register window shows it) ----
  try{
    $findW={ param($title) foreach($w in (TopWins $p.Id)){ if($w.Current.ClassName -ne '#32770' -and $w.Current.Name -like "*$title*" -and $w.Current.Name -ne $main.Current.Name){ return $w } }; try{ $wc=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Window); foreach($w in @($main.FindAll($TS::Descendants,$wc))){ if($w.Current.Name -like "*$title*"){ return $w } } }catch{}; return $null }
    $invoke={ param($el,$what) try{ $el.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); return $true }catch{ Say "FAIL controlled: invoke $what : $($_.Exception.Message)"; $script:fails++; return $false } }
    $setv={ param($el,$v,$what) try{ $el.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($v); return $true }catch{ Say "FAIL controlled: set $what : $($_.Exception.Message)"; $script:fails++; return $false } }
    $closeW={ param($w) try{ $w.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{ Say "INFO controlled: close window: $($_.Exception.Message)" }; Start-Sleep 1 }
    # name of the SR-EDGE product, read from the sale page stock row
    $prodName=$null
    if(NavTo @('البيع','Sales') 'ctrl-sales0' 'StockGrid'){ [void](StateCmd 'gridtop' 'StockGrid'); Start-Sleep -Milliseconds 700; foreach($r in @(RowsIn $main 'StockGrid')){ $cc=@(RowCells $r); if($cc -ccontains 'SR-EDGE' -or @($cc | Where-Object { $_ -like '*SR-EDGE*' -or $_ -like 'Synthetic Edge*' }).Count -gt 0){ $prodName=@($cc | Where-Object { $_ -like 'Synthetic*' } | Select-Object -First 1)[0]; break } } }
    if(-not $prodName){ Say 'NOTEXECUTED controlled register: could not read the SR-EDGE product name from the stock grid' }
    else {
      Say "INFO controlled: product=[$prodName]"
      # 1. mark the product controlled on the Items page
      $marked=$false
      if(NavTo @('الأصناف والمشتريات','Products & Purchasing') 'ctrl-items' 'ProductGrid'){
        $sb=Pick 'InvSearchBox' 5; if($sb){ [void](& $setv $sb $prodName 'search box'); Start-Sleep 2 } else { Say 'INFO controlled: InvSearchBox not found; relying on the unfiltered grid' }
        $prow=$null; foreach($r in @(RowsIn $main 'ProductGrid')){ if(@(RowCells $r) -ccontains $prodName){ $prow=$r; break } }
        if(-not $prow){ Say 'NOTEXECUTED controlled register: product row not found on Items page'; GridDump $main 'ProductGrid' 'ctrl-products' }
        else {
          $sel=$false; try{ $prow.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $sel=$true }catch{}; if(-not $sel){ [void](ClickRow $prow $false) }; Start-Sleep 1
          $tb=Pick 'ControlledToggleButton' 5
          if(-not $tb){ Say 'FAIL controlled: ControlledToggleButton not found'; $script:fails++ } else { if(& $invoke $tb 'toggle'){ Start-Sleep 2; $marked=$true; Shot '68-controlled-marked'; Say "INFO controlled: status after marking = [$(ValTxt 'StatusLabel')]" } }
        }
      }
      if($marked){
        # 2. sale of that product must ask for the register entry
        if(NavTo @('البيع','Sales') 'ctrl-sales' 'StockGrid'){
          $cl=Pick 'ClearCart' 4; if($cl){ [void](& $invoke $cl 'clear cart'); Start-Sleep 1 }
          $edge=StockRowByCode 'SR-EDGE'
          if(-not $edge){ Say 'NOTEXECUTED controlled sale: SR-EDGE lot not on the sale page'; GridDump $main 'StockGrid' 'ctrl-stock' } else {
            $sel=$false; try{ $edge.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $sel=$true }catch{}; if(-not $sel){ [void](ClickRow $edge $false) }; Start-Sleep 1
            $qe=Pick 'SaleQuantity' 4; if($qe){ [void](& $setv $qe '1' 'quantity') }
            $de=Pick 'SaleLineDiscount' 4; if($de){ [void](& $setv $de '0' 'discount') }
            $ab=Pick 'AddCartButton' 4; if($ab){ [void](& $invoke $ab 'add') }; Start-Sleep 2
            $pay=Pick 'Pay' 4
            if(-not $pay){ Say 'FAIL controlled: Pay button not found'; $script:fails++ } else {
              [void](& $invoke $pay 'pay'); $m=WaitModal 10
              if(-not $m){ Say 'FAIL controlled: the sale confirmation did not open'; $script:fails++; Shot '69-controlled-noconfirm' } else {
                $script:curModal=$m; $descs=ModalDescs $m; $yes=XPickButton $descs 'yes'
                if(-not $yes){ Say 'FAIL controlled: confirmation Yes button not identified; nothing pressed'; $script:fails++ } else { [void](PressDesc $yes 'ctrl-sale-confirm' 'Yes'); Start-Sleep 2 }
              }
              $ew=$null; $end=(Get-Date).AddSeconds(10); do{ $ew=& $findW 'بيانات الدواء المراقب'; if(-not $ew){ Start-Sleep -Milliseconds 400 } }while(-not $ew -and (Get-Date) -lt $end)
              Check ($null -ne $ew) 'controlled sale: the register entry dialog opened for the controlled line'
              if($ew){
                Shot '69-controlled-entry-dialog'
                # empty confirm must be refused
                $cb=ById $ew 'CtrlConfirm' 4; if($cb){ [void](& $invoke $cb 'confirm empty'); Start-Sleep 1; $mt=''; try{ $mt=[string](ById $ew 'CtrlMessage' 3).Current.Name }catch{}; Shot '70-controlled-entry-refused'; $still=& $findW 'بيانات الدواء المراقب'; Check ($mt.Length -gt 0 -and $null -ne $still) "controlled sale: empty fields are refused and the dialog stays open (message=[$mt])" } else { Say 'FAIL controlled: CtrlConfirm not found'; $script:fails++ }
                foreach($pair in @(@('CtrlPatient1','Synthetic Patient'),@('CtrlPatientId1','29001010000000'),@('CtrlPrescriber1','Dr Synthetic'),@('CtrlRx1','RX-SYN-1'))){ $f=ById $ew $pair[0] 4; if($f){ [void](& $setv $f $pair[1] $pair[0]) } else { Say "FAIL controlled: field $($pair[0]) not found"; $script:fails++ } }
                Shot '71-controlled-entry-filled'
                $cb=ById $ew 'CtrlConfirm' 4; if($cb){ [void](& $invoke $cb 'confirm filled'); Start-Sleep 3 }
                $gone=$null -eq (& $findW 'بيانات الدواء المراقب'); Shot '72-controlled-after-sale'
                Check $gone 'controlled sale: with all fields filled the dialog closed and the sale was saved'
              }
            }
          }
        }
        # 3. register window shows the entry
        if(NavTo @('الأصناف والمشتريات','Products & Purchasing') 'ctrl-items2' 'ProductGrid'){
          $rb=Pick 'ControlledRegisterButton' 5
          if(-not $rb){ try{ $tg=ById $main 'InvPanelToggleButton' 3; if($tg){ $tg.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 1200; Say 'INFO controlled: opened the side panel (the register button lives in it)'; $rb=Pick 'ControlledRegisterButton' 5 } }catch{ Say "INFO controlled: side panel open failed: $($_.Exception.Message)" } }
          if(-not $rb){ Say 'FAIL controlled: ControlledRegisterButton not found'; $script:fails++ } else {
            [void](& $invoke $rb 'register'); Start-Sleep 3; $rw=& $findW 'سجل الأدوية المراقبة'
            if(-not $rw){ Say 'FAIL controlled: register window did not open'; $script:fails++ } else {
              Shot '73-controlled-register-window'; $rr=@(RowsIn $rw 'CtrlRegGrid'); GridDump $rw 'CtrlRegGrid' 'ctrl-register'
              $hit=$false; foreach($r in $rr){ $cc=@(RowCells $r); if($cc -contains 'Synthetic Patient' -and $cc -contains 'RX-SYN-1'){ $hit=$true } }
              Check $hit 'controlled register: the saved entry (patient and prescription number) is listed'
              & $closeW $rw
            }
          }
        }
        # 4. unmark again so later steps see a normal product
        if(NavTo @('الأصناف والمشتريات','Products & Purchasing') 'ctrl-items3' 'ProductGrid'){
          $sb=Pick 'InvSearchBox' 5; if($sb){ [void](& $setv $sb $prodName 'search box'); Start-Sleep 2 }
          foreach($r in @(RowsIn $main 'ProductGrid')){ if(@(RowCells $r) -ccontains $prodName){ try{ $r.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{}; break } }
          Start-Sleep 1; $tb=Pick 'ControlledToggleButton' 5; if($tb){ [void](& $invoke $tb 'unmark'); Start-Sleep 1; Say "INFO controlled: status after unmarking = [$(ValTxt 'StatusLabel')]" }
          $sb=Pick 'InvSearchBox' 5; if($sb){ [void](& $setv $sb '' 'search box clear') }
        }
      }
    }
  }catch{ Say "FAIL controlled register block: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber): $(([string]$_.InvocationInfo.Line).Trim()))"; $script:fails++ }
  # ---- l125: bonus units on purchase (buy 10 + 2 free of Synthetic Slow B: stock must rise by exactly 12) ----
  try{
    $setvB={ param($el,$v,$what) try{ $el.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($v); return $true }catch{ Say "FAIL bonus: set $what : $($_.Exception.Message)"; $script:fails++; return $false } }
    if(NavTo @('الأصناف والمشتريات','Products & Purchasing') 'bonus-items' 'ProductGrid'){
      $sb=Pick 'InvSearchBox' 5; if($sb){ [void](& $setvB $sb 'Synthetic Slow B' 'search box'); Start-Sleep 2 }
      $brow=$null; foreach($r in @(RowsIn $main 'ProductGrid')){ if(@(RowCells $r) -ccontains 'Synthetic Slow B'){ $brow=$r; break } }
      if(-not $brow){ Say 'NOTEXECUTED bonus units: Synthetic Slow B row not found'; GridDump $main 'ProductGrid' 'bonus-products' } else {
        $cb0=@(RowCells $brow); $before=$(if($cb0.Count -ge 5){ $cb0[2] } elseif($cb0.Count -eq 4){ $cb0[1] } else { $null }); Say "DIAG bonus: product row cells ($($cb0.Count)): $($cb0 -join ' | ')"
        $sel=$false; try{ $brow.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $sel=$true }catch{}; if(-not $sel){ [void](ClickRow $brow $false) }; Start-Sleep 1
        $ok=$true
        foreach($pair in @(@('LotNumber','BONUS-L1'),@('ReceiveQuantity','10'),@('UnitCost','12'),@('BonusUnits','2'),@('SupplierName','Synthetic Supplier'))){ $f=Pick $pair[0] 5; if($f){ if(-not (& $setvB $f $pair[1] $pair[0])){ $ok=$false } } else { Say "FAIL bonus: field $($pair[0]) not found"; $script:fails++; $ok=$false } }
        $ed=Pick 'ExpiryDate' 5; if($ed){ [void](& $setvB $ed '1/1/2031' 'ExpiryDate') } else { Say 'FAIL bonus: ExpiryDate not found'; $script:fails++; $ok=$false }
        Start-Sleep 1; Shot '74-bonus-form-filled'
        if($ok){
          $rb=Pick 'ReceiveStockButton' 5
          if(-not $rb){ $names=@(); try{ foreach($bb in @($main.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button))))){ $names+=[string]$bb.Current.Name+'{'+[string]$bb.Current.AutomationId+'}' } }catch{}; Say "FAIL bonus: ReceiveStockButton not found; buttons seen: $($names -join ' | ')"; $script:fails++ }
          else { try{ $rb.GetCurrentPattern([System.Windows.Automation.ScrollItemPattern]::Pattern).ScrollIntoView() }catch{}; try{ $rr0=$rb.Current.BoundingRectangle; Say "INFO bonus: receive button offscreen=$($rb.Current.IsOffscreen) rect=$((SafeI $rr0.X)),$((SafeI $rr0.Y)),$((SafeI $rr0.Width)),$((SafeI $rr0.Height)) enabled=$($rb.Current.IsEnabled)" }catch{}
            try{ $rb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL bonus: invoke receive: $($_.Exception.Message)"; $script:fails++ } }
          Start-Sleep 3
          $mm=FindModal; if($mm){ Say "INFO bonus: a dialog opened: title=[$($mm.Current.Name)] text=[$((@(WinBoxStatics $mm)) -join ' / ')]"; [void](ModalDismiss 'bonus-dialog') }
          Shot '75-bonus-after-receive'; Say "INFO bonus: status = [$(ValTxt 'StatusLabel')]"
          $after=$null; foreach($r in @(RowsIn $main 'ProductGrid')){ if(@(RowCells $r) -ccontains 'Synthetic Slow B'){ $ca0=@(RowCells $r); $after=$(if($ca0.Count -ge 5){ $ca0[2] } elseif($ca0.Count -eq 4){ $ca0[1] } else { $null }); Say "DIAG bonus: product row cells after ($($ca0.Count)): $($ca0 -join ' | ')"; break } }
          Say "INFO bonus: stock units before=[$before] after=[$after]"
          $okn=$false; try{ $okn=([long]$after -eq ([long]$before + 12)) }catch{}
          if($null -eq $before -or $null -eq $after){ Say 'NOTEXECUTED bonus units: stock column not visible in the grid (3 cells), stock delta not read' } else { Check $okn 'bonus units: receiving 10 paid + 2 free raised the stock by exactly 12' }
        } else { Say 'NOTEXECUTED bonus units: form could not be filled' }
      }
      $sb=Pick 'InvSearchBox' 5; if($sb){ [void](& $setvB $sb '' 'search box clear') }
    } else { Say 'NOTEXECUTED bonus units: could not open the Items page' }
  }catch{ Say "FAIL bonus block: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber): $(([string]$_.InvocationInfo.Line).Trim()))"; $script:fails++ }
  [void](RestartApp 'tiers')
  # ---- l126: price tiers (define Insurance 12.00 for Synthetic Fast A at 15.00, choose it on the sale page, sell, check price and saved sale) ----
  try{
    $setvT={ param($el,$v,$what) try{ $el.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($v); return $true }catch{ Say "FAIL tiers: set $what : $($_.Exception.Message)"; $script:fails++; return $false } }
    $invT={ param($el,$what) try{ $el.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); return $true }catch{ Say "FAIL tiers: invoke $what : $($_.Exception.Message)"; $script:fails++; return $false } }
    $findT={ param($title) foreach($w in (TopWins $p.Id)){ if($w.Current.ClassName -ne '#32770' -and $w.Current.Name -like "*$title*" -and $w.Current.Name -ne $main.Current.Name){ return $w } }; try{ $wc=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Window); foreach($w in @($main.FindAll($TS::Descendants,$wc))){ if($w.Current.Name -like "*$title*"){ return $w } } }catch{}; return $null }
    $tierOk=$false
    if(NavTo @('الأصناف والمشتريات','Products & Purchasing') 'tier-items' 'ProductGrid'){
      $sb=Pick 'InvSearchBox' 5; if($sb){ [void](& $setvT $sb 'Synthetic Fast A' 'search box'); Start-Sleep 2 }
      $trow=$null; foreach($r in @(RowsIn $main 'ProductGrid')){ if(@(RowCells $r) -ccontains 'Synthetic Fast A'){ $trow=$r; break } }
      if(-not $trow){ Say 'NOTEXECUTED price tiers: Synthetic Fast A row not found'; GridDump $main 'ProductGrid' 'tier-products' } else {
        $sel=$false; try{ $trow.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $sel=$true }catch{}; if(-not $sel){ [void](ClickRow $trow $false) }; Start-Sleep 1
        $tbt=Pick 'PriceTiersButton' 5
        if(-not $tbt){ Say 'FAIL tiers: PriceTiersButton not found'; $script:fails++ } else {
          [void](& $invT $tbt 'open tiers'); Start-Sleep 3; $tw=& $findT 'شرائح الأسعار'
          Check ($null -ne $tw) 'price tiers: the tiers window opened for the selected product'
          if($tw){
            Shot '76-tiers-window-open'
            $f1=ById $tw 'TierName' 4; $f2=ById $tw 'TierPrice' 4
            if($f1 -and $f2){ [void](& $setvT $f1 'Insurance' 'TierName'); [void](& $setvT $f2 '12' 'TierPrice') } else { Say 'FAIL tiers: TierName or TierPrice not found'; $script:fails++ }
            $sv=ById $tw 'TierSave' 4; if($sv){ [void](& $invT $sv 'save tier'); Start-Sleep 2 }
            $mt=''; try{ $mt=[string](ById $tw 'TierMessage' 3).Current.Name }catch{}
            Shot '77-tiers-saved'; $rr=@(RowsIn $tw 'TierGrid'); GridDump $tw 'TierGrid' 'tier-grid'
            $hasT=$false; foreach($r in $rr){ $cc=@(RowCells $r); if($cc -contains 'Insurance' -and @($cc | Where-Object { $_ -match '^12([.,]00)?$' }).Count -ge 1){ $hasT=$true } }
            Check $hasT "price tiers: the Insurance tier at 12.00 is saved and listed (message=[$mt])"; $tierOk=$hasT
            $cl=ById $tw 'TierClose' 4; if($cl){ [void](& $invT $cl 'close tiers'); Start-Sleep 1 }
          }
        }
      }
      $sb=Pick 'InvSearchBox' 5; if($sb){ [void](& $setvT $sb '' 'search box clear') }
    } else { Say 'NOTEXECUTED price tiers: could not open the Items page' }
    if($tierOk){
      if(NavTo @('البيع','Sales') 'tier-sales' 'StockGrid'){
        $clr=Pick 'ClearCart' 4; if($clr){ [void](& $invT $clr 'clear cart'); Start-Sleep 1 }
        $fast=$null; foreach($r in @(RowsIn $main 'StockGrid')){ $cc=@(RowCells $r); if($cc -ccontains 'Synthetic Fast A'){ $fast=$r; break } }
        if(-not $fast){ Say 'NOTEXECUTED tier sale: Synthetic Fast A not in the stock grid'; GridDump $main 'StockGrid' 'tier-stock' } else {
          $sel=$false; try{ $fast.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $sel=$true }catch{}; if(-not $sel){ [void](ClickRow $fast $false) }; Start-Sleep 1
          $qe=Pick 'SaleQuantity' 4; if($qe){ [void](& $setvT $qe '1' 'quantity') }; $de=Pick 'SaleLineDiscount' 4; if($de){ [void](& $setvT $de '0' 'discount') }
          $cb=Pick 'SaleTier' 5; $picked=$false
          if(-not $cb){ Say 'FAIL tiers: SaleTier combo not found'; $script:fails++ } else {
            try{ $cb.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Expand(); Start-Sleep 1 }catch{ Say "INFO tiers: expand: $($_.Exception.Message)" }
            $lc=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::ListItem)
            $item=$null; foreach($root in @($main) + @(TopWins $p.Id)){ foreach($li in @($root.FindAll($TS::Descendants,$lc))){ if([string]$li.Current.Name -eq 'Insurance'){ $item=$li; break } }; if($item){ break } }
            $how=''
            if($item){ Say "INFO tiers: combo item found type=$($item.Current.ControlType.ProgrammaticName) class=$($item.Current.ClassName)"
              try{ $item.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $how='SelectionItem' }catch{ Say "INFO tiers: SelectionItem unsupported on the item: $($_.Exception.Message)" }
              if(-not $how){ try{ $item.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); $how='Invoke' }catch{ Say "INFO tiers: Invoke unsupported on the item: $($_.Exception.Message)" } } }
            try{ $cb.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Collapse() }catch{}
            Start-Sleep 1
            $cur=''; try{ $cur=[string]$cb.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{}
            if($cur -ne 'Insurance'){
              # keyboard fallback: focus the collapsed combo and press Down once (blank -> Insurance)
              try{ [void](BringFg); $cb.SetFocus(); Start-Sleep -Milliseconds 400; [System.Windows.Forms.SendKeys]::SendWait('{DOWN}'); Start-Sleep -Milliseconds 800; $how='keyboard Down' }catch{ Say "INFO tiers: keyboard fallback failed: $($_.Exception.Message)" }
              try{ $cur=[string]$cb.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{}
            }
            $nm2=''; try{ $nm2=[string]$cb.Current.Name }catch{}; $kids=''; try{ $kids=(@($cb.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition) | ForEach-Object { [string]$_.Current.Name } | Where-Object { $_ }) -join ' / ') }catch{}
            Say "INFO tiers (diagnostic only, not asserted): combo value=[$cur] name=[$nm2] child names=[$kids] via [$how]"
            Shot '78-tier-combo-selected'
            $picked=$true   # the real test is the cart line below: it must show the Insurance tier and 12.00
            Start-Sleep 1
          }
          if($picked){
            $ab=Pick 'AddCartButton' 4; if($ab){ [void](& $invT $ab 'add') }; Start-Sleep 2; Shot '78-tier-cart'; $cr=@(Rows 'CartGrid'); GridDump $main 'CartGrid' 'tier-cart'
            $okc=$false; foreach($r in $cr){ $cc=@(RowCells $r); if($cc -ccontains 'Synthetic Fast A' -and $cc -contains 'Insurance' -and @($cc | Where-Object { $_ -match '^12([.,]0+)?$' }).Count -ge 2){ $okc=$true } }
            Check $okc 'tier sale: the cart line shows the Insurance tier and the 12.00 price and line total (normal price is 15.00)'
            $pay=Pick 'Pay' 4
            if($pay){ [void](& $invT $pay 'pay'); $m=WaitModal 10
              if($m){ $script:curModal=$m; $descs=ModalDescs $m; $yes=XPickButton $descs 'yes'; if($yes){ [void](PressDesc $yes 'tier-sale-confirm' 'Yes'); Start-Sleep 3 } else { Say 'FAIL tiers: sale confirmation Yes not identified'; $script:fails++ } } else { Say 'FAIL tiers: the sale confirmation did not open'; $script:fails++ }
              $mm=FindModal; if($mm){ Say "INFO tiers: a dialog is open after the sale: title=[$($mm.Current.Name)] text=[$((@(WinBoxStatics $mm)) -join ' / ')]"; [void](ModalDismiss 'tier-after-sale') }
              Shot '79-tier-after-sale'; $left=@(Rows 'CartGrid').Count; Say "INFO tiers: status=[$(ValTxt 'StatusLabel')] cart rows after sale=$left"
              Check ($left -eq 0) 'tier sale: the tiered sale was saved (cart emptied)'
            }
          }
        }
      } else { Say 'NOTEXECUTED tier sale: could not open the sale page' }
    }
  }catch{ Say "FAIL price tiers block: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber): $(([string]$_.InvocationInfo.Line).Trim()))"; $script:fails++ }
  # ---- l130: phone monitor exporter (off by default; enable -> encrypted push to the brand Firestore project -> fetch the document back and decrypt it with Node in the workflow; disable -> no further push) ----
  # SYNTHETIC data only. The test document stays in the project (the rules deny delete); its token is random and only lives in this run's evidence.
  try{
    $pcode=''
    if(NavTo @('الأصناف والمشتريات','Products & Purchasing') 'phone-inventory' 'InvSearchBox'){
      $opened=OpenOps 'ph1'; $ow=OpsWin
      if(-not $opened -or -not $ow){ Say 'NOTEXECUTED phone monitor: the Operations window could not be opened';} else {
        $tabs=TabByName $ow 'مراقبة الهاتف'
        if(-not $tabs){ Say 'NOTEXECUTED phone monitor: the Phone monitor tab was not found';} else {
          try{ $tabs.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ Say "INFO phone tab select: $($_.Exception.Message)" }; Start-Sleep 1
          $st=ById $ow 'OpsPhoneState' 5; $st0=if($st){ [string]$st.Current.Name } else { '(missing)' }; Say "DIAG phone state before: [$st0]"; Shot '80-phone-tab-default'
          Check ($st0 -like '*متوقفة*') 'phone monitor: the default state is OFF (متوقفة)'
          Check ($st0 -like '*لا يوجد رمز ربط*') 'phone monitor: no pairing code exists before it is enabled'
          $en=ById $ow 'OpsPhoneEnable' 5
          if(-not $en){ Say 'NOTEXECUTED phone monitor: enable button not found';} else {
            try{ $en.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL phone enable invoke: $($_.Exception.Message)"; $script:fails++ }
            Start-Sleep 8
            $ce=ById $ow 'OpsPhoneCode' 5; if($ce){ try{ $pcode=[string]$ce.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{ $pcode='' } }
            $parts=@($pcode -split '\.'); Check ($parts.Count -eq 3 -and $parts[0] -eq 'OFAG1' -and $parts[1].Length -eq 43) 'phone monitor: a pairing code of the agreed shape (OFAG1.token43.key) is shown'
            $st=ById $ow 'OpsPhoneState' 5; $st1=if($st){ [string]$st.Current.Name } else { '(missing)' }; Say "DIAG phone state after enable: [$st1]"; Shot '81-phone-enabled'
            # l197: QR image of the pairing code (OpsPhoneQr). UIA bounds say it is laid out; the screen sample below says it is not blank. A person must still read 81-phone-enabled.
            try{ $qe=ById $ow 'OpsPhoneQr' 4; if(-not $qe){ $qe=ByNameRoot $ow 'OpsPhoneQr' 3 }
              if(-not $qe){ Say 'NOTEXECUTED phone QR: OpsPhoneQr element not found';} else {
                $qr=$qe.Current.BoundingRectangle; Say "DIAG phone QR: bounds $((SafeI $qr.X)),$((SafeI $qr.Y)) $((SafeI $qr.Width))x$((SafeI $qr.Height)) offscreen=$($qe.Current.IsOffscreen)"
                Check ((-not $qe.Current.IsOffscreen) -and $qr.Width -ge 120 -and $qr.Height -ge 120 -and [math]::Abs($qr.Width-$qr.Height) -le 2) 'phone QR: the QR image is on screen, at least 120 px and square (UIA bounds, not pixel proof)'
                try{ $qw=(SafeI $qr.Width); $qh=(SafeI $qr.Height); $qb=New-Object System.Drawing.Bitmap $qw,$qh; $qg=[System.Drawing.Graphics]::FromImage($qb); $qg.CopyFromScreen((SafeI $qr.X),(SafeI $qr.Y),0,0,$qb.Size); $qg.Dispose(); $dk=0; $tot=0; for($yy=0;$yy -lt $qh;$yy+=3){ for($xx=0;$xx -lt $qw;$xx+=3){ $px=$qb.GetPixel($xx,$yy); $tot++; if(($px.R+$px.G+$px.B) -lt 300){ $dk++ } } }; $qb.Dispose(); $fr=[math]::Round($dk/[math]::Max(1,$tot),3); Say "DIAG phone QR: dark-pixel fraction $fr over $tot samples"; Check ($fr -gt 0.2 -and $fr -lt 0.75) 'phone QR: the screen area holds a dark/light module pattern (dark fraction between 0.2 and 0.75)' }catch{ Say "NOTEXECUTED phone QR pixel sample: $($_.Exception.Message)";}
              } }catch{ Say "NOTEXECUTED phone QR: $($_.Exception.Message)";}
            Check ($st1 -like '*مفعّلة*') 'phone monitor: the state reads ON after enabling'
            Check ($st1 -like '*Last push OK*') 'phone monitor: the app reports the first push succeeded'
            if($parts.Count -eq 3 -and $parts[1].Length -eq 43){
              Set-Content -Path (Join-Path $OutDir 'phone-code.txt') -Value $pcode -Encoding ascii -NoNewline
              $url='https://firestore.googleapis.com/v1/projects/one-for-all-good/databases/(default)/documents/monitor/'+$parts[1]
              try{ $r1=Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 30; Set-Content -Path (Join-Path $OutDir 'phone-doc-1.json') -Value $r1.Content -Encoding utf8; $d1=$r1.Content | ConvertFrom-Json; $ts1=[string]$d1.fields.ts.integerValue; Say "INFO phone document fetched back: ts=$ts1 c-length=$(([string]$d1.fields.c.stringValue).Length)"; Check ($ts1 -match '^\d{13}$') 'phone monitor: the document exists on the server with an integer ts' }catch{ Say "FAIL phone monitor: fetching the document back failed: $($_.Exception.Message)"; $script:fails++; $ts1='' }
              $dis=ById $ow 'OpsPhoneDisable' 5
              if($dis -and $ts1){
                $nowb=Get-Date; Start-Sleep 70
                try{ $r1b=Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 30; $ts1b=[string](($r1b.Content | ConvertFrom-Json).fields.ts.integerValue); Say "INFO phone push while ON: ts moved $ts1 -> $ts1b"; Check ($ts1b -ne $ts1) 'phone monitor: while ON a later push replaced the document (60 s timer)' }catch{ Say "FAIL phone monitor: second fetch failed: $($_.Exception.Message)"; $script:fails++ }
                try{ $dis.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL phone disable invoke: $($_.Exception.Message)"; $script:fails++ }
                Start-Sleep 3; $r2=Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 30; Set-Content -Path (Join-Path $OutDir 'phone-doc-2.json') -Value $r2.Content -Encoding utf8; $tsOff=[string](($r2.Content | ConvertFrom-Json).fields.ts.integerValue)
                $st=ById $ow 'OpsPhoneState' 5; Say "DIAG phone state after disable: [$([string]$st.Current.Name)]"; Shot '82-phone-disabled'
                Check (([string]$st.Current.Name) -like '*متوقفة*') 'phone monitor: the state reads OFF after disabling'
                Start-Sleep 75
                $r3=Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 30; $tsLater=[string](($r3.Content | ConvertFrom-Json).fields.ts.integerValue); Say "INFO phone after disable: ts $tsOff then (75 s later) $tsLater"
                Check ($tsLater -eq $tsOff) 'phone monitor: after disabling nothing more is pushed (document unchanged for 75 s, longer than the 60 s timer)'
              } else { Say 'NOTEXECUTED phone monitor: disable button or first timestamp missing';}
            }
          }
        }
        [void](CloseOps 'ph1-close')
      }
    } else { Say 'NOTEXECUTED phone monitor: could not open the Products page' }
  }catch{ Say "FAIL phone monitor block: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber): $(([string]$_.InvocationInfo.Line).Trim()))"; $script:fails++ }
  Sanitize 'before-draft'
  # l120b: draft receive screen (opens, empty draft cannot be saved, a manual row stays blocked until it is complete)
  try{
    if(NavTo @('الأصناف والمشتريات','Products & Purchasing') 'draft-items' 'ProductGrid'){
      $db0=Pick 'DraftReceiveButton' 4
      if(-not $db0){ Say 'NOTEXECUTED draft receive: DraftReceiveButton not found'; Shot '61-draft-no-button' } else {
        try{ $db0.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL draft receive: open: $($_.Exception.Message)"; $script:fails++ }
        Start-Sleep 3; $dw=$null; foreach($w in (TopWins $p.Id)){ if($w.Current.Name -like '*مسودة استلام*'){ $dw=$w } }
        if(-not $dw){ try{ $wc=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Window); foreach($w in @($main.FindAll($TS::Descendants,$wc))){ if($w.Current.Name -like '*مسودة استلام*'){ $dw=$w } } }catch{} }
        if(-not $dw){ Say 'NOTEXECUTED draft receive: window did not open'; Shot '61-draft-not-open' } else {
          Shot '61-draft-open'; Say 'PASS draft receive: window opened'
          $sv=ById $dw 'DraftSave' 4; if($sv){ Check (-not $sv.Current.IsEnabled) 'draft receive: Save is disabled while the draft is empty' } else { Say 'FAIL draft receive: DraftSave not found'; $script:fails++ }
          $ad=ById $dw 'DraftAddRow' 4; if($ad){ try{ $ad.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL draft receive: add row: $($_.Exception.Message)"; $script:fails++ }; Start-Sleep 2
            $sv=ById $dw 'DraftSave' 4; if($sv){ Check (-not $sv.Current.IsEnabled) 'draft receive: Save stays disabled with an incomplete manual row' }
            GridDump $dw 'DraftGrid' 'draft-grid'; Shot '62-draft-manual-row'
            $se=ById $dw 'DraftSummary' 3; $sm=''; if($se){ $sm=$se.Current.Name }; Say "INFO draft summary: [$sm]" } else { Say 'FAIL draft receive: DraftAddRow not found'; $script:fails++ }
          try{ $dw.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{}; Start-Sleep 2
        }
      }
    }
  }catch{ Say "FAIL draft receive block: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber): $(([string]$_.InvocationInfo.Line).Trim()))"; $script:fails++ }
  Sanitize 'before-roles'
  [void](RestartApp 'roles')
  # ---- l121: cashier role and English mode (owner creates a cashier, locks, switches to English, logs in as the cashier) ----
  try{
    $ownerRail=@(RailItemsEnglish); $ownerLabels=@($ownerRail | ForEach-Object { $_.Label }); Say "INFO roles: owner rail has $($ownerLabels.Count) items"
    if(NavTo @('الإدارة والنسخ الاحتياطي','Administration and backup') 'roles-settings' 'NewUsername'){
      $nub=ById $main 'NewUiBox' 3; if($nub){ Say 'PASS NewUiBox is reachable on the first Settings entry after a fresh start' } else { Say 'INFO NewUiBox not found by the plain lookup on first Settings entry (Pick fallback follows)'; $nub=Pick 'NewUiBox' 3; if($nub){ Say 'PASS NewUiBox found by the fallback' } else { Say 'FAIL NewUiBox not reachable on Settings'; $script:fails++ } }
      $nu=Pick 'NewUsername' 5; $np=Pick 'NewPassword' 5; $ab=Pick 'AddUserButton' 5
      if(-not ($nu -and $np -and $ab)){ Say 'NOTEXECUTED roles: NewUsername, NewPassword or AddUserButton not found' } else {
        try{ $nu.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('cashier1') }catch{ Say "FAIL roles: set username: $($_.Exception.Message)"; $script:fails++ }
        [void](BringFg); $np.SetFocus(); Start-Sleep -Milliseconds 400; $tr2=TypeSecret $pwCash { FgOurs } { param($k) [System.Windows.Forms.SendKeys]::SendWait($k) }
        Say "DIAG roles: cashier password typed=$($tr2.typed)/$($tr2.expected) lost=$($tr2.lost)"
        Shot '63-roles-new-user-form'
        try{ $ab.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL roles: create button: $($_.Exception.Message)"; $script:fails++ }
        Start-Sleep 3; $md=FindModal; if(-not $md){ $script:rolesCashierMade=$true }; if($md){ Say "DIAG roles: modal after create: [$($md.Current.Name)]"; Shot 'dlg-roles-after-create'; try{ $md.SetFocus() }catch{}; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep 1 }
        $lo=FindLogout 5
        if(-not $lo){ Say 'NOTEXECUTED roles: LogoutButton not found' } else {
          try{ $lo.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL roles: lock: $($_.Exception.Message)"; $script:fails++ }
          Start-Sleep 2; Shot '64-roles-locked'
          $lg=ById $main 'LangButton' 8
          if(-not $lg){ Say 'NOTEXECUTED english: LangButton not found on the login screen' } else {
            try{ $lg.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL english: toggle: $($_.Exception.Message)"; $script:fails++ }
            Start-Sleep 2; $lbn=ById $main 'LoginButton' 5; $lbt=''; if($lbn){ $lbt=[string]$lbn.Current.Name }; Say "INFO english: login button text [$lbt]"; Shot '65-english-login'
            Check ($lbt -match '[A-Za-z]' -and $lbt -notmatch '[\u0600-\u06FF]') 'english mode: the login button text is English'
          }
          if(Login 'cashier1' $pwCash 'cashier'){
            Start-Sleep 2; Shot '66-cashier-main'
            $cr=@(); for($ri=1;$ri -le 5;$ri++){ $cr=@(RailItemsEnglish); if($cr.Count -gt 0){ break }; Say "DIAG cashier rail attempt $ri found 0, waiting 2 s"; Start-Sleep 2 }; if($cr.Count -eq 0){ [void](RailDiag 'cashier') }; $cl=@($cr | ForEach-Object { if($_.Label){ $_.Label } else { $_.Raw } }); Say "INFO cashier rail ($($cl.Count)): $($cl -join ' | ')"
            Check ($cl.Count -ge 1 -and $cl.Count -lt $ownerLabels.Count) "cashier role: the rail shows fewer pages than the owner ($($cl.Count) vs $($ownerLabels.Count))"
            Check (-not (@($cl | Where-Object { $_ -match 'Administration|Backup|Payroll|الإدارة|مسودة الرواتب' }).Count)) 'cashier role: no administration or payroll page in the rail'
            Check (@($cl | Where-Object { $_ -match '[A-Za-z]' -and $_ -notmatch '[\u0600-\u06FF]' }).Count -ge 1) 'english mode: at least one rail label is English'
            if(Get-Command BizRefusalTest -ErrorAction SilentlyContinue){ BizRefusalTest 'permissions-cashier' } else { Say 'INFO permissions-cashier: BizRefusalTest is not loaded (business steps off)' }
            $lo2=FindLogout 5; if($lo2){ try{ $lo2.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{}; Start-Sleep 2 }
            $lg2=ById $main 'LangButton' 8; if($lg2){ try{ $lg2.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{}; Start-Sleep 2 }
            [void](Login 'owner' $pwOwner 'owner-after-roles')
          }
        }
      }
    } else { Say 'NOTEXECUTED roles: could not open the administration page' }
  }catch{ Say "FAIL roles block: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber): $(([string]$_.InvocationInfo.Line).Trim()))"; $script:fails++ }
  if($env:OFAG_STAFF -ne '0'){ try{ $sp3=Join-Path $PSScriptRoot 'staff-steps.ps1'; if(Test-Path $sp3){ . $sp3; StaffSteps } else { Say 'NOTEXECUTED staff: staff-steps.ps1 not found' } }catch{ Say "FAIL staff steps: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ } } else { GateOff 'OFAG_STAFF' 'the staff step at this point' }
  if($env:OFAG_ASK -eq '1'){ try{ $ap=Join-Path $PSScriptRoot 'ask-steps.ps1'; if(Test-Path $ap){ . $ap; AskSteps } else { Say 'NOTEXECUTED ask: ask-steps.ps1 not found';} }catch{ Say "FAIL ask steps: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ } } else { GateOff 'OFAG_ASK' 'the ask step' }
  if($env:OFAG_JOURNEYS -eq '1'){ try{ $jp=Join-Path $PSScriptRoot 'journeys-steps.ps1'; if(Test-Path $jp){ . $jp; JourneySteps } else { Say 'NOTEXECUTED journeys: journeys-steps.ps1 not found';} }catch{ Say "FAIL journeys steps: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ } } else { GateOff 'OFAG_JOURNEYS' 'the journey step' }
  if($env:OFAG_PRINT -ne '0'){ try{ $pr=Join-Path $PSScriptRoot 'print-steps.ps1'; if(Test-Path $pr){ . $pr; PrintSteps } else { Say 'NOTEXECUTED print: print-steps.ps1 not found' } }catch{ Say "FAIL print steps: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ } } else { Say 'NOTEXECUTED print: the paper step was switched off with OFAG_PRINT=0' }
  # ---- l134: invoice photo OCR on a real image (Windows OCR en-US, same path and reader as the draft receive screen). The image is drawn here with SYNTHETIC text; no real invoice. ----
  # What this proves: the engine on this runner reads printed English digits and words from pixels and the reader turns them into rows. It does NOT prove Arabic, handwriting, photos taken with a phone, skew, or the draft screen's file dialog.
  try{
    Add-Type -AssemblyName System.Drawing
    $img=Join-Path $OutDir 'ocr-invoice.png'; $ocrOut=PassName (Join-Path $OutDir 'ocr-result.json')
    $bmp=New-Object System.Drawing.Bitmap 1400,520; $g=[System.Drawing.Graphics]::FromImage($bmp); $g.Clear([System.Drawing.Color]::White); $g.TextRenderingHint=[System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $f=New-Object System.Drawing.Font('Arial',26); $br=[System.Drawing.Brushes]::Black
    $g.DrawString('Synthetic Pharma Supplies',$f,$br,40,30); $g.DrawString('Invoice No 12345    Date 20/11/2026',$f,$br,40,85)
    $hx=@(40,470,580,720,830,960,1140); $hd=@('Item','Qty','Price','Disc','Net','Lot','Expiry'); for($i=0;$i -lt 7;$i++){ $g.DrawString($hd[$i],$f,$br,$hx[$i],150) }
    $rowsT=@( @('Adol Extra','20','12.50','0','250.00','AB1234','05/2028'), @('Cetal Plus','10','30.00','10','270.00','CD5678','11/2027'), @('Zinc Forte','5','45.60','0','228.00','EF9012','03/2029') )
    $y=215; foreach($rw in $rowsT){ for($i=0;$i -lt 7;$i++){ $g.DrawString($rw[$i],$f,$br,$hx[$i],$y) }; $y+=60 }
    $g.DrawString('Total 748.00',$f,$br,830,420); $g.Dispose(); $bmp.Save($img,[System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    $op=Start-Process -FilePath $exe -ArgumentList @('--ocr-selftest',('"'+$img+'"'),('"'+$ocrOut+'"')) -PassThru
    if(-not $op.WaitForExit(150000)){ try{ $op.Kill() }catch{}; Say 'FAIL ocr: the read did not finish in 150 s'; $script:fails++ }
    if(-not (Test-Path $ocrOut)){ Say 'FAIL ocr: no result file'; $script:fails++ } else {
      $oj=Get-Content $ocrOut -Raw -Encoding utf8 | ConvertFrom-Json
      if($oj.error){ Say "FAIL ocr: the engine reported: $($oj.error)"; $script:fails++ } else {
        Say "DIAG ocr: words=$($oj.words) invoiceNo=[$($oj.invoiceNo)] date=[$($oj.date)] total=[$($oj.total)] sum=[$($oj.sum)] rows=$(@($oj.rows).Count) unparsed=$(@($oj.unparsed).Count)"; Say "DIAG ocr text: [$($oj.text)]"
        Check ($oj.words -ge 20) "ocr: words were read from the image ($($oj.words))"
        Check ("$($oj.invoiceNo)" -eq '12345') 'ocr: the invoice number 12345 was read'
        Check ("$($oj.date)" -eq '20/11/2026') 'ocr: the invoice date was read'
        $orows=@($oj.rows); Check ($orows.Count -eq 3) "ocr: three item rows were found ($($orows.Count))"
        for($i=0;$i -lt [Math]::Min(3,$orows.Count);$i++){ $e=$rowsT[$i]; $r=$orows[$i]
          $okr=(("$($r.name)").Trim() -eq $e[0]) -and ([string]$r.qty -eq $e[1]) -and ([decimal]$r.price -eq [decimal]$e[2]) -and ([decimal]$r.disc -eq [decimal]$e[3]) -and ([decimal]$r.net -eq [decimal]$e[4]) -and ($r.lot -eq $e[5]) -and ($r.expiry -eq $e[6])
          Say "DIAG ocr row $($i+1): name=[$($r.name)] qty=$($r.qty) price=$($r.price) disc=$($r.disc) net=$($r.net) lot=[$($r.lot)] exp=[$($r.expiry)] status=$($r.status) flagged=$($r.flagged)"
          Check $okr "ocr: row $($i+1) ($($e[0])) was read exactly: name, quantity, price, discount, net, lot, expiry" }
        Check ([decimal]$oj.total -eq [decimal]748 -and $oj.totalMatches) 'ocr: the invoice total 748.00 was read and equals the sum of the rows'
      }
    }
    # ---- l135 A: the SAME image through the draft receive screen (real window, Pick-image button; a trial-only hook file replaces the file dialog) ----
    $hook=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'OneForAllGood-TRIAL\test-ocr-image.txt'
    try{
      if(Test-Path $img){
        Set-Content -Path $hook -Value $img -Encoding ascii
        if(NavTo @('الأصناف والمشتريات','Products & Purchasing') 'ocr-draft-items' 'ProductGrid'){
          $db1=Pick 'DraftReceiveButton' 4
          if(-not $db1){ Say 'NOTEXECUTED ocr draft screen: DraftReceiveButton not found' } else {
            try{ $db1.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL ocr draft: open: $($_.Exception.Message)"; $script:fails++ }
            Start-Sleep 3; $dw2=$null; $dwNames=@()
            foreach($w in (TopWins $p.Id)){ $dwNames+=[string]$w.Current.Name; if($w.Current.Name -like '*مسودة استلام*' -or $w.Current.Name -like '*Draft*receiv*'){ $dw2=$w } }
            if(-not $dw2){ try{ $wc2=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Window); foreach($w in @($main.FindAll($TS::Descendants,$wc2))){ $dwNames+=[string]$w.Current.Name; if($w.Current.Name -like '*مسودة استلام*' -or $w.Current.Name -like '*Draft*receiv*'){ $dw2=$w } } }catch{} }
            if(-not $dw2){ Say "DIAG ocr draft: windows seen = [$($dwNames -join ' / ')]"; Shot '99-ocr-draft-not-open' }
            if(-not $dw2){ Say 'NOTEXECUTED ocr draft screen: window did not open' } else {
              $pk=ById $dw2 'DraftPickImage' 4
              if(-not $pk){ Say 'NOTEXECUTED ocr draft screen: DraftPickImage not found' } else {
                try{ $pk.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL ocr draft: pick: $($_.Exception.Message)"; $script:fails++ }
                $mt=''; $end=(Get-Date).AddSeconds(240); do{ Start-Sleep 3; $me=ById $dw2 'DraftMessage' 1; $mt=if($me){ [string]$me.Current.Name } else { '' } }while(-not ($mt -like '*قُرئ*' -or $mt -like '*تعذّرت*' -or $mt -like '*لم تُقرأ*') -and (Get-Date) -lt $end)
                Say "DIAG ocr draft message: [$mt]"; Shot '99-ocr-draft-screen'
                $se=ById $dw2 'DraftSupplier' 3; $sv=''; if($se){ try{ $sv=[string]$se.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{} }
                $ie=ById $dw2 'DraftInvoiceNo' 3; $iv=''; if($ie){ try{ $iv=[string]$ie.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{} }
                Say "DIAG ocr draft fields: supplier=[$sv] invoiceNo=[$iv]"; GridDump $dw2 'DraftGrid' 'ocr-draft-grid'
                ClipCheck 'DraftGrid' 'ocr-draft'
                Check ($mt -like '*قُرئ 3 سطر*') 'ocr draft screen: the screen read 3 rows from the image through its own button'
                Check ($iv -eq '12345') 'ocr draft screen: the invoice number field was filled with 12345'
                Check ($sv -eq 'Synthetic Pharma Supplies') 'ocr draft screen: the supplier field holds only the supplier line (not the invoice line)'
                $gt=((@(RowsIn $dw2 'DraftGrid') | ForEach-Object { (RowCells $_) -join ' | ' }) -join ' ;; ')
                Check ($gt -like '*Adol Extra*' -and $gt -like '*Cetal Plus*' -and $gt -like '*Zinc Forte*') 'ocr draft screen: the grid shows the three item names'
              }
              try{ $dw2.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }catch{}; Start-Sleep 2
            }
          }
        } else { Say 'NOTEXECUTED ocr draft screen: could not open the Items page' }
      }
    }catch{ Say "FAIL ocr draft screen block: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber): $(([string]$_.InvocationInfo.Line).Trim()))"; $script:fails++ }
    finally{ Remove-Item $hook -Force -ErrorAction SilentlyContinue }
    # ---- l135 B: Arabic. Probe the Windows OCR languages on this runner; try the free Windows OCR Arabic capability; if an Arabic engine exists, read a SYNTHETIC Arabic-name invoice. ----
    try{
      $psExe=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
      function PsOut($cmd,$sec){ $o=Join-Path $env:TEMP ([guid]::NewGuid().ToString('N')+'.txt'); $enc=[Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($cmd)); $pp=Start-Process -FilePath $psExe -ArgumentList @('-NoProfile','-EncodedCommand',$enc) -RedirectStandardOutput $o -RedirectStandardError ($o+'.err') -PassThru -WindowStyle Hidden; if(-not $pp.WaitForExit($sec*1000)){ try{ $pp.Kill() }catch{}; return 'TIMEOUT' }; $t=''; if(Test-Path $o){ $t=(Get-Content $o -Raw) }; if(Test-Path ($o+'.err')){ $t+=' '+(Get-Content ($o+'.err') -Raw) }; return ([string]$t).Trim() }
      $probe='[void][Windows.Media.Ocr.OcrEngine,Windows.Foundation,ContentType=WindowsRuntime]; ([Windows.Media.Ocr.OcrEngine]::AvailableRecognizerLanguages | ForEach-Object { $_.LanguageTag }) -join ","'
      $langs=PsOut $probe 60; Say "DIAG ocr languages installed: [$langs]"
      if($langs -notmatch 'ar'){
        $inst=PsOut 'try{ (Get-WindowsCapability -Online -Name "Language.OCR*ar-SA*" | Out-String); (Add-WindowsCapability -Online -Name "Language.OCR~~~ar-SA~0.0.1.0" | Out-String) }catch{ "ERR: "+$_.Exception.Message }' 420
        Say "DIAG ocr arabic capability install: [$inst]"
        $langs=PsOut $probe 60; Say "DIAG ocr languages after the install attempt: [$langs]"
      }
      if($langs -notmatch 'ar'){ Say 'NOTEXECUTED arabic ocr: no Arabic OCR engine on this runner (the Windows Arabic OCR capability could not be installed)' } else {
        $imgA=Join-Path $OutDir 'ocr-invoice-ar.png'; $bm=New-Object System.Drawing.Bitmap 1400,520; $g2=[System.Drawing.Graphics]::FromImage($bm); $g2.Clear([System.Drawing.Color]::White); $g2.TextRenderingHint=[System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
        $f2=New-Object System.Drawing.Font('Arial',26); $b2=[System.Drawing.Brushes]::Black; $sf=New-Object System.Drawing.StringFormat; $sf.FormatFlags=[System.Drawing.StringFormatFlags]::DirectionRightToLeft
        $ar1=-join ([char[]](0x0634,0x0631,0x0643,0x0629,0x20,0x0627,0x0644,0x062A,0x062C,0x0631,0x0628,0x0629,0x20,0x0644,0x0644,0x0623,0x062F,0x0648,0x064A,0x0629))
        $nm=@( (-join ([char[]](0x0623,0x062F,0x0648,0x0644,0x20,0x0625,0x0643,0x0633,0x062A,0x0631,0x0627))), (-join ([char[]](0x0633,0x064A,0x062A,0x0627,0x0644,0x20,0x0628,0x0644,0x0633))), (-join ([char[]](0x0632,0x0646,0x0643,0x20,0x0641,0x0648,0x0631,0x062A))) )
        $g2.DrawString($ar1,$f2,$b2,(New-Object System.Drawing.PointF(1300,30)),$sf); $g2.DrawString('Invoice No 12345    Date 20/11/2026',$f2,$b2,40,85)
        $hx2=@(470,580,720,830,960,1140); $hd2=@('Qty','Price','Disc','Net','Lot','Expiry'); for($i=0;$i -lt 6;$i++){ $g2.DrawString($hd2[$i],$f2,$b2,$hx2[$i],150) }
        $y=215; for($r=0;$r -lt 3;$r++){ $rw=$rowsT[$r]; $g2.DrawString($nm[$r],$f2,$b2,(New-Object System.Drawing.PointF(440,$y)),$sf); for($i=1;$i -lt 7;$i++){ $g2.DrawString($rw[$i],$f2,$b2,$hx2[$i-1],$y) }; $y+=60 }
        $g2.DrawString('Total 748.00',$f2,$b2,830,420); $g2.Dispose(); $bm.Save($imgA,[System.Drawing.Imaging.ImageFormat]::Png); $bm.Dispose()
        foreach($mode in @('ar-SA','both')){
          $oa=PassName (Join-Path $OutDir ("ocr-result-ar-$mode.json"))
          $po=Start-Process -FilePath $exe -ArgumentList @('--ocr-selftest',('"'+$imgA+'"'),('"'+$oa+'"'),$mode) -PassThru; if(-not $po.WaitForExit(240000)){ try{ $po.Kill() }catch{}; Say "FAIL arabic ocr ($mode): timed out"; $script:fails++ }
          if(-not (Test-Path $oa)){ Say "FAIL arabic ocr ($mode): no result file"; $script:fails++; continue }
          $oa2=Get-Content $oa -Raw -Encoding utf8 | ConvertFrom-Json; if($oa2.error){ Say "FAIL arabic ocr ($mode): $($oa2.error)"; $script:fails++; continue }
          Say "DIAG arabic ocr ($mode): words=$($oa2.words) rows=$(@($oa2.rows).Count) supplier=[$($oa2.supplier)] text=[$($oa2.text)]"
          if($mode -eq 'both'){
            $ar_rows=@($oa2.rows); Check ($ar_rows.Count -eq 3) "arabic ocr (both engines): three item rows found ($($ar_rows.Count))"
            function FoldAr($t){ return ([regex]::Replace([string]$t,'[\u0622\u0623\u0625\u0671]',[string][char]0x0627)).Trim() }
            $supExp=[regex]::Unescape('\u0634\u0631\u0643\u0629 \u0627\u0644\u062A\u062C\u0631\u0628\u0629 \u0644\u0644\u0623\u062F\u0648\u064A\u0629')
            Check ((FoldAr $oa2.supplier) -eq (FoldAr $supExp)) 'arabic ocr: the supplier line reads in reading order (alef variants folded)'
            for($i=0;$i -lt [Math]::Min(3,$ar_rows.Count);$i++){ $e=$rowsT[$i]; $r=$ar_rows[$i]
              $okn=([decimal]$r.price -eq [decimal]$e[2]) -and ([string]$r.qty -eq $e[1]) -and ([decimal]$r.net -eq [decimal]$e[4]) -and ($r.lot -eq $e[5]) -and ($r.expiry -eq $e[6])
              Say "DIAG arabic ocr row $($i+1): name=[$($r.name)] qty=$($r.qty) price=$($r.price) net=$($r.net) lot=[$($r.lot)] exp=[$($r.expiry)]"
              Check $okn "arabic ocr: row $($i+1) numbers, lot and expiry read exactly"
              Check (([string]$r.name) -match '[\u0600-\u06FF]') "arabic ocr: row $($i+1) name came back as Arabic letters"
              Check ((FoldAr $r.name) -eq (FoldAr $nm[$i])) "arabic ocr: row $($i+1) Arabic name in reading order (alef variants folded: the engine drops hamza marks, display keeps what it read)"
              Say "INFO arabic ocr row $($i+1): hamza kept exactly=$((([string]$r.name).Trim()) -eq $nm[$i])" } } }
      }
    }catch{ Say "FAIL arabic ocr block: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber): $(([string]$_.InvocationInfo.Line).Trim()))"; $script:fails++ }
  }catch{ Say "FAIL ocr block: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber): $(([string]$_.InvocationInfo.Line).Trim()))"; $script:fails++ }
  # ---- l132: network cashier link (host on the main PC, a second program instance started with --station connects over TCP) ----
  # SYNTHETIC data only. This runs on ONE machine over 127.0.0.1: it proves the protocol, security checks and the station screens, NOT a second physical PC, the LAN or the Windows firewall.
  try{
    function PortOpen($pt){ try{ $tc=New-Object System.Net.Sockets.TcpClient; $iar=$tc.BeginConnect('127.0.0.1',$pt,$null,$null); $okc=$iar.AsyncWaitHandle.WaitOne(2000); $res=($okc -and $tc.Connected); $tc.Close(); return $res }catch{ return $false } }
    function NetOps($tag,$act){ try{ return (NetOpsInner $tag $act) }catch{ Say "FAIL network $tag step: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber): $(([string]$_.InvocationInfo.Line).Trim()))"; $script:fails++; try{ [void](CloseOps ($tag+'-close-after-error')) }catch{}; return $null } }
    function NetOpsInner($tag,$act){ if(-not (NavTo @('الأصناف والمشتريات','Products & Purchasing') ($tag+'-inv') 'InvSearchBox')){ Say "NOTEXECUTED network: could not open the Products page ($tag)"; return $null }
      $opened=OpenOps $tag; $ow=OpsWin; if(-not $opened -or -not $ow){ Say "NOTEXECUTED network: the Operations window could not be opened ($tag)"; return $null }
      $tabs=TabByName $ow 'محطات الكاشير'; if(-not $tabs){ Say "NOTEXECUTED network: the stations tab was not found ($tag)"; [void](CloseOps ($tag+'-close')); return $null }
      try{ $tabs.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ Say "INFO net tab select: $($_.Exception.Message)" }; Start-Sleep 1
      $r=& $act $ow; [void](CloseOps ($tag+'-close')); return $r }
    $netCode=NetOps 'net1' { param($ow)
      $st=ById $ow 'OpsNetState' 5; $st0=if($st){ [string]$st.Current.Name } else { '(missing)' }; Say "DIAG net state before: [$st0]"; Shot '91-net-tab-default'
      Check ($st0 -like '*متوقف*') 'network link: the default state is OFF (متوقف)'
      Check (-not (PortOpen 47621)) 'network link: nothing listens on the port before it is enabled'
      $en=ById $ow 'OpsNetEnable' 5; if(-not $en){ Say 'NOTEXECUTED network: enable button not found'; return '' }
      try{ $en.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL net enable invoke: $($_.Exception.Message)"; $script:fails++ }; Start-Sleep 4
      $ce=ById $ow 'OpsNetCode' 5; $c=''; if($ce){ try{ $c=[string]$ce.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{} }
      $pp=@($c -split '\.'); Check ($pp.Count -eq 2 -and $pp[0] -eq 'OFAGN1' -and $pp[1].Length -eq 43) 'network link: a station code of the agreed shape (OFAGN1.43 chars) is shown'
      $st=ById $ow 'OpsNetState' 5; $st1=if($st){ [string]$st.Current.Name } else { '(missing)' }; Say "DIAG net state after enable: [$st1]"; Shot '92-net-enabled'
      Check ($st1 -like '*يعمل*') 'network link: the state reads RUNNING after enabling'
      Check (PortOpen 47621) 'network link: the host now accepts TCP connections on the port (loopback)'
      return $c }
    if($netCode -and $netCode.StartsWith('OFAGN1.')){
      Set-Content -Path (Join-Path $OutDir 'net-code.txt') -Value $netCode -Encoding ascii -NoNewline
      $sp=Start-Process -FilePath $exe -ArgumentList '--station' -PassThru
      $sw=$null; $end=(Get-Date).AddSeconds(40); do{ foreach($w in (TopWins $sp.Id)){ if($w.Current.Name -eq 'محطة كاشير'){ $sw=$w } }; if(-not $sw){ Start-Sleep -Milliseconds 500 } }while(-not $sw -and (Get-Date) -lt $end)
      if(-not $sw){ Say 'FAIL network: the station window did not open'; $script:fails++; Shot '93-net-no-station' } else {
        function SetV($id,$v){ $e=ById $sw $id 5; if(-not $e){ Say "FAIL network: control $id not found"; $script:fails++; return }; try{ $e.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($v) }catch{ Say "FAIL network: set $id : $($_.Exception.Message)"; $script:fails++ } }
        function Clk($id){ $e=ById $sw $id 5; if(-not $e){ Say "FAIL network: button $id not found"; $script:fails++; return }; try{ $e.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL network: click $id : $($_.Exception.Message)"; $script:fails++ } }
        function StatusT(){ $e=ById $sw 'StationStatus' 3; if($e){ return [string]$e.Current.Name } else { return '(missing)' } }
        function StationLogin(){ $pb=ById $sw 'StationPassword' 5; if(-not $pb){ Say 'FAIL network: password box not found'; $script:fails++; return }
          try{ $h=[System.IntPtr]([int]$sw.Current.NativeWindowHandle); [void][M.W]::SetForegroundWindow($h); $sw.SetFocus() }catch{}; Start-Sleep -Milliseconds 400; $pb.SetFocus(); Start-Sleep -Milliseconds 400; [System.Windows.Forms.SendKeys]::SendWait('^a'); Start-Sleep -Milliseconds 100; [System.Windows.Forms.SendKeys]::SendWait('{BACKSPACE}'); Start-Sleep -Milliseconds 150
          $fgS={ try{ $h=[M.W]::GetForegroundWindow(); [uint32]$fp=0; [void][M.W]::GetWindowThreadProcessId($h,[ref]$fp); return ($fp -eq [uint32]$sp.Id) }catch{ return $false } }
          $tr=TypeSecret $pwCash $fgS { param($k) [System.Windows.Forms.SendKeys]::SendWait($k) }; Say "DIAG network: station password typed=$($tr.typed)/$($tr.expected) lost=$($tr.lost)"; Clk 'StationLoginButton'; Start-Sleep 3 }
        Start-Sleep 2; Shot '93-net-station-open'
        # 1. a WRONG station code must not give access
        SetV 'StationHost' '127.0.0.1'; SetV 'StationPort' '47621'; SetV 'StationCode' ('OFAGN1.'+('A'*43)); Clk 'StationConnect'; Start-Sleep 2
        SetV 'StationUser' 'cashier1'; StationLogin; $sb=StatusT; Say "DIAG network wrong-code status: [$sb]"; Shot '94-net-wrong-code'
        $saleBox=ById $sw 'StationSearchButton' 2; Check ($sb -notlike '*تم الدخول*' -and ($null -eq $saleBox -or -not $saleBox.Current.IsEnabled)) 'network link: a station with a WRONG code is not signed in and the sale panel stays disabled'
        # 2. the right code
        SetV 'StationCode' $netCode; Clk 'StationConnect'; Start-Sleep 3; $sc=StatusT; Say "DIAG network connect status: [$sc]"; Check ($sc -like '*تم الاتصال*') 'network link: the station connects with the right code'
        StationLogin; $sl=StatusT; Say "DIAG network login status: [$sl]"; Shot '95-net-station-login'; Check ($sl -like '*تم الدخول*cashier1*Cashier*') 'network link: the cashier signs in over the link and the host reports the real role (Cashier)'
        Clk 'StationShiftButton'; Start-Sleep 3; Say "DIAG network shift status: [$(StatusT)]"
        SetV 'StationSearch' 'Synthetic'; Clk 'StationSearchButton'; Start-Sleep 3; $ss=StatusT; Say "DIAG network search status: [$ss]"
        $g=ById $sw 'StationGrid' 5; $rows=@(); if($g){ $rows=@($g.FindAll($TS::Children,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem)))) }
        Check ($rows.Count -ge 1) "network link: the search returns stock rows from the host ($($rows.Count) rows)"
        if($rows.Count -ge 1){
          # l367: the station grid lists every product the host matches in name order, and the first ones have no sellable stock (l366 tried "Synthetic Expiry Seed", stock 0, and the host correctly refused: not enough unexpired stock).
          # Pick the row by asking the host: try the candidates, add one unit, and keep the first row the host actually puts in the cart. A controlled SR-EDGE line is never tried (l232).
          $cand=@(); foreach($rr in $rows){ $cc=@(RowCells $rr); if($cc.Count -eq 0){ continue }; if(@($cc | Where-Object { $_ -like '*EDGE*' }).Count -gt 0){ continue }; $pos=0; foreach($ix in @(4,5)){ if($ix -lt $cc.Count){ $v=[string]$cc[$ix]; if($v -match '^\d+(\.\d+)?$' -and [decimal]$v -gt 0){ $pos++ } } }; $cand+=[pscustomobject]@{ row=$rr; cells=($cc -join ' | '); pos=$pos } }
          $cand=@($cand | Sort-Object -Property pos -Descending)
          Say "DIAG network: $($cand.Count) candidate rows of $($rows.Count) (SR-EDGE lines skipped; rows that show a positive number in the stock columns are tried first)"
          $ci=@(); $sold=$null; $attempt=0
          foreach($cd in $cand){ $attempt++
            try{ $cd.row.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ Say "INFO network: select row $attempt failed: $($_.Exception.Message)" }; Start-Sleep 1
            SetV 'StationUnits' '1'; Clk 'StationAddButton'; Start-Sleep 3
            $stAdd=StatusT; $cb=ById $sw 'StationCart' 3; $ci=@(); if($cb){ $ci=@($cb.FindAll($TS::Children,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::ListItem)))) }
            Say "DIAG network: attempt $attempt row [$($cd.cells)] -> cart lines=$($ci.Count) status=[$stAdd]"
            if($ci.Count -ge 1){ $sold=$cd; break } }
          if($sold){ Say "DIAG network: selling row [$($sold.cells)] (attempt $attempt of $($cand.Count); l232: a controlled SR-EDGE line is never tried)" }
          Check ($ci.Count -ge 1) "network link: the FEFO pick from the host fills the cart ($($ci.Count) line, from $attempt attempt(s) of $($cand.Count) candidate rows)"; Shot '96-net-cart'
          Clk 'StationSellButton'; Start-Sleep 4; $re=ById $sw 'StationReceipt' 3; $rt=if($re){ [string]$re.Current.Name } else { '(missing)' }; Say "DIAG network receipt: [$rt]"; Shot '97-net-sold'
          Check ($rt -like '*الإيصال*الإجمالي*cashier1*') 'network link: the sale completed on the host and its receipt came back to the station'
        }
      }
      try{ if($sp -and -not $sp.HasExited){ $sp.Kill() } }catch{}; Start-Sleep 2
      [void](NetOps 'net2' { param($ow)
        $dis=ById $ow 'OpsNetDisable' 5; if(-not $dis){ Say 'NOTEXECUTED network: disable button not found'; return $null }
        try{ $dis.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL net disable invoke: $($_.Exception.Message)"; $script:fails++ }; Start-Sleep 3
        $st=ById $ow 'OpsNetState' 5; $st2=if($st){ [string]$st.Current.Name } else { '(missing)' }; Say "DIAG net state after disable: [$st2]"; Shot '98-net-disabled'
        Check ($st2 -like '*متوقف*') 'network link: the state reads OFF after disabling'
        Check (-not (PortOpen 47621)) 'network link: after disabling, the port no longer accepts connections'
        return $null })
    } else { Say 'NOTEXECUTED network link: no station code, the station part did not run';}
  }catch{ Say "FAIL network link block: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber): $(([string]$_.InvocationInfo.Line).Trim()))"; $script:fails++ }
  # l244: the picture pass runs LAST (after every other step) so that a stuck dialog can never cascade into other steps.
  if($env:OFAG_ASK -eq '1'){ try{ if(Get-Command ImageSteps -ErrorAction SilentlyContinue){ $h0=$script:halt; try{ ImageSteps }catch{ Say "FAIL image: $($_.Exception.Message)"; $script:fails++ }; Win32CloseDialogs 'after-image'; if(-not $h0 -and $script:halt -and (-not $p.HasExited)){ Say 'INFO image: a halt raised inside the picture pass was cleared; it ran last'; $script:halt=$false } } else { GateOff 'OFAG_ASK' 'the picture pass (ImageSteps is not defined)' } }catch{ Say "FAIL image (last): $($_.Exception.Message)"; $script:fails++ } } else { GateOff 'OFAG_ASK' 'the picture pass' }
  Sanitize 'before-restart'
  # persistence across a restart
  try{ $p.CloseMainWindow() | Out-Null; Start-Sleep 3; if(-not $p.HasExited){ $p.Kill() } }catch{}
  Start-Sleep 2
  Launch 'launch2'
  if(Login 'owner' $pwOwner 'owner2'){ Start-Sleep 2; Shot '30-relaunch-after-login'; $r2=@(RailDiag 'relaunch'); Check ($r2.Count -ge 8) "after a restart the rail is still the layout ($($r2.Count) items)" }
  # ---- l130: live database encryption (SQLite3 Multiple Ciphers 3.54.1). Runs last because it restarts the app several times. SYNTHETIC trial data only. ----
  try{
    $dbp=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'OneForAllGood-TRIAL\pharmacy.db'; $dbdir=Split-Path $dbp
    function Hdr($f){ try{ $fs=[System.IO.File]::Open($f,'Open','Read','ReadWrite'); $b=New-Object byte[] 15; [void]$fs.Read($b,0,15); $fs.Close(); return [System.Text.Encoding]::ASCII.GetString($b) }catch{ return "(unreadable: $($_.Exception.Message))" } }
    function FindWinWith($id,$sec){ $end=(Get-Date).AddSeconds($sec); do{ foreach($w in (TopWins $p.Id)){ $e=ById $w $id 1; if($e){ return @{ win=$w; el=$e } } }; Start-Sleep -Milliseconds 300 }while((Get-Date) -lt $end); return $null }
    function LaunchWith($tag,$pre){
      $script:p=Start-Process -FilePath $exe -PassThru
      & $pre
      $mb=$null; $mw=$null; $surf='none'; $end=(Get-Date).AddSeconds(150); do{
        $mb=$null; $mw=$null
        foreach($w in (TopWins $script:p.Id)){ if([string]$w.Current.ClassName -eq '#32770'){ $mb=$w } elseif([string]$w.Current.Name){ $mw=$w } }
        if($script:p.HasExited){ Say "FAIL $tag exited early"; return $false }
        $ds=@(); if($mb){ $ds+=@{class='#32770';name=[string]$mb.Current.Name} }; if($mw){ $ds+=@{class=[string]$mw.Current.ClassName;name=[string]$mw.Current.Name} }
        $surf=LaunchSurface $ds
        if($surf -eq 'none'){ Start-Sleep -Milliseconds 400 } }while($surf -eq 'none' -and (Get-Date) -lt $end)
      if($surf -eq 'dialog'){ Say "PASS $tag start warning found"; try{$mb.SetFocus()}catch{}; Start-Sleep -Milliseconds 500; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep 3 }
      elseif($surf -eq 'main'){ Say "INFO $tag no start banner: this build skips it when POS_UI_STATE is set (l473+), and a real application window is up (class=[$([string]$mw.Current.ClassName)] name=[$([string]$mw.Current.Name)])" }
      else { Say "FAIL $tag no start warning"; return $false }
      $script:main=$null; $end=(Get-Date).AddSeconds(150); do{ foreach($w in (TopWins $script:p.Id)){ if($w.Current.ClassName -ne '#32770' -and $w.Current.Name){ $script:main=$w } }; if(-not $script:main){ Start-Sleep -Milliseconds 400 } }while(-not $script:main -and (Get-Date) -lt $end)
      if(-not $script:main){ Say "FAIL $tag no main window"; return $false }
      Say "PASS $tag main window: $($script:main.Current.Name)"; Start-Sleep 2; return $true }
    $h0=Hdr $dbp; Say "DIAG db header before encryption: [$h0]"; Check ($h0 -eq 'SQLite format 3') 'database encryption: before, the file has the plain SQLite header'
    $encOk=$false
    if(NavTo @('الأصناف والمشتريات','Products & Purchasing') 'enc-inventory' 'InvSearchBox'){
      $opened=OpenOps 'enc1'; $ow=OpsWin
      if(-not $opened -or -not $ow){ Say 'NOTEXECUTED database encryption: the Operations window could not be opened';} else {
        $es=ById $ow 'OpsEncState' 6; $es0=if($es){ [string]$es.Current.Name } else { '(missing)' }; Say "DIAG enc state before: [$es0]"; Shot '83-enc-before'
        Check ($es0 -like '*غير مشفرة*') 'database encryption: the window says the database is not encrypted yet'
        $eb=ById $ow 'OpsEncryptDb' 6
        if(-not $eb){ Say 'NOTEXECUTED database encryption: OpsEncryptDb button not found';} else {
          try{ $eb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL enc invoke: $($_.Exception.Message)"; $script:fails++ }
          $m=WaitModal 12
          if($m){ $script:curModal=$m; $descs=ModalDescs $m; $yes=XPickButton $descs 'yes'; if($yes){ [void](PressDesc $yes 'enc-confirm' 'Yes') } else { Say 'FAIL enc: confirmation Yes not identified'; $script:fails++ } } else { Say 'FAIL enc: the confirmation did not appear'; $script:fails++ }
          $rkw=FindWinWith 'RecKeyText' 15
          if(-not $rkw){ Say 'FAIL enc: the recovery key window did not appear'; $script:fails++; Shot '84-enc-no-reckey' } else {
            $rk=''; try{ $rk=[string]$rkw.el.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{}
            Shot '84-enc-recovery-key'
            Check ($rk -match '^[0-9a-f]{64}$') 'database encryption: the recovery key (64 hex = 256-bit) is shown'
            $okb=ById $rkw.win 'RecKeyOk' 3; $okEnabledBefore=$false; try{ $okEnabledBefore=[bool]$okb.Current.IsEnabled }catch{}
            Check (-not $okEnabledBefore) 'database encryption: OK stays disabled until the owner ticks "I saved the key"'
            $cbx=ById $rkw.win 'RecKeySaved' 3; if($cbx){ try{ $cbx.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Toggle() }catch{ Say "FAIL enc tick: $($_.Exception.Message)"; $script:fails++ } }; Start-Sleep 1
            Set-Content -Path (Join-Path $OutDir 'enc-recovery-key.txt') -Value $rk -Encoding ascii -NoNewline
            try{ $okb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL enc OK invoke: $($_.Exception.Message)"; $script:fails++ }
            $m2=WaitModal 40; if($m2){ Say "MODAL enc-done text=[$((@(WinBoxStatics $m2)) -join ' / ')]"; Shot '85-enc-done'; [void](ModalDismiss 'enc-done') } else { Say 'FAIL enc: the finished message did not appear'; $script:fails++ }
            $end=(Get-Date).AddSeconds(60); while(-not $p.HasExited -and (Get-Date) -lt $end){ Start-Sleep -Milliseconds 400 }
            Check ($p.HasExited) 'database encryption: the program closes itself after encrypting'
            $encOk=$true
          }
        }
      }
    } else { Say 'NOTEXECUTED database encryption: could not open the Products page' }
    if($encOk){
      if(-not $p.HasExited){ try{ $p.Kill() }catch{} }; Start-Sleep 2
      $h1=Hdr $dbp; Say "DIAG db header after encryption: [$h1]"; Check ($h1 -ne 'SQLite format 3' -and $h1 -notlike '(unreadable*') 'database encryption: after, the file does NOT have the SQLite header'
      $bytes=[System.IO.File]::ReadAllBytes($dbp); $txt=[System.Text.Encoding]::UTF8.GetString($bytes); Check (-not $txt.Contains('Synthetic Fast A') -and -not $txt.Contains('owner')) 'database encryption: product and user names are not readable in the file bytes'
      Check (Test-Path (Join-Path $dbdir 'db-key.dat')) 'database encryption: the Windows-protected key file exists'
      $pb=@(Get-ChildItem -Path $dbdir -Filter 'pharmacy.db.plain-backup-*' -ErrorAction SilentlyContinue); Check ($pb.Count -ge 1 -and (Hdr $pb[0].FullName) -eq 'SQLite format 3') 'database encryption: a plain safety copy exists (and is plain, to be deleted by the owner)'
      # restart: key comes from Windows silently, data is there
      $okL=LaunchWith 'launch3' {}
      if(-not $okL){ Say 'FAIL launch3 (encrypted database, stored key) did not start'; $script:fails++ } elseif(Login 'owner' $pwOwner 'owner-encrypted'){
        Start-Sleep 2; Shot '86-enc-relaunch'
        if(NavTo @('الأصناف والمشتريات','Products & Purchasing') 'enc-items' 'InvSearchBox'){
          $sb=Pick 'InvSearchBox' 5; if($sb){ try{ $sb.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('Synthetic Fast A') }catch{} ; Start-Sleep 2 }
          $found=$false; foreach($r in @(RowsIn $main 'ProductGrid')){ if(@(RowCells $r) -ccontains 'Synthetic Fast A'){ $found=$true; break } }
          Check $found 'database encryption: after restart (key from Windows, no prompt) the data is there: Synthetic Fast A is listed'
          Shot '87-enc-items'
        }
        # delete the plain copies from the app
        $opened=OpenOps 'enc2'; $ow=OpsWin
        if($opened -and $ow){
          $es=ById $ow 'OpsEncState' 6; Check (([string]$es.Current.Name) -like '*مشفرة.*' -and ([string]$es.Current.Name) -notlike '*غير*') 'database encryption: the window now says the database is encrypted'
          $dp=ById $ow 'OpsDeletePlain' 6
          if($dp){ try{ $dp.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL delete-plain invoke: $($_.Exception.Message)"; $script:fails++ }
            $m=WaitModal 10; if($m){ $script:curModal=$m; $descs=ModalDescs $m; $yes=XPickButton $descs 'yes'; if($yes){ [void](PressDesc $yes 'enc-del-confirm' 'Yes') } else { Say 'FAIL enc: delete confirmation Yes not identified'; $script:fails++ } } else { Say 'FAIL enc: the delete confirmation did not appear'; $script:fails++ }
            Start-Sleep 2; Shot '88-enc-plain-deleted'
            $pb2=@(Get-ChildItem -Path $dbdir -Filter 'pharmacy.db.plain-backup-*' -ErrorAction SilentlyContinue); Check ($pb2.Count -eq 0) 'database encryption: the plain safety copies are gone after the owner deletes them in the app'
          } else { Say 'NOTEXECUTED delete plain copies: button not found';}
          [void](CloseOps 'enc2-close')
        } else { Say 'NOTEXECUTED delete plain copies: Operations window did not open';}
      }
      # lost Windows key file: recovery key path (wrong key first, then the right one)
      try{ $p.CloseMainWindow() | Out-Null; Start-Sleep 3; if(-not $p.HasExited){ $p.Kill() } }catch{}; Start-Sleep 2
      Remove-Item -Path (Join-Path $dbdir 'db-key.dat') -Force -ErrorAction SilentlyContinue
      $rkSaved=(Get-Content (Join-Path $OutDir 'enc-recovery-key.txt') -Raw).Trim()
      $okR=LaunchWith 'launch4' {
        $w1=FindWinWith 'RecKeyInput' 25
        if(-not $w1){ Say 'FAIL recovery: the key prompt did not appear when the Windows key file was missing'; $script:fails++; return }
        Say 'PASS recovery: the app asks for the recovery key when the Windows key file is missing'; Shot '89-enc-recovery-prompt'
        try{ $w1.el.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue(('a'*64)) }catch{}
        try{ (ById $w1.win 'RecKeyOk' 3).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{}
        $bad=WaitModal 10; Check ($null -ne $bad) 'recovery: a wrong key is refused with a message'; if($bad){ [void](ModalDismiss 'enc-wrong-key') }
        $w2=FindWinWith 'RecKeyInput' 15
        if(-not $w2){ Say 'FAIL recovery: the prompt did not come back after a wrong key'; $script:fails++; return }
        try{ $w2.el.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($rkSaved) }catch{}
        try{ (ById $w2.win 'RecKeyOk' 3).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "FAIL recovery OK invoke: $($_.Exception.Message)"; $script:fails++ }
      }
      if($okR -and (Login 'owner' $pwOwner 'owner-recovered')){ Start-Sleep 2; Shot '90-enc-recovered'; Check (Test-Path (Join-Path $dbdir 'db-key.dat')) 'recovery: the right recovery key opened the data and re-saved the Windows key file'; $r4=@(RailDiag 'recovered'); Check ($r4.Count -ge 8) "recovery: the app is usable after the recovery key ($($r4.Count) rail items)" }
      elseif(-not $okR){ Say 'FAIL recovery launch did not complete'; $script:fails++ }
    }
  }catch{ Say "FAIL database encryption block: $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber): $(([string]$_.InvocationInfo.Line).Trim()))"; $script:fails++ }
}


if($script:swapDone){ Say 'process at end: the swap block closed the app on purpose and the new build was started, so the running-at-end check does not apply' $true } else { try{ $p.Refresh(); if(-not $p.HasExited){ Say 'PASS process still running at end' } else { Say 'FAIL process exited during the run'; $script:fails++ } }catch{} }
DumpLockLog 'end of run'
DumpCrashLog 'end of run'
try{ Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }catch{}
Say "DIAG navsummary select_reachable=$($script:navSel.Count) attempts=$($script:navTries) per_page=[$(($script:navSel) -join ', ')]"
Say 'EXCLUDED-SCOPE: Manager, Inventory and HR roles, cashier sale and permission refusals, English mode beyond the login screen and rail, DPI scaling, real data'
$closedGateList=if(@($script:closedGates).Count -gt 0){ (@($script:closedGates) | Select-Object -Unique) -join ', ' } else { 'none' }
if($script:fails -gt 0 -or $script:halt -or $script:everHalted -or $script:abort){ Say "RESULT FAILED fails=$($script:fails) halt=$($script:halt) everHalted=$($script:everHalted) notexecuted=$($script:notexec) notexecuted_intended=$($script:notexecIntended) abort=$($script:abort) gates_closed=[$closedGateList] pixel_claims=$($script:pixelClaims) pixel_refused=$($script:pixelRefused)"; WriteVerdict 'run'; exit 1 }
elseif([int]$script:notexec -gt 0){ Say "RESULT PARTIAL fails=0 notexecuted=$($script:notexec) notexecuted_intended=$($script:notexecIntended) gates_closed=[$closedGateList] pixel_claims=$($script:pixelClaims) pixel_refused=$($script:pixelRefused): every assertion that ran held, and $($script:notexec) step(s) did not execute, so this run is partial and is not a pass"; WriteVerdict 'run'; exit 2 }
else { Say "RESULT PASSED fails=0 notexecuted=0 notexecuted_intended=$($script:notexecIntended) gates_closed=[$closedGateList] pixel_claims=$($script:pixelClaims) pixel_refused=$($script:pixelRefused): all assertions passed"; WriteVerdict 'run'; exit 0 }

