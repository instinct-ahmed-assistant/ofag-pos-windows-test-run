# l513q (Main, 09:36): the expiry screen, proved rather than described, and launched through the shared helper so this driver carries no launch logic of
# its own. The near-expiry list must appear when the horizon reaches the seeded batches and must be empty when it does not, so the number in the box is
# shown to be used rather than decorative. Both states are possible, so both are asserted.
#
# Synthetic TRIAL data only.
param(
  [Parameter(Mandatory=$true)][string]$Exe,
  [Parameter(Mandatory=$true)][string]$OutDir
)
$ErrorActionPreference='Continue'
. "$PSScriptRoot/lib.ps1"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
function Say($m){
  # l513am (Main, 13:31): a logging helper that writes into the pipeline makes every function that logs and returns a value return its log lines as well.
  Lib-Say $OutDir $m | Out-Null
  Write-Host $m
}

$fails=0
$till = Lib-StartTill $Exe $OutDir
if(-not $till){ Say 'RESULT expiry fails=1'; exit 1 }
$p = $till.Proc
$win = $till.Win
$root = $till.Root

$page = Lib-FindId $win 'NavPage_ExpiryTab'
if(-not $page){ Lib-DumpUi $win $OutDir 'the expiry page is not on the rail (NavPage_ExpiryTab)'; Say 'FAIL no expiry page on the rail'; Say 'RESULT expiry fails=1'; exit 1 }
try{ $page.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }
catch{ try{ $page.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "WARN could not open the expiry page: $($_.Exception.Message)" } }
Start-Sleep 3

function SetDays($days){
  $box = Lib-FindId $win 'ExpiryDays'
  if(-not $box){ Lib-DumpUi $win $OutDir 'the expiry screen carries no day box (ExpiryDays)'; return $false }
  if(-not (Lib-SetField $OutDir $box 'the days box' $days)){ return $false }
  $save = Lib-FindId $win 'ExpirySaveButton'
  if(-not $save){ Lib-DumpUi $win $OutDir 'the expiry screen carries no save button (ExpirySaveButton)'; return $false }
  try{ $save.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "WARN could not press save: $($_.Exception.Message)"; return $false }
  Start-Sleep 3
  return $true
}
function RowCount(){
  $grid = Lib-FindId $win 'ExpiryGrid'
  if(-not $grid){ return -1 }
  try{ return @($grid.FindAll($TS::Children,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem)))).Count }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message); return -1 }
}
function GridText(){
  $grid = Lib-FindId $win 'ExpiryGrid'
  if(-not $grid){ return '' }
  $all=@($grid.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))
  return (($all | ForEach-Object { try{ $_.Current.Name }catch{ '' } }) -join ' | ')
}

if(-not (SetDays '500')){ Say 'RESULT expiry fails=1'; exit 1 }
$n = RowCount
$t = GridText
Lib-Shot $p $OutDir 'expiry-01-near-expiry'
Say "INFO rows at 500 days: $n"
if($n -le 0){ Say 'FAIL the near-expiry list is empty at 500 days, when the seeded batches expire inside it'; $fails++ }
elseif($t -match '2027'){ Say 'PASS the near-expiry list carries the seeded expiry date' }
else{ Say "FAIL the near-expiry rows carry no 2027 expiry: $t"; $fails++ }

if(-not (SetDays '1')){ Say 'RESULT expiry fails=1'; exit 1 }
$n2 = RowCount
Lib-Shot $p $OutDir 'expiry-02-one-day'
Say "INFO rows at 1 day: $n2"
if($n2 -gt 0){ Say 'FAIL the list still shows rows at a one-day horizon, so the number in the box is not being used'; $fails++ }
else{ Say 'PASS the list is empty at a one-day horizon' }

# l513t (Main, 10:20): the driver leaves nothing behind, and says so in its own log, so the next run inherits nothing.
if(-not (Lib-StopTill $p $OutDir)){ Say 'FAIL the trial database was still held after this driver finished'; $fails++ }
Say "RESULT expiry fails=$fails"
exit $fails
