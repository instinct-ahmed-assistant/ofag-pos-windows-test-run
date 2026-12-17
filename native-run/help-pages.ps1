# l510zz (Main, 4:37 PM, 17 December): the two pages of the help window, photographed on the bytes the download actually serves.
#
# This drives the app the way a person does - the About button on the screen a new install shows, then the tabs - because the shipping bytes carry no
# command channel at all (that is what hooks-absent proves). So nothing here may depend on the state channel: if a step needs one, it is the wrong step.
#
# It also reads the pages: the header must name github.com and must not name our repository path, and the printing page must say the corrected wording.
# Synthetic TRIAL data only. Nothing is installed, nothing is written outside the run.

param(
  [Parameter(Mandatory=$true)][string]$Exe,
  [Parameter(Mandatory=$true)][string]$OutDir
)

$ErrorActionPreference='Continue'
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$log=Join-Path $OutDir 'help-pages.log'
function Say($m){ $l=('{0:HH:mm:ss} {1}' -f (Get-Date),$m); Add-Content -Path $log -Value $l; Write-Output $l }
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes,System.Windows.Forms,System.Drawing
$AE=[System.Windows.Automation.AutomationElement]; $TS=[System.Windows.Automation.TreeScope]
$script:fails=0
function Fail($m){ Say "FAIL $m"; $script:fails++ }
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
namespace OFAGHELP {
  public static class M {
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, IntPtr e);
  }
}
"@
function Press($el){
  # l510zz: press it the way the automation client presses it; if the element exposes no pattern, click its middle, which is what a person does.
  try{ $iv=$el.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern); $iv.Invoke(); return 'invoked' }catch{}
  try{ $r=$el.Current.BoundingRectangle; if($r.Width -gt 0){
      [OFAGHELP.M]::SetCursorPos([int]($r.X+$r.Width/2),[int]($r.Y+$r.Height/2)) | Out-Null
      [OFAGHELP.M]::mouse_event(0x0002,0,0,0,[IntPtr]::Zero); [OFAGHELP.M]::mouse_event(0x0004,0,0,0,[IntPtr]::Zero)
      return 'clicked' } }catch{}
  return 'not_pressed'
}
function Shot($name,$r){
  try{
    $bmp=New-Object System.Drawing.Bitmap ([int]$r.Width),([int]$r.Height)
    $g=[System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen([int]$r.X,[int]$r.Y,0,0,$bmp.Size)
    $bmp.Save((Join-Path $OutDir ($name+'.png')),[System.Drawing.Imaging.ImageFormat]::Png)
    Say "SCREENSHOT $name.png is the window as it opens: $([int]$r.Width)x$([int]$r.Height) at $([int]$r.X),$([int]$r.Y)"
  }catch{ Fail "the picture $name could not be taken: $($_.Exception.Message)" }
}
function TextOf($root){
  try{
    $els=$root.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Text)))
    return (($els | ForEach-Object { $_.Current.Name }) -join ' | ')
  }catch{ return '' }
}

$p=Start-Process -FilePath $Exe -PassThru
$w=$null; $end=(Get-Date).AddSeconds(120)
do{
  Start-Sleep -Milliseconds 500
  try{ $c=New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$p.Id); $w=$AE::RootElement.FindFirst($TS::Children,$c) }catch{}
}while(-not $w -and (Get-Date) -lt $end)
if(-not $w){ Fail "the app opened no window in 120 seconds"; "VERDICT FAILED fails=$script:fails" | Set-Content -Path (Join-Path $OutDir 'VERDICT.txt') -Encoding UTF8; exit 1 }
Say "CHECK the app started: [$($w.Current.Name)]"
Start-Sleep -Seconds 4

# l510zz: the first window on a machine that has never run the program is not the sign-in screen, so this run records what a person can actually press
# there before it tries to press anything. The tree goes into the log and into a file beside it, so the next step is written against the real screen.
try{
  $all=$w.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition)
  $lines=@()
  foreach($e in $all){
    $ct=''; $id=''; $nm=''; $en=''
    try{ $ct=[string]$e.Current.ControlType.ProgrammaticName }catch{}
    try{ $id=[string]$e.Current.AutomationId }catch{}
    try{ $nm=[string]$e.Current.Name }catch{}
    try{ $en=[string]$e.Current.IsEnabled }catch{}
    if($ct -match 'Button|Edit|Text|Tab|Window|Pane|Hyperlink|MenuItem'){ $lines+=("$ct id=[$id] enabled=$en name=[$($nm.Substring(0,[Math]::Min(70,$nm.Length)))]") }
  }
  $lines | Set-Content -Path (Join-Path $OutDir 'first-window-tree.txt') -Encoding UTF8
  Say "TREE the first window carries $($lines.Count) controls a person could see; the full list is first-window-tree.txt"
  foreach($l in $lines){ Say "TREE $l" }
}catch{ Say "WARN could not read the first window's tree: $($_.Exception.Message)" }

# l510zz: on a machine that has never run the program the first thing on screen is the trial notice, with one button on it. A person presses it; the
# proof does the same, then looks for the About button on the screen underneath.
try{
  $okc=New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,'OK')
  $ok=$w.FindFirst($TS::Descendants,$okc)
  if($ok){ Say "CHECK the trial notice is on screen and is being dismissed: $(Press $ok)"; Start-Sleep -Seconds 3 } else { Say "INFO no trial notice on screen" }
  # l510zz: the notice is its own window, so the handle held from before the click belongs to a window that is now gone. The screen underneath is a new
  # top-level window of the same process, and that is where the About button lives.
  $end=(Get-Date).AddSeconds(40)
  do{
    Start-Sleep -Milliseconds 500
    try{
      $c9=New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$p.Id)
      $cands=$AE::RootElement.FindAll($TS::Children,$c9)
      foreach($cw in $cands){ if($cw.Current.NativeWindowHandle -ne $w.Current.NativeWindowHandle){ $w=$cw; Say "CHECK the window after the notice is [$($cw.Current.Name)]" } }
    }catch{}
  }while((Get-Date) -lt $end -and $w.Current.NativeWindowHandle -eq 0)
}catch{ Say "WARN could not dismiss the trial notice: $($_.Exception.Message)" }

$cond=New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,'LoginAbout')
$btn=$null; $end=(Get-Date).AddSeconds(60)
do{ try{ $btn=$w.FindFirst($TS::Descendants,$cond) }catch{}; if(-not $btn){ Start-Sleep -Milliseconds 500 } }while(-not $btn -and (Get-Date) -lt $end)
if(-not $btn){
  Fail "the screen a new install shows carries no About button (id LoginAbout), so a person cannot reach the help window at all"
  try{
    $all2=$w.FindAll($TS::Descendants,[System.Windows.Automation.Condition]::TrueCondition)
    foreach($e in $all2){ $ct=''; $id=''; $nm=''; try{ $ct=[string]$e.Current.ControlType.ProgrammaticName }catch{}; try{ $id=[string]$e.Current.AutomationId }catch{}; try{ $nm=[string]$e.Current.Name }catch{}; if($ct -match 'Button|Edit|Text|Tab|Hyperlink|MenuItem'){ Say "TREE after-dismiss $ct id=[$id] name=[$($nm.Substring(0,[Math]::Min(70,$nm.Length)))]" } }
  }catch{}
}
else{
  try{ $iv=$btn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern); $iv.Invoke(); Say "CHECK the About button was pressed, the way a person presses it" }catch{ Fail "the About button could not be pressed: $($_.Exception.Message)" }
}
Start-Sleep -Seconds 3

$hw=$null; $end=(Get-Date).AddSeconds(30)
do{
  Start-Sleep -Milliseconds 500
  try{
    $c1=New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$p.Id)
    $c2=New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,'المساعدة وحول البرنامج')
    $and=New-Object System.Windows.Automation.AndCondition($c1,$c2)
    $hw=$AE::RootElement.FindFirst($TS::Children,$and)
  }catch{}
}while(-not $hw -and (Get-Date) -lt $end)
if(-not $hw){
  Fail "the help window did not open from the About button"
  try{ if(-not $p.HasExited){ Stop-Process -Id $p.Id -Force } }catch{}
  "VERDICT FAILED fails=$script:fails" | Set-Content -Path (Join-Path $OutDir 'VERDICT.txt') -Encoding UTF8
  exit 1
}
Say "CHECK the help window opened: [$($hw.Current.Name)]"
Start-Sleep -Seconds 2

$r=$hw.Current.BoundingRectangle
Say "MEASURE the help window as it opens: $([int]$r.Width)x$([int]$r.Height) at $([int]$r.X),$([int]$r.Y)"
Shot 'help-01-privacy' $r

$t1=TextOf $hw
if($t1 -match 'github\.com'){ Say "PASS the header names the domain (github.com)" } else { Fail "the header does not name github.com" }
if($t1 -match 'ofag-pos-windows-test-run'){ Fail "the header still names our repository path" } else { Say "PASS the header does not name the repository path" }
if($t1 -match '1\.0\.\d+\.\d+'){ Say "PASS the page states a version: $($Matches[0])" } else { Fail "the page states no version" }
if($t1 -match 'ما يتصل به البرنامج'){ Say "PASS the privacy page is showing" } else { Fail "the privacy page's heading is not on screen" }

# the second page, selected the way a person selects it
$tab=$null
try{
  $tabs=$hw.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::TabItem)))
  foreach($t in $tabs){ if($t.Current.Name -match 'الطباعة'){ $tab=$t } }
}catch{}
if(-not $tab){ Fail "no tab named الطباعة in the help window" }
else{
  try{ $sel=$tab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern); $sel.Select(); Say "CHECK the printing page was selected by its own tab" }catch{ Fail "the printing tab could not be selected: $($_.Exception.Message)" }
}
Start-Sleep -Seconds 2
Shot 'help-02-printing' $r
$t2=TextOf $hw
if($t2 -match 'خمس إجابات وورقة واحدة'){ Say "PASS the printing page says five answers and one sheet" } else { Fail "the printing page does not carry the corrected wording (خمس إجابات وورقة واحدة)" }
if($t2 -match 'اسم الطابعة'){ Say "PASS the printing page asks for the printer's name" } else { Fail "the printing page does not ask for the printer's name" }
if($t2 -match '58' -and $t2 -match '80'){ Say "PASS the printing page asks for the paper width, naming 58 and 80" } else { Fail "the printing page does not name the paper widths" }

try{ if(-not $p.HasExited){ Stop-Process -Id $p.Id -Force } }catch{}
if($script:fails -eq 0){ "VERDICT PASSED fails=0" | Set-Content -Path (Join-Path $OutDir 'VERDICT.txt') -Encoding UTF8; Say 'VERDICT PASSED fails=0'; exit 0 }
"VERDICT FAILED fails=$script:fails" | Set-Content -Path (Join-Path $OutDir 'VERDICT.txt') -Encoding UTF8
Say "VERDICT FAILED fails=$script:fails"
exit 1
