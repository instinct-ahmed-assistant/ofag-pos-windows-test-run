# l471 report-shots: the four pictures of the report centre, taken by the app itself.
#
# Why a new file: native-run/print-steps.ps1 belongs to the coordinator, and native-run/parse-gate.ps1 is not to be
# touched. This script only uses the app's own TRIAL command channel (POS_UI_STATE -> <state>.cmd) and the l471 verb,
# which runs on a temporary synthetic database inside the app and writes its own pictures and its own JSON result.
#
# It proves, with pictures and numbers a person can open:
#   1. the report list as Owner (34 statements) and as a Manager (31, with the three Owner-only ones absent, not greyed)
#   2. the account picker on a statement, the month box on the controlled register, and switching the product on
#      product movements
#   3. an Excel export written by the window's own Export() branch, then read back and shown (first 15 rows)
#   4. the same for the controlled register CSV
#
# Exit code is non-zero when the app never answers, when any step reports ok=false, or when a picture is missing.
param(
    [string]$Exe = "",
    [string]$Out = "",
    [int]$TimeoutSeconds = 300
)

$ErrorActionPreference = 'Stop'
$script:fails = 0
function Say($m) { Write-Host $m }

# l472: what the app's own process has open right now. A dialog nobody closed is the one thing a blocked run cannot report
# about itself, so the driver asks the window system directly.
function Show-AppWindows($procId) {
    $sig = @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public static class L472Win {
    delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc cb, IntPtr l);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowTextW(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    public static string Titles(uint me) {
        List<string> found = new List<string>();
        EnumWindows(delegate(IntPtr h, IntPtr l) {
            uint pid;
            GetWindowThreadProcessId(h, out pid);
            if (pid == me && IsWindowVisible(h)) {
                StringBuilder sb = new StringBuilder(512);
                GetWindowTextW(h, sb, sb.Capacity);
                found.Add(sb.ToString());
            }
            return true;
        }, IntPtr.Zero);
        return found.Count == 0 ? "(no visible window)" : string.Join(" / ", found.ToArray());
    }
}
'@
    try {
        Add-Type -TypeDefinition $sig -ErrorAction Stop
        return [L472Win]::Titles([uint32]$procId)
    }
    catch { return "(could not list the app's windows: $($_.Exception.Message))" }
}

if (-not $Exe) {
    $hit = Get-ChildItem -Path (Get-Location) -Filter 'OneForAllGood.Pharmacy.TRIAL.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($hit) { $Exe = $hit.FullName }
}
if (-not $Exe -or -not (Test-Path $Exe)) { Say "L471 FAIL report-shots: no TRIAL exe given and none found under $(Get-Location)"; exit 1 }
if ($Exe -notmatch 'TRIAL') { Say "L471 FAIL report-shots: [$Exe] is not the TRIAL build, and the command channel exists only in TRIAL"; exit 1 }
if (-not $Out) { $Out = Join-Path (Get-Location) 'l471-shots' }
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$Out = (Resolve-Path $Out).Path

$state = Join-Path ([System.IO.Path]::GetTempPath()) ('l471-' + [guid]::NewGuid().ToString('N'))
foreach ($f in @($state, "$state.cmd", "$state.cmdresult", "$state.l470.json")) { Remove-Item $f -ErrorAction SilentlyContinue }
$env:POS_UI_STATE = $state
Say "L471 INFO report-shots: exe=$Exe"
Say "L471 INFO report-shots: pictures go to $Out"
Say "L471 INFO report-shots: command channel $state.cmd"

$proc = $null
try {
    $proc = Start-Process -FilePath $Exe -PassThru
    Say "L471 INFO report-shots: started pid $($proc.Id), waiting for its window"
    $end = (Get-Date).AddSeconds(120)
    while ((Get-Date) -lt $end) {
        Start-Sleep -Milliseconds 500
        try { $proc.Refresh() } catch { }
        if ($proc.HasExited) { break }
        if ($proc.MainWindowHandle -ne 0) { break }
    }
    if ($proc.HasExited) { Say "L471 FAIL report-shots: the app exited before it showed a window (exit $($proc.ExitCode))"; exit 1 }
    if ($proc.MainWindowHandle -eq 0) { Say "L471 FAIL report-shots: the app showed no window in 120 s"; exit 1 }
    Say "L471 INFO report-shots: window is up, asking for the pictures"
    Start-Sleep -Seconds 3

    Set-Content -Path "$state.cmd" -Value ("l470:" + $Out) -Encoding UTF8
    $json = $null
    $end = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $end) {
        Start-Sleep -Milliseconds 700
        if (Test-Path "$state.l470.json") {
            try { $json = Get-Content "$state.l470.json" -Raw | ConvertFrom-Json } catch { $json = $null }
            if ($json) { break }
        }
        try { $proc.Refresh() } catch { }
        if ($proc.HasExited) { Say "L471 FAIL report-shots: the app exited while the pictures were being taken"; break }
    }
    if (-not $json) { Say "L471 FAIL report-shots: no result from the app in $TimeoutSeconds s (looked for $state.l470.json)"; $script:fails++ }
    else {
        foreach ($s in $json.l471) {
            if ($s.ok) { Say ("L471 PASS report-shots: {0} - {1}" -f $s.step, $s.detail) }
            else { Say ("L471 FAIL report-shots: {0} - {1}" -f $s.step, $s.detail); $script:fails++ }
        }
        if ($json.fault) { Say "L471 FAIL report-shots: the app recorded a fault: $($json.fault)" }
        if ($json.phase) { Say "L471 INFO report-shots: the run reached phase [$($json.phase)]" }
    }

    # l472: the trace is printed whatever the outcome. A silent failure was the whole problem: the driver now shows whether
    # the app read the command file, what the app itself wrote back, and which windows it had open at that moment.
    Say "L471 INFO report-shots: the app's visible windows now: $(Show-AppWindows $proc.Id)"
    if (Test-Path "$state.cmd") {
        Say "L471 FAIL report-shots: the app never read the command file - it is still on disk at $state.cmd"
        $script:fails++
    }
    else { Say "L471 INFO report-shots: the app read the command file" }
    if (Test-Path "$state.cmdresult") {
        Say "L471 INFO report-shots: the app wrote back: $((Get-Content "$state.cmdresult" -Raw).Trim())"
    }
    else { Say "L471 FAIL report-shots: the app wrote no cmdresult, so the command never reached a verb"; $script:fails++ }
    if (Test-Path "$state.l470.json") {
        Say "L471 INFO report-shots: the app's result file: $((Get-Content "$state.l470.json" -Raw).Trim())"
    }
    else { Say "L471 INFO report-shots: the app wrote no result file at all" }
}
finally {
    if ($proc -and -not $proc.HasExited) { try { Stop-Process -Id $proc.Id -Force } catch { } }
    Remove-Item "$state.cmd" -ErrorAction SilentlyContinue
}

# the pictures themselves: named, non-empty, and listed in the log so a reader knows what to open
$need = @(
    'l470-01-list-owner.png',
    'l470-02-list-manager.png',
    'l470-03-party-picker.png',
    'l470-04-month-box.png',
    'l470-05-product-picker.png',
    'l470-06-excel-rows.png',
    'l470-07-csv-rows.png'
)
foreach ($n in $need) {
    $p = Join-Path $Out $n
    if (Test-Path $p) {
        $len = (Get-Item $p).Length
        if ($len -lt 5000) { Say "L471 FAIL report-shots: $n is only $len bytes, which is not a drawn window"; $script:fails++ }
        else { Say "L471 INFO report-shots: picture $n ($len bytes)" }
    }
    else { Say "L471 FAIL report-shots: picture $n was not written"; $script:fails++ }
}
foreach ($n in @('l470-statement.xlsx', 'l470-register.csv')) {
    $p = Join-Path $Out $n
    if (Test-Path $p) { Say "L471 INFO report-shots: exported file $n ($((Get-Item $p).Length) bytes)" }
    else { Say "L471 FAIL report-shots: exported file $n was not written"; $script:fails++ }
}

if ($script:fails -gt 0) { Say "L471 FAIL report-shots: $($script:fails) failure(s)"; exit 1 }
Say "L471 PASS report-shots: every picture was drawn, both files were written, and every step reported ok"
exit 0
