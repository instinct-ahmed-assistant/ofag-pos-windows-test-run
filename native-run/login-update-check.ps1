# l506e (Main, 2:27 AM): «تحقق من التحديث» answers always, in one sentence, one per decision, and the check nobody pressed at
# startup stays silent. Two facts about where and how this can be read, both learned from the runs rather than assumed:
#
# 1. The button is on the SIGN-IN header. The first l506e run looked for it after login, found the signed-in header (قفل الحساب,
#    كلمة مروري, داكن, أسأل البرنامج) and no update button, while the run's own first-window picture showed the button on the
#    sign-in header. The header is rebuilt at login, so the button only exists before it.
# 2. The box it opens must not be allowed to gate anything. On the third l506e run the press was delivered, no box was visible for
#    30 s, and sixteen minutes later a window titled «تحديث البرنامج» carrying the right sentence sat in the automation tree, could
#    not be dismissed (UI Automation click, a physical click inside it, and the harness's own dismiss all left it open), and it
#    halted the staff block, skipped the logout and failed the credit-owner login. The picture taken at that moment shows no dialog
#    on screen at all.
#
# So the press is the LAST thing the flow does, the app is killed straight after it, and the gate is the record the check writes
# BEFORE it shows anything: update-check.log in the TRIAL folder must gain a line naming the decision, the candidate it saw and why.
# Main allowed the answer to be read on screen or in the log; the log is the half a driven run can hold, and the screen half is
# reported as INFO when it happens to appear.
function LoginUpdateCheck(){
  $trialLog=Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL\update-check.log'
  $realLog=Join-Path $env:LOCALAPPDATA 'OneForAllGood\update-check.log'
  $pre=@(); if(Test-Path $trialLog){ $pre=@(Get-Content $trialLog) }
  Say "INFO update-startup-rule: $trialLog held $($pre.Count) line(s) before the press; the app skips the startup check when POS_UI_STATE is set, so a driven run cannot exercise that half and does not grade it"
  $before=$null
  foreach($w in @(TopWins $script:p.Id)){ try{ if($w.Current.ClassName -eq '#32770' -and ([string]$w.Current.Name) -eq 'تحديث البرنامج'){ $before=$w } }catch{} }
  if($before){ Say 'FAIL update-quiet-startup: an update box was already open before the button was pressed, so the startup check did not stay silent'; $script:fails++ } else { Say 'PASS update-quiet-startup: no update box was open before the button was pressed' }
  $btn=$null; $labels=@(); $end=(Get-Date).AddSeconds(25)
  do{
    foreach($w in @(TopWins $script:p.Id)){
      try{ if($w.Current.ClassName -eq '#32770'){ continue } }catch{ continue }
      try{
        $cond=New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)
        foreach($b in @($w.FindAll($TS::Descendants,$cond))){
          $lab=[string]$b.Current.Name
          try{ foreach($ch in @($b.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition))){ $cn=[string]$ch.Current.Name; if($cn.Trim().Length -gt 0){ $lab=$lab+' '+$cn } } }catch{}
          $flat=([string]$lab -replace '\s+','').Trim()
          if($flat.Length -gt 0){ $labels+=$flat }
          if(-not $btn -and $flat.Contains('تحققمنالتحديث')){ $btn=$b; break }
        }
      }catch{}
      if($btn){ break }
    }
    if(-not $btn){ Start-Sleep -Milliseconds 500 }
  }while(-not $btn -and (Get-Date) -lt $end)
  Say "INFO update-answer: the buttons on the app windows read [$((@($labels | Select-Object -Unique | Select-Object -First 24)) -join ' | ')]"
  if(-not $btn){ Say 'FAIL update-answer: no button on any window of the app says «تحقق من التحديث», so the check was never pressed; the labels that were there are printed above'; $script:fails++; return }
  try{ $btn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Say 'STEP update-answer: pressed the update button' }catch{ Say "FAIL update-answer: Invoke failed on the update button: $($_.Exception.Message)"; $script:fails++; return }
  # The record the check writes before it shows anything: that is the gate.
  $newLine=''; $endl=(Get-Date).AddSeconds(150)
  do{
    Start-Sleep -Milliseconds 1000
    $now=@(); if(Test-Path $trialLog){ $now=@(Get-Content $trialLog) }
    if($now.Count -gt $pre.Count){ $newLine=[string]$now[-1]; break }
  }while((Get-Date) -lt $endl)
  if(-not $newLine){ Say "FAIL update-log: the press wrote no new line to $trialLog within 150 s, so nothing records what the check decided"; $script:fails++ }
  else {
    Say "INFO update-check.log: the press wrote [$newLine]"
    $dm=[regex]::Match($newLine,'update_check decision=(?<d>[a-z_]+)')
    if(-not $dm.Success){ Say "FAIL update-log: the new line is [$newLine], which is not an update_check decision line"; $script:fails++ }
    elseif(@('same','older','no_manifest','unsigned','unreadable','unreachable') -notcontains $dm.Groups['d'].Value){ Say "FAIL update-log: the new line names decision=$($dm.Groups['d'].Value), which is not one of the six decisions the app has"; $script:fails++ }
    elseif(-not $newLine.Contains('why=[')){ Say "FAIL update-log: the new line is [$newLine], which carries no why=[...], so it does not say what happened"; $script:fails++ }
    else { Say "PASS update-log: the pressed check recorded decision=$($dm.Groups['d'].Value) with its reason in the TRIAL folder" }
  }
  # The screen half, reported and never graded: the box may never paint in a driven session, and a box that will not close must not
  # be able to stop anything that follows, because nothing follows.
  $box=$null; $endb=(Get-Date).AddSeconds(20)
  while((Get-Date) -lt $endb){
    foreach($w in @(TopWins $script:p.Id)){ try{ if($w.Current.ClassName -eq '#32770' -and ([string]$w.Current.Name) -eq 'تحديث البرنامج'){ $box=$w } }catch{} }
    if($box){ break }
    Start-Sleep -Milliseconds 500
  }
  if($box){
    $boxLines=@(WinBoxStatics $box | Where-Object { ([string]$_).Trim().Length -gt 0 })
    Say "INFO update-answer-box: the answer box is in the automation tree, title=[$([string]$box.Current.Name)] text=[$($boxLines -join ' / ')]"
    Shot 'update-check-answer'
    $sentence=[string]($boxLines | Sort-Object -Property Length -Descending | Select-Object -First 1)
    if($sentence.Contains('1.0.98.5357') -and ($sentence.Contains('أقدم من النسخة التي تعمل عليها') -or $sentence.Contains('أنت على أحدث إصدار') -or $sentence.Contains('لا يوجد تحديث منشور بعد') -or $sentence.Contains('غير موقّع منّا'))){ Say "DIAG update-answer-box: the box sentence names the running version and one decision: [$sentence]" }
    else { Say "DIAG update-answer-box: the box text does not carry the running version with a decision sentence, so the screen half was not read cleanly: [$sentence]" }
  } else { Say 'INFO update-answer-box: no answer box was in the automation tree within 20 s of the press, so the screen half was not read; the log line above is the record' }
  if(Test-Path $realLog){ Say "FAIL update-log-folder: an update-check.log is at $realLog, which is a real install folder"; $script:fails++ } else { Say 'PASS update-log-folder: no update-check.log in the real install folder' }
}
