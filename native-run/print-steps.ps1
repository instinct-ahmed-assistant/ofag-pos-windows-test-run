# l400 (Main, 3:04 AM): the printed paper. The receipt and the invoice had never been measured as output, only the windows around them.
# This step asks the app to build a real sale, print the 80 mm receipt and the A4 invoice through the print path itself, render each page the way
# the printer receives it, and measure the pictures. Everything checked here is checked on the captured page, not asserted from the code.
# Synthetic TRIAL data only; the sale is made in a temporary database and deleted afterwards.
function PrintSteps(){
  $tag = 'print'
  try {
    $r = StateCmd 'printcapture' 'paper' 300
    $sf = $env:POS_UI_STATE
    if (-not $sf) { Say "FAIL $tag : no state file path, the capture cannot be found"; $script:fails++; return }
    $jf = "$sf.print.json"
    if (-not (Test-Path $jf)) { Say "FAIL $tag : the app wrote no record at $jf (state-cmd answer [$r])"; $script:fails++; return }
    Copy-Item $jf (Join-Path $OutDir 'print.json') -Force -ErrorAction SilentlyContinue
    $j = Get-Content $jf -Raw -Encoding UTF8 | ConvertFrom-Json
    Say "DIAG $tag : sale $($j.sale) discount $($j.sale_discount) papers $(@($j.papers).Count)"
    foreach ($p in @($j.papers)) {
      $mm = [int]$p.paper_mm
      if ($p.error) { Say "FAIL $tag : $mm mm paper failed: $($p.error)"; $script:fails++; continue }
      $idx = 0
      foreach ($pg in @($p.page)) {
        $idx++
        if ($pg.png -and (Test-Path $pg.png)) {
          $dest = Join-Path $OutDir ("paper-{0}mm-page{1}.png" -f $mm, $idx)
          Copy-Item $pg.png $dest -Force -ErrorAction SilentlyContinue
          Say "SCREENSHOT paper-${mm}mm-page$idx.png"
        } else { Say "FAIL $tag : $mm mm page $idx wrote no picture"; $script:fails++ }
        $m = $pg.metrics
        $pp = $pg.page
        # l403 (Main, 4:40 AM): the page's own pixel size and resolution, and the size it was laid out at, printed before any verdict so two builds are compared from
        # whether they were drawn at the same scale instead of from a difference between two pictures.
        Say "DIAG $tag : $mm mm page $idx $($pp.width_px)x$($pp.height_px) px at $($pp.dpi) dpi, document $($pp.doc_width_mm)x$($pp.doc_height_mm) mm, ink $($m.ink_left_mm) to $($m.ink_right_mm) mm, printable $($m.printable_left_mm) to $($m.printable_right_mm) mm, ink pixels $($m.ink_pixels)"
        Check ([math]::Abs([double]$pp.width_mm - $mm) -le 1.0) "$tag : $mm mm paper measures $($pp.width_mm) mm across its own pixels"
        Check ([math]::Abs([double]$pp.doc_width_mm - $mm) -le 1.0) "$tag : $mm mm page is laid out $($pp.doc_width_mm) mm wide, which is the paper it prints on"
        Check (-not [bool]$m.clipped) "$tag : $mm mm page $idx has nothing cut at either edge (left $($m.left_margin_mm) mm, right $($m.right_margin_mm) mm)"
        # l403: the lines are counted from the text the page drew, not from the white gaps between bands of ink. A page of rules and borders has ink in nearly every row
        # and reads as one band; it is not one line of text.
        Check ([int]$pg.text.lines -ge 5) "$tag : $mm mm page $idx draws $($pg.text.lines) lines of text, not a stub"
        Check ([int]$pg.text.runs -gt 0) "$tag : $mm mm page $idx draws $($pg.text.runs) text runs, $($pg.text.arabic_runs) of them Arabic"
        # l402: the hardware prints about 72 mm of an 80 mm roll, so ink has to stay inside the printable box, not merely inside the page.
        Check (-not [bool]$m.ink_outside_printable) "$tag : $mm mm page $idx keeps its ink inside the printable box ($($m.printable_left_mm) to $($m.printable_right_mm) mm, ink $($m.ink_left_mm) to $($m.ink_right_mm) mm)"
        # l403: the two instruments have to agree. A run the page drew that the raster did not put down is a broken print; an element past the printable box is what the hardware cuts.
        Check (@($pg.runs_outside_ink).Count -eq 0) "$tag : $mm mm page $idx puts every run it drew inside the ink the raster found ($((@($pg.runs_outside_ink)) -join '; '))"
        Check (@($pg.elements_outside_printable).Count -eq 0) "$tag : $mm mm page $idx keeps everything it drew inside the printable box ($((@($pg.elements_outside_printable)) -join '; '))"
        # l402: the lines have to print in the order of the sale, read as the lines the item names sit on.
        Check ([bool]$pg.order.ok) "$tag : $mm mm page $idx prints the item lines in the order of the sale (their lines at $((@($pg.order.tops)) -join ',') mm)"
        $s = $pg.store_name
        Check ([bool]$s.found) "$tag : $mm mm the store name [$($s.text)] is on the paper ($($s.how)) at $($s.x_mm) mm, $($s.y_mm) mm"
        Check ([bool]$s.shaped) "$tag : $mm mm the store name is drawn as joined Arabic ($($s.glyphs) glyphs for $($s.letters) letters in $($s.runs) run(s))"
        Check ([bool]$s.rtl) "$tag : $mm mm the store name is laid out right to left (bidi $($s.bidi))"
        Check ([bool]$pg.date.found) "$tag : $mm mm the date and time [$($pg.date.text)] is on the paper at $($pg.date.y_mm) mm"
        Check ([bool]$pg.return_line.found) "$tag : $mm mm the return line starts on the paper with [$($pg.return_line.first_word)] at $($pg.return_line.y_mm) mm"
        Check ([bool]$pg.return_line.day_found) "$tag : $mm mm the return line's 14 days are on the paper"
        Check ([bool]$pg.direction.ok) "$tag : $mm mm the total line runs right to left on the paper ($($pg.direction.how))"
        foreach ($n in @($pg.numbers)) {
          Check ([bool]$n.found) "$tag : $mm mm $($n.what) [$($n.text)] is on the paper ($($n.how)) at $($n.y_mm) mm"
          Check ([string]$n.match -eq 'yes') "$tag : $mm mm $($n.what) on the paper agrees with the sale ($($n.text) vs $($n.sale))"
        }
      }
    }
    # l402: A4 is an invoice, so the sheet has to carry an invoice's blocks and not the receipt layout with the lower half empty.
    $a4 = @($j.papers | Where-Object { [int]$_.paper_mm -eq 210 })[0]
    if ($a4 -and -not $a4.error) {
      $p1 = @($a4.page)[0]
      $blocks = @($p1.invoice.blocks)
      Say "DIAG $tag : A4 invoice blocks [$($blocks -join ',')]"
      foreach ($need in @('head','items','totals','policy','barcode','qr','footer')) { Check ($blocks -contains $need) "$tag : the A4 sheet carries the invoice block [$need]" }
      Check ([double]$p1.metrics.ink_bottom_mm -ge 90.0) "$tag : the A4 sheet is used down the page, not a receipt anchored at the top (ink reaches $($p1.metrics.ink_bottom_mm) mm)"
      Check ([math]::Abs([double]$p1.page.doc_height_mm - 297.0) -le 1.0) "$tag : the A4 sheet is laid out 297 mm tall ($($p1.page.doc_height_mm) mm)"
    }
    foreach ($pr in @($j.problems)) { Say "FAIL $tag : $pr"; $script:fails++ }
    Check ([bool]$j.ok) "$tag : the capture itself reported no problems"
  } catch { Say "FAIL $tag : $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
}
