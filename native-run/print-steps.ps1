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
        Check ([math]::Abs([double]$m.width_mm - $mm) -le 1.0) "$tag : $mm mm paper measures $($m.width_mm) mm across its own pixels"
        Check (-not [bool]$m.clipped) "$tag : $mm mm page $idx has nothing cut at either edge (left $($m.left_margin_mm) mm, right $($m.right_margin_mm) mm)"
        Check ([int]$m.lines -ge 5) "$tag : $mm mm page $idx carries $($m.lines) lines of ink, not a stub"
        $s = $pg.store_name
        Check ([bool]$s.found) "$tag : $mm mm the store name [$($s.text)] is on the paper at $($s.x_mm) mm (closest ink differs by $([math]::Round([double]$s.mismatch * 100))%)"
        Check ([bool]$s.joined) "$tag : $mm mm the store name is joined Arabic on the paper ($($s.bodies) letter bodies for $($s.letters) letters, $($s.dots) dots, limit $($s.body_limit))"
        Check ([bool]$pg.date.found) "$tag : $mm mm the date and time [$($pg.date.text)] is on the paper at $($pg.date.x_mm) mm"
        Check ([bool]$pg.return_line.found) "$tag : $mm mm the return line starts on the paper with [$($pg.return_line.first_word)] at $($pg.return_line.x_mm) mm"
        Check ([bool]$pg.return_line.day_found) "$tag : $mm mm the return line's 14 days are on the paper"
        $d = $pg.direction
        Check ([bool]$d.ok) "$tag : $mm mm total line runs right to left on the paper (label at $($d.label_x) px, number at $($d.digits_x) px)"
        foreach ($n in @($pg.numbers)) {
          Check ([bool]$n.found) "$tag : $mm mm $($n.what) [$($n.text)] is on the paper at $($n.x_mm) mm from the left edge"
          Check ([string]$n.match -eq 'yes') "$tag : $mm mm $($n.what) on the paper agrees with the sale ($($n.text) vs $($n.sale))"
        }
      }
    }
    foreach ($pr in @($j.problems)) { Say "FAIL $tag : $pr"; $script:fails++ }
    Check ([bool]$j.ok) "$tag : the capture itself reported no problems"
  } catch { Say "FAIL $tag : $($_.Exception.Message) (script line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
}
