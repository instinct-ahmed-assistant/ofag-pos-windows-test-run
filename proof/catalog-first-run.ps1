# l513as (Main, 14:17): the number that says the bundled catalogue landed. On a fresh install - the trial database deleted, nothing imported by the driver - the
# program should come up onto a full catalogue rather than an empty one. This deletes the database, launches, waits for the program's own import line, and then
# reads the count the stock search box returns with an empty query, which is what a person sees when the program opens.
#
# Synthetic TRIAL data only. The catalogue seed is the store's own data, shipped beside the exe.
param(
  [Parameter(Mandatory=$true)][string]$Exe,
  [Parameter(Mandatory=$true)][string]$OutDir
)
$ErrorActionPreference='Continue'
. "$PSScriptRoot/lib.ps1"
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$log = if($env:POS_DRIVER_LOG){ $env:POS_DRIVER_LOG } else { Join-Path $OutDir 'catalog-first-run.log' }
function Say($m){
  $l=('{0:HH:mm:ss} {1}' -f (Get-Date),$m); Add-Content -Path $log -Value $l
  Write-Host $m
}
$AE=[System.Windows.Automation.AutomationElement]; $TS=[System.Windows.Automation.TreeScope]
$fails=0
function Rect($e){ try{ $b=$e.Current.BoundingRectangle; if($b.Width -gt 0){ return @{x=[int]$b.X;y=[int]$b.Y;w=[int]$b.Width;h=[int]$b.Height} } }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }; return $null }
function Shot($name){
  try{
    $r=$null
    if($script:proc -and -not $script:proc.HasExited){ try{ $r=Rect ([System.Windows.Automation.AutomationElement]::FromHandle($script:proc.MainWindowHandle)) }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) } }
    if(-not $r){ $b=[System.Windows.Forms.SystemInformation]::VirtualScreen; $r=@{x=$b.Left;y=$b.Top;w=$b.Width;h=$b.Height} }
    $bmp=New-Object System.Drawing.Bitmap $r.w,$r.h
    $g=[System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($r.x,$r.y,0,0,$bmp.Size)
    $bmp.Save((Join-Path $OutDir ($name+'.png')),[System.Drawing.Imaging.ImageFormat]::Png); Say "SCREENSHOT $name.png"
  }catch{ Say "WARN screenshot $name failed: $($_.Exception.Message)" }
}

# ---- the install is fresh: no trial database at all, so nothing can have imported anything before this run
$db = Lib-TrialDbPath
foreach($f in @($db, ($db + '-wal'), ($db + '-shm'), ($db + '-journal'))){
  if(Test-Path $f){ Remove-Item $f -Force -ErrorAction SilentlyContinue }
}
$deletedAt = (Get-Date).ToUniversalTime()
if(Test-Path $db){ Say "FAIL the trial database could not be removed, so this is not a fresh install: $db"; $fails++ }
else{ Say ("PASS the trial database is gone, so the program starts on nothing: $db (deleted at " + $deletedAt.ToString('o') + ")") }

# ---- what the seed is, as it sits beside this exe
$seed = Join-Path (Split-Path $Exe) 'catalog-seed.db'
if(Test-Path $seed){
  $h=(Get-FileHash $seed -Algorithm SHA256).Hash.ToLower()
  $size=(Get-Item $seed).Length
  $built=(Get-Item $seed).LastWriteTimeUtc.ToString('o')
  Say ("INFO catalogue seed beside the exe: catalog-seed.db, $size bytes, sha256 $h, written $built")
}else{
  Say "FAIL there is no catalog-seed.db beside the exe, so nothing could have been seeded: $seed"
  $fails++
}

# ---- launch and sign in. The catalogue question only appears when the database already holds rows, so on a fresh install it must NOT appear.
$env:POS_UI_STATE=Join-Path $OutDir 'state.json'
Lib-KillLeftovers $Exe $OutDir | Out-Null
$p=Start-Process -FilePath $Exe -PassThru
$script:proc=$p
if((Lib-WaitWindow $p 90) -ne 'window'){ Say 'FAIL the app did not draw a window'; exit 1 }
Start-Sleep 3
Lib-DismissTrialNotice $p $OutDir | Out-Null
$win=[System.Windows.Automation.AutomationElement]::FromHandle($p.MainWindowHandle)
if(Lib-SignedIn $win){ Say 'PASS the app came up already signed in' }
elseif(Lib-SignIn $win $OutDir){ Say 'PASS signed in: the sales screen is ready' }
else{ Say 'FAIL could not reach the sales screen'; Lib-DumpUi $win $OutDir 'the first screen is neither sign-in nor the sales screen'; exit 1 }
$win=[System.Windows.Automation.AutomationElement]::FromHandle($p.MainWindowHandle)

$dlg=$null
try{ $dlg=[System.Windows.Automation.AutomationElement]::RootElement.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,'CatalogKeepMine'))) }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
if($dlg){
  Say 'FAIL the catalogue question appeared on a fresh install, which means the database was not empty and the seed was not the thing that filled it'
  $fails++
  try{ $dlg.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
  Start-Sleep 2
}else{
  Say 'PASS no catalogue question appeared: the database was empty, so anything in it came from the seed'
}

# ---- the line a person reads while it loads, caught if this driver is quick enough to see it
$statusSeen = $null
try{
  $st = Lib-FindId $win 'HeaderStatus'
  if($st){ $statusSeen = $st.Current.Name }
}catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
if($statusSeen){ Say ("INFO the header line right after sign-in reads: " + $statusSeen) }
else{ Say 'INFO the header line was empty right after sign-in, so the loading sentence was not caught in time (it is cleared when the import finishes)' }

# ---- the program's own record of the import
$navLog = Join-Path (Split-Path $db) 'nav.log'
$line = $null
$stale = $null
$end=(Get-Date).AddSeconds(240)
do{
  if(Test-Path $navLog){
    foreach($candidate in @(Get-Content $navLog -Tail 600 | Where-Object { $_ -match 'catalog: ran=' })){
      # a line written before this run deleted the database is not evidence of this install's import. Its own timestamp decides, not its position in the file.
      $stampText = ($candidate -split ' ')[0]
      $stamp = [DateTimeOffset]::MinValue
      if([DateTimeOffset]::TryParse($stampText, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::AssumeUniversal, [ref]$stamp)){
        if($stamp.UtcDateTime -ge $deletedAt){ $line = $candidate.Trim() }
        else{ $stale = $candidate.Trim() }
      }
      else{ Say ("WARN an import line carries no readable timestamp, so it is not evidence: " + $candidate.Trim()) }
    }
  }
  if($line){ break }
  Start-Sleep -Seconds 2
}while((Get-Date) -lt $end)
# whether the program entered the import at all is a different fact from whether it reported a result, and the two failures read differently
$entered = $null
if(Test-Path $navLog){
  foreach($candidate in @(Get-Content $navLog -Tail 600 | Where-Object { $_ -match 'catalog: entered #' })){
    $stampText = ($candidate -split ' ')[0]
    $stamp = [DateTimeOffset]::MinValue
    if([DateTimeOffset]::TryParse($stampText, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::AssumeUniversal, [ref]$stamp)){
      if($stamp.UtcDateTime -ge $deletedAt){ $entered = $candidate.Trim() }
    }
  }
}
if($entered){ Say ("INFO the program entered the import after this fresh start: " + $entered) }
else{ Say 'FAIL the program never entered the import after this fresh start: nothing called it on a database that had just been created' ; $fails++ }
if($line){
  Say ("INFO the program's own import line, written after this run deleted the database: " + $line)
  # the line has to add up on its own before it is believed: rows in must equal products out plus extra packs
  $m = [regex]::Match($line, 'rows=(\d+) items=(\d+) packs=(\d+)')
  if($m.Success){
    $rows = [int]$m.Groups[1].Value; $items = [int]$m.Groups[2].Value; $packs = [int]$m.Groups[3].Value
    $script:importRows = $rows
    Say ("INFO the import line says rows=$rows items=$items packs=$packs")
    if($rows -ne ($items + $packs)){ Say ("FAIL the import line does not add up: rows=$rows but items=$items plus packs=$packs is " + ($items + $packs)); $fails++ }
    else{ Say 'PASS the import line adds up: rows in equals products out plus the extra packs' }
  }else{
    Say ("FAIL the import line does not carry rows, items and packs in that order: " + $line)
    $fails++
  }
}
elseif($stale){ Say ("FAIL every import line in " + $navLog + " is older than this run's fresh start, so the line is stale and the import did not run on this database. The newest is: " + $stale); $fails++ }
else{ Say ("FAIL the program wrote no import line at all to " + $navLog + " within 240 seconds"); $fails++ }

# ---- what the search box returns with nothing typed in it: the grid's own row count, not the rows that happen to be drawn
$search = Lib-FindId $win 'StockSearch'
$grid = Lib-FindId $win 'StockGrid'
if(-not $grid){ Lib-DumpUi $win $OutDir 'the stock grid is not on the sales screen (StockGrid)'; Say 'FAIL no stock grid on screen'; $fails++ }
else{
  if($search){ try{ $search.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('') }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }; Start-Sleep 2 }
  # the import runs on a background thread and the screen is usable while it works, so the grid is given time to fill before it is read
  $rows = -1
  $gridEnd = (Get-Date).AddSeconds(90)
  do{
    try{ $rows = $grid.GetCurrentPattern([System.Windows.Automation.GridPattern]::Pattern).Current.RowCount }catch{ $rows = -1 }
    if($rows -gt 0){ break }
    Start-Sleep -Seconds 3
  }while((Get-Date) -lt $gridEnd)
  if($rows -ge 0){
    Say ("INFO the stock search box with nothing typed in it lists $rows row(s), read from the grid's own row count")
    if($rows -le 0){ Say 'FAIL the search box finds nothing on a fresh install, so the catalogue did not land'; $fails++ }
    elseif($null -ne $script:importRows -and $rows -ne $script:importRows){ Say ("FAIL the sales grid lists $rows row(s) and the import reported " + $script:importRows + " row(s) in the seed; the screen and the record disagree"); $fails++ }
    elseif($null -ne $script:importRows){ Say ("PASS the sales grid lists $rows row(s), the same number the import reported from the seed") }
  }else{
    $items = @($grid.FindAll($TS::Children,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem))))
    Say ("WARN the grid did not report a row count; the rows drawn on screen are " + $items.Count + ", which is what is visible and not the total")
  }
}
# the sales screen is photographed before the driver leaves it, so each state has its own picture rather than two of the same one
Shot 'catalog-sales-grid'

# ---- the screen his request is about: the products list, which lists the catalogue whether or not anything is stocked
# l513ax (Main, 15:18): the rail's own buttons are drawn on screen but are not in the accessibility tree at all - the dump of a signed-in window lists 225
# controls and not one NavPage_ id - so this reaches the page by its TabItem, which is a real control with a real id. The rail gap is recorded separately.
$page = Lib-FindId $win 'NavPage_InventoryTab'
$route = 'the rail button'
if(-not $page){ $page = Lib-FindId $win 'InventoryTab'; $route = 'the page tab' }
if($page){
  Say ("INFO reaching the items page by " + $route)
  try{ $page.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ try{ $page.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) } }
  Start-Sleep 3
  $pgrid = Lib-FindId $win 'ProductGrid'
  if($pgrid){
    $prows = -1
    $pend = (Get-Date).AddSeconds(60)
    do{
      try{ $prows = $pgrid.GetCurrentPattern([System.Windows.Automation.GridPattern]::Pattern).Current.RowCount }catch{ $prows = -1 }
      if($prows -gt 0){ break }
      Start-Sleep -Seconds 2
    }while((Get-Date) -lt $pend)
    if($prows -ge 0){
      Say ("INFO the products list on the items page lists $prows row(s) on a fresh install")
      if($prows -le 0){ Say 'FAIL the products list is empty on a fresh install, so the catalogue did not arrive on the screen his request is about'; $fails++ }
    }else{
      Say 'WARN the products list did not report a row count'
    }
  }else{
    Lib-DumpUi $win $OutDir 'the items page carries no ProductGrid'
    Say 'FAIL no products list on the items page'
    $fails++
  }
  Shot 'catalog-items-page'
}else{
  Lib-DumpUi $win $OutDir 'the items page is not on the rail (NavPage_InventoryTab)'
  $seen = @()
  try{
    foreach($e in @($win.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){
      try{ $id=$e.Current.AutomationId; if($id -like 'NavPage_*'){ $seen += $id } }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
    }
  }catch{ $null = Lib-Note ("WARN swallowed: " + $_.Exception.Message) }
  Say ("FAIL the items page is not on the rail (NavPage_InventoryTab). The rail ids that are there: " + (($seen | Sort-Object -Unique) -join ', '))
  $fails++
}

Shot 'catalog-items-page-confirmed'
Lib-StopTill $p $OutDir | Out-Null
Say "RESULT catalog-first-run fails=$fails"
exit $fails
