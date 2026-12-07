# l400 (Main, 3:04 AM): the printed paper. The receipt and the invoice had never been measured as output, only the windows around them.
# This step asks the app to build a real sale, print the 80 mm receipt and the A4 invoice through the print path itself, render each page the way
# the printer receives it, and measure the pictures. Everything checked here is checked on the captured page, not asserted from the code.
# Synthetic TRIAL data only; the sale is made in a temporary database and deleted afterwards.
# l404 (Main, 5:04 AM): every counted failure prints its line, and this step counts the lines it printed. One function prints and counts, so a failure cannot be
# counted with nothing printed; the reconciliation at the end of the step compares the lines printed with the change in the run's failure counter and names any
# difference, instead of leaving it to be found in a total that no line explains.
$script:stepLines = 0
function Fail($msg){ $script:stepLines++; Say ("FAIL " + $msg); $script:fails++ }
function StepCheck($ok,$msg){ if($ok){ Say "PASS $msg" } else { $script:stepLines++; Say "FAIL $msg"; $script:fails++ } }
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
    Say "DIAG $tag : sale $($j.sale) discount $($j.sale_discount) papers $(@($j.papers).Count)"
    foreach ($p in @($j.papers)) {
      $mm = [int]$p.paper_mm
      if ($p.error) { Fail "$tag : $mm mm paper failed: $($p.error)"; continue }
      $idx = 0
      foreach ($pg in @($p.page)) {
        $idx++
        if ($pg.png -and (Test-Path $pg.png)) {
          $dest = Join-Path $OutDir ("paper-{0}mm-page{1}.png" -f $mm, $idx)
          Copy-Item $pg.png $dest -Force -ErrorAction SilentlyContinue
          Say "SCREENSHOT paper-${mm}mm-page$idx.png"
        } else { Fail "$tag : $mm mm page $idx wrote no picture" }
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
        StepCheck ([bool]$pg.order.ok) "$tag : $mm mm page $idx prints the item lines in the order of the sale (their lines at $((@($pg.order.tops)) -join ',') mm)"
        $s = $pg.store_name
        StepCheck ([bool]$s.found) "$tag : $mm mm the store name [$($s.text)] is on the paper ($($s.how)) at $($s.x_mm) mm, $($s.y_mm) mm"
        # l404 (Main, 5:04 AM): the verdict is the glyph indices against the font's isolated forms, and the line carries both counts. A count of glyphs against a count of
        # letters was never evidence of shaping: a joined word still draws one glyph per letter.
        StepCheck ([bool]$s.shaped) "$tag : $mm mm the store name is drawn as joined Arabic ($($s.other_forms) of $($s.glyphs) glyphs are not the isolated form of their own character, $($s.iso_forms) are; $($s.shaped_why))"
        StepCheck ([bool]$s.rtl) "$tag : $mm mm the store name is laid out right to left (bidi $($s.bidi))"
        StepCheck ([bool]$pg.date.found) "$tag : $mm mm the date and time [$($pg.date.text)] is on the paper at $($pg.date.y_mm) mm"
        StepCheck ([bool]$pg.return_line.found) "$tag : $mm mm the return line starts on the paper with [$($pg.return_line.first_word)] at $($pg.return_line.y_mm) mm"
        StepCheck ([bool]$pg.return_line.day_found) "$tag : $mm mm the return line's 14 days are on the paper"
        StepCheck ([bool]$pg.direction.ok) "$tag : $mm mm the total line runs right to left on the paper ($($pg.direction.how))"
        foreach ($n in @($pg.numbers)) {
          StepCheck ([bool]$n.found) "$tag : $mm mm $($n.what) [$($n.text)] is on the paper ($($n.how)) at $($n.y_mm) mm"
          StepCheck ([string]$n.match -eq 'yes') "$tag : $mm mm $($n.what) on the paper agrees with the sale ($($n.text) vs $($n.sale))"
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
# l400 (Main, 3:04 AM): the printed paper. The receipt and the invoice had never been measured as output, only the windows around them.
# This step asks the app to build a real sale, print the 80 mm receipt and the A4 invoice through the print path itself, render each page the way
# the printer receives it, and measure the pictures. Everything checked here is checked on the captured page, not asserted from the code.
# Synthetic TRIAL data only; the sale is made in a temporary database and deleted afterwards.
# l404 (Main, 5:04 AM): every counted failure prints its line, and this step counts the lines it printed. One function prints and counts, so a failure cannot be
# counted with nothing printed; the reconciliation at the end of the step compares the lines printed with the change in the run's failure counter and names any
# difference, instead of leaving it to be found in a total that no line explains.
$script:stepLines = 0
function Fail($msg){ $script:stepLines++; Say ("FAIL " + $msg); $script:fails++ }
function StepCheck($ok,$msg){ if($ok){ Say "PASS $msg" } else { $script:stepLines++; Say "FAIL $msg"; $script:fails++ } }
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
    Say "DIAG $tag : sale $($j.sale) discount $($j.sale_discount) papers $(@($j.papers).Count)"
    foreach ($p in @($j.papers)) {
      $mm = [int]$p.paper_mm
      if ($p.error) { Fail "$tag : $mm mm paper failed: $($p.error)"; continue }
      $idx = 0
      foreach ($pg in @($p.page)) {
        $idx++
        if ($pg.png -and (Test-Path $pg.png)) {
          $dest = Join-Path $OutDir ("paper-{0}mm-page{1}.png" -f $mm, $idx)
          Copy-Item $pg.png $dest -Force -ErrorAction SilentlyContinue
          Say "SCREENSHOT paper-${mm}mm-page$idx.png"
        } else { Fail "$tag : $mm mm page $idx wrote no picture" }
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
        StepCheck ([bool]$pg.order.ok) "$tag : $mm mm page $idx prints the item lines in the order of the sale (their lines at $((@($pg.order.tops)) -join ',') mm)"
        $s = $pg.store_name
        StepCheck ([bool]$s.found) "$tag : $mm mm the store name [$($s.text)] is on the paper ($($s.how)) at $($s.x_mm) mm, $($s.y_mm) mm"
        # l404 (Main, 5:04 AM): the verdict is the glyph indices against the font's isolated forms, and the line carries both counts. A count of glyphs against a count of
        # letters was never evidence of shaping: a joined word still draws one glyph per letter.
        StepCheck ([bool]$s.shaped) "$tag : $mm mm the store name is drawn as joined Arabic ($($s.other_forms) of $($s.glyphs) glyphs are not the isolated form of their own character, $($s.iso_forms) are; $($s.shaped_why))"
        StepCheck ([bool]$s.rtl) "$tag : $mm mm the store name is laid out right to left (bidi $($s.bidi))"
        StepCheck ([bool]$pg.date.found) "$tag : $mm mm the date and time [$($pg.date.text)] is on the paper at $($pg.date.y_mm) mm"
        StepCheck ([bool]$pg.return_line.found) "$tag : $mm mm the return line starts on the paper with [$($pg.return_line.first_word)] at $($pg.return_line.y_mm) mm"
        StepCheck ([bool]$pg.return_line.day_found) "$tag : $mm mm the return line's 14 days are on the paper"
        StepCheck ([bool]$pg.direction.ok) "$tag : $mm mm the total line runs right to left on the paper ($($pg.direction.how))"
        foreach ($n in @($pg.numbers)) {
          StepCheck ([bool]$n.found) "$tag : $mm mm $($n.what) [$($n.text)] is on the paper ($($n.how)) at $($n.y_mm) mm"
          StepCheck ([string]$n.match -eq 'yes') "$tag : $mm mm $($n.what) on the paper agrees with the sale ($($n.text) vs $($n.sale))"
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
