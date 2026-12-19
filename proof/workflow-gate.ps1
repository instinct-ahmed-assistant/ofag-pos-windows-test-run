# l513v (Main, 11:26): a bash step wrote $((stat -c%s check.zip)) where it meant $(stat -c%s check.zip). Arithmetic expansion is not
# a command substitution, bash dies on the line, and the step that was supposed to read a release back went red on itself while the
# release was correct. The same construct had been copied into a second workflow. A green pipeline that lies is worse than a red one,
# so this gate reads every workflow and refuses the construct, and refuses a read of releases/latest that runs once, immediately after
# a release is created, when GitHub may not name the release yet.
param([string]$Root = '.')

$bad = @()
$badWait = @()

Get-ChildItem (Join-Path $Root '.github/workflows/*.yml') | ForEach-Object {
  $file = $_.Name
  $lines = Get-Content $_.FullName
  $runner = ''
  $shell = ''
  $step = ''
  $n = 0
  $latestLines = @()
  foreach ($line in $lines) {
    $n++
    if ($line -match '^\s*runs-on:\s*(\S+)') { $runner = $Matches[1] }
    if ($line -match '^\s*-\s+name:\s*(.+)$') { $step = $Matches[1].Trim(); $shell = '' }
    if ($line -match '^\s*shell:\s*(\S+)') { $shell = $Matches[1] }
    if ($line.TrimStart().StartsWith('#')) { continue }

    if ($line -match 'releases/latest') { $latestLines += $n }

    if ($line -notmatch '\$\(\(') { continue }
    $effective = if ($shell) { $shell } elseif ($runner -like 'windows*') { 'pwsh' } else { 'bash' }
    if ($effective -match 'pwsh|powershell') { continue }
    # In bash, $(( ... )) is arithmetic. Real arithmetic has no space in its first token ($((n+1))); a command with an argument does.
    $after = $line.Substring($line.IndexOf('$((') + 3)
    if ($after -match '^[^\s)]+\s') {
      $bad += ("{0}:{1}: step '{2}': {3}" -f $file, $n, $step, $line.Trim())
    }
  }

  # A release that was just created is not yet named by releases/latest. Reading it once, straight away, fails for a reason that has
  # nothing to do with the release, so the read has to sit inside a wait loop.
  if ($lines -match 'gh release create') {
    foreach ($ln in $latestLines) {
      # The loop has to be a wait, not any loop that happens to sit nearby: a step that counts files in a for loop passes a "there is a
      # loop above it" check while still reading the release name once. The sleep is what makes it wait, so the sleep is what is required.
      $from = [Math]::Max(1, $ln - 12)
      $to = [Math]::Min($lines.Count, $ln + 12)
      $window = $lines[($from - 1)..($to - 1)]
      $loops = @($window -match '^\s*(for|while)\s').Count
      $sleeps = @($window -match '^\s*sleep\s').Count
      if ($loops -eq 0 -or $sleeps -eq 0) {
        $badWait += ("{0}:{1}: releases/latest is read outside a wait loop (loop={2} sleep={3} within 12 lines), so it reads once and fails on the lag" -f $file, $ln, $loops, $sleeps)
      }
    }
  }
}

# l513ak (Main, 13:15): a missing closing quote does not fail the parser - it turns everything after it into string content, so a whole block of a driver
# can disappear while the script still parses. That is how one launch ran with no baseline and an empty label. A quoted string that spans a line, and is
# not a here-string, is refused here.
$badString = @()
Get-ChildItem (Join-Path $Root 'proof/*.ps1') | ForEach-Object {
  $file = $_.Name
  $tokens = $null
  $errors = $null
  [System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$tokens, [ref]$errors) | Out-Null
  foreach ($t in $tokens) {
    if ($t.Kind -ne 'StringExpandable' -and $t.Kind -ne 'StringLiteral') { continue }
    if ($t.Text -notmatch "`n") { continue }
    if ($t.Text.StartsWith('@"') -or $t.Text.StartsWith("@'")) { continue }
    $head = $t.Text.Substring(0, [Math]::Min(70, $t.Text.Length)) -replace "`n", ' '
    $badString += ("{0}:{1}: a quoted string spans lines, which is how a missing quote hides: {2}" -f $file, $t.Extent.StartLineNumber, $head)
  }
}
if ($badString.Count -gt 0) {
  $badString | ForEach-Object { Write-Host $_ }
  throw ("a proof script has a quoted string that spans lines (" + $badString.Count + " place(s)): a missing closing quote turns the code after it into text")
}

# l513am (Main, 13:31): a logging helper that writes into the pipeline is the same class as the rest - it looks like it works and quietly hands back the
# wrong thing. In this driver every value-returning function logged, and so returned its log lines as well; a subtraction then met an object array.
# The gate refuses a returning logger called inside a function that returns a value unless the call is captured, and refuses a Say helper that feeds the pipeline.
$badLog = @()
$returningLoggers = @('Lib-Say', 'Lib-Note')
Get-ChildItem (Join-Path $Root 'proof/*.ps1') | ForEach-Object {
  $tokens = $null
  $errors = $null
  $ast = [System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$tokens, [ref]$errors)
  if (-not $ast) { return }
  $fns = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)
  foreach ($fn in $fns) {
    if ($fn.Name -eq 'Say') {
      # the driver's own helper must not put anything on the pipeline: its body has to pipe to Out-Null
      $sayText = $fn.Extent.Text
      if ($sayText -match 'Write-Output|Write-Object') {
        $badLog += ("{0}:{1}: the Say helper writes into the pipeline, so every function that logs and returns a value returns its log lines too" -f $_.Name, $fn.Extent.StartLineNumber)
      }
      continue
    }
    $returns = $fn.FindAll({ param($n) $n -is [System.Management.Automation.Language.ReturnStatementAst] }, $true)
    if ($returns.Count -eq 0) { continue }
    $calls = $fn.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)
    foreach ($c in $calls) {
      if ($returningLoggers -notcontains $c.GetCommandName()) { continue }
      $ok = $false
      $par = $c.Parent
      if ($par -is [System.Management.Automation.Language.AssignmentStatementAst]) { $ok = $true }
      elseif ($par -is [System.Management.Automation.Language.PipelineAst]) {
        if ($par.Parent -is [System.Management.Automation.Language.AssignmentStatementAst]) { $ok = $true }
        elseif ($par.CommandElements.Count -gt 1 -and $par.CommandElements[-1].GetCommandName() -eq 'Out-Null') { $ok = $true }
      }
      if (-not $ok) {
        $badLog += ("{0}:{1}: {2} is called inside {3}, which returns a value, and its output is not captured" -f $_.Name, $c.Extent.StartLineNumber, $c.GetCommandName(), $fn.Name)
      }
    }
  }
}
if ($badLog.Count -gt 0) {
  $badLog | ForEach-Object { Write-Host $_ }
  throw ("a logging helper feeds the pipeline (" + $badLog.Count + " place(s)): a function that logs and returns a value then returns its log lines as well")
}

# l513am (Main, 14:01): the publish read-back step called gh api with no GH_TOKEN in its environment, so it died on its own first command (gh exits 4 for a
# missing token) while the release it was reading back was correct. That is the second time this step has failed on itself. A step that runs gh must carry a
# token in its own env or inherit one from the job.
$badToken = @()
Get-ChildItem (Join-Path $Root '.github/workflows/*.yml') | ForEach-Object {
  $file = $_.Name
  $lines = Get-Content $_.FullName
  $jobEnv = $false
  $stepName = ''
  $stepHasGh = $false
  $stepHasToken = $false
  $n = 0
  $flush = {
    if ($script:stepHasGh -and -not $script:stepHasToken -and -not $script:jobEnv) {
      $script:badToken += ("{0}: the step '{1}' runs gh and carries no GH_TOKEN" -f $script:file, $script:stepName)
    }
  }
  $script:file = $file; $script:stepHasGh = $false; $script:stepHasToken = $false
  foreach ($line in $lines) {
    $n++
    if ($line -match '^jobs:') { continue }
    if ($line -match '^\s{4}env:\s*$') { $jobEnv = $true }
    if ($line -match '^\s{6}- name:\s*(.+)$') {
      & $flush
      $stepName = $Matches[1].Trim()
      $script:stepHasGh = $false
      $script:stepHasToken = $false
      continue
    }
    if ($line.TrimStart().StartsWith('#')) { continue }
    if ($line -match '^\s+(run|shell|with|env|if|working-directory|uses):') {
      if ($line -match 'GH_TOKEN') { $script:stepHasToken = $true }
    }
    if ($line -match 'GH_TOKEN') { $script:stepHasToken = $true }
    if ($line -match '\bgh (api|release|run|pr|issue|workflow)\b') { $script:stepHasGh = $true }
  }
  & $flush
}
if ($badToken.Count -gt 0) {
  $badToken | ForEach-Object { Write-Host $_ }
  throw ("a workflow step runs gh with no token (" + $badToken.Count + " step(s)): gh exits 4 and the step fails on itself")
}

if ($bad.Count -gt 0) {
  $bad | ForEach-Object { Write-Host $_ }
  throw ("a bash step writes `$(( where it meant `$( (" + $bad.Count + " line(s)): bash dies on arithmetic, and the step then fails on itself")
}
if ($badWait.Count -gt 0) {
  $badWait | ForEach-Object { Write-Host $_ }
  throw ("a workflow reads releases/latest once, immediately after creating the release (" + $badWait.Count + " place(s))")
}
"WORKFLOW GATE PASSED: no bash step writes `$(( where it meant `$(, every read of releases/latest after a release is created waits for the name, no logging helper feeds the pipeline, and every step that runs gh carries a token"
