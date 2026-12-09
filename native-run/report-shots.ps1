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
$script:cleanupCalls = 0
$script:windowReadFailed = $false
function Say($m) { Write-Host $m }

# l472: what the app's own process has open right now. A dialog nobody closed is the one thing a blocked run cannot report
# about itself, so the driver asks the window system directly.
# l474 (Main, 12:35 AM): the class is registered here, at load time, before anything asks for a window list. Until l473 it was
# registered only inside Show-AppWindows, which the readiness loop never reached: every read threw, the catch answered with an
# empty list, and a run that could not read a window was reported as an app that had none.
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
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassNameW(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    // "class|title" for every visible top-level window of that process: a readiness check needs the class, because a
    // dialog is also a visible top-level window and was mistaken for the main window once already.
    public static string[] Windows(uint me) {
        List<string> found = new List<string>();
        EnumWindows(delegate(IntPtr h, IntPtr l) {
            uint pid;
            GetWindowThreadProcessId(h, out pid);
            if (pid == me && IsWindowVisible(h)) {
                StringBuilder t = new StringBuilder(512);
                GetWindowTextW(h, t, t.Capacity);
                StringBuilder c = new StringBuilder(256);
                GetClassNameW(h, c, c.Capacity);
                found.Add(c.ToString() + "|" + t.ToString());
            }
            return true;
        }, IntPtr.Zero);
        return found.ToArray();
    }
    public static string Titles(uint me) {
        List<string> found = new List<string>();
        foreach (string w in Windows(me)) {
            string[] parts = w.Split(new char[] { '|' }, 2);
            found.Add(parts.Length > 1 && parts[1].Length > 0 ? parts[1] : "(" + parts[0] + ")");
        }
        return found.Count == 0 ? "(no visible window)" : string.Join(" / ", found.ToArray());
    }
}
'@
Add-Type -TypeDefinition $sig -ErrorAction Stop
if (-not ('L472Win' -as [type])) {
    Say "L471 FAIL report-shots: the window class L472Win did not register, so the app's windows cannot be read at all"
    exit 1
}

function Show-AppWindows($procId) {
    try { return [L472Win]::Titles([uint32]$procId) }
    catch { return "(could not list the app's windows: $($_.Exception.Message))" }
}

# "class|title" rows for the app's visible windows, and the one condition that means the app is actually up
# l474: a failed read is never an empty list. It says so once, counts as a failure, and returns $null so the caller stops
# instead of reporting an app with no window.
function AppWindows($procId) {
    if (-not ('L472Win' -as [type])) {
        if (-not $script:windowReadFailed) { $script:windowReadFailed = $true; Say "L471 FAIL report-shots: the window class is not registered, so the app's windows cannot be read at all"; $script:fails++ }
        return $null
    }
    try { return @([L472Win]::Windows([uint32]$procId)) }
    catch {
        if (-not $script:windowReadFailed) { $script:windowReadFailed = $true; Say "L471 FAIL report-shots: the app's windows could not be read at all: $($_.Exception.Message)"; $script:fails++ }
        return $null
    }
}

# l473 (Main, 12:26 AM): the process's main-window handle being non-zero was the wrong readiness condition. The TRIAL start banner is a #32770
# dialog, it is the process's main window handle while it is open, and the app has no main window or command timer
# behind it. Ready means a real application window: a WPF class (HwndWrapper*), a title of its own, and not the dialog.
function RealMainWindow($windows) {
    foreach ($w in $windows) {
        $parts = $w -split '\|', 2
        $cls = $parts[0]
        $title = if ($parts.Count -gt 1) { $parts[1] } else { '' }
        if ($cls -like 'HwndWrapper*' -and $title -and $title -ne 'TRIAL') { return $w }
    }
    return $null
}

# l244 pattern, taken from native-run/trial-l118-fresh.ps1 unchanged: close stray native dialogs with Win32 only (no UI
# Automation), then verify by enumerating again. $script:p is the app process.
Add-Type -Namespace W32 -Name D -MemberDefinition '[System.Runtime.InteropServices.DllImport("user32.dll",CharSet=System.Runtime.InteropServices.CharSet.Unicode)] public static extern System.IntPtr FindWindowEx(System.IntPtr p,System.IntPtr a,string cls,string title); [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(System.IntPtr h,out uint pid); [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool PostMessage(System.IntPtr h,uint m,System.IntPtr w,System.IntPtr l); [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool IsWindowVisible(System.IntPtr h);'
function Win32Dialogs(){ $o=@(); $h=[System.IntPtr]::Zero; for($i=0;$i -lt 30;$i++){ $h=[W32.D]::FindWindowEx([System.IntPtr]::Zero,$h,'#32770',$null); if($h -eq [System.IntPtr]::Zero){ break }; $pid2=[uint32]0; [void][W32.D]::GetWindowThreadProcessId($h,[ref]$pid2); if($pid2 -eq [uint32]$script:p.Id -and [W32.D]::IsWindowVisible($h)){ $o+=$h } }; return $o }
function Win32CloseDialogs($tag){ $script:cleanupCalls++; $loud = (($script:cleanupCalls % 10) -eq 1); try{ $n0=@(Win32Dialogs).Count; for($k=0;$k -lt 5;$k++){ $d=@(Win32Dialogs); if($d.Count -eq 0){ break }; foreach($h in $d){ [void][W32.D]::PostMessage($h,0x0010,[System.IntPtr]::Zero,[System.IntPtr]::Zero) }; Start-Sleep -Milliseconds 700 }
    $left=@(Win32Dialogs).Count; if($left -gt 0){ Say "L471 FAIL report-shots: a dialog is still open after WM_CLOSE ($tag; before=$n0 after=$left)"; $script:fails++ } elseif($loud){ Say "L471 INFO report-shots: dialog cleanup ($tag): dialogs before=$n0, none left (check $($script:cleanupCalls))" } }catch{ if($loud){ Say "L471 INFO report-shots: dialog cleanup ${tag}: $($_.Exception.Message)" } } }

if (-not $Exe) {
    $hit = Get-ChildItem -Path (Get-Location) -Filter 'OneForAllGood.Pharmacy.TRIAL.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($hit) { $Exe = $hit.FullName }
}
if (-not $Exe -or -not (Test-Path $Exe)) { Say "L471 FAIL report-shots: no TRIAL exe given and none found under $(Get-Location)"; exit 1 }
# l478 (Main, 12:48 AM): the build name is the file's own name, not the path it sits in. A production exe inside a folder
# called trial used to pass this check because the whole path was matched.
$exeName = Split-Path -Leaf $Exe
if ($exeName -notmatch 'TRIAL') { Say "L471 FAIL report-shots: the file [$exeName] is not the TRIAL build, and the command channel exists only in TRIAL (the folder is not checked)"; exit 1 }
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
    $script:p = Start-Process -FilePath $Exe -PassThru
    $proc = $script:p
    Say "L471 INFO report-shots: started pid $($proc.Id), waiting for a real main window (a dialog is not one)"
    $end = (Get-Date).AddSeconds(120)
    $stable = 0
    $wins = @()
    $readFailed = $false
    while ((Get-Date) -lt $end) {
        # l474: never faster than one check every 500 ms, and the cleanup line is printed once every ten checks
        Start-Sleep -Milliseconds 500
        try { $proc.Refresh() } catch { }
        if ($proc.HasExited) { break }
        Win32CloseDialogs 'while-waiting'
        # l475: an empty result and a failed read are different things, and PowerShell hands both back as $null when a
        # function outputs nothing. The failure is read from the flag AppWindows sets, never from the return value, and
        # @() makes "no window yet" an empty list so the loop can keep waiting.
        $w = AppWindows $proc.Id
        if ($script:windowReadFailed) { $readFailed = $true; break }
        $wins = @($w)
        if (RealMainWindow $wins) { $stable++; if ($stable -ge 2) { break } } else { $stable = 0 }
    }
    if ($readFailed) {
        Say "L471 FAIL report-shots: the driver cannot read the app's windows at all, so this run says nothing about whether the app is up"
        exit 1
    }
    $shown = if ($wins.Count -eq 0) { '(none)' } else { $wins -join ' / ' }
    Say "L471 INFO report-shots: the app's windows: $shown"
    if ($proc.HasExited) { Say "L471 FAIL report-shots: the app exited before it showed a main window (exit $($proc.ExitCode))"; exit 1 }
    $mainWin = RealMainWindow $wins
    if (-not $mainWin) { Say "L471 FAIL report-shots: the app showed no real main window in 120 s (a dialog is not one)"; exit 1 }
    Say "L471 INFO report-shots: main window is up: $mainWin"
    # l473: and no dialog is left open before the command is written, so nothing can swallow it
    Win32CloseDialogs 'before-the-command'
    Start-Sleep -Seconds 3

    Set-Content -Path "$state.cmd" -Value ("l470:" + $Out) -Encoding UTF8
    $json = $null
    $last = $null
    $end = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $end) {
        Start-Sleep -Milliseconds 700
        if (Test-Path "$state.l470.json") {
            try { $json = Get-Content "$state.l470.json" -Raw | ConvertFrom-Json } catch { $json = $null }
            # l476: the app rewrites this file after every step, so the first time it parses is not the end of the run.
            # l477 (the app owner's contract, 12:40 AM): phase "finished" is written first and then one more row, "the run
            # ended", is flushed; stopping at phase would read a file that is missing its last row. And a run that failed
            # inside the app still reaches phase "finished" with a fault, so the phase is not a verdict either.
            if ($json) {
                $last = $json
                if (@($json.l471 | Where-Object { $_.step -eq 'the run ended' }).Count -gt 0) { break }
            }
        }
        try { $proc.Refresh() } catch { }
        if ($proc.HasExited) { Say "L471 FAIL report-shots: the app exited while the pictures were being taken"; break }
    }
    if ($json -and -not (@($json.l471 | Where-Object { $_.step -eq 'the run ended' }).Count -gt 0)) { $json = $null }
    if (-not $json) {
        $where = if ($last) { "the last trace reached phase [$($last.phase)] with $($last.l471.Count) step(s) and no 'the run ended' row" } else { "no trace file was ever written" }
        Say "L471 FAIL report-shots: no finished result from the app in $TimeoutSeconds s ($where; looked for $state.l470.json)"
        if (Test-Path "$state.l470.json") { Say "L471 INFO report-shots: the last trace the app wrote, as it stands on disk: $(Get-Content "$state.l470.json" -Raw)" }
        $script:fails++
    }
    else {
        foreach ($s in $json.l471) {
            if ($s.ok) { Say ("L471 PASS report-shots: {0} - {1}" -f $s.step, $s.detail) }
            else { Say ("L471 FAIL report-shots: {0} - {1}" -f $s.step, $s.detail); $script:fails++ }
        }
        if ($json.fault) { Say "L471 FAIL report-shots: the app recorded a fault: $($json.fault)" }
        if ($json.phase) { Say "L471 INFO report-shots: the run reached phase [$($json.phase)]" }
        # l477: the verdict is the rows and the fault, never the phase: no step may report ok=false and the fault must be empty
        # the summary row "the run ended" is itself ok=false whenever anything failed, so it is not counted as a step
        $anyBad = @($json.l471 | Where-Object { -not $_.ok }).Count
        $bad = @($json.l471 | Where-Object { (-not $_.ok) -and ($_.step -ne 'the run ended') }).Count
        $faulted = [bool]$json.fault
        Say ("L471 INFO report-shots: verdict {0} - steps={1} failed={2} fault={3}" -f $(if (($anyBad -eq 0) -and (-not $faulted)) { 'passed' } else { 'failed' }), $json.l471.Count, $bad, $(if ($faulted) { 'yes' } else { 'none' }))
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
