# l506e (Main, 2:27 AM): «تحقق من التحديث» always answers, in one sentence, one per decision, and the check nobody pressed at
# startup stays silent. The button is on the SIGN-IN screen's header, not on the header a signed-in person sees: the first l506e
# run looked for it after login, found a header carrying «قفل الحساب» and «كلمة مروري» and no update button, while the run's own
# first-window picture showed the button on the sign-in header. So this check runs before the login, which is also where a person
# who wants to know about updates presses it. It is dot-sourced by the driver at that point and nothing else in the run depends on it.
function LoginUpdateCheck(){
  $trialLog=Join-Path $env:LOCALAPPDATA 'OneForAllGood-TRIAL\update-check.log'
  $realLog=Join-Path $env:LOCALAPPDATA 'OneForAllGood\update-check.log'
  $pre=@(); if(Test-Path $trialLog){ $pre=@(Get-Content $trialLog) }
  # The startup check is not run at all in a driven run: MainWindow.cs skips it when POS_UI_STATE is set, because a dialog nobody
  # can answer would stop a sweep. So a line count of 0 here is the build's own rule, not a silence to grade, and the run says so.
  Say "INFO update-startup-rule: $trialLog held $($pre.Count) line(s) before the press; the app skips the startup check when POS_UI_STATE is set, so a driven run cannot exercise that half and does not grade it"
  $before=$null
  foreach($w in @(TopWins $script:p.Id)){ try{ if($w.Current.ClassName -eq '#32770' -and ([string]$w.Current.Name) -eq 'تحديث البرنامج'){ $before=$w } }catch{} }
  if($before){ Say 'FAIL update-quiet-startup: an update box was already open before the button was pressed, so the startup check did not stay silent'; $script:fails++ } else { Say 'PASS update-quiet-startup: no update box was open before the button was pressed' }
  # The button is found by what it says rather than by an exact Name, because a wrapped button's text can live in a child TextBlock.
  # Every button on every window of the app is listed and its label is printed, so a miss says what was there.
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
  try{ $btn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Say 'STEP update-answer: pressed the update button on the sign-in screen' }catch{ Say "FAIL update-answer: Invoke failed on the update button: $($_.Exception.Message)"; $script:fails++; return }
  $box=$null; $endb=(Get-Date).AddSeconds(30)
  while((Get-Date) -lt $endb){
    foreach($w in @(TopWins $script:p.Id)){ try{ if($w.Current.ClassName -eq '#32770' -and ([string]$w.Current.Name) -eq 'تحديث البرنامج'){ $box=$w } }catch{} }
    if($box){ break }
    Start-Sleep -Milliseconds 500
  }
  if(-not $box){ Say 'FAIL update-answer: pressing the update button opened no answer box within 30 s, so a check somebody pressed still says nothing'; $script:fails++; return }
  Start-Sleep -Milliseconds 600
  $boxLines=@(WinBoxStatics $box | Where-Object { ([string]$_).Trim().Length -gt 0 })
  Shot 'update-check-answer'
  Say "INFO update answer box: title=[$([string]$box.Current.Name)] lines=$($boxLines.Count) text=[$($boxLines -join ' / ')]"
  try{ $box.SetFocus() }catch{}
  Start-Sleep -Milliseconds 300
  try{ [System.Windows.Forms.SendKeys]::SendWait('{ENTER}') }catch{ Say "WARN update-answer: the box could not be dismissed with ENTER: $($_.Exception.Message)" }
  $endg=(Get-Date).AddSeconds(10)
  do{ Start-Sleep -Milliseconds 400; $still=$null; foreach($w in @(TopWins $script:p.Id)){ try{ if($w.Current.ClassName -eq '#32770' -and ([string]$w.Current.Name) -eq 'تحديث البرنامج'){ $still=$w } }catch{} } }while($still -and (Get-Date) -lt $endg)
  if($still){ Say 'WARN update-answer: the answer box was still open 10 s after ENTER, so the login step may find it in the way' }
  $sentence=[string]($boxLines | Sort-Object -Property Length -Descending | Select-Object -First 1)
  $families=@(
    @{ d='same'; f='أنت على أحدث إصدار' },
    @{ d='older'; f='أقدم من النسخة التي تعمل عليها' },
    @{ d='no_manifest'; f='لا يوجد تحديث منشور بعد' },
    @{ d='unsigned'; f='غير موقّع منّا' },
    @{ d='unreadable'; f='تعذّر قراءة بيان التحديث' },
    @{ d='unreachable'; f='تعذّر الوصول إلى التحقق' }
  )
  $matched=@($families | Where-Object { $sentence.Contains([string]$_.f) })
  if($matched.Count -eq 0){ Say "FAIL update-answer: the box says [$sentence], which is none of the app sentences for the six decisions"; $script:fails++; return }
  if($matched.Count -gt 1){ Say "FAIL update-answer: the box says [$sentence], which carries more than one decision sentence, so it does not say which happened"; $script:fails++; return }
  $dec=[string]$matched[0].d
  if(($dec -eq 'same' -or $dec -eq 'older' -or $dec -eq 'no_manifest' -or $dec -eq 'unsigned') -and -not $sentence.Contains('1.0.98.5357')){ Say "FAIL update-answer: the box sentence [$sentence] does not name the running version 1.0.98.5357"; $script:fails++ }
  else { Say "PASS update-answer: the button answered in one sentence, decision=$dec, text=[$sentence]" }
  if(-not (Test-Path $trialLog)){ Say "FAIL update-log: the TRIAL folder has no update-check.log at $trialLog, so nothing records why this build did or did not update"; $script:fails++ }
  else {
    $ul=@(Get-Content $trialLog); $last=[string]$ul[-1]
    Say "INFO update-check.log: $trialLog holds $($ul.Count) line(s), last line [$last]"
    if($ul.Count -le $pre.Count){ Say "FAIL update-log: the log held $($pre.Count) line(s) before the press and $($ul.Count) after it, so the pressed check wrote nothing"; $script:fails++ }
    else {
      $dm=[regex]::Match($last,'update_check decision=(?<d>[a-z_]+)')
      if(-not $dm.Success){ Say "FAIL update-log: the last line is [$last], which is not an update_check decision line"; $script:fails++ }
      elseif($dm.Groups['d'].Value -ne $dec){ Say "FAIL update-log: the log last decision is $($dm.Groups['d'].Value) and the box sentence is decision=$dec, so the record and the screen disagree"; $script:fails++ }
      else { Say "PASS update-log: the TRIAL folder new line names the same decision the box answered ($dec)" }
    }
  }
  if(Test-Path $realLog){ Say "FAIL update-log-folder: an update-check.log is at $realLog, which is a real install folder"; $script:fails++ } else { Say 'PASS update-log-folder: no update-check.log in the real install folder' }
}
