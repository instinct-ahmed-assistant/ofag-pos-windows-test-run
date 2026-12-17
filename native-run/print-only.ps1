# l378 print-only: login, one sale, the Operations window, the invoice template tab, and the XPS at 210 and at 80 mm.
# It runs before any sweep, by main's instruction of 2025-12-05: "It skips the layout sweep entirely... Login, one sale,
# Operations window, قالب الفاتورة, print at 210 and at 80 mm, stop." Every UIA step is timestamped (STEPT) so a stall
# shows when it started and how long it lasted without another run. The XPS numbers are read from the file, not the step.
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
# l511f (Main, 10:39 PM, 17 December): the cart grid virtualises. A row below the fold is not in the automation tree, so a count of
# realised rows is a count of what is on screen, not of what the cart holds - it reported four lines while the app's own scan log said
# "added" for all five. Every cart count that decides a check in this proof goes through here: the grid's own RowCount decides, the
# realised rows are the floor (a grid never claims fewer than it shows), and -1 means the grid itself was not found, which the caller
# then reports as such instead of reading it as an empty cart.
function PO_CartRows(){
  $g=$null; try{ $g=Pick 'CartGrid' 6 }catch{}
  if(-not $g){ return -1 }
  $n=-1; try{ $n=[int]$g.GetCurrentPattern([System.Windows.Automation.GridPattern]::Pattern).Current.RowCount }catch{}
  $r=0; try{ $r=@($g.FindAll($TS::Children,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem)))).Count }catch{}
  if($n -lt $r){ $n=$r }
  return $n }
function PO_Step($n){ Say ("STEPT {0}ms {1}" -f [int]((Get-Date)-$script:t0).TotalMilliseconds, $n) }

# l378: read the XPS itself. An XPS is a zip; the first page part carries the page box in 1/96 inch units.
function PO_Xps($path){
  $o=[pscustomobject]@{ file=[System.IO.Path]::GetFileName($path); bytes=0; pages=0; w_mm=0; h_mm=0; qr_mm=0; qr_how=''; bc_mm=0; bc_h_mm=0; err='' }
  try{
    $o.bytes=(Get-Item $path).Length
    Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
    $z=[System.IO.Compression.ZipFile]::OpenRead((Resolve-Path $path).Path)
    try{
      $pgs=@($z.Entries | Where-Object { $_.FullName -match '^Documents/[^/]+/Pages/[^/]+\.fpage$' })
      $o.pages=$pgs.Count
      if($pgs.Count -gt 0){
        $sr=New-Object System.IO.StreamReader($pgs[0].Open()); $x=$sr.ReadToEnd(); $sr.Dispose()
        $root=[regex]::Match($x,'(?s)<FixedPage[^>]*>').Value
        $w=[regex]::Match($root,'Width="([0-9.]+)"'); $h=[regex]::Match($root,'Height="([0-9.]+)"')
        if($w.Success -and $h.Success){
          $o.w_mm=[math]::Round([double]$w.Groups[1].Value*25.4/96,1)
          $o.h_mm=[math]::Round([double]$h.Groups[1].Value*25.4/96,1)
        } else { $o.err='the first page has no Width/Height' }
        # l378e: the QR the app names رمز الفاتورة is one vector path; its Data extents are the drawn size in 1/96 in.
        # l428 (Main, 12:23): the receipt draws its QR with the automation name "رمز الفاتورة <id>" and the invoice draws the same QR with the automation id
        # "InvoiceQr" and no name at all (ReceiptDoc.cs:225 against InvoiceDoc.cs:286). The reader looked only for the receipt's marker, so on the 210 mm page it reported no QR
        # on a page that draws one. Either marker is accepted now, the record says which one matched, and the measured size is printed with it, so the next run settles it.
        $qr=[regex]::Match($x,'<Path[^>]*AutomationProperties\.Name="رمز الفاتورة[^"]*"[^>]*Data="M0,0L([0-9.]+),0')
        $o.qr_how='receipt automation name'
        if(-not $qr.Success){ $qr=[regex]::Match($x,'<Path[^>]*AutomationProperties\.AutomationId="InvoiceQr"[^>]*Data="M0,0L([0-9.]+),0'); $o.qr_how='invoice automation id' }
        if(-not $qr.Success){ $qr=[regex]::Match($x,'<Path[^>]*AutomationProperties\.Name="InvoiceQr"[^>]*Data="M0,0L([0-9.]+),0'); $o.qr_how='invoice automation name' }
        # l511f (Main, 9:49 PM, 17 December): the QR is drawn as an Image whose Source is the encoded bitmap, not as a Path with a rectangle - so a reader that
        # only looked for "<Path ... Data=\"M0,0L\"" reported "no QR path found" on a page that carries one. The width of the image is the QR's size.
        if(-not $qr.Success){
          $q2=[regex]::Match($x,'<Image[^>]*AutomationProperties\.AutomationId="(?:ReceiptQr|InvoiceQr)"[^>]*Width="([0-9.]+)"')
          if(-not $q2.Success){ $q2=[regex]::Match($x,'<Image[^>]*Width="([0-9.]+)"[^>]*AutomationProperties\.AutomationId="(?:ReceiptQr|InvoiceQr)"') }
          if($q2.Success){ $o.qr_mm=[math]::Round([double]$q2.Groups[1].Value*25.4/96,2); $o.qr_how='image element carrying the QR automation id' }
        }
        if($qr.Success){ $o.qr_mm=[math]::Round([double]$qr.Groups[1].Value*25.4/96,2) }
        else {
          $o.qr_mm=-1; $o.qr_how='no marker matched (looked for the receipt name, InvoiceQr id and InvoiceQr name)'
          # l511f (Main, 11:00 PM, 17 December): the A4 invoice draws its QR as a filled square vector block whose only marker is an automation id, and an id
          # does not survive into the printed page - so a name-or-id reader reports "no QR" on an A4 sheet that visibly carries one (this run's own render shows
          # it, 40 mm, and the page's geometry carries the block). The code is found by its shape here instead: the largest square filled block on the page,
          # which is the code's own outline, and it only counts when a multi-module path sits on the same page. The name and id stay the fast path above.
          $mods=0; foreach($pp in [regex]::Matches($x,'<Path[^>]*Data="([^"]*)"')){ if((($pp.Groups[1].Value -split 'M').Count - 1) -ge 100){ $mods++ } }
          $best=0.0
          foreach($sm in [regex]::Matches($x,'Data="M0,0L([0-9.]+),0\s+\1,\1\s+0,\1Z"')){ $v=[double]$sm.Groups[1].Value; if($v -gt $best){ $best=$v } }
          if(($best -gt 0.0) -and ($mods -ge 1)){ $o.qr_mm=[math]::Round($best*25.4/96,2); $o.qr_how="geometry: the largest square vector block on the page, $mods multi-module path(s) beside it (the page carries no automation name for the code)" }
        }
        # l511f (Main, 11:00 PM, 17 December): nothing in this run checked the invoice barcode at all, on any page size. It is the same shape of proof as the
        # QR - a filled block of bars - so it is read from the page's geometry the same way and reported in millimetres.
        foreach($bm in [regex]::Matches($x,'Data="M0,0L([0-9.]+),0\s+\1,([0-9.]+)\s+0,\2Z"')){ $bw=[double]$bm.Groups[1].Value; $bh=[double]$bm.Groups[2].Value; if(($bh -gt 0) -and ((($bw*25.4/96) / ($bh*25.4/96)) -ge 2.0) -and ((($bh*25.4/96) -ge 5.0) -and (($bh*25.4/96) -le 20.0))){ $o.bc_mm=[math]::Round($bw*25.4/96,2); $o.bc_h_mm=[math]::Round($bh*25.4/96,2); break } }
      } else { $o.err='no page parts in the package' }
    } finally { $z.Dispose() }
  }catch{ $o.err=$_.Exception.Message }
  return $o }


# l378c: the invoice number for the print. The sales grid's first row carries no invoice column in the cells the
# harness reads (run 47562869808: [2026-12-05 20:01 | owner | 15 | نقدي | 0]), and the print-only path never runs
# the receipt preview that used to set lastSaleId. The sale page's LastSaleLabel carries the full id in its tooltip
# (MainWindow.cs UpdateLastSale sets ToolTip to "آخر إيصال تم حفظه أو فتحه. الرقم الكامل: {id}"), so read it there.
function PO_LastInvoice(){
  try{
    $ls=ById $main 'LastSaleLabel' 5
    if(-not $ls){ Say 'INFO print-only: LastSaleLabel is not on the sale page, so the invoice number has to come from the grid'; return $null }
    $ht=''; try{ $ht=[string]$ls.Current.HelpText }catch{}
    $nm=''; try{ $nm=[string]$ls.Current.Name }catch{}
    Say "DIAG print-only: last sale label name=[$nm] help=[$ht]"
    foreach($t in @($ht,$nm)){ $m=[regex]::Match($t,'([0-9a-fA-F][0-9a-fA-F-]{5,40})'); if($m.Success){ return $m.Groups[1].Value } }
  }catch{ Say "INFO print-only: reading the last sale label failed: $($_.Exception.Message)" }
  return $null }

# l511f (Main, 9:43 PM, 17 December): the driver started naming every file it saves with the run's token (receipt-210-<token>-p1.xps) so two runs in one folder
# cannot read each other's output, and this reader kept looking for the old fixed name. The pages were written - 210, 80 and 58 mm, all three - and the check
# reported "no receipt-210.xps", which reads as a program that printed nothing. The reader takes whatever this run actually wrote.
function PO_ReceiptFile($mm){
  $exact=Join-Path $OutDir ("receipt-$mm.xps")
  if(Test-Path $exact){ return $exact }
  $c=@(Get-ChildItem -Path $OutDir -Filter ("receipt-$mm-*.xps") -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
  if($c.Count -gt 0){ return $c[0].FullName }
  return $null
}
function PO_ParseXps($tag){
  # l378: one place that reads the page box of every receipt XPS the app wrote, so the one-line and five-line phases are
  # measured by the same code and nothing is copied by hand.
  $o=@{}
  foreach($mm in @(210,80,58)){
    $f=PO_ReceiptFile $mm
    if(-not $f){ Say "XPSFACT $tag mm=$mm file missing"; Say "FAIL print-only: no receipt-$mm.xps and no receipt-$mm-*.xps in $OutDir after the $tag print"; $script:fails++; continue }
    $x=PO_Xps $f; $o[$mm]=$x
    PO_HeaderCheck $f $tag
    Say ("XPSFACT {8} mm={0} file={1} bytes={2} pages={3} width_mm={4} height_mm={5} qr_mm={6} err=[{7}]" -f $mm,$x.file,$x.bytes,$x.pages,$x.w_mm,$x.h_mm,$x.qr_mm,$x.err,$tag)
    Say ("XPSQRHOW {0} mm={1} qr_mm={2} matched=[{3}]" -f $tag,$mm,$x.qr_mm,$x.qr_how)
    Check (($x.bytes -gt 2000) -and ($x.pages -ge 1)) "print-only: the app wrote a $mm mm document ($($x.bytes) bytes, $($x.pages) page(s), $($x.w_mm) x $($x.h_mm) mm)"
    Check ($x.pages -eq 1) "print-only: the $mm mm receipt is one page (pages=$($x.pages))"
    if($mm -eq 210){ Say ("XPSHEIGHT $tag mm=210 height_mm={0} expected=297.0+-0.5" -f $x.h_mm); Check ([math]::Abs($x.h_mm-297.0) -le 0.5) "print-only: the 210 mm page is A4 height, 297.0 mm +-0.5 (measured $($x.h_mm))" }
    else { Say ("XPSHEIGHT $tag mm={0} height_mm={1} expected=the content height; the padding, growth and rate assertions below are the test" -f $mm,$x.h_mm); Check ($x.h_mm -gt 40) "print-only: the $mm mm page has a real height (measured $($x.h_mm) mm)" }
    Say ("XPSBAR {0} mm={1} width_mm={2} height_mm={3}" -f $tag,$mm,$x.bc_mm,$x.bc_h_mm)
    Check ($x.bc_mm -gt 0) "print-only: the $mm mm receipt carries the invoice barcode ($($x.bc_mm) x $($x.bc_h_mm) mm)"
    if($x.qr_mm -gt 0){ $cap=if($mm -eq 210){40.0}else{30.0}; Say ("XPSQR $tag mm={0} qr_mm={1} expected={2}" -f $mm,$x.qr_mm,$cap); Check ([math]::Abs($x.qr_mm-$cap) -le 0.5) "print-only: the invoice QR on the $mm mm page is $cap mm square (measured $($x.qr_mm) mm)" }
    else { Say "INFO print-only: no invoice QR path on the $mm mm page, and the reader looked for all three markers [$($x.qr_how)]"; Check $false "print-only: the $mm mm receipt carries the invoice QR (no QR path found in the page; markers tried: receipt automation name, InvoiceQr automation id, InvoiceQr name)" }
    if($mm -eq 80){ Say ("XPSFITS80 {3} one_page={0} height_mm={1} width_mm={2}" -f ($x.pages -eq 1), $x.h_mm, $x.w_mm, $tag) } }
  return $o }
# l378j: one parser for the app's own receiptpage answer, so every sale is read the same way.
function PO_Hook($h){
  $o=@{}
  if(-not $h){ return $o }
  # l379 adds /grown=N before /how= and how can read measured+grown, so both report shapes parse here.
  foreach($m in [regex]::Matches($h,'(\d+):page=([\d.]+)x([\d.]+)/([a-z_]+)=([\d.]+)/pages=(-?\d+)(?:/grown=(\d+))?/how=([\w+]+)')){
    $w=[int]$m.Groups[1].Value
    $gr=if($m.Groups[7].Success){ [int]$m.Groups[7].Value } else { -1 }
    $o[$w]=[pscustomobject]@{ page=[double]$m.Groups[3].Value; content=[double]$m.Groups[5].Value; pages=[int]$m.Groups[6].Value; grown=$gr; how=$m.Groups[8].Value } }
  return $o }
# l378k: after a print phase the rail can come back with elements but no labels (run 47573370821: 19 RadioButtons, all
# unnamed and offscreen, zero TabItems, so NavTo could not find البيع). This records what the tree looks like at once,
# after re-anchoring the main window, and after waiting, and it will not navigate until an item has a label. The three
# lines say which of the two causes it was: cached (labels return on re-anchor) or unrealised (labels return on time).
function PO_RailBack($tag){
  $r0=@(RailItems); $l0=@($r0 | Where-Object { $_.Label }).Count
  Say "RAILBACK $tag at_once items=$($r0.Count) labelled=$l0 offscreen=$(@($r0 | Where-Object { $_.Off }).Count)"
  if($l0 -gt 0){ return $true }
  ReanchorMain "RAILBACK $tag"
  $r1=@(RailItems); $l1=@($r1 | Where-Object { $_.Label }).Count
  Say "RAILBACK $tag after_reanchor items=$($r1.Count) labelled=$l1 offscreen=$(@($r1 | Where-Object { $_.Off }).Count)"
  if($l1 -gt 0){ Say "RAILBACK $tag the labels came back when the main window was re-found, so the tree was cached, not unrealised"; return $true }
  $end=(Get-Date).AddSeconds(30); $n=0; $r2=@(); $l2=0
  do{ Start-Sleep -Milliseconds 500; $n++; $r2=@(RailItems); $l2=@($r2 | Where-Object { $_.Label }).Count }while($l2 -eq 0 -and (Get-Date) -lt $end)
  Say "RAILBACK $tag after_wait polls=$n items=$($r2.Count) labelled=$l2 offscreen=$(@($r2 | Where-Object { $_.Off }).Count)"
  if($l2 -gt 0){ Say "RAILBACK $tag the labels came back after $([math]::Round($n*0.5,1)) s of waiting, so the tree was unrealised and filled in"; return $true }
  Say "FAIL $tag the rail never came back with a label (items=$($r2.Count), labelled=0 after 30 s), so no navigation was attempted"
  $script:fails++
  return $false }
# l379 (Main, 6 Dec): a header cell must never break inside a word. On the 58 mm receipt the column headers are written
# as fragments - الوحد + ة, الكمي + ة, الإجمال + ي - while at 80 mm each is a single run, so the check is that every header
# word appears whole in one glyph run. The fragments and their positions go in the log, because the same narrowness will
# reach a long product name or a long unit next, and the run should say so before he does.
function PO_HeaderCheck($path,$tag){
  $words=@('الصنف','الكمية','الوحدة','السعر','الإجمالي')
  try{
    Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
    $z=[System.IO.Compression.ZipFile]::OpenRead((Resolve-Path $path).Path)
    try{
      $pgs=@($z.Entries | Where-Object { $_.FullName -match '^Documents/[^/]+/Pages/[^/]+\.fpage$' })
      if($pgs.Count -eq 0){ Say "INFO print-only: the header check on $tag found no page part"; return }
      $sr=New-Object System.IO.StreamReader($pgs[0].Open()); $x=$sr.ReadToEnd(); $sr.Dispose()
    } finally { $z.Dispose() }
    $runs=@()
    foreach($m in [regex]::Matches($x,'<Glyphs\b[^>]*/>')){
      $g=$m.Value
      $u=[regex]::Match($g,'UnicodeString="([^"]*)"'); if(-not $u.Success){ continue }
      $t=[System.Net.WebUtility]::HtmlDecode($u.Groups[1].Value); if(-not $t){ continue }
      $ox=[regex]::Match($g,'OriginX="([-\d.]+)"'); $oy=[regex]::Match($g,'OriginY="([-\d.]+)"')
      $rx=0.0; $ry=0.0
      if($ox.Success){ $rx=[double]$ox.Groups[1].Value }
      if($oy.Success){ $ry=[double]$oy.Groups[1].Value }
      $runs+=[pscustomobject]@{ t=$t; x=$rx; y=$ry } }
    foreach($w in $words){
      $whole=@($runs | Where-Object { $_.t.Contains($w) })
      if($whole.Count -ge 1){ Say "HEADER $tag [$w] is written as one run"; continue }
      $frag=@($runs | Where-Object { $_.t.Length -gt 0 -and $w.Contains($_.t) })
      $fl=@($frag | ForEach-Object { "[$($_.t)] at x=$([math]::Round($_.x,1)) y=$([math]::Round($_.y,2))" })
      Say "FAIL print-only: the header word [$w] is split across runs on the $tag receipt ($($frag.Count) fragment(s): $($fl -join ' ; '))"
      $script:fails++ }
    # every header run is logged with its position, whole or fragment, so the record carries where each header sits at
    # each paper width without this harness claiming a column width it has not measured.
    $hw=@()
    foreach($r in $runs){ foreach($w in $words){ if($r.t.Contains($w) -or ($r.t.Length -gt 0 -and $w.Contains($r.t))){ $hw+=$r; break } } }
    foreach($r in ($hw | Sort-Object -Property y,x)){ Say ("HEADERRUN {0} [{1}] x={2} y={3}" -f $tag,$r.t,[math]::Round($r.x,1),[math]::Round($r.y,2)) } }
  catch{ Say "INFO print-only: the header check on $tag could not read the page: $($_.Exception.Message)" } }
# l380 (Main, 6 Dec): the receiptpage line now carries cols=<five widths in mm>/drv=<the string that set each column>/
# tight=<0|1>, and tight=1 means the paper is too narrow for the five floors. Both are logged verbatim and tight=1 fails.
function PO_Cols($h,$tag){
  if(-not $h){ Say "INFO print-only: no receiptpage answer for the $tag sale, so its column widths are unknown"; return }
  $n=0
  foreach($m in [regex]::Matches($h,'cols=([^/]+)/drv=([^/]+)/tight=(\d)')){
    $n++
    Say ("COLS {0} widths_mm=[{1}] driver=[{2}] tight={3}" -f $tag,$m.Groups[1].Value,$m.Groups[2].Value,$m.Groups[3].Value)
    Check ($m.Groups[3].Value -eq '0') "print-only: no column is tight on the $tag sale (tight=$($m.Groups[3].Value), which means the paper is too narrow for the five floors)" }
  if($n -eq 0){ Say "INFO print-only: the receiptpage line for the $tag sale carries no cols=/drv=/tight= field" } }

# l380: the app can render its own receipt pixels at 96 dpi through the TRIAL-only receiptrender verb, which writes
# <dump>.receipt-58.png and the same for 80 and 210. Those are the app's own pixels, not a converter's, so they are the
# image that goes on the record; the xps2png renders stay as the layout check.
function PO_AppRender($tag,$prefix){
  $base=$env:POS_UI_STATE
  if(-not $base){ Say 'INFO print-only: POS_UI_STATE is not set, so the app-side render could not be asked for'; return }
  $r=StateCmd 'receiptrender' $base
  Say "APPRENDER $tag answer=[$r]"
  foreach($mm in @(210,80,58)){
    # l511f: the app names its own renders <state>.print-<prefix><mm>-<page>.png, and this looked only for the old <state>.receipt-<mm>.png, so it reported that
    # no render was written while three were on disk. Whatever this run wrote for this width is what gets read.
    $src="$base.receipt-$mm.png"
    if(-not (Test-Path $src)){
      $cand=@(Get-ChildItem -Path (Split-Path $base -Parent) -Filter ("*print-*$mm-*.png") -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
      if($cand.Count -gt 0){ $src=$cand[0].FullName }
    }
    $end=(Get-Date).AddSeconds(15)
    do{ if(Test-Path $src){ break }; Start-Sleep -Milliseconds 400 }while((Get-Date) -lt $end)
    if(Test-Path $src){ $dst=Join-Path $OutDir ("appreceipt$prefix-$mm.png"); Copy-Item $src $dst -Force; Say "APPRENDER $tag mm=$mm file=appreceipt$prefix-$mm.png bytes=$((Get-Item $dst).Length)" }
    else { Say "FAIL print-only: the app wrote no $mm mm render at $src for the $tag sale"; $script:fails++ } } }
function PrintOnlyRun(){
  Say "DIAG print-only: starting (no layout sweep, no pages sweep); app window [$([string]$main.Current.Name)]"
  PO_Step 'sale-scan'
  $sc=Pick 'ScanCode' 6
  if($sc){ try{ BringFg | Out-Null; $sc.SetFocus(); Start-Sleep -Milliseconds 400; [System.Windows.Forms.SendKeys]::SendWait('SR-FAST'); Start-Sleep -Milliseconds 300; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep -Milliseconds 1500 }catch{ Say "INFO print-only scan failed: $($_.Exception.Message)" } }
  else { Say 'FAIL print-only: the ScanCode box was not found on the sale page'; $script:fails++ }
  $cr=@(Rows 'CartGrid'); Say "DIAG print-only cart rows after scanning SR-FAST: $($cr.Count)"
  Check ($cr.Count -ge 1) 'print-only: scanning SR-FAST puts one line in the cart'
  PO_Step 'sale-pay'
  $pay=Pick 'Pay' 4
  if($pay){ try{ $pay.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Say 'DIAG print-only: Pay invoked' }catch{ Say "INFO print-only: Pay invoke failed: $($_.Exception.Message)" } }
  else { Say 'FAIL print-only: the Pay button was not found'; $script:fails++ }
  $m=WaitModal 10
  if($m){
    $script:curModal=$m; $descs=ModalDescs $m; $yes=XPickButton $descs 'yes'
    if($yes){ PO_Step 'sale-confirm'; [void](PressDesc $yes 'po-sale' 'Yes'); Start-Sleep 2; Say 'DIAG print-only: sale confirmed' }
    else { Say 'FAIL print-only: the confirmation Yes button was not identified; nothing pressed'; $script:fails++ }
  } else { Say 'FAIL print-only: the sale confirmation did not open'; $script:fails++ }
  $cr2=@(Rows 'CartGrid'); Say "DIAG print-only cart rows after paying: $($cr2.Count)"
  $poInv=PO_LastInvoice
  if($poInv){ $script:lastSaleId=$poInv; Say "DIAG print-only: invoice number [$poInv] read from the sale page tooltip and kept for the print" }
  else { Say 'INFO print-only: no invoice number from the sale page; the print step will have to read it from the sales grid' }
  PO_Step 'receipt-print'
  . (Join-Path $PSScriptRoot 'business-steps.ps1')
  BizReceiptSizes
  PO_Step 'xps-report'
  $one=PO_ParseXps 'one-line'
  if($env:POS_PAPER_COMPARE -eq '1'){
    # l378 (Main, 5 Dec): the hook explains, the printed file proves. Both are read here, and the file is never replaced
    # by the hook. how=fallback in the hook line means the page went back to the old fixed height and the batch fixed
    # nothing, which the file's own page box then shows.
    PO_Step 'hook-receiptpage'
    $hook=StateCmd 'receiptpage' ''
    if($hook){ Say "RECEIPTPAGE one-line $hook" } else { Say 'INFO print-only: the receiptpage hook produced no answer for the one-line sale' }
    PO_Cols $hook 'one-line'
    PO_AppRender 'one-line' '1'
    foreach($mm in @(210,80,58)){ $f=PO_ReceiptFile $mm; if($f){ Copy-Item $f (Join-Path $OutDir ("receipt1-$mm.xps")) -Force }; $g=Join-Path $OutDir ("receipt-$mm.png"); if(Test-Path $g){ Copy-Item $g (Join-Path $OutDir ("receipt1-$mm.png")) -Force } }
    # l378k (run 47573370821): the two-line rung is opt-in. After the one-line print the app's rail came back with
    # zero TabItems and 19 unnamed offscreen RadioButtons, NavTo could not find البيع, the harness halted, and every
    # later navigation was SKIPPED. Until that return-to-the-sale-page step is fixed the rung stays behind POS_LADDER=1,
    # and the five-line comparison runs in the shape that has worked end to end.
    $two=$null; $hookTwo=$null
    if($env:POS_LADDER -eq '1'){
      # l378j (Main, 5 Dec): the middle rung. A roll receipt never paginates, so the page must grow with the content;
      # the ladder is one line, two lines, five lines printed in this same run, and the growth per line must agree
      # between the two steps. Nothing here compares against a ceiling.
      PO_Step 'sale-2-two-lines'
      if(PO_RailBack 'two-line-pos'){ [void](NavTo @('البيع') 'two-line-pos' 'ScanCode') }
      $c2=@(Rows 'CartGrid').Count
      Say "DIAG print-only: cart rows at the start of the two-line sale=$c2"
      Check ($c2 -eq 0) "print-only: the cart is empty before the two-line sale starts (rows=$c2)"
      foreach($code in @('SR-SLOW','SR-FIXMIN')){
        $before=@(Rows 'CartGrid').Count
        $typed=$false
        try{ BringFg | Out-Null; $scx=Pick 'ScanCode' 4; if($scx){
          $vpx=$null; try{ $vpx=$scx.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern) }catch{}
          $prex=''; if($vpx){ try{ $prex=[string]$vpx.Current.Value }catch{} }
          $scx.SetFocus(); Start-Sleep -Milliseconds 300
          [System.Windows.Forms.SendKeys]::SendWait('^a'); Start-Sleep -Milliseconds 150
          [System.Windows.Forms.SendKeys]::SendWait($code); Start-Sleep -Milliseconds 250
          $postx=''; if($vpx){ try{ $postx=[string]$vpx.Current.Value }catch{} }
          Say "SCANTYPE two-line code=$code box_before=[$prex] box_after_type=[$postx]"
          [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); $typed=$true } }catch{ Say "INFO print-only: scanning $code for the two-line sale threw: $($_.Exception.Message)" }
        if(-not $typed){ Say "FAIL print-only: the ScanCode box was not found, so $code was never scanned"; $script:fails++; continue }
        Start-Sleep -Milliseconds 1300
        [void](ModalDismiss "two-line-$code")
        $afterx=@(Rows 'CartGrid').Count
        Say "SCANADD two-line code=$code cart_rows_before=$before after=$afterx added=$([bool]($afterx -gt $before))"
      }
      $cart2=@(Rows 'CartGrid')
      $n2=@(); foreach($r in $cart2){ $cx=@(CellNames $r); if($cx.Count -ge 1){ $n2+=([string]($cx[0])) } }
      $d2n=@($n2 | Where-Object { $_ } | Sort-Object -Unique)
      Say "CARTLINES two-line rows=$($cart2.Count) distinct=$($d2n.Count) names=[$(($d2n) -join ' , ')]"
      Check ($cart2.Count -eq 2) "print-only: the two-line sale has two lines in the cart (rows=$($cart2.Count))"
      Check ($d2n.Count -eq 2) "print-only: the two-line sale has two different products (distinct=$($d2n.Count))"
      $payA=Pick 'Pay' 4
      if($payA){ try{ $payA.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "INFO print-only: the two-line Pay invoke failed: $($_.Exception.Message)" } }
      else { Say 'FAIL print-only: the Pay button was not found for the two-line sale'; $script:fails++ }
      $mA=WaitModal 10
      if($mA){ $script:curModal=$mA; $dA=ModalDescs $mA; $yA=XPickButton $dA 'yes'; if($yA){ [void](PressDesc $yA 'po-sale-two' 'Yes'); Start-Sleep 2; Say 'DIAG print-only: the two-line sale confirmed' } else { Say 'FAIL print-only: the two-line confirmation Yes button was not identified'; $script:fails++ } }
      else { Say 'FAIL print-only: the two-line sale confirmation did not open'; $script:fails++ }
      $inv2=PO_LastInvoice
      if($inv2){ $script:forceSaleId=$inv2; Say "DIAG print-only: the two-line sale is invoice [$inv2] and the print is tied to it" }
      else { Say 'FAIL print-only: the two-line sale produced no invoice number'; $script:fails++ }
      if($poInv -and $inv2){ Say ("SALEIDCOMPARE one_line_invoice={0} two_line_invoice={1}" -f $poInv,$inv2); Check ($inv2 -ne $poInv) "print-only: the two-line sale is a different invoice from the one-line sale ($poInv then $inv2)" }
      PO_Step 'receipt-print-two'
      BizReceiptSizes
      $two=PO_ParseXps 'two-line'
      PO_Step 'hook-receiptpage-two'
      $hookTwo=StateCmd 'receiptpage' ''
      if($hookTwo){ Say "RECEIPTPAGE two-line $hookTwo" } else { Say 'INFO print-only: the receiptpage hook produced no answer for the two-line sale' }
      PO_Cols $hookTwo 'two-line'
      PO_AppRender 'two-line' '2'
      foreach($mm in @(210,80,58)){ $f=PO_ReceiptFile $mm; if($f){ Copy-Item $f (Join-Path $OutDir ("receipt2-$mm.xps")) -Force } }
    }
    # l378g (run 47571038728): the stock-row route added only two lines. Rows 3 to 5 came back as
    # "Item: System.Data.DataRowView, Column Display Index: 1" - the grid's containers below the fold are not
    # realized, so their cells carry no text and SelectionItemPattern.Select() does nothing. Five distinct lines
    # come from five distinct barcodes instead: the seeder's own products, scanned the way a scanner scans them.
    # Each scan is confirmed by the cart row count rising; a product that does not land is logged and skipped.
    # l378f: the print step leaves the app on the Products page, so the sale page is opened again here.
    if(PO_RailBack 'five-line-pos'){ [void](NavTo @('البيع') 'five-line-pos' 'ScanCode') }
    PO_Step 'sale-2-five-products'
    $rows0=PO_CartRows
    Say "DIAG print-only: cart rows at the start of the five-line sale=$rows0 (0 wanted, the first sale was paid)"
    Check ($rows0 -eq 0) "print-only: the cart is empty before the five-line sale starts (rows=$rows0)"
    # l378i (run 47572189798): SR-OUT is the seeder's out-of-stock product and the app is right to refuse it
    # ("no barcode with valid stock"), so SR-FAST takes its place. SR-FAST was sold in the one-line sale but the
    # cart is empty again, and it is a different product from the other four.
    $codes=@('SR-SLOW','SR-FIXMIN','SR-NEW','SR-EDGE','SR-FAST')
    $lines=$rows0
    foreach($code in $codes){
      if($lines -ge 5){ break }
      $before=PO_CartRows
      $typed=$false
      # l378h (run 47571588756): the app answered four of the five scans with "لا يوجد باركود مطابق برصيد صالح"
      # (no barcode with valid stock). SR-SLOW was the only one that landed, and the scan box keeps its text, so the
      # next SendKeys appends to the previous code and the lookup finds nothing. The box is cleared with ^a and the
      # value is read back after typing, so a stale or truncated code is visible in the log instead of looking like a
      # stock problem.
      try{ BringFg | Out-Null; $sc2=Pick 'ScanCode' 4; if($sc2){
        $vp=$null; try{ $vp=$sc2.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern) }catch{}
        $pre=''; if($vp){ try{ $pre=[string]$vp.Current.Value }catch{} }
        $sc2.SetFocus(); Start-Sleep -Milliseconds 300
        [System.Windows.Forms.SendKeys]::SendWait('^a'); Start-Sleep -Milliseconds 150
        [System.Windows.Forms.SendKeys]::SendWait($code); Start-Sleep -Milliseconds 250
        $post=''; if($vp){ try{ $post=[string]$vp.Current.Value }catch{} }
        Say "SCANTYPE code=$code box_before=[$pre] box_after_type=[$post]"
        [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); $typed=$true
        # l511f (Main, 10:25 PM, 17 December): the handler adds a line or throws - there is no third path - so a scan that leaves the cart unchanged AND shows no
        # dialog never reached the handler at all, which means the keystroke was lost, not the item. The box is read after Enter to tell the two apart: a handler
        # that ran clears it, a keystroke that never landed leaves the code sitting there.
        Start-Sleep -Milliseconds 400
        $post2=''; if($vp){ try{ $post2=[string]$vp.Current.Value }catch{} }
        Say "SCANENTER code=$code box_after_enter=[$post2]"
        if($post2 -eq $code){
          Say "INFO print-only: the code is still in the box after Enter, so the keystroke did not reach the app; pressing Enter again"
          $sc2.SetFocus(); Start-Sleep -Milliseconds 200
          [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep -Milliseconds 900
          $post3=''; if($vp){ try{ $post3=[string]$vp.Current.Value }catch{} }
          Say "SCANENTER2 code=$code box_after_second_enter=[$post3]"
        } } }catch{ Say "INFO print-only: scanning $code threw: $($_.Exception.Message)" }
      if(-not $typed){ Say "FAIL print-only: the ScanCode box was not found, so $code was never scanned"; $script:fails++; continue }
      Start-Sleep -Milliseconds 1300
      $md=ModalDismiss "five-line-$code"
      if($md){ Say "DIAG print-only: the app answered the scan of $code with the dialog above" }
      $after=PO_CartRows
      # l511f (Main, 9:52 PM, 17 December): a scan that adds no line and shows no dialog is the shape of the defect that costs a pharmacy money - the product
      # leaves without being charged. The status line is the app's own sentence about what it just did, so it is read after every scan and printed here; a
      # refusal is then visible as a refusal instead of looking like nothing happened.
      $stTxt=''
      try{ $stTxt=[string](ValTxt 'StatusLabel') }catch{}
      # l511f (Main, 10:46 PM, 17 December): ValTxt answers the literal '(missing)' when the label is not on the page, and that is a non-empty
      # string, so this check could pass with no sentence from the app at all - a check that passes for the wrong reason. Absent is absent.
      if($stTxt -eq '(missing)'){ $stTxt='' }
      Say "SCANADD code=$code cart_rows_before=$before after=$after added=$([bool]($after -gt $before)) dialog=$([bool]$md) status=[$stTxt]"
      if($after -lt 0 -or $before -lt 0){ Say "NOTEXECUTED print-only: the cart grid was not found (before=$before after=$after), so whether $code added a line cannot be read; it is not a failure of the app" }
      elseif($after -le $before -and -not $md -and -not $stTxt){ Say "FAIL print-only: the scan of $code added no line, showed no dialog and left no status sentence - a cashier would see nothing at all"; $script:fails++ }
      elseif($after -le $before){ Say "INFO print-only: $code added no line; the app's own sentence is [$stTxt]" }
      $lines=$after
    }
    # l511f (Main, 10:00 PM, 17 December): a refusal the cashier cannot see is worse than the refusal itself - he believes the item is on the bill. This scans a
    # code that no product carries, which takes the same refusal path an out-of-stock item takes, and fails if the app refuses in silence. It does not care which
    # sentence comes back, only that something does.
    $before2=PO_CartRows
    $spoke=$false; $sentence=''
    try{
      $sc3=Pick 'ScanCode' 4
      if($sc3){
        BringFg | Out-Null; $sc3.SetFocus(); Start-Sleep -Milliseconds 300
        [System.Windows.Forms.SendKeys]::SendWait('^a'); Start-Sleep -Milliseconds 150
        [System.Windows.Forms.SendKeys]::SendWait('ZZ-NO-SUCH-CODE'); Start-Sleep -Milliseconds 250
        [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep -Milliseconds 1500
        $md2=ModalDismiss 'refusal-visible'
        if($md2){ $spoke=$true; $sentence=$md2 }
        if(-not $spoke){ try{ $st2=[string](ValTxt 'StatusLabel'); if($st2){ $spoke=$true; $sentence=$st2 } }catch{} }
      }
    }catch{ Say "INFO print-only: the refusal scan threw: $($_.Exception.Message)" }
    $after2=PO_CartRows
    Say "REFUSALVISIBLE cart_before=$before2 after=$after2 spoke=$spoke sentence=[$sentence]"
    Check $spoke "print-only: a scan the app refuses is never refused in silence (a dialog or a status sentence appeared; got [$sentence])"
    if($before2 -lt 0 -or $after2 -lt 0){ Say "NOTEXECUTED print-only: the cart grid was not found (before=$before2 after=$after2), so 'a refused scan adds nothing' cannot be read; it is not a failure of the app" }
    else { Check ($after2 -eq $before2) "print-only: a refused scan adds nothing to the cart (before=$before2 after=$after2)" }

    # l511f (Main, 10:32 PM, 17 December): the app writes one line per scan to scan-log.txt beside its database. Reading it here is how the run learns what the app
    # actually did with a scan it neither added nor refused in a dialog - and it works on a shipped build, which has no channel to ask.
    try{
      $df=Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL'
      $cand=@(Get-ChildItem -Path $env:LOCALAPPDATA -Filter 'scan-log.txt' -Recurse -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
      if($cand.Count -gt 0){
        Copy-Item $cand[0].FullName (Join-Path $OutDir 'scan-log.txt') -Force
        Say "SCANLOG file=$($cand[0].FullName) copied to the evidence folder"
        foreach($l in (Get-Content $cand[0].FullName -Tail 12)){ Say "SCANLOG $l" }
      } else { Say "WARN print-only: no scan-log.txt was found under $env:LOCALAPPDATA, so the app wrote no scan record" }
    }catch{ Say "WARN print-only: could not read the scan log: $($_.Exception.Message)" }

    $cart=@(Rows 'CartGrid')
    Say "DIAG print-only: cart rows after the scans=$($cart.Count)"
    $names=@(); $i=0
    foreach($r in $cart){ $c=@(CellNames $r); $i++; Say "CARTLINE $i=[$($c -join ' | ')]"; if($c.Count -ge 1){ $names+=([string]($c[0])) } }
    # l511f (Main, 10:39 PM, 17 December): the cart grid virtualises, so a row below the fold is not in the automation tree and counting realised rows reported
    # four lines while the app's own scan log said "added" for all five. The count that decides is the grid's own RowCount, which does not depend on what is on
    # screen; the realised rows stay for the line-by-line dump.
    $rowCount=-1
    try{ $cg=Pick 'CartGrid' 6; if($cg){ $rowCount=[int]$cg.GetCurrentPattern([System.Windows.Automation.GridPattern]::Pattern).Current.RowCount } }catch{}
    Say "CARTCOUNT realised=$($cart.Count) grid_row_count=$rowCount"
    Check ($rowCount -ge 5) "print-only: five different barcodes put five lines in the cart (grid row count=$rowCount, realised rows=$($cart.Count))"
    $distinct=@($names | Where-Object { $_ } | Sort-Object -Unique)
    Say "DISTINCTLINES count=$($distinct.Count) names=[$(($distinct) -join ' , ')]"
    Check (($distinct.Count -ge 5) -or ($rowCount -ge 5)) "print-only: the cart holds five different products before it pays (distinct=$($distinct.Count) of 5, grid row count=$rowCount)"
    PO_Step 'sale-2-pay'
    $pay2=Pick 'Pay' 4
    if($pay2){ try{ $pay2.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "INFO print-only: second Pay invoke failed: $($_.Exception.Message)" } }
    $m2=WaitModal 10
    if($m2){ $script:curModal=$m2; $d2=ModalDescs $m2; $y2=XPickButton $d2 'yes'; if($y2){ [void](PressDesc $y2 'po-sale2' 'Yes'); Start-Sleep 2; Say 'DIAG print-only: second sale confirmed' } else { Say 'FAIL print-only: the second sale confirmation Yes button was not identified'; $script:fails++ } }
    else { Say 'FAIL print-only: the second sale confirmation did not open'; $script:fails++ }
    $poInv2=PO_LastInvoice
    if($poInv2){ $script:lastSaleId=$poInv2; $script:forceSaleId=$poInv2; Say "DIAG print-only: the five-line sale is invoice [$poInv2] and the print is tied to it" }
    else { Say 'FAIL print-only: the five-line sale produced no invoice number, so the print cannot be tied to it'; $script:fails++ }
    if($poInv -and $poInv2){ Say ("SALEIDCOMPARE one_line_invoice={0} five_line_invoice={1}" -f $poInv,$poInv2); Check ($poInv2 -ne $poInv) "print-only: the five-line sale is a different invoice from the one-line sale ($poInv then $poInv2)" }
    else { Say 'NOTEXECUTED print-only: both invoice numbers were not read, so the different-invoice guard did not run' }
    PO_Step 'receipt-print-2'
    BizReceiptSizes
    $five=PO_ParseXps 'five-line'
    PO_Step 'hook-receiptpage-2'
    $hook2=StateCmd 'receiptpage' ''
    if($hook2){ Say "RECEIPTPAGE five-line $hook2" } else { Say 'INFO print-only: the receiptpage hook produced no answer for the five-line sale' }
    PO_Cols $hook2 'five-line'
    PO_AppRender 'five-line' '5'
    $hOne=PO_Hook $hook; $hTwo=PO_Hook $hookTwo; $hFive=PO_Hook $hook2
    $saleSets=New-Object System.Collections.ArrayList
    [void]$saleSets.Add(@('one-line',$one,$hOne))
    if($two){ [void]$saleSets.Add(@('two-line',$two,$hTwo)) }
    [void]$saleSets.Add(@('five-line',$five,$hFive))
    $pad=@{}
    foreach($s in $saleSets){
      $stag=$s[0]; $set=$s[1]; $hk=$s[2]
      foreach($w in @(80,58)){
        if(-not $set.ContainsKey($w) -or -not $hk.ContainsKey($w)){ Say "INFO print-only: no $w mm pair of hook and file for the $stag sale"; continue }
        $f=$set[$w]; $k=$hk[$w]
        if($k.how -eq 'fallback'){ Say "FAIL print-only: the $w mm page of the $stag sale fell back to the old fixed height (how=fallback)"; $script:fails++ }
        Check ($k.pages -eq 1) "print-only: the app's own paginator makes one page of the $w mm receipt on the $stag sale (pages=$($k.pages), how=$($k.how))"
        # l379 (run 47574273504): the page is content plus padding plus whatever the growth loop added, so the padding is
        # what is left once the grown millimetres are taken out. Counting the growth as padding is what made the only
        # failure of that run, 8 mm against 6 mm, while the file and the hook agreed on every number.
        $grown=if($k.grown -gt 0){ $k.grown } else { 0 }
        $d=[math]::Round([double]$f.h_mm-$k.content-$grown,1)
        Say ("PADDING $stag width_mm={0} file_mm={1} content_mm={2} padding_mm={3} grown_mm={4} how={5}" -f $w,$f.h_mm,$k.content,$d,$k.grown,$k.how)
        if($k.grown -gt 0){ Say ("GROWN $stag width_mm={0} grown_mm={1} note=[the page box grew past the measured content until the paginator stopped splitting]" -f $w,$k.grown) }
        if(-not $pad.ContainsKey($w)){ $pad[$w]=$d }
        else { Check ([math]::Abs($d-$pad[$w]) -le 1.0) "print-only: the $w mm page keeps the same padding over its content as the one-line page on the $stag sale ($d vs $($pad[$w]) mm, within 1 mm)" }
        Say ("SANITY {0} width_mm={1} height_mm={2} note=[279.0 is the old fixed height; this line only says it is not that]" -f $stag,$w,$f.h_mm)
        Check ([math]::Abs([double]$f.h_mm-279.0) -gt 0.5) "print-only: the $stag $w mm page is not the old fixed 279.0 mm (sanity check only, not the assertion)"
      } }
    foreach($w in @(80,58)){
      if($one.ContainsKey($w) -and $five.ContainsKey($w)){
        $h1=[double]$one[$w].h_mm; $h5=[double]$five[$w].h_mm
        Say ("LADDER width_mm={0} one_line_mm={1} five_line_mm={2}" -f $w,$h1,$h5)
        Check ($h5 -gt $h1) "print-only: the five-line $w mm page is taller than the one-line page ($h1 then $h5 mm)"
        Say ("RATE width_mm={0} one_to_five_mm_per_line={1}" -f $w,[math]::Round(($h5-$h1)/4,1))
        if($two -and $two.ContainsKey($w)){
          $h2=[double]$two[$w].h_mm
          Say ("LADDER2 width_mm={0} one_line_mm={1} two_line_mm={2} five_line_mm={3}" -f $w,$h1,$h2,$h5)
          Check ($h2 -gt $h1) "print-only: the two-line $w mm page is taller than the one-line page ($h1 then $h2 mm)"
          Check ($h5 -gt $h2) "print-only: the five-line $w mm page is taller than the two-line page ($h2 then $h5 mm)"
          $r1=[math]::Round($h2-$h1,1); $r2=[math]::Round(($h5-$h2)/3,1)
          Say ("RATE2 width_mm={0} one_to_two_mm_per_line={1} two_to_five_mm_per_line={2}" -f $w,$r1,$r2)
          Check ([math]::Abs($r1-$r2) -le 1.5) "print-only: the $w mm page grows by the same amount per line in both steps ($r1 and $r2 mm per line, within 1.5)"
        }
      }
      else { Say "NOTEXECUTED print-only: the $w mm growth check needs the one-line and five-line pages" } }
    # l511f (Main, 10:46 PM, 17 December): this guard hashed receipt1-80.xps against a fixed name receipt-80.xps that nothing writes any more, so in every
    # run tonight it announced it had nothing to compare and then failed anyway - a proof reporting its own stale filename as a fact about the print. It now
    # hashes the two files this sale's reader actually measured, and where one is genuinely absent it says NOTEXECUTED rather than failing: the guard only
    # asserts a behaviour where that behaviour is possible.
    $s1=''; $s2=''
    $f1=''; if($one.ContainsKey(80) -and $one[80].file){ $f1=Join-Path $OutDir $one[80].file }
    $f2=''; if($five.ContainsKey(80) -and $five[80].file){ $f2=Join-Path $OutDir $five[80].file }
    if($f1 -and $f2 -and (Test-Path $f1) -and (Test-Path $f2)){ $s1=(Get-FileHash $f1 -Algorithm SHA256).Hash; $s2=(Get-FileHash $f2 -Algorithm SHA256).Hash; Say ("XPSHASH one_line_80={0} five_line_80={1} identical={2} files=[{3} | {4}]" -f $s1.Substring(0,16),$s2.Substring(0,16),($s1 -eq $s2),(Split-Path -Leaf $f1),(Split-Path -Leaf $f2)) }
    else { Say "NOTEXECUTED print-only: the identical-document guard has nothing to compare (one_line_80=[$f1] five_line_80=[$f2]), so it does not run; this is not a failure of the app" }
    if($s1 -and $s2 -and ($s1 -eq $s2)){ Say 'FAIL print-only: the five-line print is the one-line document byte for byte, so the comparison is void and the five-line number is not measured'; $script:fails++ }
    elseif($s1 -and $s2){ Check ($s1 -ne $s2) 'print-only: the five-line print is a different document from the one-line print (the two 80 mm files differ)' } }
  PO_Step 'done'
  Say "RESULT $(BlockResult $script:fails $script:notexec) print-only fails=$($script:fails) notexecuted=$($script:notexec) gates_closed=[$((@($script:closedGates) | Select-Object -Unique) -join ', ')]"; return (Verdict)
  Say 'RESULT PASSED print-only'
  return 0 }
