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
function PO_Step($n){ Say ("STEPT {0}ms {1}" -f [int]((Get-Date)-$script:t0).TotalMilliseconds, $n) }

# l378: read the XPS itself. An XPS is a zip; the first page part carries the page box in 1/96 inch units.
function PO_Xps($path){
  $o=[pscustomobject]@{ file=[System.IO.Path]::GetFileName($path); bytes=0; pages=0; w_mm=0; h_mm=0; qr_mm=0; err='' }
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
        $qr=[regex]::Match($x,'<Path[^>]*AutomationProperties\.Name="رمز الفاتورة[^"]*"[^>]*Data="M0,0L([0-9.]+),0')
        if($qr.Success){ $o.qr_mm=[math]::Round([double]$qr.Groups[1].Value*25.4/96,2) } else { $o.qr_mm=-1 }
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

function PO_ParseXps($tag){
  # l378: one place that reads the page box of every receipt XPS the app wrote, so the one-line and five-line phases are
  # measured by the same code and nothing is copied by hand.
  $o=@{}
  foreach($mm in @(210,80,58)){
    $f=Join-Path $OutDir ("receipt-$mm.xps")
    if(-not (Test-Path $f)){ Say "XPSFACT $tag mm=$mm file missing"; Say "FAIL print-only: no receipt-$mm.xps in $OutDir after the $tag print"; $script:fails++; continue }
    $x=PO_Xps $f; $o[$mm]=$x
    Say ("XPSFACT {8} mm={0} file={1} bytes={2} pages={3} width_mm={4} height_mm={5} qr_mm={6} err=[{7}]" -f $mm,$x.file,$x.bytes,$x.pages,$x.w_mm,$x.h_mm,$x.qr_mm,$x.err,$tag)
    Check (($x.bytes -gt 2000) -and ($x.pages -ge 1)) "print-only: the app wrote a $mm mm document ($($x.bytes) bytes, $($x.pages) page(s), $($x.w_mm) x $($x.h_mm) mm)"
    Check ($x.pages -eq 1) "print-only: the $mm mm receipt is one page (pages=$($x.pages))"
    if($mm -eq 210){ Say ("XPSHEIGHT $tag mm=210 height_mm={0} expected=297.0+-0.5" -f $x.h_mm); Check ([math]::Abs($x.h_mm-297.0) -le 0.5) "print-only: the 210 mm page is A4 height, 297.0 mm +-0.5 (measured $($x.h_mm))" }
    else { Say ("XPSHEIGHT $tag mm={0} height_mm={1} expected=the content height, below the old fixed 279.4 and above 40" -f $mm,$x.h_mm); Check ($x.h_mm -lt 270 -and $x.h_mm -gt 40) "print-only: the $mm mm page is as tall as its content and not the old fixed height (measured $($x.h_mm) mm, must be under 270 and not 279.4)" }
    if($x.qr_mm -gt 0){ $cap=if($mm -eq 210){40.0}else{30.0}; Say ("XPSQR $tag mm={0} qr_mm={1} expected={2}" -f $mm,$x.qr_mm,$cap); Check ([math]::Abs($x.qr_mm-$cap) -le 0.5) "print-only: the invoice QR on the $mm mm page is $cap mm square (measured $($x.qr_mm) mm)" }
    else { Say "INFO print-only: no invoice QR path on the $mm mm page, so no QR was drawn"; Check $false "print-only: the $mm mm receipt carries the invoice QR (no QR path found in the page)" }
    if($mm -eq 80){ Say ("XPSFITS80 {3} one_page={0} height_mm={1} width_mm={2}" -f ($x.pages -eq 1), $x.h_mm, $x.w_mm, $tag) } }
  return $o }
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
    foreach($mm in @(210,80,58)){ $f=Join-Path $OutDir ("receipt-$mm.xps"); if(Test-Path $f){ Copy-Item $f (Join-Path $OutDir ("receipt1-$mm.xps")) -Force } }
    # l378g (run 47571038728): the stock-row route added only two lines. Rows 3 to 5 came back as
    # "Item: System.Data.DataRowView, Column Display Index: 1" - the grid's containers below the fold are not
    # realized, so their cells carry no text and SelectionItemPattern.Select() does nothing. Five distinct lines
    # come from five distinct barcodes instead: the seeder's own products, scanned the way a scanner scans them.
    # Each scan is confirmed by the cart row count rising; a product that does not land is logged and skipped.
    # l378f: the print step leaves the app on the Products page, so the sale page is opened again here.
    [void](NavTo @('البيع') 'five-line-pos' 'ScanCode')
    PO_Step 'sale-2-five-products'
    $rows0=@(Rows 'CartGrid').Count
    Say "DIAG print-only: cart rows at the start of the five-line sale=$rows0 (0 wanted, the first sale was paid)"
    Check ($rows0 -eq 0) "print-only: the cart is empty before the five-line sale starts (rows=$rows0)"
    # l378i (run 47572189798): SR-OUT is the seeder's out-of-stock product and the app is right to refuse it
    # ("no barcode with valid stock"), so SR-FAST takes its place. SR-FAST was sold in the one-line sale but the
    # cart is empty again, and it is a different product from the other four.
    $codes=@('SR-SLOW','SR-FIXMIN','SR-NEW','SR-EDGE','SR-FAST')
    $lines=$rows0
    foreach($code in $codes){
      if($lines -ge 5){ break }
      $before=@(Rows 'CartGrid').Count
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
        [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); $typed=$true } }catch{ Say "INFO print-only: scanning $code threw: $($_.Exception.Message)" }
      if(-not $typed){ Say "FAIL print-only: the ScanCode box was not found, so $code was never scanned"; $script:fails++; continue }
      Start-Sleep -Milliseconds 1300
      $md=ModalDismiss "five-line-$code"
      if($md){ Say "DIAG print-only: the app answered the scan of $code with the dialog above" }
      $after=@(Rows 'CartGrid').Count
      Say "SCANADD code=$code cart_rows_before=$before after=$after added=$([bool]($after -gt $before)) dialog=$([bool]$md)"
      if($after -le $before){ Say "INFO print-only: $code added no line, so the next barcode is tried" }
      $lines=$after
    }
    $cart=@(Rows 'CartGrid')
    Say "DIAG print-only: cart rows after the scans=$($cart.Count)"
    $names=@(); $i=0
    foreach($r in $cart){ $c=@(CellNames $r); $i++; Say "CARTLINE $i=[$($c -join ' | ')]"; if($c.Count -ge 1){ $names+=([string]($c[0])) } }
    Check ($cart.Count -ge 5) "print-only: five different barcodes put five lines in the cart (rows=$($cart.Count))"
    $distinct=@($names | Where-Object { $_ } | Sort-Object -Unique)
    Say "DISTINCTLINES count=$($distinct.Count) names=[$(($distinct) -join ' , ')]"
    Check ($distinct.Count -ge 5) "print-only: the cart holds five different products before it pays (distinct=$($distinct.Count) of 5, rows=$($cart.Count))"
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
    $hookSets=@(@('one-line',$hook,$one),@('five-line',$hook2,$five))
    foreach($hs in $hookSets){
      $h=$hs[1]; $set=$hs[2]
      if(-not $h){ continue }
      foreach($m in [regex]::Matches($h,'(\d+):page=([\d.]+)x([\d.]+)/([a-z_]+)=([\d.]+)/pages=(-?\d+)/how=(\w+)')){
        $w=[int]$m.Groups[1].Value; $pw=[double]$m.Groups[2].Value; $ph=[double]$m.Groups[3].Value; $cnt=$m.Groups[5].Value; $pgs=[int]$m.Groups[6].Value; $how=$m.Groups[7].Value
        Say ("HOOKPAGE width_mm={0} page={1}x{2} content={3} pages={4} how={5}" -f $w,$pw,$ph,$cnt,$pgs,$how)
        if($how -eq 'fallback'){ Say "FAIL print-only: the $w mm page fell back to the old fixed height, so this batch did not fit the page (how=fallback)" ; $script:fails++ }
        else { Check ($pgs -eq 1) "print-only: the app's own paginator makes one page of the $w mm receipt (pages=$pgs, how=$how)" }
        $xf=if($w -eq 210){ $set[210] } elseif($w -eq 80){ $set[80] } else { $set[58] }
        if($xf -and $xf.h_mm -gt 0){ Say ("HOOKMATCH {4} width_mm={0} hook_page_mm={1} xps_height_mm={2} delta={3}" -f $w,$ph,$xf.h_mm,[math]::Round($xf.h_mm-$ph,2),$hs[0]); Check ([math]::Abs($xf.h_mm-$ph) -le 1.0) "print-only: the $w mm file's page box matches the height the app says it set ($($xf.h_mm) vs $ph mm)" } } }
    if($one[80] -and $five[80]){
      $h1=[double]$one[80].h_mm; $h2=[double]$five[80].h_mm
      Say ("XPSCOMPARE width=80 one_line_height_mm={0} five_line_height_mm={1} delta_mm={2}" -f $h1,$h2,[math]::Round($h2-$h1,1))
      # l378f: delta 0 between two prints of the same sale must not read as a pass. The two files are hashed first, and
      # an identical pair fails loudly instead of being compared.
      $f1=Join-Path $OutDir 'receipt1-80.xps'; $f2=Join-Path $OutDir 'receipt-80.xps'; $s1=''; $s2=''
      if((Test-Path $f1) -and (Test-Path $f2)){ $s1=(Get-FileHash $f1 -Algorithm SHA256).Hash; $s2=(Get-FileHash $f2 -Algorithm SHA256).Hash; Say ("XPSHASH one_line_80={0} five_line_80={1} identical={2}" -f $s1.Substring(0,16),$s2.Substring(0,16),($s1 -eq $s2)) }
      else { Say "INFO print-only: the two 80 mm files are not both on disk (one=$(Test-Path $f1) five=$(Test-Path $f2)), so the identical-document guard has nothing to compare" }
      if($s1 -and $s2 -and ($s1 -eq $s2)){ Say 'FAIL print-only: the five-line print is the one-line document byte for byte, so the comparison is void and the five-line number is not measured'; $script:fails++ }
      else { Check (($s1 -ne '') -and ($s1 -ne $s2)) 'print-only: the five-line print is a different document from the one-line print (the two 80 mm files differ)' }
      Check (($h2-$h1) -gt 3.0) "print-only: a five-line sale gets a taller 80 mm page than a one-line sale ($h1 mm then $h2 mm)" }
    else { Say 'NOTEXECUTED print-only: the two-length comparison needs both XPS sets' } }
  PO_Step 'done'
  if((Verdict) -ne 0){ Say "RESULT FAILED print-only fails=$($script:fails) notexecuted=$($script:notexec)"; return 1 }
  Say 'RESULT PASSED print-only'
  return 0 }
