# l510zk (Main, 6:45 AM, 17 December): the station screen is the one a cashier on a second till types a host, a port and a code into. A link layer that works
# under a screen nobody has driven is a feature that exists in the tests and not in the shop, so this run drives the real screen: the owner turns hosting on in the
# operations window, two station windows are launched the way the shortcut launches them (--station), each connects through the screen, signs in and takes a sale,
# and the host's own figures have to agree with both - two sales, the stock down by two, each station seeing the other's sale in the stock it reads.
#
# It also drives the two failures a person will actually hit - a code that is wrong and a host that is not there - and prints, word for word, what the screen says.
# A cashier reading a stack trace or an English sentence is the thing this run exists to catch.
#
# Synthetic TRIAL data only. The three hooks used here (session, seedbiz, ops) are absent from the shipped build and are proved absent separately.

param(
  [Parameter(Mandatory=$true)][string]$Exe,
  [Parameter(Mandatory=$true)][string]$OutDir
)

$ErrorActionPreference='Continue'
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$log=Join-Path $OutDir 'station-screen.log'
function Say($m){ $l=('{0:HH:mm:ss} {1}' -f (Get-Date),$m); Add-Content -Path $log -Value $l; Write-Output $l }
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes,System.Windows.Forms,System.Drawing
$AE=[System.Windows.Automation.AutomationElement]; $TS=[System.Windows.Automation.TreeScope]
$script:fails=0
function Fail($m){ Say "FAIL $m"; $script:fails++ }
function Shot($name){ try{ $b=[System.Windows.Forms.SystemInformation]::VirtualScreen; $bmp=New-Object System.Drawing.Bitmap $b.Width,$b.Height; $g=[System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($b.Left,$b.Top,0,0,$bmp.Size); $bmp.Save((Join-Path $OutDir ($name+'.png')),[System.Drawing.Imaging.ImageFormat]::Png); Say "SCREENSHOT $name.png" }catch{ Say "WARN screenshot $name failed: $($_.Exception.Message)" } }

function WinOf($procId,$secs){
  $c=New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$procId)
  $end=(Get-Date).AddSeconds($secs)
  do{ try{ $w=$AE::RootElement.FindFirst($TS::Children,$c); if($w){ return $w } }catch{}; Start-Sleep -Milliseconds 400 }while((Get-Date) -lt $end)
  return $null
}
function ById($root,$id,$secs){
  $c=New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,$id)
  $end=(Get-Date).AddSeconds($secs)
  do{ try{ $e=$root.FindFirst($TS::Descendants,$c); if($e){ return $e } }catch{}; Start-Sleep -Milliseconds 250 }while((Get-Date) -lt $end)
  return $null
}
function SetVal($el,$v){
  if($null -eq $el){ return $false }
  try{ $el.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($v); return $true }catch{ Say "WARN could not set a field: $($_.Exception.Message)"; return $false }
}
function Click($el){
  if($null -eq $el){ return $false }
  try{ $el.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); return $true }catch{ Say "WARN could not press a button: $($_.Exception.Message)"; return $false }
}
function Txt($el){
  if($null -eq $el){ return '' }
  try{ return [string]$el.Current.Name }catch{}
  try{ return [string]$el.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{}
  return ''
}
function Fore($win){ try{ [void][System.Windows.Automation.AutomationElement]::FromHandle([IntPtr]$win.Current.NativeWindowHandle) }catch{}; try{ $win.SetFocus() }catch{}; Start-Sleep -Milliseconds 300 }
function Ask($stateFile,$verb,$arg,$secs){
  try{
    Remove-Item "$stateFile.cmdresult" -ErrorAction SilentlyContinue
    Set-Content -Path "$stateFile.cmd" -Value "${verb}:${arg}" -Encoding UTF8
    $end=(Get-Date).AddSeconds($secs)
    do{ Start-Sleep -Milliseconds 300; if(Test-Path "$stateFile.cmdresult"){ return (Get-Content "$stateFile.cmdresult" -Raw).Trim() } }while((Get-Date) -lt $end)
    return ''
  }catch{ Say "WARN asking ${verb} failed: $($_.Exception.Message)"; return '' }
}
function Figs($s){ $h=@{}; foreach($kv in (([string]$s) -replace '^figures=','') -split ';'){ $p=$kv -split '=',2; if($p.Count -eq 2){ $h[$p[0]]=$p[1] } }; return $h }
function Arabic($s){ return ($s -match '[\u0600-\u06FF]') }
function Generic($s){ return ($s -like '*حدث خطأ غير متوقع*') }

# ---------------------------------------------------------------- the host till
$hostData=Join-Path $OutDir 'hostData'
$hostState=Join-Path $OutDir 'host.json'
New-Item -ItemType Directory -Force -Path $hostData | Out-Null
$env:OFAG_TRIAL_BASE=$hostData
$env:POS_UI_STATE=$hostState
$hp=Start-Process -FilePath $Exe -PassThru
$hw=WinOf $hp.Id 90
Say "CHECK the host till started: $(if($hw){'window'}else{'timeout'})"
if(-not $hw){ Fail 'the host till did not start, so nothing below could be driven'; 'VERDICT FAILED' | Set-Content (Join-Path $OutDir 'VERDICT.txt'); exit 1 }
$so=Ask $hostState 'session' 'owner:PwStation123456' 40
Say "INFO host sign-in: [$so]"
$sb=Ask $hostState 'seedbiz' '' 60
Say "INFO host seed (synthetic stock to sell): [$sb]"
if($sb -notlike 'seedbiz=ok*'){ Fail "the synthetic stock was not seeded: [$sb]" }
# l510zk: every number below is compared with the same number taken before any station touched the till. The field called sales in this answer counts the rows
# of two exports together (sales and shifts), so an absolute count of it proves nothing; the money and the stock at cost do.
$base=Figs (Ask $hostState 'figures' '' 40)
Say "INFO host figures before any sale: stock=$($base['stock']) cash=$($base['cash']) salestotal=$($base['salestotal'])"
if(-not $base['stock']){ Fail 'the host did not answer its own figures before the sale, so nothing below can be compared' }

# the operations window, the cashier-stations tab, and the button a person presses to turn hosting on
$op=Ask $hostState 'ops' 'open' 40
Say "INFO operations window: [$op]"
$ow=$null
$end=(Get-Date).AddSeconds(20)
do{ foreach($w in @($AE::RootElement.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$hp.Id))))){ try{ if(([string]$w.Current.Name) -like '*العمليات*' -and ([string]$w.Current.ClassName) -like '*Window*'){ $ow=$w; break } }catch{} }; if($ow){ break }; Start-Sleep -Milliseconds 400 }while((Get-Date) -lt $end)
if(-not $ow){ Fail 'the operations window did not open, so the host could not be put on the network from its own screen' }
$code=''
if($ow){
  $tab=$null
  foreach($ti in @($ow.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::TabItem))))){ try{ if(([string]$ti.Current.Name) -eq 'محطات الكاشير'){ $tab=$ti; break } }catch{} }
  if(-not $tab){ Fail 'the cashier-stations tab was not found in the operations window' }
  else{
    try{ $tab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); Start-Sleep -Milliseconds 900; Say 'CHECK the cashier-stations tab was selected' }catch{ Fail "the cashier-stations tab could not be selected: $($_.Exception.Message)" }
    $en=ById $ow 'OpsNetEnable' 15
    if(-not $en){ Fail 'the button that turns hosting on was not found' }
    else{
      [void](Click $en); Start-Sleep -Milliseconds 1500
      # l510zk: the code box is read by what it holds, not by its name. The first version asked for the name and got the label beside it, so every
      # connect below used an empty code and the run proved nothing about connecting.
      $code=''
      $end2=(Get-Date).AddSeconds(10)
      $edits=0
      do{
        $all=@()
        try{ $all=@($ow.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition)) }catch{}
        foreach($ed in $all){
          try{
            if($ed.Current.ControlType -eq [System.Windows.Automation.ControlType]::Edit){ $edits++ }
            $v=''
            try{ $v=[string]$ed.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value }catch{ continue }
            if($v -like 'OFAGN1.*'){ $code=$v.Trim(); break }
          }catch{}
        }
        if($code -ne ''){ break }
        Start-Sleep -Milliseconds 500
      }while((Get-Date) -lt $end2)
      Say "INFO code scan: $edits edit controls seen in the operations window, code found=$($code -ne '')"
      if($code -eq ''){ try{ $edNames=@(); foreach($ed in @($ow.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){ try{ $vv=[string]$ed.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value; if($vv -ne ''){ $edNames+=($ed.Current.ControlType.ProgrammaticName+'='+$vv.Substring(0,[Math]::Min(18,$vv.Length))) } }catch{} }; Say "INFO every field value on the ops window: [$($edNames -join ' | ')]" }catch{} }
      $state=Txt (ById $ow 'OpsNetState' 10)
      Say "INFO host says: [$state]"
      $shown=$code
      if($code.Length -gt 14){ $shown=$code.Substring(0,14)+'... ('+$code.Length+' characters)' }
      Say "INFO station code on the host screen: [$shown]"
      if($code -notlike 'OFAGN1.*'){ Fail "the host screen did not show a station code: [$code]" } else { Say 'PASS the host screen shows a station code once hosting is turned on' }
      if($state -notlike '*يعمل*'){ Fail "the host screen does not say hosting is running: [$state]" } else { Say 'PASS the host screen says hosting is running' }
    }
  }
  Shot 'station-01-host-net'
}

# ---------------------------------------------------------------- a station window
function OpenStation($tag,$stateFile){
  $env:POS_UI_STATE=$stateFile
  $p=Start-Process -FilePath $Exe -ArgumentList '--station' -PassThru
  $w=WinOf $p.Id 90
  Say "CHECK $tag station window started: $(if($w){'window'}else{'timeout'})"
  if(-not $w){ Fail "$tag station window did not start" }
  return @{proc=$p; win=$w}
}
function Status($w){ return Txt (ById $w 'StationStatus' 5) }
function Grid($w){
  $g=ById $w 'StationGrid' 5
  if(-not $g){ return '' }
  try{ $rows=@($g.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem)))) }catch{ return '' }
  if($rows.Count -eq 0){ return '' }
  try{ return ((@($rows[0].FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition)) | ForEach-Object { [string]$_.Current.Name } | Where-Object { $_ -ne '' }) -join ' | ') }catch{ return '' }
}

$wrongCode='OFAGN1.'+([Convert]::ToBase64String((1..32 | ForEach-Object { Get-Random -Maximum 256 } | ForEach-Object { [byte]$_ })).TrimEnd('=').Replace('+','-').Replace('/','_'))

$s1=OpenStation 'first' (Join-Path $OutDir 'st1.json')
if(-not $s1.win){ 'VERDICT FAILED' | Set-Content (Join-Path $OutDir 'VERDICT.txt'); exit 1 }
$w1=$s1.win
[void](SetVal (ById $w1 'StationHost' 10) '127.0.0.1')

# failure one: nothing is listening
[void](SetVal (ById $w1 'StationPort' 10) '47629')
[void](SetVal (ById $w1 'StationCode' 10) $wrongCode)
[void](Click (ById $w1 'StationConnect' 10)); Start-Sleep -Milliseconds 2500
$noHost=Status $w1
Say "WORDS nothing answers: [$noHost]"
Shot 'station-02-nothing-answers'
if(-not (Arabic $noHost)){ Fail "the sentence a cashier reads when nothing answers is not Arabic: [$noHost]" }
elseif(Generic $noHost){ Fail "the sentence a cashier reads when nothing answers is the generic unexpected-error line, which tells them nothing they can act on: [$noHost]" }
else{ Say 'PASS the sentence a cashier reads when nothing answers is Arabic and specific' }

# failure two: something answers, the code is wrong
[void](SetVal (ById $w1 'StationPort' 10) '47621')
[void](Click (ById $w1 'StationConnect' 10)); Start-Sleep -Milliseconds 3000
$badCode=Status $w1
Say "WORDS wrong code: [$badCode]"
Shot 'station-03-wrong-code'
if(-not (Arabic $badCode)){ Fail "the sentence a cashier reads when the code is wrong is not Arabic: [$badCode]" }
elseif(Generic $badCode){ Fail "the sentence a cashier reads when the code is wrong is the generic unexpected-error line, which tells them nothing they can act on: [$badCode]" }
else{ Say 'PASS the sentence a cashier reads when the code is wrong is Arabic and specific' }

# the real thing: the right code, typed on the screen
[void](SetVal (ById $w1 'StationCode' 10) $code)
[void](Click (ById $w1 'StationConnect' 10)); Start-Sleep -Milliseconds 3000
$connected=Status $w1
Say "INFO connected: [$connected]"
if($connected -notlike '*تم الاتصال*'){ Fail "the station did not report a connection through the screen: [$connected]" } else { Say 'PASS the station window connects to the host with the code the host screen showed' }

# sign in through the station screen
[void](SetVal (ById $w1 'StationUser' 10) 'owner')
Fore $w1
$pw1=ById $w1 'StationPassword' 10
if($pw1){ try{ $pw1.SetFocus(); Start-Sleep -Milliseconds 400; [System.Windows.Forms.SendKeys]::SendWait('PwStation123456') }catch{ Fail "the password field could not be typed into: $($_.Exception.Message)" } } else { Fail 'the station password field was not found' }
[void](Click (ById $w1 'StationLoginButton' 10)); Start-Sleep -Milliseconds 2500
$signed=Status $w1
Say "INFO signed in: [$signed]"
if($signed -notlike '*تم الدخول*'){ Fail "the station did not sign in through the screen: [$signed]" } else { Say 'PASS the station signs a cashier in through the screen' }
Shot 'station-04-connected'

[void](Click (ById $w1 'StationShiftButton' 10)); Start-Sleep -Milliseconds 1500
Say "INFO shift: [$(Status $w1)]"

function SellOnStation($w,$tag){
  [void](SetVal (ById $w 'StationSearch' 10) '6221000344001')
  [void](Click (ById $w 'StationSearchButton' 10)); Start-Sleep -Milliseconds 2000
  $row=Grid $w
  Say "INFO $tag search row: [$row]"
  # l510zk: the add button needs a chosen row, exactly as a cashier would click one. Pressing it with nothing chosen is refused with "Choose a product first.",
  # which is what the first runs of this proof did: the sale never existed and every number after it was the cascade.
  $picked=$false
  $g=ById $w 'StationGrid' 5
  if($g){
    $items=@($g.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem))))
    Say "INFO $tag rows in the grid: $($items.Count)"
    if($items.Count -gt 0){ try{ $items[0].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); $picked=$true; Start-Sleep -Milliseconds 500 }catch{ Say "WARN $tag could not select the first row: $($_.Exception.Message)" } }
  }
  if(-not $picked){ Say "FAIL $tag no row could be chosen, so nothing can be added to the cart" }
  [void](SetVal (ById $w 'StationUnits' 10) '1')
  [void](Click (ById $w 'StationAddButton' 10)); Start-Sleep -Milliseconds 1200
  $afterAdd=Status $w
  Say "INFO $tag after add: [$afterAdd]"
  $cart=Txt (ById $w 'StationCart' 5)
  Say "INFO $tag cart: [$cart]"
  [void](Click (ById $w 'StationSellButton' 10)); Start-Sleep -Milliseconds 2500
  $rc=Txt (ById $w 'StationReceipt' 5)
  Say "INFO $tag receipt: [$rc]"
  Say "INFO $tag after sell: [$(Status $w)]"
  return @{row=$row; receipt=$rc; status=(Status $w)}
}

$sale1=SellOnStation $w1 'first'
if($sale1.receipt -eq ''){ Fail 'the first station did not draw a receipt for its sale' } else { Say 'PASS the first station took a sale through its own screen and drew a receipt' }
Shot 'station-05-sold'

$f1=Figs (Ask $hostState 'figures' '' 40)
Say "INFO host figures after the first station sold: stock=$($f1['stock']) cash=$($f1['cash']) salestotal=$($f1['salestotal'])"
$taken1=[long]$f1['salestotal']-[long]$base['salestotal']
$cost1=[long]$f1['stock']-[long]$base['stock']
if($taken1 -eq 10000){ Say 'PASS the host took 100.00 once for the one station sale, not 200.00' } else { Fail "the money the host took does not match one sale of 100.00: took $($taken1)" }
if($cost1 -eq -2000){ Say 'PASS the stock at cost fell by exactly one unit, so the sale was written once' } else { Fail "the stock at cost moved by $($cost1) for one unit sold" }

# ---------------------------------------------------------------- the second station
$s2=OpenStation 'second' (Join-Path $OutDir 'st2.json')
if(-not $s2.win){ Fail 'the second station window did not start' } else {
  $w2=$s2.win
  [void](SetVal (ById $w2 'StationHost' 10) '127.0.0.1')
  [void](SetVal (ById $w2 'StationPort' 10) '47621')
  [void](SetVal (ById $w2 'StationCode' 10) $code)
  [void](Click (ById $w2 'StationConnect' 10)); Start-Sleep -Milliseconds 3000
  Say "INFO second station connected: [$(Status $w2)]"
  [void](SetVal (ById $w2 'StationUser' 10) 'owner')
  Fore $w2
  $pw2=ById $w2 'StationPassword' 10
  if($pw2){ try{ $pw2.SetFocus(); Start-Sleep -Milliseconds 400; [System.Windows.Forms.SendKeys]::SendWait('PwStation123456') }catch{ Fail 'the password field on the second station could not be typed into' } } else { Fail 'the second station password field was not found' }
  [void](Click (ById $w2 'StationLoginButton' 10)); Start-Sleep -Milliseconds 2500
  Say "INFO second station signed in: [$(Status $w2)]"
  [void](Click (ById $w2 'StationShiftButton' 10)); Start-Sleep -Milliseconds 1500
  # the first station sale has to be visible here, in the stock this screen reads
  [void](SetVal (ById $w2 'StationSearch' 10) '6221000344001')
  [void](Click (ById $w2 'StationSearchButton' 10)); Start-Sleep -Milliseconds 2000
  $seen=Grid $w2
  Say "INFO second station sees after the first station sold: [$seen]"
  if($seen -match '\b4\b'){ Say 'PASS the second station sees the first station sale in the stock it reads (4 left of 5)' } else { Fail "the second station does not see the first station sale in its stock: [$seen]" }
  Shot 'station-06-second-sees'
  $sale2=SellOnStation $w2 'second'
  if($sale2.receipt -eq ''){ Fail 'the second station did not draw a receipt for its sale' } else { Say 'PASS the second station took a sale through its own screen' }
  Shot 'station-07-second-sold'
}

$f2=Figs (Ask $hostState 'figures' '' 40)
Say "INFO host figures after both stations sold: stock=$($f2['stock']) cash=$($f2['cash']) salestotal=$($f2['salestotal'])"
$taken2=[long]$f2['salestotal']-[long]$base['salestotal']
$cash2=[long]$f2['cash']-[long]$base['cash']
$cost2=[long]$f2['stock']-[long]$base['stock']
if($taken2 -eq 20000){ Say 'PASS the two station sales add up to 200.00 once each, not 400.00' } else { Fail "the money the host took does not match two sales of 100.00: took $($taken2)" }
if($cash2 -eq 20000){ Say 'PASS the drawer holds exactly the 200.00 the two stations took' } else { Fail "the drawer moved by $($cash2) for two sales of 100.00" }
if($cost2 -eq -4000){ Say 'PASS the stock at cost fell by exactly the two units that were sold, so neither sale was written twice' } else { Fail "the stock at cost moved by $($cost2) for two units sold" }

# and the first station, asked again, sees the sale the second station took
[void](SetVal (ById $w1 'StationSearch' 10) '6221000344001')
[void](Click (ById $w1 'StationSearchButton' 10)); Start-Sleep -Milliseconds 2000
$back=Grid $w1
Say "INFO first station sees after the second station sold: [$back]"
if($back -match '\b3\b'){ Say 'PASS the first station sees the second station sale in the stock it reads (3 left)' } else { Fail "the first station does not see the second station sale: [$back]" }
Shot 'station-08-first-sees'

# ---------------------------------------------------------------- close up
foreach($p in @($s1,$s2)){ try{ if($p.proc -and -not $p.proc.HasExited){ Stop-Process -Id $p.proc.Id -Force } }catch{} }
[void](Ask $hostState 'ops' 'close' 20)
try{ if(-not $hp.HasExited){ Stop-Process -Id $hp.Id -Force } }catch{}

$verdict=if($script:fails -eq 0){'PASSED'}else{'FAILED'}
"VERDICT $verdict fails=$($script:fails)" | Set-Content -Path (Join-Path $OutDir 'VERDICT.txt') -Encoding UTF8
Say "VERDICT $verdict fails=$($script:fails)"
exit $script:fails
