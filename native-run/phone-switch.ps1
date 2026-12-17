# l510zv (Main, 12:13 PM, 17 December): the phone dashboard has never been exercised from the build when switched on. The wire proof shows it is not contacted by
# default; it does not show that switching it on makes the program try, nor what leaves the machine when it tries. This run switches it on from the real screen,
# with the program behind the same logging proxy the wire proof uses, and reads back what the program attempted. Then it switches the dashboard off and requires
# that the attempts stop.
#
# What this proves and what it does not: it proves the attempt, its destination, its timing and its size, on the screen's own switch. It does not prove that a
# paired phone displays anything, because there is no phone here; the worker will refuse a code it has never been told, and that refusal is reported as what it
# is, not dressed up as a working dashboard.
#
# Synthetic TRIAL data only.

param(
  [Parameter(Mandatory=$true)][string]$Exe,
  [Parameter(Mandatory=$true)][string]$OutDir,
  [Parameter(Mandatory=$true)][string]$ProxyLog
)

$ErrorActionPreference='Continue'
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$log=Join-Path $OutDir 'phone-switch.log'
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
function Click($el){ if($null -eq $el){ return $false }; try{ $el.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); return $true }catch{ return $false } }
function Ask($stateFile,$verb,$arg,$secs){
  try{
    Remove-Item "$stateFile.cmdresult" -ErrorAction SilentlyContinue
    Set-Content -Path "$stateFile.cmd" -Value "${verb}:${arg}" -Encoding UTF8
    $end=(Get-Date).AddSeconds($secs)
    do{ Start-Sleep -Milliseconds 300; if(Test-Path "$stateFile.cmdresult"){ return (Get-Content "$stateFile.cmdresult" -Raw).Trim() } }while((Get-Date) -lt $end)
    return ''
  }catch{ return '' }
}
function PhoneLines(){
  try{
    if(-not (Test-Path $ProxyLog)){ return @() }
    return @(Get-Content $ProxyLog | Where-Object { $_ -match 'phone-monitor' })
  }catch{ return @() }
}

$data=Join-Path $OutDir 'phoneData'
$state=Join-Path $OutDir 'phone.json'
New-Item -ItemType Directory -Force -Path $data | Out-Null
$env:OFAG_TRIAL_BASE=$data
$env:POS_UI_STATE=$state
$env:HTTP_PROXY='http://127.0.0.1:8899'
$env:HTTPS_PROXY='http://127.0.0.1:8899'
$p=Start-Process -FilePath $Exe -PassThru
$w=WinOf $p.Id 90
Say "CHECK the app started: $(if($w){'window'}else{'timeout'})"
if(-not $w){ Fail 'the app did not start'; 'VERDICT FAILED' | Set-Content (Join-Path $OutDir 'VERDICT.txt'); exit 1 }
# l510zv: the account and the stock come from the hooks, but the sign-in itself has to be the app's own, because the phone service sends as the session the login
# screen established. A hook that only sets the database session leaves the service with nobody to send as, which the first run of this proof showed.
$so=Ask $state 'session' 'owner:PwPhone1234567' 40
Say "INFO owner created: [$so]"
$sb=Ask $state 'seedbiz' '' 60
Say "INFO synthetic stock: [$sb]"
try{ if(-not $p.HasExited){ Stop-Process -Id $p.Id -Force } }catch{}
Start-Sleep -Milliseconds 1500
$p=Start-Process -FilePath $Exe -PassThru
$w=WinOf $p.Id 90
Say "CHECK the app started for the sign-in: $(if($w){'window'}else{'timeout'})"
if(-not $w){ Fail 'the app did not start for the sign-in'; 'VERDICT FAILED' | Set-Content (Join-Path $OutDir 'VERDICT.txt'); exit 1 }
Start-Sleep -Milliseconds 1500
$user=$null
$endU=(Get-Date).AddSeconds(15)
do{ try{ $user=$w.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,'LoginUsername'))) }catch{}; if($user){ break }; Start-Sleep -Milliseconds 400 }while((Get-Date) -lt $endU)
if($user){
  try{ $user.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('owner') }catch{}
  $pw=$null
  try{ $pw=$w.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,'LoginPassword'))) }catch{}
  if($pw){ try{ $pw.SetFocus(); Start-Sleep -Milliseconds 400; [System.Windows.Forms.SendKeys]::SendWait('PwPhone1234567') }catch{} }
  $lb=$null
  try{ $lb=$w.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,'LoginButton'))) }catch{}
  if($lb){ try{ $lb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Say 'CHECK the login button was pressed' }catch{} }
  Start-Sleep -Seconds 4
} else { Fail 'the login form did not appear, so the phone service would have nobody to send as' }
Start-Sleep -Seconds 6

# 1. before anything is switched on, the phone service must not have been contacted at all
$before=@(PhoneLines)
Say "INFO requests to the phone service before the switch was touched: $($before.Count)"
if($before.Count -eq 0){ Say 'PASS with the dashboard off, the program did not contact the phone service at all' } else { Fail "the phone service was contacted $($before.Count) times with the dashboard off"; $before | ForEach-Object { Say "  $_" } }

# 2. switch it on from the real screen
$op=Ask $state 'ops' 'open' 40
Say "INFO operations window: [$op]"
$ow=$null
$end=(Get-Date).AddSeconds(20)
do{ foreach($x in @($AE::RootElement.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$p.Id))))){ try{ if(([string]$x.Current.Name) -like '*العمليات*' -and ([string]$x.Current.ClassName) -like '*Window*'){ $ow=$x; break } }catch{} }; if($ow){ break }; Start-Sleep -Milliseconds 400 }while((Get-Date) -lt $end)
if(-not $ow){ Fail 'the operations window did not open, so the phone switch could not be used' }
if($ow){
  $tab=$null
  foreach($ti in @($ow.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::TabItem))))){ try{ if(([string]$ti.Current.Name) -eq 'مراقبة الهاتف'){ $tab=$ti; break } }catch{} }
  if(-not $tab){ Fail 'the phone tab was not found in the operations window' }
  else{
    try{ $tab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); Start-Sleep -Milliseconds 900 }catch{ Fail 'the phone tab could not be selected' }
    $en=ById $ow 'OpsPhoneEnable' 15
    if(-not $en){ Fail 'the button that switches the phone dashboard on was not found' }
    else{
      [void](Click $en)
      Say 'CHECK the phone dashboard was switched on from its own button'
      Start-Sleep -Seconds 30
      Shot 'phone-01-switched-on'
      # l510zv: the screen's own answer, so the run says whether the program tried and what came back, instead of only counting proxy lines.
      $pst=ById $ow 'OpsPhoneState' 5; if($pst){ Say "INFO the phone section says: [$([string]$pst.Current.Name)]" }
      $pwh=ById $ow 'OpsPhoneWhat' 5; if($pwh){ Say "INFO the phone section adds: [$([string]$pwh.Current.Name)]" }
      $pcode=ById $ow 'OpsPhoneCode' 5; if($pcode){ try{ Say "INFO the pairing code on screen is $((([string]$pcode.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value)).Length) characters long" }catch{} }
      $after=@(PhoneLines)
      Say "INFO requests to the phone service after switching on: $($after.Count)"
      $new=@($after | Select-Object -Skip $before.Count)
      if($new.Count -gt 0){
        Say 'PASS switching the dashboard on made the program try the phone service, and this is what it attempted:'
        $new | ForEach-Object { Say "  $_" }
      } else { Fail 'the dashboard was switched on and the program did not attempt the phone service within 30 seconds' }

      # 3. switch it off and require the attempts to stop
      $dis=ById $ow 'OpsPhoneDisable' 15
      if($dis){ [void](Click $dis); Say 'CHECK the phone dashboard was switched off from its own button' } else { Fail 'the button that switches the phone dashboard off was not found' }
      $mark=@(PhoneLines).Count
      Start-Sleep -Seconds 40
      $later=@(PhoneLines)
      Say "INFO requests to the phone service after switching off: $($later.Count) (was $mark)"
      if($later.Count -eq $mark){ Say 'PASS after switching it off, the program made no further attempt in 40 seconds' } else { Fail "the program kept contacting the phone service after it was switched off ($($later.Count - $mark) more)" }
      Shot 'phone-02-switched-off'
    }
  }
}

[void](Ask $state 'ops' 'close' 20)
try{ if(-not $p.HasExited){ Stop-Process -Id $p.Id -Force } }catch{}
$verdict=if($script:fails -eq 0){'PASSED'}else{'FAILED'}
"VERDICT $verdict fails=$($script:fails)" | Set-Content -Path (Join-Path $OutDir 'VERDICT.txt') -Encoding UTF8
Say "VERDICT $verdict fails=$($script:fails)"
exit $script:fails
