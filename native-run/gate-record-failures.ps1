# l504j (Main, 12 December): a gate of its own, not a change to any existing check.
#
# The app names a table or a page in the record's `record_failures` list when a rule it implements fails: a panel edge that
# cannot be reached, a panel whose content overflows after containment, a label with no value, a child drawn across the edge
# of a clip that cannot scroll. Until now that list was printed on layout-detail.ps1's SERIALIZER line and nothing failed on
# it, so a sweep could report green over a page it had just named. Main's ruling: a named failure that does not turn the run
# red is how both wasted runs looked green.
#
# This gate fails closed. It fails when the list has entries, and it also fails when it cannot read the list at all: no file,
# no parse, no property. An unreadable gate is never a pass.
#
# Usage:
#   ./native-run/gate-record-failures.ps1                     # reads $env:POS_UI_STATE + '.layout.json'
#   ./native-run/gate-record-failures.ps1 -Record <path>      # reads one named record
#   ./native-run/gate-record-failures.ps1 -SelfTest           # proves the gate both ways on synthetic records, then exits
param(
  [string]$Record = $(if($env:POS_UI_STATE){ "$env:POS_UI_STATE.layout.json" } else { '' }),
  [switch]$SelfTest
)
$ErrorActionPreference = 'Stop'

function Say([string]$m){ Write-Output $m }

function Get-RecordFailures([string]$path){
  if([string]::IsNullOrWhiteSpace($path)){ return @{ ok=$false; names=@(); why='no record path was given and POS_UI_STATE is not set, so this gate has nothing to read' } }
  if(-not (Test-Path -LiteralPath $path)){ return @{ ok=$false; names=@(); why="no record at $path, so this gate cannot say the sweep was clean" } }
  $js = $null
  try { $js = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json } catch { return @{ ok=$false; names=@(); why="the record at $path did not parse: $($_.Exception.Message)" } }
  if($null -eq $js){ return @{ ok=$false; names=@(); why="the record at $path parsed to nothing" } }
  if(-not $js.PSObject.Properties['record_failures']){ return @{ ok=$false; names=@(); why="the record at $path carries no record_failures field, and a missing list is not an empty one" } }
  $names = @()
  foreach($n in @($js.record_failures)){ $s = [string]$n; if($s.Trim().Length -gt 0){ $names += $s } }
  return @{ ok=$true; names=$names; why='' }
}

function Invoke-Gate([string]$path, [switch]$quiet){
  if(-not $quiet){ Write-Host "RECORDPATH gate-record-failures resolved=[$path] source=$(if($env:POS_UI_STATE){'POS_UI_STATE'}else{'none, no POS_UI_STATE in this process'})" }
  $r = Get-RecordFailures $path
  if(-not $r.ok){
    if(-not $quiet){ Write-Host "FAIL gate-record-failures: $($r.why)"; Write-Host "RESULT gate-record-failures fails=1 notexecuted=0" }
    return 1
  }
  if($r.names.Count -gt 0){
    if(-not $quiet){
      foreach($n in $r.names){ Write-Host "FAIL gate-record-failures: named in the record's record_failures: $n" }
      Write-Host "RESULT gate-record-failures fails=$($r.names.Count) notexecuted=0"
    }
    return 1
  }
  if(-not $quiet){ Write-Host "PASS gate-record-failures: record_failures is empty on this record"; Write-Host "RESULT gate-record-failures fails=0 notexecuted=0" }
  return 0
}

function Invoke-SelfTest {
  # Both ways on records written here, including the two ways the gate must refuse to pass: a list it cannot read and a
  # record that is not there. A gate that only ever proves its pass is the thing Main ruled out.
  $dir = Join-Path ([System.IO.Path]::GetTempPath()) ("gate-record-failures-" + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  $cases = @()
  $p1 = Join-Path $dir 'named.json'; Set-Content -LiteralPath $p1 -Value '{"done":true,"pass":1,"record_failures":["SalesGrid","page 02 [stock]: panel"]}' -Encoding utf8; $cases += @{ path=$p1; want=1; what='a record naming two failures' }
  $p2 = Join-Path $dir 'clean.json'; Set-Content -LiteralPath $p2 -Value '{"done":true,"pass":1,"record_failures":[]}' -Encoding utf8; $cases += @{ path=$p2; want=0; what='a record with an empty list' }
  $p3 = Join-Path $dir 'noprop.json'; Set-Content -LiteralPath $p3 -Value '{"done":true,"pass":1}' -Encoding utf8; $cases += @{ path=$p3; want=1; what='a record with no record_failures field' }
  $p4 = Join-Path $dir 'broken.json'; Set-Content -LiteralPath $p4 -Value '{"done":true,' -Encoding utf8; $cases += @{ path=$p4; want=1; what='a record that does not parse' }
  $cases += @{ path=(Join-Path $dir 'absent.json'); want=1; what='a record that is not there' }
  $cases += @{ path=''; want=1; what='no path at all' }
  $bad = 0
  foreach($c in $cases){
    $got = Invoke-Gate $c.path -quiet
    # Write-Host, not Say: this function returns a count, and a line written to the output stream is captured into that
    # return value by the caller ($st = Invoke-SelfTest). On 12 December that made $st an array of strings and the
    # caller's $st -gt 0 true on every run, so the gate was red on every run and never judged a record.
    if($got -eq $c.want){ Write-Host "SELFTEST gate-record-failures ok: $($c.what) -> exit $got as expected" }
    else { Write-Host "FAIL gate-record-failures selftest: $($c.what) -> exit $got, expected $($c.want)"; $bad++ }
  }
  Remove-Item -Recurse -Force $dir -ErrorAction SilentlyContinue
  if($bad -gt 0){ Write-Host "RESULT gate-record-failures selftest fails=$bad notexecuted=0" }
  else { Write-Host "SELFTEST gate-record-failures: all $($cases.Count) cases read as expected" }
  return $bad
}

# The both-ways proof runs on every invocation, so a run's log always shows this gate reading a named record, an empty one,
# an unreadable one and an absent one as it should. A gate whose proof lives only in a mode nobody runs is not proved.
$st = Invoke-SelfTest
# The count is read from the last element on purpose. If a line ever reaches the output stream again, $st becomes an array
# and a bare $st -gt 0 is true for any non-empty string, which is how this gate went red on every run on 12 December.
$stArr = @($st); $stCount = [int]$stArr[$stArr.Count - 1]
if($SelfTest){ if($stCount -gt 0){ exit 1 }; exit 0 }
if($stCount -gt 0){ Say "FAIL gate-record-failures: its own both-ways selftest did not read as expected, so nothing this gate says below can be trusted"; Say "RESULT gate-record-failures fails=1 notexecuted=0"; exit 1 }


# The judgement lines go to the host and the count comes back as one int. On 12 December the Say lines were captured
# into $rc and "exit $rc" took an array, so the step exited 0 on a record that named four tables: a check that reported
# success while saying nothing, which is the failure this whole night is about.
$rc = Invoke-Gate $Record
$rcArr = @($rc); $rcCode = [int]$rcArr[$rcArr.Count - 1]
exit $rcCode
