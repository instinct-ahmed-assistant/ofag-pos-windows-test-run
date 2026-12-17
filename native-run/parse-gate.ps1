# Blocking parse gate: fails the job (exit 1) if any given PowerShell file has a syntax error, or calls a command that is neither defined in the file nor available. Runs BEFORE the app is launched.
# l510y (Main, 12:48 AM, 17 December): -Files is optional. A caller that named only the two files it cared about got 77 "undefined command" lines for functions
# that live in the other scripts, and the gate refused to launch the app for a fault that was the gate's own input. With no list, the gate takes every script in
# native-run, which is the only list that can be right: a definition can never be reported missing because a file was left out.
param([string[]]$Files)
if(-not $Files -or @($Files).Count -eq 0){ $Files=@(Get-ChildItem -Path (Join-Path $PSScriptRoot '*.ps1') | ForEach-Object { $_.FullName }) }
$Files=@($Files | ForEach-Object { $_ -split "," } | Where-Object { $_ })
$bad=0
# v3: functions defined in ANY of the given files count as defined (a driver may dot-source a helper library given in the same list)
# l511d (Main, 9:22 PM, 17 December): the definitions are gathered from EVERY script in native-run, not only the ones this caller listed. A stale list in a
# workflow reported PrintSteps, SliceForcedFailures, SliceForcedBackup and Fail as undefined - functions that exist in print-steps.ps1, l451-failures.ps1 and
# gate-record-failures.ps1 - and the gate then refused to launch the app for a fault that was its own input. A list can still choose which files are CHECKED;
# it can no longer make a definition that exists look missing.
$allDefs=@(); foreach($f0 in @(Get-ChildItem -Path $PSScriptRoot -Filter *.ps1 -File)){ $t0=$null; $e0=$null; $a0=[System.Management.Automation.Language.Parser]::ParseFile($f0.FullName,[ref]$t0,[ref]$e0); if($e0.Count -eq 0){ $allDefs+=@($a0.FindAll({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst]},$true) | ForEach-Object { $_.Name }) } }
foreach($f in $Files){
  $t=$null; $e=$null; $ast=[System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $f).Path,[ref]$t,[ref]$e)
  if($e.Count -gt 0){ foreach($x in $e){ Write-Output "PARSE ERROR $f line $($x.Extent.StartLineNumber): $($x.Message)" }; $bad++; continue }
  $defs=@($ast.FindAll({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst]},$true) | ForEach-Object { $_.Name })
  foreach($c in $ast.FindAll({param($n) $n -is [System.Management.Automation.Language.CommandAst]},$true)){
    $n=$c.GetCommandName(); if(-not $n){ continue }
    if(($defs -contains $n) -or ($allDefs -contains $n)){ continue }; if(Get-Command $n -ErrorAction SilentlyContinue){ continue }; if(@('Get-WinEvent') -contains $n){ continue }   # Windows-only cmdlet, present on windows-2022
    Write-Output "UNDEFINED COMMAND '$n' in $f line $($c.Extent.StartLineNumber)"; $bad++ }
  if($bad -eq 0){ Write-Output "PASS parse gate $f (functions: $($defs.Count))" }
}
if($bad -gt 0){ Write-Output "FAIL parse gate: $bad problem(s); app not launched"; exit 1 }
