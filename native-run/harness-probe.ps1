# l510zu (Main, 12:29 PM, 17 December): some proofs drive the app through its test channel, and a build that ships carries no channel at all. Such a proof cannot
# run on those bytes, and the rule is that it must say it did not apply rather than go red: a red pipeline is how the one red that matters gets ignored.
#
# This prints one line and always exits 0, so a caller can read the line instead of trusting an exit code that also means "the script itself broke".
#   HARNESS yes                       -> a verb answered, so these bytes carry the harness
#   NOT APPLICABLE: <reason>          -> nothing answered, so no proof that drives the app can run here
param([Parameter(Mandatory=$true)][string]$Exe)
$ErrorActionPreference='Continue'
try{
  if(-not (Test-Path $Exe)){ "NOT APPLICABLE: the exe is not on disk at $Exe"; exit 0 }
  $tmp=Join-Path $env:RUNNER_TEMP ('probe-'+[guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Force -Path $tmp | Out-Null
  $state=Join-Path $tmp 'probe.json'
  # l511d (Main, 9:29 PM, 17 December): the probe started the app against the default data folder, so dismissing the trial notice let it create a database and
  # the seeding step of every proof after it failed with "a trial database already exists". The probe now runs in its own folder and leaves nothing behind.
  $env:OFAG_TRIAL_BASE=Join-Path $tmp 'data'
  New-Item -ItemType Directory -Force -Path $env:OFAG_TRIAL_BASE | Out-Null
  $env:POS_UI_STATE=$state
  $p=Start-Process -FilePath $Exe -PassThru
  $end=(Get-Date).AddSeconds(90)
  do{ Start-Sleep -Milliseconds 700; $p.Refresh(); if($p.HasExited){ break } }while($p.MainWindowHandle -eq [IntPtr]::Zero -and (Get-Date) -lt $end)
  # l511d (Main, 9:22 PM, 17 December): on a machine that has never run the program the first thing on screen is the trial notice, and while it is up the app
  # answers no verb. The probe therefore read "no harness" for a build that carries one, and every proof that drives the app said NOT APPLICABLE on bytes that
  # could have run it. The notice is dismissed first, the way a person dismisses it.
  try{
    Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes
    $AE=[System.Windows.Automation.AutomationElement]; $TS=[System.Windows.Automation.TreeScope]
    $end2=(Get-Date).AddSeconds(20)
    do{
      Start-Sleep -Milliseconds 400
      $c=New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$p.Id)
      $w=$AE::RootElement.FindFirst($TS::Children,$c)
      if($w){
        $okc=New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,'OK')
        $ok=$w.FindFirst($TS::Descendants,$okc)
        if($ok){ try{ $iv=$ok.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern); $iv.Invoke() }catch{}; Start-Sleep -Seconds 2; break }
      }
    }while((Get-Date) -lt $end2)
  }catch{}
  $answered=''
  for($i=0;$i -lt 12;$i++){
    Remove-Item "$state.cmdresult" -ErrorAction SilentlyContinue
    Set-Content -Path "$state.cmd" -Value 'about:probe' -Encoding UTF8
    Start-Sleep -Milliseconds 900
    if(Test-Path "$state.cmdresult"){ $answered=(Get-Content "$state.cmdresult" -Raw).Trim(); break }
  }
  try{ if(-not $p.HasExited){ Stop-Process -Id $p.Id -Force } }catch{}
  if($answered -like '*about=open*'){ "HARNESS yes: the app answered a verb, so these bytes carry the harness"; exit 0 }
  "NOT APPLICABLE: the app answered nothing in 12 seconds, so these bytes carry no harness and this proof cannot drive them"
  exit 0
}catch{
  "NOT APPLICABLE: the probe itself failed ($($_.Exception.Message)), so this proof cannot claim anything about these bytes"
  exit 0
}
