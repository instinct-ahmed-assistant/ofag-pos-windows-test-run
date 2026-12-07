# l400 (Main, 3:04 AM): the printed paper. The receipt and the invoice had never been measured as output, only the windows around them.
# This step asks the app to build a real sale, print the 80 mm receipt and the A4 invoice through the print path itself, render each page the way
# the printer receives it, and measure the pictures. Everything checked here is checked on the captured page, not asserted from the code.
# Synthetic TRIAL data only; the sale is made in a temporary database and deleted afterwards.
# l404 (Main, 5:04 AM): every counted failure prints its line, and this step counts the lines it printed. One function prints and counts, so a failure cannot be
# counted with nothing printed; the reconciliation at the end of the step compares the lines printed with the change in the run's failure counter and names any
# difference, instead of leaving it to be found in a total that no line explains.
$script:stepLines = 0
# l427 (Main, 12:05): a step attempted after the run halted did not execute, so it is NOTEXECUTED and never a failure.
function Fail($msg){ if($script:halt){ Say ("NOTEXECUTED " + $msg + " : the run halted before this step could run, so it is not a failure"); return }; $script:stepLines++; Say ("FAIL " + $msg); $script:fails++ }
function StepCheck($ok,$msg){ if($script:halt){ Say "NOTEXECUTED $msg : the run halted before this check could run, so it is not a failure"; return }; if($ok){ Say "PASS $msg" } else { $script:stepLines++; Say "FAIL $msg"; $script:fails++ } }
# l411 (Main, 07:36): placement, not only direction. A line can read right to left and still sit nowhere near the margin, with its number flung across the page from
# its own label, or with one field against the left margin while its neighbours sit on the right. These read the page picture itself, so placement is measured on the
# paper rather than asserted from the code. The png is decoded here rather than through System.Drawing, so the same reader runs wherever this step runs.
function Read-PngRows([string]$path){
  $b=[System.IO.File]::ReadAllBytes($path)
  if($b.Length -lt 8){ throw 'the file is too short to be a png' }
  $pos=8; $w=0; $h=0; $bd=0; $ct=0
  $idat=New-Object System.Collections.Generic.List[byte]
  while($pos+8 -le $b.Length){
    $len=([int]$b[$pos] -shl 24) -bor ([int]$b[$pos+1] -shl 16) -bor ([int]$b[$pos+2] -shl 8) -bor [int]$b[$pos+3]
    $typ=[System.Text.Encoding]::ASCII.GetString($b,$pos+4,4)
    $dp=$pos+8
    if($typ -eq 'IHDR'){
      $w=([int]$b[$dp] -shl 24) -bor ([int]$b[$dp+1] -shl 16) -bor ([int]$b[$dp+2] -shl 8) -bor [int]$b[$dp+3]
      $h=([int]$b[$dp+4] -shl 24) -bor ([int]$b[$dp+5] -shl 16) -bor ([int]$b[$dp+6] -shl 8) -bor [int]$b[$dp+7]
      $bd=[int]$b[$dp+8]; $ct=[int]$b[$dp+9]
    } elseif($typ -eq 'IDAT'){
      for($i=0;$i -lt $len;$i++){ $idat.Add($b[$dp+$i]) }
    } elseif($typ -eq 'IEND'){ break }
    $pos=$dp+$len+4
  }
  if($w -le 0 -or $h -le 0){ throw 'the png header carries no size' }
  if($bd -ne 8){ throw "the png is $bd bits per channel, and this reader takes 8" }
  $bpp=0
  if($ct -eq 6){ $bpp=4 } elseif($ct -eq 2){ $bpp=3 } elseif($ct -eq 0){ $bpp=1 } elseif($ct -eq 4){ $bpp=2 } else { throw "the png is colour type $ct, which this reader does not take" }
  $ms=New-Object System.IO.MemoryStream (,$idat.ToArray())
  $ms.Position=2
  $ds=New-Object System.IO.Compression.DeflateStream($ms,[System.IO.Compression.CompressionMode]::Decompress)
  $out=New-Object System.IO.MemoryStream
  $ds.CopyTo($out); $ds.Dispose()
  $raw=$out.ToArray()
  $stride=$w*$bpp
  if($raw.Length -lt ($stride+1)*$h){ throw "the png carries $($raw.Length) bytes where $((($stride+1)*$h)) are needed" }
  $rows=New-Object 'System.Collections.Generic.List[byte[]]'
  $prev=New-Object 'byte[]' $stride
  $p=0
  for($y=0;$y -lt $h;$y++){
    $ft=[int]$raw[$p]; $p++
    $cur=New-Object 'byte[]' $stride
    for($i=0;$i -lt $stride;$i++){
      $x=[int]$raw[$p+$i]
      $a=0; if($i -ge $bpp){ $a=[int]$cur[$i-$bpp] }
      $bb=[int]$prev[$i]
      $c=0; if($i -ge $bpp){ $c=[int]$prev[$i-$bpp] }
      $v=$x
      switch($ft){
        0 { $v=$x }
        1 { $v=$x+$a }
        2 { $v=$x+$bb }
        3 { $v=$x+[int][math]::Floor(($a+$bb)/2) }
        4 { $pp=$a+$bb-$c; $pa=[math]::Abs($pp-$a); $pb=[math]::Abs($pp-$bb); $pc=[math]::Abs($pp-$c); $pr=0; if($pa -le $pb -and $pa -le $pc){ $pr=$a } elseif($pb -le $pc){ $pr=$bb } else { $pr=$c }; $v=$x+$pr }
        default { throw "the png uses filter $ft, which is not a png filter" }
      }
      $cur[$i]=[byte]($v -band 255)
    }
    $rows.Add($cur); $prev=$cur; $p+=$stride
  }
  return @{ width=$w; height=$h; bpp=$bpp; rows=$rows }
}
# l412 (Main, 08:00): the gap is searched between the two anchors the record already carries for the line, the label's centre and the value's centre, instead of
# across the whole row band. The band is only as tall as the line, so on a page where the line above hangs a descender into it, or where a build stacks two columns of
# fields on the same rows, the widest white across the band is not the white inside this line and the gate reads a hole that is not there. The anchors bound the search;
# the ceilings (3 mm to the margin, 6 mm inside the line, 4 mm across a block) are unchanged.
# l412 run (08:19): the l412 record no longer carries label_mm and value_mm. It carries the line's own left edge and the label's left edge instead, and it records the
# value's pieces and the gaps between them as evidence. So there is a second way to bound the same search: when the record carries the label's left edge, the gap is the
# white that ends at that edge, measured on the picture, which is the white between the value and its label and cannot be a space inside either of them.
# l443 (Main, 7:52 PM): the item name's right edge had no anchor anywhere. The record carries no table border at all
# (its background_elements is a count, and no run in it is a rule), so the anchor is measured on the picture: the right
# edge of the item table's own header fill, which on these papers is the table's right border, and the name's edge is the
# rightmost dark ink in that row's own band. Both come back in millimetres, so the gap between them is the number it is.
function PictureColumns($img,[double]$spm,[double]$y0mm,[double]$y1mm,[int]$thr){
  $w=$img.width; $h=$img.height; $bpp=$img.bpp; $rows=$img.rows
  $y0=[int][math]::Max(0,[math]::Floor($y0mm*$spm)); $y1=[int][math]::Min($h-1,[math]::Ceiling($y1mm*$spm))
  if($y1 -lt $y0){ return $null }
  $cnt=New-Object 'int[]' $w; $n=0
  for($y=$y0;$y -le $y1;$y++){
    $row=$rows[$y]; $any=$false
    for($x=0;$x -lt $w;$x++){
      $o=$x*$bpp; $r=[int]$row[$o]; $g=[int]$row[$o+1]; $b=[int]$row[$o+2]
      $al=255; if($bpp -eq 4){ $al=[int]$row[$o+3] } elseif($bpp -eq 2){ $al=[int]$row[$o+1] }
      if($al -ge 128 -and ([int](($r+$g+$b)/3)) -lt $thr){ $cnt[$x]=$cnt[$x]+1; $any=$true }
    }
    if($any){ $n=$n+1 }
  }
  return @{ count=$cnt; rows=$n; width=$w; spm=$spm }
}
# the rightmost column carrying at least this many rows of the band: 1 is ink anywhere in the band, and the fill's
# edge takes most of the band's rows. The count, not a share, is what the two callers need, and a share of "rows with
# any ink" is not the same denominator for a fill as for a glyph: it hid the fill on the 80 mm page, whose grey is 236
# and sits just under the 235 the ink scan uses.
function PictureRightOf($cols,[int]$minCount){
  if($null -eq $cols -or $cols.rows -le 0){ return -1.0 }
  if($minCount -lt 1){ $minCount=1 }
  for($x=$cols.width-1;$x -ge 0;$x--){ if($cols.count[$x] -ge $minCount){ return (($x+1)/$cols.spm) } }
  return -1.0
}
function InkExtent($img,[double]$spm,[double]$y0mm,[double]$y1mm,[double]$winA=-1.0,[double]$winB=-1.0,[double]$labEdge=-1.0){
  $w=$img.width; $h=$img.height; $bpp=$img.bpp; $rows=$img.rows
  $y0=[int][math]::Max(0,[math]::Floor($y0mm*$spm)); $y1=[int][math]::Min($h-1,[math]::Ceiling($y1mm*$spm))
  if($y1 -lt $y0){ return $null }
  $col=New-Object 'bool[]' $w
  for($y=$y0;$y -le $y1;$y++){
    $row=$rows[$y]; $dark=0
    for($x=0;$x -lt $w;$x++){
      $o=$x*$bpp; $r=[int]$row[$o]; $g=[int]$row[$o+1]; $b=[int]$row[$o+2]
      $al=255; if($bpp -eq 4){ $al=[int]$row[$o+3] } elseif($bpp -eq 2){ $al=[int]$row[$o+1] }
      if($al -ge 128 -and $r -lt 128 -and $g -lt 128 -and $b -lt 128){ $dark++ }
    }
    if($dark -eq 0){ continue }
    if($dark -gt (0.85*$w)){ continue }
    for($x=0;$x -lt $w;$x++){
      $o=$x*$bpp; $r=[int]$row[$o]; $g=[int]$row[$o+1]; $b=[int]$row[$o+2]
      $al=255; if($bpp -eq 4){ $al=[int]$row[$o+3] } elseif($bpp -eq 2){ $al=[int]$row[$o+1] }
      if($al -ge 128 -and $r -lt 128 -and $g -lt 128 -and $b -lt 128){ $col[$x]=$true }
    }
  }
  $first=-1; $last=-1
  for($x=0;$x -lt $w;$x++){ if($col[$x]){ if($first -lt 0){ $first=$x }; $last=$x } }
  if($first -lt 0){ return $null }
  $wf=$winA; $wt=$winB; if($wf -ge 0 -and $wt -ge 0 -and $wf -gt $wt){ $sw=$wf; $wf=$wt; $wt=$sw }
  $gap=0.0; $gf=0.0; $gt=0.0; $run=0; $start=0
  $anchorOk=$true; $inkAt=0.0; $anchorOff=0.0
  if($labEdge -gt 0){
    # l412 re-dispatch (Main, 08:24): the record's label edge is only a place to look, so the gate checks it against the picture before it measures anything. The label's
    # ink must begin near that edge, white to its left and ink to its right, and the offset is reported per line. The window is 1.5 mm because the record's edge is a run's
    # pen position: on these pages the picture's first label ink sits between 0.31 mm left and 1.19 mm right of it, the 1.19 mm being a 16 pt label run whose text ends in a
    # space. If no such edge exists the line is unmeasured and named as an anchor mismatch, so a record that lies about where the label starts cannot produce a pass, and a
    # mismatch can never be reported as a fault in the paper.
    $lo=[int][math]::Floor(($labEdge-1.5)*$spm); if($lo -lt 0){ $lo=0 }
    $hi=[int][math]::Ceiling(($labEdge+1.5)*$spm); if($hi -gt $w-1){ $hi=$w-1 }
    $t=-1; $bd=1e9
    for($k=$lo;$k -le $hi;$k++){
      if($col[$k] -and ($k -eq 0 -or -not $col[$k-1])){
        $off=[math]::Abs(($k/$spm)-$labEdge)
        if($off -lt $bd){ $bd=$off; $t=$k }
      }
    }
    if($t -lt 0){ $anchorOk=$false }
    else {
      $inkAt=$t/$spm; $anchorOff=($inkAt-$labEdge)
      $j=$t-1
      while($j -ge 0 -and -not $col[$j]){ $j-- }
      if($j -ge 0){ $gf=(($j+1)/$spm); $gt=($t/$spm); $gap=($gt-$gf) }
      else { $anchorOk=$false }
    }
  } else {
    for($x=$first;$x -le $last;$x++){
      if(-not $col[$x]){ if($run -eq 0){ $start=$x }; $run++ }
      else {
        if($run -gt 0){
          $gs=$start/$spm; $ge=$x/$spm; $okw=$true
          if($wf -ge 0 -and $wt -gt 0){ if($ge -le $wf -or $gs -ge $wt){ $okw=$false } }
          if($okw -and ($ge-$gs) -gt $gap){ $gap=$ge-$gs; $gf=$gs; $gt=$ge }
        }
        $run=0
      }
    }
  }
  return @{ left=($first/$spm); right=(($last+1)/$spm); gap=$gap; gap_from=$gf; gap_to=$gt; win_from=$wf; win_to=$wt; lab_edge=$labEdge; anchor_ok=$anchorOk; ink_at=$inkAt; anchor_off=$anchorOff }
}
function RevText([string]$s){ if(-not $s){ return "" }; $a=$s.ToCharArray(); [array]::Reverse($a); return (-join $a) }
function PrintSteps(){
  $tag = 'print'
  $f0 = $script:fails
  $script:stepLines = 0
  try {
    $r = StateCmd 'printcapture' 'paper' 300
    $sf = $env:POS_UI_STATE
    if (-not $sf) { Fail "$tag : no state file path, the capture cannot be found"; return }
    $jf = "$sf.print.json"
    if (-not (Test-Path $jf)) { Fail "$tag : the app wrote no record at $jf (state-cmd answer [$r])"; return }
    Copy-Item $jf (Join-Path $OutDir 'print.json') -Force -ErrorAction SilentlyContinue
    $j = Get-Content $jf -Raw -Encoding UTF8 | ConvertFrom-Json
    Say "DIAG $tag : sale $($j.sale) discount $($j.sale_discount) papers $(@($j.papers).Count) cases [$((@($j.papers | ForEach-Object { [string]$_.case })) -join ',')]"
    # l410: the capture now holds two cases, one sale with a discount and one without, each at 80 mm and at A4. The pictures carry their case in their names, so a
    # discounted page and a plain page can never be read for one another.
    $cases = @($j.papers | ForEach-Object { [string]$_.case })
    StepCheck (@($j.papers).Count -eq 4) "$tag : the capture holds four papers, two with a discount and two without ($(@($j.papers).Count) found)"
    foreach ($need in @('discount','plain')) { StepCheck ($cases -contains $need) "$tag : the capture carries the [$need] case" }
    foreach ($p in @($j.papers)) {
      $mm = [int]$p.paper_mm
      $case = ''; try { $case = [string]$p.case } catch {}
      $pre = ''; if ($case -eq 'plain') { $pre = 'plain-' }
      if ($p.error) { Fail "$tag : $mm mm paper failed: $($p.error)"; continue }
      $idx = 0
      foreach ($pg in @($p.page)) {
        $idx++
        if ($pg.png -and (Test-Path $pg.png)) {
          $dest = Join-Path $OutDir ("paper-{0}{1}mm-page{2}.png" -f $pre, $mm, $idx)
          Copy-Item $pg.png $dest -Force -ErrorAction SilentlyContinue
          Say "SCREENSHOT paper-$pre${mm}mm-page$idx.png"
        } else { Fail "$tag : $mm mm page $idx wrote no picture" }
        # l416 (the owner, 7 Dec 09:32): every Arabic line on the page is a right-to-left paragraph. The build counts them, and this fails on the count with the first wrong line named.
        # l420 (Main, 10:11 AM): the counts live inside the page record's own [metrics] block. Read one level up they came back empty, and an empty count compared as zero, so this
        # gate passed on a page it had never measured. A count that is not in the record is now a failure, and every page carries a self-check: the build breaks one Arabic
        # paragraph of a throwaway copy, so the counter has to find the broken line and name it before its zero on the real page means anything.
        $rm = $pg.metrics
        if ($null -eq $rm -or $null -eq $rm.rtl_arabic_left_to_right) {
          Fail "$tag : $mm mm page $idx carries no right-to-left count in its record, so nothing was measured"
        } else {
          Say "DIAG $tag : $mm mm right-to-left audit: lines drawn $($rm.rtl_drawn), carrying Arabic $($rm.rtl_arabic), right-to-left paragraphs $($rm.rtl_paragraphs), Arabic left-to-right $($rm.rtl_arabic_left_to_right), first wrong [$($rm.rtl_first_wrong)]"
          StepCheck ([int]$rm.rtl_arabic_left_to_right -eq 0) "$tag : $mm mm every line that carries Arabic is drawn right to left ($($rm.rtl_arabic) of $($rm.rtl_drawn) lines carry Arabic, $($rm.rtl_arabic_left_to_right) left-to-right, first wrong [$($rm.rtl_first_wrong)])"
          Say "DIAG $tag : $mm mm counter self-check on a deliberately broken copy: Arabic left-to-right $($rm.rtl_selfcheck_arabic_left_to_right), named line [$($rm.rtl_selfcheck_first_wrong)]"
          $ra=@($rm.rtl_allowed_lines)
          $rbad=@($ra | Where-Object { -not ([string]$_ -match '\d{5,}') -and -not ([string]$_ -match '\.[a-z]{2,}') })
          StepCheck ($rbad.Count -eq 0) "$tag : $mm mm every line the page marks as deliberately left to right is a link or a phone line ($($ra.Count) allowed: $($ra -join ' | '))"
          StepCheck ([int]$rm.rtl_selfcheck_arabic_left_to_right -eq ([int]$rm.rtl_arabic_left_to_right + 1)) "$tag : $mm mm the counter finds exactly one more left-to-right Arabic line than the page legitimately carries, and that one is the line broken on purpose ($($rm.rtl_selfcheck_arabic_left_to_right) against $($rm.rtl_arabic_left_to_right))"
          StepCheck ([string]$rm.rtl_selfcheck_first_wrong -match '[\u0600-\u06FF]') "$tag : $mm mm the counter names the broken line [$($rm.rtl_selfcheck_first_wrong)]"
        }
        $m = $pg.metrics
        $pp = $pg.page
        # l403 (Main, 4:40 AM): the page's own pixel size and resolution, and the size it was laid out at, printed before any verdict so two builds are compared from
        # whether they were drawn at the same scale instead of from a difference between two pictures.
        Say "DIAG $tag : $mm mm page $idx $($pp.width_px)x$($pp.height_px) px at $($pp.dpi) dpi, document $($pp.doc_width_mm)x$($pp.doc_height_mm) mm, ink $($m.ink_left_mm) to $($m.ink_right_mm) mm, printable $($m.printable_left_mm) to $($m.printable_right_mm) mm, ink pixels $($m.ink_pixels), uncovered pixels $($pp.alpha_zero_px), edge pixels cleared $($pp.edge_px), ink box $($m.ink_left_mm),$($m.ink_top_mm) to $($m.ink_right_mm),$($m.ink_bottom_mm) mm, margins $($m.left_margin_mm)/$($m.right_margin_mm) mm, headroom against the printable box $($m.headroom_left_mm)/$($m.headroom_right_mm) mm"
        StepCheck ([math]::Abs([double]$pp.width_mm - $mm) -le 1.0) "$tag : $mm mm paper measures $($pp.width_mm) mm across its own pixels"
        StepCheck ([math]::Abs([double]$pp.doc_width_mm - $mm) -le 1.0) "$tag : $mm mm page is laid out $($pp.doc_width_mm) mm wide, which is the paper it prints on"
        StepCheck (-not [bool]$m.clipped) "$tag : $mm mm page $idx has nothing cut at either edge (left $($m.left_margin_mm) mm, right $($m.right_margin_mm) mm)"
        # l403: the lines are counted from the text the page drew, not from the white gaps between bands of ink. A page of rules and borders has ink in nearly every row
        # and reads as one band; it is not one line of text.
        StepCheck ([int]$pg.text.lines -ge 5) "$tag : $mm mm page $idx draws $($pg.text.lines) lines of text, not a stub"
        StepCheck ([int]$pg.text.runs -gt 0) "$tag : $mm mm page $idx draws $($pg.text.runs) text runs, $($pg.text.arabic_runs) of them Arabic"
        # l404 (Main, 5:04 AM): the ink box is measured from the page's content. The last run reported the raster's own width and top edge as ink, so this fails a box
        # that reaches the bitmap's boundary: nothing a page draws sits on the outermost row or column of its own raster, and a box that does is the box of the bitmap.
        StepCheck ((([double]$m.ink_left_mm -gt 0.2) -and ([double]$m.ink_top_mm -gt 0.2) -and ([double]$m.ink_right_mm -lt ([double]$pp.width_mm - 0.2)) -and ([double]$m.ink_bottom_mm -lt ([double]$pp.height_mm - 0.2)))) "$tag : $mm mm page $idx the ink box is the page's content and not the bitmap's edge (ink $($m.ink_left_mm),$($m.ink_top_mm) to $($m.ink_right_mm),$($m.ink_bottom_mm) mm inside a $($pp.width_mm)x$($pp.height_mm) mm raster; $($pp.alpha_zero_px) uncovered pixels, $($pp.edge_px) edge pixels cleared)"
        # l402: the hardware prints about 72 mm of an 80 mm roll, so ink has to stay inside the printable box, not merely inside the page.
        StepCheck (-not [bool]$m.ink_outside_printable) "$tag : $mm mm page $idx keeps its ink inside the printable box ($($m.printable_left_mm) to $($m.printable_right_mm) mm, ink $($m.ink_left_mm) to $($m.ink_right_mm) mm)"
        # l403: the two instruments have to agree. A run the page drew that the raster did not put down is a broken print; an element past the printable box is what the hardware cuts.
        StepCheck (@($pg.runs_outside_ink).Count -eq 0) "$tag : $mm mm page $idx puts every run it drew inside the ink the raster found ($((@($pg.runs_outside_ink)) -join '; '))"
        StepCheck (@($pg.elements_outside_printable).Count -eq 0) "$tag : $mm mm page $idx keeps everything it drew inside the printable box ($((@($pg.elements_outside_printable)) -join '; '))"
        # l402: the lines have to print in the order of the sale, read as the lines the item names sit on.
        # l427 (Main, 11:58 AM): the record names the item it could not find and says what the count was, so this line can no longer report a sorting fault for a name
        # the reader could not see. A page whose order is wrong and a page whose item name is missing now print different sentences.
        StepCheck ([bool]$pg.order.ok) "$tag : $mm mm page $idx prints the item lines in the order of the sale (their lines at $((@($pg.order.tops)) -join ',') mm of $($pg.order.items) item(s)$(if ([string]$pg.order.why) { '; ' + [string]$pg.order.why }))"
        # l429 (Main, 12:52 PM): a check that fails prints the evidence it decided on, not a summary of it. On failure this prints the runs the page drew, with the
        # box each one occupied, and the window the reader computed for every cell it tried. On a good run none of this is printed.
        if (-not [bool]$pg.order.ok) {
          $rl = @($pg.text.run_list)
          for ($li = 0; $li -lt $rl.Count; $li++) {
            $runs = @($rl[$li])
            foreach ($rr in $runs) { Say "EVIDENCE $tag : $mm mm page $idx run line $li text=[$($rr.t)] x=$($rr.x0)..$($rr.x1) y=$($rr.y0)..$($rr.y1) bidi=$($rr.b) letters=$($rr.l)" }
          }
          foreach ($oe in @($pg.order_evidence)) { if ($null -ne $oe) { Say "EVIDENCE $tag : $mm mm page $idx cell join: $([string]$oe)" } }
        }
        $s = $pg.store_name
        StepCheck ([bool]$s.found) "$tag : $mm mm the store name [$($s.text)] is on the paper ($($s.how)) at $($s.x_mm) mm, $($s.y_mm) mm"
        # l404 (Main, 5:04 AM): the verdict is the glyph indices against the font's isolated forms, and the line carries both counts. A count of glyphs against a count of
        # letters was never evidence of shaping: a joined word still draws one glyph per letter.
        StepCheck ([bool]$s.shaped) "$tag : $mm mm the store name is drawn as joined Arabic ($($s.other_forms) of $($s.glyphs) glyphs are not the isolated form of their own character, $($s.iso_forms) are; $($s.shaped_why))"
        StepCheck ([bool]$s.rtl) "$tag : $mm mm the store name is laid out right to left (bidi $($s.bidi))"
        StepCheck ([bool]$pg.date.found) "$tag : $mm mm the date and time [$($pg.date.text)] is on the paper at $($pg.date.y_mm) mm"
        StepCheck ([bool]$pg.return_line.found) "$tag : $mm mm the return line starts on the paper with [$($pg.return_line.first_word)] at $($pg.return_line.y_mm) mm"
        StepCheck ([bool]$pg.return_line.day_found) "$tag : $mm mm the return line's 14 days are on the paper"
        StepCheck ([bool]$pg.direction.ok) "$tag : $mm mm page $idx the total line runs right to left on the paper ($($pg.direction.how))"
        # l410 (the owner, 5 Dec 13:08): the invoice number, the time, the cashier and the payment method run from the right, so each label sits at the right of its own value.
        # The record reads every one of them off the page's own runs, and the line below prints the two positions and both bidi levels for every field on every page.
        $flds = @($pg.fields | Where-Object { $null -ne $_ })
        StepCheck ($flds.Count -eq 4) "$tag : $mm mm page $idx the record carries the four header fields ($($flds.Count) found)"
        if ($flds.Count -gt 0) {
          foreach ($fd in $flds) {
            $fname = [string]$fd.field
            Say "DIAG $tag : $mm mm page $idx ($case) field [$fname] label [$($fd.label)] at $($fd.label_mm) mm bidi $($fd.label_bidi), value [$($fd.value)] at $($fd.value_mm) mm bidi $($fd.value_bidi), found=$($fd.found), read by [$($fd.by)]"
            StepCheck ([bool]$fd.found) "$tag : $mm mm page $idx the $fname line is on the paper"
            StepCheck ([bool]$fd.rtl_ok) "$tag : $mm mm page $idx the $fname label starts at the right of its value (label $($fd.label_mm) mm, value $($fd.value_mm) mm, label bidi $($fd.label_bidi), value bidi $($fd.value_bidi)): $($fd.how)"
          }
        }
        StepCheck ([bool]$pg.fields_ok) "$tag : $mm mm page $idx all four header fields read right to left off the page"
        # l410: the discount lines exist only when the sale has a discount, and the totals block stays right either way. Both cases are asserted, not just the one that
        # happens to be on the page.
        $tb = $pg.totals_block
        Say "DIAG $tag : $mm mm page $idx ($case) totals block case [$($tb.case)] has_discount=$($tb.has_discount) subtotal_found=$($tb.subtotal_found) discount_found=$($tb.discount_found) subtotal_rtl=$($tb.subtotal_rtl) discount_rtl=$($tb.discount_rtl) ok=$($tb.ok)"
        if ([bool]$tb.has_discount) {
          StepCheck ([bool]$tb.subtotal_found) "$tag : $mm mm page $idx the sale has a discount and the total-before-discount line is on the paper"
          StepCheck ([bool]$tb.discount_found) "$tag : $mm mm page $idx the sale has a discount and the discount line is on the paper"
          StepCheck ([bool]$tb.subtotal_rtl) "$tag : $mm mm page $idx the total-before-discount line runs right to left"
          StepCheck ([bool]$tb.discount_rtl) "$tag : $mm mm page $idx the discount line runs right to left"
        } else {
          StepCheck (-not [bool]$tb.subtotal_found) "$tag : $mm mm page $idx the sale has no discount and the paper carries no total-before-discount line"
          StepCheck (-not [bool]$tb.discount_found) "$tag : $mm mm page $idx the sale has no discount and the paper carries no discount line"
        }
        StepCheck ([bool]$tb.ok) "$tag : $mm mm page $idx the totals block is right for a sale $(if([bool]$tb.has_discount){'with'}else{'without'}) a discount"
        # l411 (Main, 07:36): where the header block and the totals block land on the page. Direction can be right while the line sits nowhere near the margin, so
        # every line of both blocks is measured on the picture: where its ink ends against the right margin, how wide the widest gap inside it is, and whether the
        # lines of one block agree with each other. A value flung to the far margin, or a field against the left margin while its neighbours are on the right, fails here.
        $mrow=0.0; $spm=0.0
        try { $mrow=[double]$pg.metrics.printable_right_mm; $spm=[double]$pg.metrics.width_px/[double]$pg.metrics.width_mm } catch {}
        $ppng=Join-Path $OutDir ("paper-{0}{1}mm-page{2}.png" -f $pre, $mm, $idx)
        if($mrow -le 0 -or $spm -le 0){
          Fail "$tag : $mm mm page $idx the record carries no printable right margin or no page width, so the placement of the header and totals lines is unmeasured"
        } elseif(-not (Test-Path $ppng)){
          Fail "$tag : $mm mm page $idx has no picture at $ppng, so the placement of the header and totals lines is unmeasured"
        } else {
          $place=@()
          foreach($fd in $flds){
            $rl=RevText ([string]$fd.label)
            $hit=@($pg.text.line_list | Where-Object { ([string]$_.text).Contains($rl) })
            if($hit.Count -gt 0){
              $wa=-1.0; $wb=-1.0; $le=-1.0; $lm=0.0; $vm=0.0; $ll=0.0; $lw=0.0; $lx0=0.0; $lx1=0.0
              try { $ll=[double]$fd.label_left_mm } catch {}
              # the label's own run box is the record's raw evidence of where the label was drawn, and the derived edge is checked against it before the picture is read, so a
              # single field that lies about where the label starts cannot send the gate to the wrong place and still pass.
              try {
                $best=$null
                foreach($rn in @($fd.runs)){ if([int]$rn.bidi -eq 1){ if(-not $best -or [double]$rn.x1_mm -gt [double]$best.x1_mm){ $best=$rn } } }
                if($best){ $lx0=[double]$best.x0_mm; $lx1=[double]$best.x1_mm; if($lx0 -gt 0 -and $lx1 -gt $lx0){ $lw=$lx1-$lx0 } }
              } catch {}
              try { $lm=[double]$fd.label_mm; $vm=[double]$fd.value_mm } catch {}
              if($ll -gt 0){ $le=$ll }
              elseif($lm -gt 0 -and $vm -gt 0){ $wa=[math]::Min($lm,$vm); $wb=[math]::Max($lm,$vm) }
              $place+=[pscustomobject]@{ block='header'; name=[string]$fd.field; top=[double]$hit[0].top_mm; wa=$wa; wb=$wb; le=$le; lw=$lw; lm=$lm; vm=$vm; ll=$ll; lx0=$lx0; lx1=$lx1 }
            }
            else { Fail "$tag : $mm mm page $idx the header field [$($fd.field)] cannot be found on the page by its own label, so its placement is unmeasured" }
          }
          foreach($n in @($pg.numbers)){
            $what=[string]$n.what
            if($what -eq 'total before discount' -or $what -eq 'discount' -or $what -eq 'total'){ $place+=[pscustomobject]@{ block='totals'; name=$what; top=[double]$n.y_mm; wa=-1.0; wb=-1.0; le=-1.0; lw=0.0; lm=0.0; vm=0.0; ll=0.0 } }
          }
          $img=$null
          try { $img=Read-PngRows $ppng } catch { Fail "$tag : $mm mm page $idx the picture could not be read for the placement check: $($_.Exception.Message)" }
          if($img){
            # l443 (Main, 7:57 PM): the item name's right edge, anchored on the picture's own table border and gated.
            # The record carries no table border, so the anchor is the right edge of the item table's header fill: on A4
            # that fill ends on the table's border rule at 194.98 mm against a margin of 195.07, and on 80 mm, where the
            # table has no rules, it is the fill's own edge. The name's edge is the rightmost dark ink in that row's band,
            # and the band stops at the next line's top, so a sub-line hanging lower is never read as part of the name.
            # Every cell in this build is drawn at the left of its column, so this gate fails by name today, with the
            # number, on both papers: about 58 mm inside on A4 and about 15 mm on 80 mm. It turns green when the cells
            # are right-aligned. The record's own run box for the row is printed beside the picture's measurement.
            $itops=@()
            try { $itops=@($pg.order.tops) } catch {}
            $allTops=@()
            try { $allTops=@($pg.text.line_list | ForEach-Object { [double]$_.top_mm }) } catch {}
            if($itops.Count -eq 0 -or $allTops.Count -eq 0){
              Fail "$tag : $mm mm page $idx the record carries no item row tops or no line tops, so the item name's right edge is unmeasured"
            } else {
              $hline=-1.0
              foreach($t in $allTops){ if($t -lt [double]$itops[0]){ if($t -gt $hline){ $hline=$t } } }
              $hband=& PictureColumns $img $spm ($hline-0.5) ($hline+3.5) 250
              $hhdr=& PictureColumns $img $spm ($hline-0.5) ($hline+3.5) 128
              $tableEdge=& PictureRightOf $hband ([int][math]::Ceiling(0.8*$hband.rows))
              $hink=& PictureRightOf $hhdr 1
              if($hline -le 0 -or $tableEdge -le 0 -or $hink -le 0){
                Fail "$tag : $mm mm page $idx the item table's right edge or its header row's ink could not be found on the picture, so the item name's right edge is unmeasured"
              } else {
                Say "DIAG $tag : $mm mm page $idx ($case) the item table's right edge, measured on the picture as the right edge of the header fill, is at $([math]::Round($tableEdge,2)) mm against the printable right margin of $([math]::Round($mrow,2)) mm"
                StepCheck ([math]::Abs($tableEdge-$mrow) -le 2.0) "$tag : $mm mm page $idx the item table's right edge sits at the printable margin: measured $([math]::Round($tableEdge,2)) mm against $([math]::Round($mrow,2)) mm"
                $hg=[math]::Round($tableEdge-$hink,2)
                Say "DIAG $tag : $mm mm page $idx ($case) the header row's rightmost cell text ends at $([math]::Round($hink,2)) mm, $hg mm inside the table's right edge"
                StepCheck ($hg -ge -0.3 -and $hg -le 3.0) "$tag : $mm mm page $idx the item table's header row ends at the table's right edge: its rightmost cell text ends $hg mm inside it, and the ceiling is 3.0 mm"
                $gaps=@()
                for($ri=0;$ri -lt $itops.Count;$ri++){
                  $t=[double]$itops[$ri]
                  $next=-1.0
                  foreach($t2 in $allTops){ if($t2 -gt $t){ if($next -lt 0 -or $t2 -lt $next){ $next=$t2 } } }
                  $y1b=$t+3.2
                  if($next -gt 0 -and ($next-0.6) -lt $y1b){ $y1b=$next-0.6 }
                  $rband=& PictureColumns $img $spm ($t-0.8) $y1b 128
                  $ink=& PictureRightOf $rband 1
                  $recBox=-1.0
                  try {
                    for($li=0;$li -lt @($pg.text.line_list).Count;$li++){
                      if([math]::Abs([double]$pg.text.line_list[$li].top_mm - $t) -lt 0.05){
                        foreach($rn in @(@($pg.text.run_list)[$li])){ if([double]$rn.x1 -gt $recBox){ $recBox=[double]$rn.x1 } }
                      }
                    }
                  } catch {}
                  if($ink -le 0){
                    Fail "$tag : $mm mm page $idx item row $($ri+1) carries no ink in its own band, so its name's right edge is unmeasured"
                  } else {
                    $g=[math]::Round($tableEdge-$ink,2)
                    $gaps+=$g
                    Say "DIAG $tag : $mm mm page $idx ($case) item row $($ri+1) the name's ink ends at $([math]::Round($ink,2)) mm and the table's right edge is at $([math]::Round($tableEdge,2)) mm, so the name ends $g mm inside it; the record's own rightmost run box for that row ends at $([math]::Round($recBox,2)) mm"
                    StepCheck ($g -ge -0.3 -and $g -le 3.0) "$tag : $mm mm page $idx item row $($ri+1) the item name ends at the table's right edge: it ends $g mm inside it, and the ceiling is 3.0 mm"
                  }
                  # l444 (Main, 8:04 PM): the sub-line sits on its own line under the name, so it gets its own band, its own ink
                  # edge and its own gap against the same border, and its text is printed as the page draws it, laid out from
                  # the cell's own runs. It is the second thing the lead's fix moves, so it is measured and gated too.
                  # a row's sub-line can wrap onto more than one line: on 80 mm الصلاحية sits on one line and التشغيلة on the
                  # next. Every line between this item row and the next one that carries a date or a batch code is a sub-line,
                  # and each is measured and gated on its own.
                  $rowEnd=1e9
                  foreach($t4 in $itops){ if([double]$t4 -gt $t){ if([double]$t4 -lt $rowEnd){ $rowEnd=[double]$t4 } } }
                  $subs=@()
                  for($li2=0;$li2 -lt @($pg.text.line_list).Count;$li2++){
                    $lt=[double]$pg.text.line_list[$li2].top_mm
                    if($lt -le $t -or $lt -ge $rowEnd){ continue }
                    $tx=[string]$pg.text.line_list[$li2].text
                    if($tx -match '[0-9]{2}[-/.][0-9]{2}[-/.][0-9]{2,4}' -or $tx -match 'PC'){ $subs+=$li2 }
                  }
                  foreach($subIdx in $subs){
                    $subTop=[double]$pg.text.line_list[$subIdx].top_mm
                    $sno=$subs.IndexOf($subIdx)+1
                    $nnext=-1.0
                    foreach($t3 in $allTops){ if($t3 -gt $subTop){ if($nnext -lt 0 -or $t3 -lt $nnext){ $nnext=$t3 } } }
                    $sy1=$subTop+3.2
                    if($nnext -gt 0 -and ($nnext-0.6) -lt $sy1){ $sy1=$nnext-0.6 }
                    $sband=& PictureColumns $img $spm ($subTop-0.8) $sy1 128
                    $sink=& PictureRightOf $sband 1
                    $stxt=''
                    try {
                      if($rl -and $rl.Count -gt $subIdx){ $stxt=& $VisualOf @($rl[$subIdx]) }
                      if([string]::IsNullOrWhiteSpace($stxt)){ $stxt=[string]$pg.text.line_list[$subIdx].text }
                    } catch {}
                    if($sink -le 0){
                      Fail "$tag : $mm mm page $idx item row $($ri+1) sub-line $sno of $($subs.Count) carries no ink in its own band, so its right edge is unmeasured"
                    } else {
                      $sg=[math]::Round($tableEdge-$sink,2)
                      Say "DIAG $tag : $mm mm page $idx ($case) item row $($ri+1) sub-line $sno of $($subs.Count) reads [$stxt] and its ink ends at $([math]::Round($sink,2)) mm, $sg mm inside the table's right edge"
                      StepCheck ($sg -ge -0.3 -and $sg -le 3.0) "$tag : $mm mm page $idx item row $($ri+1) sub-line $sno of $($subs.Count) ends at the table's right edge: it ends $sg mm inside it, and the ceiling is 3.0 mm"
                    }
                  }
                }
                if($gaps.Count -gt 0){
                  Say "DIAG $tag : $mm mm page $idx ($case) the item name's gap to the table's right edge, row by row: $((@($gaps)) -join ', ') mm"
                }
              }
            }
            $tol=3.0; $gaptol=6.0; $grouptol=4.0
            $measured=@()
            foreach($pl in $place){
              $e=$null
              try { $e=InkExtent $img $spm ($pl.top-0.6) ($pl.top+3.4) ([double]$pl.wa) ([double]$pl.wb) ([double]$pl.le) } catch { Fail "$tag : $mm mm page $idx the picture could not be scanned for the $($pl.block) line [$($pl.name)]: $($_.Exception.Message)" }
              $unmeas=''
              if(-not $e){ $unmeas="it drew no ink where the record puts it ($($pl.top) mm)" }
              elseif($pl.le -gt 0 -and $pl.lx0 -gt 0 -and [math]::Abs([double]$pl.le-[double]$pl.lx0) -gt 0.05){ $unmeas="the record's label left edge at $([math]::Round($pl.le,2)) mm does not agree with the label's own run box, which starts at $([math]::Round($pl.lx0,2)) mm" }
              elseif($pl.le -gt 0 -and -not [bool]$e.anchor_ok){ $unmeas="the record puts the label's left edge at $([math]::Round($pl.le,2)) mm and the picture shows no label ink beginning within 1.5 mm of it" }
              elseif($pl.le -gt 0 -and $pl.lw -gt 0){
                $inkW=[double]$e.right-[double]$e.ink_at
                if([math]::Abs($inkW-[double]$pl.lw) -gt 2.0){ $unmeas="the ink from the edge it found at $([math]::Round($e.ink_at,2)) mm to the line's right edge at $([math]::Round($e.right,2)) mm measures $([math]::Round($inkW,2)) mm where the record's label run is $([math]::Round($pl.lw,2)) mm wide, so that edge is not the label's left edge" }
              }
              if($unmeas){ $script:pixelRefused=[int]$script:pixelRefused+1; Fail "$tag : $mm mm page $idx the $($pl.block) line [$($pl.name)] is unmeasured: $unmeas, so the gap between the label and its value cannot be measured. Anchor mismatch, not a fault in the paper" }
              else { $script:pixelClaims=[int]$script:pixelClaims+1; try{ $script:claimedShots+=@((Split-Path -Leaf $ppng)) }catch{}; $measured+=[pscustomobject]@{ block=$pl.block; name=$pl.name; left=[double]$e.left; right=[double]$e.right; gap=[double]$e.gap; gf=[double]$e.gap_from; gt=[double]$e.gap_to; wa=[double]$pl.wa; wb=[double]$pl.wb; le=[double]$pl.le; ink_at=[double]$e.ink_at; anchor_off=[double]$e.anchor_off } }
            }
            foreach($r in $measured){
              $short=$mrow-$r.right
              $where='searched across the whole line, because the record carries no label and value centres for it'
              $anch=''
              if($r.le -gt 0){ $where="the white that ends at the label's left edge, which the record puts at $([math]::Round($r.le,2)) mm"; $anch="anchor the label's left edge at $([math]::Round($r.le,2)) mm, label ink begins at $([math]::Round($r.ink_at,2)) mm, $([math]::Round($r.anchor_off,2)) mm from the anchor, " }
              elseif($r.wa -ge 0 -and $r.wb -gt 0){ $where="searched between the value's centre at $([math]::Round($r.wa,2)) mm and the label's centre at $([math]::Round($r.wb,2)) mm" }
              Say "DIAG $tag : $mm mm page $idx ($case) placement of the $($r.block) line [$($r.name)]: ink $([math]::Round($r.left,2)) to $([math]::Round($r.right,2)) mm, $([math]::Round($short,2)) mm short of the right margin at $mrow mm, $anch widest gap inside the line $([math]::Round($r.gap,2)) mm at $([math]::Round($r.gf,2)) to $([math]::Round($r.gt,2)) mm ($where)"
              StepCheck ($short -le $tol) "$tag : $mm mm page $idx the $($r.block) line [$($r.name)] ends at $([math]::Round($r.right,2)) mm, $([math]::Round($short,2)) mm from the right margin at $mrow mm"
              StepCheck ($r.gap -le $gaptol) "$tag : $mm mm page $idx the $($r.block) line [$($r.name)] keeps its label and its value together: the widest gap inside the line is $([math]::Round($r.gap,2)) mm at $([math]::Round($r.gf,2)) to $([math]::Round($r.gt,2)) mm, $where"
            }
            foreach($blk in @('header','totals')){
              $g=@($measured | Where-Object { $_.block -eq $blk })
              if($g.Count -gt 1){
                $rs=@($g | ForEach-Object { [double]$_.right })
                $spread=($rs | Measure-Object -Maximum).Maximum - ($rs | Measure-Object -Minimum).Minimum
                StepCheck ($spread -le $grouptol) "$tag : $mm mm page $idx the $blk block is one group: its $($g.Count) lines end at $((@($rs | ForEach-Object { [math]::Round($_,2) })) -join ', ') mm, a spread of $([math]::Round($spread,2)) mm"
                $gs=@($g | ForEach-Object { [double]$_.gap })
                $gspread=($gs | Measure-Object -Maximum).Maximum - ($gs | Measure-Object -Minimum).Minimum
                StepCheck ($gspread -le $grouptol) "$tag : $mm mm page $idx the gaps inside the $blk block agree with each other: $((@($gs | ForEach-Object { [math]::Round($_,2) })) -join ', ') mm, a spread of $([math]::Round($gspread,2)) mm"
              }
            }
          }
        }
        # l439 (the owner, 5:26 PM): «العربى يبدأ من اول السطر من اليمين». The store block and the footer now start at the right margin, so every one of
        # those lines is measured from the record's own run boxes, which are the boxes the page laid the text out in: the rightmost run of each line must end
        # within 3 mm of the printable right margin, and the lines of the block must agree with each other. The band is every line above the first header
        # field, which is the store name, the address lines and the phone, so the harness does not need to know their text; the footer is found by its words.
        # A line with no run boxes in the record is named as unmeasured rather than passed.
        try {
          $mmPerDip=25.4/96.0
          $pRight=[double]$pg.metrics.printable_right_mm
          $runList=@($pg.text.run_list)
          $hdrTops=@()
          foreach($fd in $flds){ $rl=RevText ([string]$fd.label); $hit=@($pg.text.line_list | Where-Object { ([string]$_.text).Contains($rl) }); if($hit.Count -gt 0){ $hdrTops+=[double]$hit[0].top_mm } }
          $bandIdx=@(); $footIdx=@()
          if($hdrTops.Count -gt 0){
            $hmin=($hdrTops | Measure-Object -Minimum).Minimum
            for($i=0; $i -lt @($pg.text.line_list).Count; $i++){
              $ln=@($pg.text.line_list)[$i]
              if(([string]$ln.text).Trim().Length -eq 0){ continue }
              if([double]$ln.top_mm -lt $hmin){ $bandIdx+=$i }
              elseif(([string]$ln.text).Contains('شكرا لزيارتكم')){ $footIdx+=$i }
            }
            Say "DIAG $tag : $mm mm page $idx ($case) store band above the first header field at $([math]::Round($hmin,2)) mm carries $($bandIdx.Count) line(s): $((@($bandIdx | ForEach-Object { [math]::Round([double](@($pg.text.line_list)[$_]).top_mm,2).ToString()+'mm ['+([string](@($pg.text.line_list)[$_]).text)+']' })) -join ' | ')"
            if($bandIdx.Count -eq 0){ Fail "$tag : $mm mm page $idx has no line above the first header field, so the store block's placement is unmeasured" }
          } else { Fail "$tag : $mm mm page $idx carries no header field that can be found by its label, so the store block's band cannot be delimited and its placement is unmeasured" }
          if($footIdx.Count -eq 0){ Say "INFO $tag : $mm mm page $idx carries no footer line [شكرا لزيارتكم], so the footer's placement was not measured" }
          # l441 (Main, 6:01 PM): the record's run boxes are millimetres. Run 47854821638 multiplied them by 25.4/96 and
          # read the store lines as ending 20.12 mm from the left when the record's own box and the pixels both put their
          # right edge at 76.03 against a 76.04 margin. The unit is established from the page before any comparison, and a
          # page whose unit cannot be established fails by name and skips: a comparison in the wrong unit is a measurement
          # fault, not a finding about the paper.
          $unitK=$null; $unitWhy=''
          $allX1=@(); foreach($rset in @($runList)){ foreach($rr in @($rset)){ try{ $allX1+=[double]$rr.x1 }catch{} } }
          if($allX1.Count -gt 0){
            $maxX=($allX1 | Measure-Object -Maximum).Maximum
            $pRightDip=$pRight/25.4*96.0
            if([math]::Abs($maxX-$pRight) -le ($pRight*0.05)){ $unitK=1.0; $unitWhy="the widest run box ends at $([math]::Round($maxX,2)), which is the printable right margin in millimetres ($([math]::Round($pRight,2)))" }
            elseif([math]::Abs($maxX-$pRightDip) -le ($pRightDip*0.05)){ $unitK=25.4/96.0; $unitWhy="the widest run box ends at $([math]::Round($maxX,2)), which is the printable right margin in device-independent pixels ($([math]::Round($pRightDip,2)))" }
            else { $unitWhy="the widest run box ends at $([math]::Round($maxX,2)), which is neither the printable right margin in mm ($([math]::Round($pRight,2))) nor in device-independent pixels ($([math]::Round($pRightDip,2)))" }
          } else { $unitWhy='the record carries no run box at all' }
          Say "DIAG $tag : $mm mm page $idx ($case) run-box unit $(if($null -ne $unitK){'established'}else{'NOT established'}): $unitWhy"
          if($null -eq $unitK){
            Fail "$tag : $mm mm page $idx the unit of the record's run boxes could not be established ($unitWhy), so the store and footer placement was not measured; a comparison in the wrong unit is a measurement fault, not a finding about the paper"
            $bandIdx=@(); $footIdx=@()
          }
          $rows=@()
          foreach($pair in @(@{ block='store'; idx=$bandIdx }, @{ block='footer'; idx=$footIdx })){
            foreach($i in @($pair.idx)){
              $ln=@($pg.text.line_list)[$i]
              $runs=@()
              if($i -lt $runList.Count){ $runs=@($runList[$i]) }
              $xs=@($runs | ForEach-Object { [double]$_.x1 })
              $xl=@($runs | ForEach-Object { [double]$_.x0 })
              if($xs.Count -eq 0){
                Fail "$tag : $mm mm page $idx the $($pair.block) line [$([string]$ln.text)] at $([math]::Round([double]$ln.top_mm,2)) mm carries no run box in the record, so its place against the right margin is unmeasured"
                continue }
              $rightMm=(($xs | Measure-Object -Maximum).Maximum)*$unitK
              $leftMm=(($xl | Measure-Object -Minimum).Minimum)*$unitK
              $rows+=[pscustomobject]@{ block=$pair.block; text=[string]$ln.text; top=[double]$ln.top_mm; left=$leftMm; right=$rightMm }
            }
          }
          foreach($r in $rows){
            $short=$pRight-$r.right
            Say "DIAG $tag : $mm mm page $idx ($case) placement of the $($r.block) line [$($r.text)]: laid out from $([math]::Round($r.left,2)) to $([math]::Round($r.right,2)) mm, $([math]::Round($short,2)) mm from the right margin at $([math]::Round($pRight,2)) mm"
            StepCheck ($short -le 3.0) "$tag : $mm mm page $idx the $($r.block) line [$($r.text)] ends at $([math]::Round($r.right,2)) mm, $([math]::Round($short,2)) mm from the right margin at $([math]::Round($pRight,2)) mm"
            StepCheck ($short -ge -0.5) "$tag : $mm mm page $idx the $($r.block) line [$($r.text)] does not run past the right margin (it ends $([math]::Round($short,2)) mm inside it)"
          }
          foreach($blk in @('store','footer')){
            $g=@($rows | Where-Object { $_.block -eq $blk })
            if($g.Count -gt 1){
              $rs=@($g | ForEach-Object { [double]$_.right })
              $spread=($rs | Measure-Object -Maximum).Maximum - ($rs | Measure-Object -Minimum).Minimum
              StepCheck ($spread -le 4.0) "$tag : $mm mm page $idx the $blk block is one group at the right margin: its $($g.Count) lines end at $((@($rs | ForEach-Object { [math]::Round($_,2) })) -join ', ') mm, a spread of $([math]::Round($spread,2)) mm"
            }
          }
          # l441 (Main, 6:05 PM, the lead's spec): the returns paragraph now rides the store band's right alignment and
          # nothing measured it. The block is delimited from the record and never from its wording: it runs from the last
          # totals line above the barcode caption to the barcode caption itself, and every non-empty line between them is a
          # returns line. Each line's text is printed so a wrong pick shows in the log, and its right edge is compared with
          # the printable margin in the unit this page established above: the record's boxes are millimetres, and the DIP
          # factor is used only on a page that proves it is DIP. A block that cannot be delimited, or a line with no run box,
          # is a named measurement fault that skips these checks.
          if($null -ne $unitK){
            $lineList=@($pg.text.line_list)
            $rid=''
            try{ $rid=[string](@($flds | Where-Object { [string]$_.field -eq 'invoice number' })[0].value) }catch{}
            $bcTop=$null
            if($rid -ne ''){ foreach($ln in $lineList){ if(([string]$ln.text).Trim() -eq $rid){ $bcTop=[double]$ln.top_mm } } }
            $totTop=$null
            if($null -ne $bcTop){ foreach($ln in $lineList){ if(([double]$ln.top_mm -lt $bcTop) -and (([string]$ln.text) -match '\d+\.\d\d')){ $totTop=[double]$ln.top_mm } } }
            if(($null -eq $bcTop) -or ($null -eq $totTop)){
              Fail "$tag : $mm mm page $idx the returns block could not be delimited (barcode caption top $(if($null -eq $bcTop){'not found'}else{"$([math]::Round($bcTop,2)) mm"}), last totals line top $(if($null -eq $totTop){'not found'}else{"$([math]::Round($totTop,2)) mm"})), so the returns placement was not measured"
            } else {
              $ridx=@()
              for($i=0; $i -lt $lineList.Count; $i++){
                $ln=$lineList[$i]; $tp=[double]$ln.top_mm
                if(($tp -gt $totTop) -and ($tp -lt $bcTop) -and (([string]$ln.text).Trim().Length -gt 0)){ $ridx+=$i } }
              if($ridx.Count -eq 0){
                Fail "$tag : $mm mm page $idx carries no line between the last totals line at $([math]::Round($totTop,2)) mm and the barcode caption at $([math]::Round($bcTop,2)) mm, so the returns placement was not measured"
              } else {
                Say "DIAG $tag : $mm mm page $idx ($case) returns block between the last totals line at $([math]::Round($totTop,2)) mm and the barcode caption at $([math]::Round($bcTop,2)) mm carries $($ridx.Count) line(s): $((@($ridx | ForEach-Object { '[' + ([string]$lineList[$_].text) + ']' })) -join ' ')"
                $rrows=@()
                foreach($i in $ridx){
                  $ln=$lineList[$i]
                  $runs=@(); if($i -lt $runList.Count){ $runs=@($runList[$i]) }
                  $xs=@($runs | ForEach-Object { [double]$_.x1 })
                  if($xs.Count -eq 0){
                    Fail "$tag : $mm mm page $idx the returns line [$([string]$ln.text)] at $([math]::Round([double]$ln.top_mm,2)) mm carries no run box in the record, so its place against the right margin is unmeasured"
                    continue }
                  $rrows+=[pscustomobject]@{ text=[string]$ln.text; top=[double]$ln.top_mm; right=(($xs | Measure-Object -Maximum).Maximum)*$unitK } }
                foreach($r in $rrows){
                  $short=$pRight-$r.right
                  Say "DIAG $tag : $mm mm page $idx ($case) returns line [$($r.text)] at $([math]::Round($r.top,2)) mm ends at $([math]::Round($r.right,2)) mm, $([math]::Round($short,2)) mm from the right margin at $([math]::Round($pRight,2)) mm"
                  StepCheck ($short -le 3.0) "$tag : $mm mm page $idx the returns line [$($r.text)] ends within 3 mm of the right margin ($([math]::Round($r.right,2)) mm, $([math]::Round($short,2)) mm from it)"
                  StepCheck ($short -ge -0.5) "$tag : $mm mm page $idx the returns line [$($r.text)] does not run past the right margin (it ends $([math]::Round($short,2)) mm inside it)" }
                if($rrows.Count -gt 1){
                  $rs=@($rrows | ForEach-Object { [double]$_.right })
                  $spread=($rs | Measure-Object -Maximum).Maximum - ($rs | Measure-Object -Minimum).Minimum
                  StepCheck ($spread -le 4.0) "$tag : $mm mm page $idx the returns block is one group at the right margin: its $($rrows.Count) lines end at $((@($rs | ForEach-Object { [math]::Round($_,2) })) -join ', ') mm, a spread of $([math]::Round($spread,2)) mm" }
              }
            }
          }
        } catch { Fail "$tag : $mm mm page $idx the store block and footer placement could not be read from the record: $($_.Exception.Message)" }
        foreach ($n in @($pg.numbers)) {
          StepCheck ([bool]$n.found) "$tag : $mm mm $($n.what) [$($n.text)] is on the paper ($($n.how)) at $($n.y_mm) mm"
          StepCheck ([string]$n.match -eq 'yes') "$tag : $mm mm $($n.what) on the paper agrees with the sale ($($n.text) vs $($n.sale))"
        }
      }
    }
    # l416 (Main, 9:36 AM): the four example pages the owner asked to see before any of them is built. One printed A4 page per addition, drawn by the same build, the same renderer and the
    # same measuring as the invoice above, so what he looks at is the printing path and not a drawing of it. Each page is exported as a picture and its counters printed. The examples
    # live in their own record, so an example can never change the shipping page; a problem in an example is named here.
    # l421 (Main, 10:17 AM): the app is a running process driven by a polled command file, so an environment variable set here never reaches it. The path is read from the launch
    # environment, which is the only moment the app can be told; the record's own fallback path is tried after the command; and when the app was never launched with the flag,
    # the step says so in words instead of reporting a page that failed to appear.
    $spf = [string]$env:OFAG_SPECIMEN_OUT
    $specFlag = [string]$env:OFAG_SPECIMEN
    $stateRecord = ''
    if ($env:POS_UI_STATE) { $stateRecord = ([string]$env:POS_UI_STATE) + '.specimens.json' }
    if ($specFlag -ne '1') {
      Say "NOTEXECUTED $tag : the example pages were not asked for, because the app was not launched with OFAG_SPECIMEN=1, and a step cannot set that for a process that is already running"
    }
    else {
      $r2 = StateCmd 'printcapture' 'specimen' 300
      if ((-not $spf) -or (-not (Test-Path $spf))) { if ($stateRecord -and (Test-Path $stateRecord)) { $spf = $stateRecord } }
      if ((-not $spf) -or (-not (Test-Path $spf))) {
        Fail "$tag : the example pages were asked for and the app wrote no record (it was told the path [$spf]; the state-cmd answer was [$r2])"
      }
      else {
      Copy-Item $spf (Join-Path $OutDir 'specimens.json') -Force -ErrorAction SilentlyContinue
      $sj = Get-Content $spf -Raw -Encoding UTF8 | ConvertFrom-Json
      $probs = @($sj.problems)
      StepCheck ($probs.Count -eq 0) "$tag : the four example pages build with nothing recorded against them ($($probs.Count) recorded: $($probs -join ' | '))"
      StepCheck (@($sj.specimens).Count -eq 4) "$tag : one printed example per addition ($(@($sj.specimens).Count) pages drawn)"
      foreach ($sp in @($sj.specimens)) {
        $nm = [string]$sp.case
        if ($sp.error) { Fail "$tag : example $nm failed: $($sp.error)"; continue }
        $i2 = 0
        foreach ($pg in @($sp.page)) {
          $i2++
          if ($pg.png -and (Test-Path $pg.png)) {
            $leaf = "example-$nm-page$i2.png"
            Copy-Item $pg.png (Join-Path $OutDir $leaf) -Force -ErrorAction SilentlyContinue
            Say "SCREENSHOT $leaf"
          } else { Fail "$tag : example $nm page $i2 wrote no picture" }
          $sm = $pg.metrics
          if ($null -eq $sm -or $null -eq $sm.rtl_arabic_left_to_right) {
            Fail "$tag : example $nm page $i2 carries no right-to-left count in its record, so nothing was measured"
          } else {
            Say "DIAG $tag : example $nm page $i2 lines drawn $($sm.rtl_drawn), carrying Arabic $($sm.rtl_arabic), Arabic left-to-right $($sm.rtl_arabic_left_to_right), first wrong [$($sm.rtl_first_wrong)], self-check $($sm.rtl_selfcheck_arabic_left_to_right) naming [$($sm.rtl_selfcheck_first_wrong)]"
            StepCheck ([int]$sm.rtl_arabic_left_to_right -eq 0) "$tag : example $nm page $i2 every line that carries Arabic is drawn right to left ($($sm.rtl_arabic_left_to_right) left-to-right, first wrong [$($sm.rtl_first_wrong)])"
            $sa=@($sm.rtl_allowed_lines)
            $sbad=@($sa | Where-Object { -not ([string]$_ -match '\d{5,}') -and -not ([string]$_ -match '\.[a-z]{2,}') })
            StepCheck ($sbad.Count -eq 0) "$tag : example $nm page $i2 every line the page marks as deliberately left to right is a link or a phone line ($($sa.Count) allowed: $($sa -join ' | '))"
            StepCheck ([int]$sm.rtl_selfcheck_arabic_left_to_right -eq ([int]$sm.rtl_arabic_left_to_right + 1)) "$tag : example $nm page $i2 the counter finds exactly one more left-to-right Arabic line than the page legitimately carries, and that one is the line broken on purpose ($($sm.rtl_selfcheck_arabic_left_to_right) against $($sm.rtl_arabic_left_to_right))"
            StepCheck (([string]$sm.rtl_selfcheck_broken).Length -gt 0 -and [string]$sm.rtl_selfcheck_broken -match '[\u0600-\u06FF]') "$tag : example $nm page $i2 the line broken on purpose is named on the record [$($sm.rtl_selfcheck_broken)]"
            if ($nm -eq 'specimen-batch') {
              # l421 (Main, 10:44 AM): the expiry date must never wrap. The defect was «2030-01-0» on one line and «1» on the next, so this reads the page's own line list
              # and fails on any line that carries a date with its last digit pushed onto the next line. The batch example is printed on a sale whose first product name is
              # long enough to squeeze that column, which is the case that breaks in a real pharmacy, not the short synthetic names.
              # l423 (Main, 11:22 AM): the line list lives on the page record's text block, not on its metrics block. Reading the wrong one returned nothing, so the check
              # reported "0 whole, 0 broken" on a page that plainly carries three whole dates, and a count of zero can never pass. The list is now read where it is written,
              # the check fails loudly when the record carries no list at all, and the matcher is proven both ways on a probe before it is trusted on the page.
              $ll=@()
              if ($pg.text -and $pg.text.line_list) { $ll=@($pg.text.line_list) } elseif ($sm.line_list) { $ll=@($sm.line_list) }
              $rl=@()
              if ($pg.text -and $pg.text.run_list) { $rl=@($pg.text.run_list) } elseif ($sm.run_list) { $rl=@($sm.run_list) }
              StepCheck ($ll.Count -gt 0) "$tag : batch example page $i2 the record carries the page's own line list, so a date can be looked for at all ($($ll.Count) line(s))"
              # l427 (Main, 11:58 AM): the page draws 2030-01-01 whole on every row, and the line list stores it in the order it was drawn inside a right-to-left run, so it
              # comes back as 01-01-2030. A matcher for YYYY-MM-DD found nothing and a matcher for a split date found nothing either, because nothing was split: the two zeros
              # together were the signature of a whole date read backwards, and the reader was the suspect both times. This matcher reads every date-shaped token both ways, so
              # the direction the page drew it in cannot decide the verdict, and it is proved both ways on fabricated strings before it is trusted on the page.
              # l443 (Main, 7:52 PM): the record glues the batch code to the date, and the matcher was handed the line's
              # text with the runs already run together, so PC0 beside 01-01-2030 arrived as one token and the date inside
              # it was counted as neither whole nor broken. The cell's own runs are laid out in visual order here and
              # joined only where they touch, so the matcher reads the string the page draws, and the tokens it read are
              # printed. The record's boxes are the drawn boxes: on the A4 page the name row's rightmost run ends at
              # 137.11 mm and the picture's rightmost ink in that row ends at 136.82 mm, 0.29 mm apart.
              $VisualOf = {
                param($runs)
                $rr=@($runs)
                if($rr.Count -eq 0){ return '' }
                $sorted=@($rr | Sort-Object { [double]$_.x0 })
                $sb=New-Object System.Text.StringBuilder
                $prevEnd=$null
                foreach($r in $sorted){
                  $x0=[double]$r.x0
                  if($null -ne $prevEnd -and ($x0 - $prevEnd) -gt 0.3){ [void]$sb.Append(' ') }
                  [void]$sb.Append([string]$r.t)
                  $prevEnd=[double]$r.x1
                }
                $sb.ToString()
              }
              $DateRead = {
                param([string]$t)
                $whole=@(); $broken=@(); $ignored=@()
                foreach ($m in [regex]::Matches($t,'(?<![\d:.])(\d{1,4})[-/.](\d{1,2})[-/.](\d{0,4})(?!\d)')) {
                  $a=$m.Groups[1].Value; $b=$m.Groups[2].Value; $c=$m.Groups[3].Value
                  $y=''; $d=''
                  if ($a.Length -eq 4) { $y=$a; $d=$c } elseif ($c.Length -eq 4) { $y=$c; $d=$a }
                  $mo=0
                  if ($b.Length -eq 2) { $mo=[int]$b }
                  if ($y -eq '' -or $mo -lt 1 -or $mo -gt 12) { $ignored += $m.Value; continue }
                  if ($d.Length -ge 1 -and $d.Length -le 2 -and [int]$d -ge 1 -and [int]$d -le 31) {
                    $whole += ('{0}-{1:D2}-{2:D2}' -f [int]$y,$mo,[int]$d)
                  } elseif ($d.Length -le 1) {
                    $broken += $m.Value
                  } else {
                    $ignored += $m.Value
                  }
                }
                [pscustomobject]@{whole=$whole;broken=$broken;ignored=$ignored}
              }
              $probeDates=@(
                @{text='2030-01-01'; want='2030-01-01'; why='drawn forwards'},
                @{text='01-01-2030'; want='2030-01-01'; why='drawn backwards with the day and the month the same number'},
                @{text='05-11-2030'; want='2030-11-05'; why='drawn backwards with the day and the month different numbers, so a silent swap cannot pass'},
                @{text='28-02-2031'; want='2031-02-28'; why='drawn backwards into a short month'},
                @{text='1 300.00 LONG-PC 01-01-2030'; want='2030-01-01'; why='the shape this page stores, a date at the end of a row with the other cells beside it'}
              )
              $probeOk=$true
              foreach ($pc in $probeDates) {
                $r=& $DateRead $pc.text
                if (-not (@($r.whole) -contains $pc.want) -or @($r.broken).Count -ne 0) { $probeOk=$false; Say "DIAG $tag : the date matcher read [$($pc.text)] ($($pc.why)) as whole [$((@($r.whole)) -join ',')] broken [$((@($r.broken)) -join ',')], and it must read it as $($pc.want)" }
              }
              $joinOk=$true
              $probeJoins=@(
                @{ name='a batch code drawn beside the date, the shape l443 stores'
                   runs=@(@{t='2030';x0=130.71;x1=136.41}, @{t='-';x0=136.09;x1=137.3}, @{t='01';x0=136.98;x1=139.91}, @{t='-';x0=139.7;x1=140.91}, @{t='01';x0=140.59;x1=143.52}, @{t='PC0';x0=144.92;x1=149.37})
                   wantText='2030-01-01 PC0'; wantWhole=1; wantBroken=0 }
                @{ name='the same row with the last digit of the date pushed onto the next line'
                   runs=@(@{t='2030';x0=130.71;x1=136.41}, @{t='-';x0=136.09;x1=137.3}, @{t='01';x0=136.98;x1=139.91}, @{t='-';x0=139.7;x1=140.91}, @{t='0';x0=140.59;x1=142.4}, @{t='PC0';x0=144.92;x1=149.37})
                   wantText='2030-01-0 PC0'; wantWhole=0; wantBroken=1 }
              )
              foreach($pj in $probeJoins){
                $vis=& $VisualOf $pj.runs
                $r=& $DateRead $vis
                if($vis -ne $pj.wantText -or @($r.whole).Count -ne $pj.wantWhole -or @($r.broken).Count -ne $pj.wantBroken){
                  $joinOk=$false
                  Say "DIAG $tag : the run join read [$vis] ($($pj.name)) as whole [$((@($r.whole)) -join ',')] broken [$((@($r.broken)) -join ',')], and it must read [$($pj.wantText)] as $($pj.wantWhole) whole and $($pj.wantBroken) broken"
                }
              }
              StepCheck $joinOk "$tag : the run join lays a cell's runs out in visual order and joins them only where they touch, proved on the measured boxes of this page's own batch row, both with the date whole and with a digit pushed onto the next line"
              $splitOk=$true
              foreach ($pc in @(@{text='2030-01-0'; why='the last digit pushed onto the next line'}, @{text='0-01-2030'; why='the same split date drawn backwards'})) {
                $r=& $DateRead $pc.text
                if (@($r.broken).Count -ne 1 -or @($r.whole).Count -ne 0) { $splitOk=$false; Say "DIAG $tag : the date matcher read [$($pc.text)] ($($pc.why)) as whole [$((@($r.whole)) -join ',')] broken [$((@($r.broken)) -join ',')], and a split date has to read as exactly one broken date" }
              }
              foreach ($pc in @(@{text='150.00'; why='a price'}, @{text='2150.00300.00'; why='two prices run together'}, @{text='001-01-2030'; why='a batch code glued to the front of a date, which is neither a date nor a break'})) {
                $r=& $DateRead $pc.text
                if (@($r.whole).Count -ne 0 -or @($r.broken).Count -ne 0) { $splitOk=$false; Say "DIAG $tag : the date matcher read [$($pc.text)] ($($pc.why)) as a date, whole [$((@($r.whole)) -join ',')] broken [$((@($r.broken)) -join ',')]" }
              }
              StepCheck ($probeOk -and $splitOk) "$tag : the date matcher reads a date drawn forwards and a date drawn backwards as the same date, reads a split date as broken, and reads a price and a batch code glued to a date as neither, so this assertion can fail"
              $whole=@(); $broken=@(); $ignored=@(); $readTokens=@()
              for($li=0;$li -lt $ll.Count;$li++){
                $ln=$ll[$li]
                $vis=$null
                if($rl -and $rl.Count -gt $li){ $vis=& $VisualOf @($rl[$li]) }
                if([string]::IsNullOrWhiteSpace($vis)){ $vis=[string]$ln.text; Say "DIAG $tag : batch example page $i2 line $li carries no run boxes, so the matcher read the line text [$vis] instead of the runs" }
                if($vis -match '[0-9]' -and $vis -match '[-/.]'){ $readTokens += ('{0}mm [{1}]' -f $ln.top_mm, $vis) }
                $r=& $DateRead ([string]$vis)
                foreach ($w in @($r.whole)) { $whole += [pscustomobject]@{date=$w; top=$ln.top_mm} }
                foreach ($b in @($r.broken)) { $broken += [pscustomobject]@{date=$b; top=$ln.top_mm} }
                foreach ($i in @($r.ignored)) { $ignored += [pscustomobject]@{date=$i; top=$ln.top_mm} }
              }
              Say "DIAG $tag : batch example page $i2 dates read whole $($whole.Count) [$((@($whole | ForEach-Object { $_.date + '@' + $_.top + 'mm' })) -join ' ')], broken $($broken.Count) [$((@($broken | ForEach-Object { $_.date + '@' + $_.top + 'mm' })) -join ' ')], neither $($ignored.Count) [$((@($ignored | ForEach-Object { $_.date + '@' + $_.top + 'mm' })) -join ' ')]"
              Say "DIAG $tag : batch example page $i2 the tokens the matcher read, line by line, laid out in visual order from the cell's own runs: $($readTokens -join ' | ')"
              StepCheck ($whole.Count -ge 3) "$tag : batch example page $i2 the expiry date is drawn whole on every item row ($($whole.Count) line(s) carry a full date, three rows)"
              StepCheck ($broken.Count -eq 0) "$tag : batch example page $i2 no line carries a date with a part of it pushed onto the next line ($($broken.Count) broken)"
            }
          }
        }
      }
      }
    }
    # l402: A4 is an invoice, so the sheet has to carry an invoice's blocks and not the receipt layout with the lower half empty.
    $a4 = @($j.papers | Where-Object { [int]$_.paper_mm -eq 210 })[0]
    if ($a4 -and -not $a4.error) {
      $p1 = @($a4.page)[0]
      $blocks = @($p1.invoice.blocks)
      Say "DIAG $tag : A4 invoice blocks [$($blocks -join ',')]"
      foreach ($need in @('head','items','totals','policy','barcode','qr','footer')) { StepCheck ($blocks -contains $need) "$tag : the A4 sheet carries the invoice block [$need]" }
      StepCheck ([double]$p1.metrics.ink_bottom_mm -ge 90.0) "$tag : the A4 sheet is used down the page, not a receipt anchored at the top (ink reaches $($p1.metrics.ink_bottom_mm) mm)"
      StepCheck ([math]::Abs([double]$p1.page.doc_height_mm - 297.0) -le 1.0) "$tag : the A4 sheet is laid out 297 mm tall ($($p1.page.doc_height_mm) mm)"
    }
    foreach ($pr in @($j.problems)) { Fail "$tag : $pr" }
    StepCheck ([bool]$j.ok) "$tag : the capture itself reported no problems"
  } catch { Fail "$tag : $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber))" }
  finally {
    # l404 (Main, 5:04 AM): the step's own audit. Every failure it counted printed a line, and this prints both numbers, so a total can never disagree with the log again.
    $delta = $script:fails - $f0
    if ($delta -ne $script:stepLines) { Fail "$tag : $delta failure(s) counted in this step against $($script:stepLines) printed line(s), so $($delta - $script:stepLines) counted failure(s) have no line" }
    Say "DIAG $tag : failures counted $($script:fails - $f0), lines printed $($script:stepLines)"
  }
}
