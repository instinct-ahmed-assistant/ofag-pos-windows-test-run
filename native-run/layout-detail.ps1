# l384 layout-detail: the app's own layout sweep at the scaled display, with the detail behind the clipped-cell count written out for the POS lead. No app code is changed; this only runs the app's existing sweep command and reshapes what the app already wrote. Synthetic data only.
function LD_Trunc($t,$n){ $s=[string]$t; $s=($s -replace '[\r\n\t]+',' ').Trim(); if($s.Length -gt $n){ return $s.Substring(0,$n)+'...' } return $s }
function LD_Run(){
  Say 'DIAG layout-detail: starting'
  $sf=$env:POS_UI_STATE; if(-not $sf){ Say 'FAIL layout-detail: no state file'; $script:fails++; return }
  $lf="$sf.layout.json"; $ld="$sf.layout"; Remove-Item $lf -ErrorAction SilentlyContinue
  try{ $hd2=Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL'; New-Item -ItemType Directory -Force -Path $hd2 | Out-Null; $fx=Join-Path $PSScriptRoot 'ocr-fixtures\photo-page2.png'; $pimg=Join-Path $OutDir 'sweep-photo-page2.png'; if(Test-Path $fx){ Copy-Item $fx $pimg -Force; Set-Content -Path (Join-Path $hd2 'sweep-page2-source.txt') -Value $pimg -Encoding UTF8; Say 'DIAG layout-detail: photo page fixture placed for the draft pages' } }catch{ Say "INFO layout-detail: fixture step: $($_.Exception.Message)" }
  $r=StateCmd 'layout' 'sweep'; Say "INFO layout-detail: the app answered [$r]"
  $js=$null; $end=(Get-Date).AddSeconds(900)
  while((Get-Date) -lt $end){ Start-Sleep -Seconds 3; try{ if(Test-Path $lf){ $j=Get-Content $lf -Raw | ConvertFrom-Json; if($j.done -eq $true){ $js=$j; break } } }catch{} }
  if(-not $js){ Say 'FAIL layout-detail: the sweep did not finish in 900 s'; $script:fails++; return }
  $dest=Join-Path $OutDir 'layout-detail'; $worst=Join-Path $dest 'worst-pages'; $allp=Join-Path $dest 'all-pages'
  foreach($d in $dest,$worst,$allp){ New-Item -ItemType Directory -Force -Path $d | Out-Null }
  Copy-Item $lf (Join-Path $dest 'layout-sweep.json') -Force
  if(Test-Path $ld){ Copy-Item -Path "$ld\*.png" -Destination $allp -ErrorAction SilentlyContinue }
  Say "DIAG layout-detail: pages=$($js.pages_checked) pages_with_cut_text=$($js.pages_with_cut_text) scale=$($js.scale_percent); page pictures copied: $(@(Get-ChildItem $allp -Filter *.png -ErrorAction SilentlyContinue).Count)"
  $cells=@(); $rank=@()
  foreach($pg in @($js.pages)){
    $c=@($pg.clipped); $pic=''; try{ $pic=[string]$pg.picture }catch{}; $leaf=''; if($pic){ $leaf=Split-Path $pic -Leaf }
    $rank+=[pscustomobject]@{ page_index=$pg.index; page=$pg.title; clipped_entries=$c.Count; picture=$leaf; scrolling_tables=((@($pg.scrolling)) -join ' ; ') }
    foreach($s in $c){ $parts=([string]$s -split '\|',3); $grid=$parts[0]; $col=$(if($parts.Count -gt 1){ $parts[1] } else { '' }); $txt=$(if($parts.Count -gt 2){ $parts[2] } else { '' })
      $kind='cell text wider than its cell'; if($txt -match '^\[edge\] '){ $kind='cell partly outside the visible area (edge)'; $txt=$txt.Substring(7) } elseif($txt -match '\[need [0-9.]+ px, box'){ $kind='header: longest word wider than its box' }
      $cells+=[pscustomobject]@{ page_index=$pg.index; page=$pg.title; grid=$grid; column=$col; kind=$kind; text=(LD_Trunc $txt 90); row='not recorded by the app'; picture=$leaf } }
  }
  $rank=@($rank | Sort-Object -Property clipped_entries -Descending)
  $rank | Export-Csv -Path (Join-Path $dest 'page-ranking.csv') -NoTypeInformation -Encoding UTF8
  $cells | Export-Csv -Path (Join-Path $dest 'clipped-cells.csv') -NoTypeInformation -Encoding UTF8
  $top=@($rank | Where-Object { $_.clipped_entries -gt 0 } | Select-Object -First 12)
  foreach($t in $top){ if($t.picture){ $src=Join-Path $ld $t.picture; if(Test-Path $src){ Copy-Item $src (Join-Path $worst ('{0:00}-' -f ([array]::IndexOf($top,$t)+1) + $t.picture)) -Force } } }
  $st=@(); try{ $st=@($js.settle) }catch{}; Set-Content -Path (Join-Path $dest 'tablefit-settle.txt') -Value $st -Encoding UTF8
  Say "DIAG layout-detail: clipped cell entries total=$($cells.Count); tablefit settle lines=$($st.Count); worst pages copied=$(@(Get-ChildItem $worst -Filter *.png -ErrorAction SilentlyContinue).Count)"
  foreach($t in ($rank | Select-Object -First 12)){ Say "LAYOUTRANK page $($t.page_index) [$($t.page)] clipped_entries=$($t.clipped_entries) scrolling=[$($t.scrolling_tables)] picture=$($t.picture)" }
  foreach($c0 in ($cells | Select-Object -First 400)){ Say "CLIPPED page $($c0.page_index) [$($c0.page)] grid=$($c0.grid) column=[$($c0.column)] kind=[$($c0.kind)] text=[$($c0.text)]" }
  foreach($l in ($st | Select-Object -First 400)){ Say "TABLEFIT $l" }
  $readme=@('Layout sweep detail for the released l384 bytes, 125% display, public runner, synthetic data only.','','page-ranking.csv    every page, how many clipped entries it has, its picture file and any table that scrolls sideways.','clipped-cells.csv   one line per clipped entry: page, grid, column header, kind of cut, the cell text (cut to 90 characters).','tablefit-settle.txt the app''s own TableFit decision log for the whole sweep, as the app wrote it.','layout-sweep.json   the raw file the app wrote.','worst-pages\         pictures of the pages with the most clipped entries, in rank order.','all-pages\           every page picture the sweep took.','','Limits: the app records the cell text and column, not the row number, and keeps at most 40 distinct entries per page. The count is distinct entries, not every cell. No app code was changed to produce this.')
  Set-Content -Path (Join-Path $dest 'README.txt') -Value $readme -Encoding UTF8
}
function LayoutDetailRun(){
  try{ LD_Run }catch{ Say "FAIL layout-detail: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"; $script:fails++ }
  if((Verdict) -ne 0){ Say "RESULT FAILED layout-detail fails=$($script:fails) notexecuted=$($script:notexec)"; return 1 } else { Say 'RESULT PASSED layout-detail'; return 0 }
}
