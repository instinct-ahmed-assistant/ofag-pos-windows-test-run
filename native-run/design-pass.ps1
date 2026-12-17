# l510zm (Main, 10:15 AM, 17 December): a read-only visual pass over the cashier screen against the design standard. It changes nothing in the app: it opens
# the sell page on the build it is given, sets the window to the two sizes the standard names (1024x680 and 1440x900 at 100%), and at each size records the
# numbers a person would have to guess at by eye - the window the app actually gave, the height of a table row, the height of the smallest button, and whether
# the app's own layout reader found any cell cut off - and takes a picture.
#
# It is a measurement, not a gate: it reports and does not fail the build. The pictures are the evidence; the numbers are what makes the pictures checkable.
#
# Synthetic TRIAL data only.

param(
  [Parameter(Mandatory=$true)][string]$Exe,
  [Parameter(Mandatory=$true)][string]$OutDir
)

$ErrorActionPreference='Continue'
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$log=Join-Path $OutDir 'design-pass.log'
function Say($m){ $l=('{0:HH:mm:ss} {1}' -f (Get-Date),$m); Add-Content -Path $log -Value $l; Write-Output $l }
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes,System.Windows.Forms,System.Drawing
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
namespace OFAGDESIGN {
  public static class Win {
    [DllImport("user32.dll", SetLastError=true)] public static extern bool SetWindowPos(System.IntPtr hWnd, System.IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(System.IntPtr hWnd);
  }
}
"@
$AE=[System.Windows.Automation.AutomationElement]; $TS=[System.Windows.Automation.TreeScope]
function Shot($name){ try{ $b=[System.Windows.Forms.SystemInformation]::VirtualScreen; $bmp=New-Object System.Drawing.Bitmap $b.Width,$b.Height; $g=[System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($b.Left,$b.Top,0,0,$bmp.Size); $bmp.Save((Join-Path $OutDir ($name+'.png')),[System.Drawing.Imaging.ImageFormat]::Png); Say "SCREENSHOT $name.png" }catch{ Say "WARN screenshot $name failed: $($_.Exception.Message)" } }
function WinOf($procId,$secs){
  $c=New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$procId)
  $end=(Get-Date).AddSeconds($secs)
  do{ try{ $w=$AE::RootElement.FindFirst($TS::Children,$c); if($w){ return $w } }catch{}; Start-Sleep -Milliseconds 400 }while((Get-Date) -lt $end)
  return $null
}
function Ask($stateFile,$verb,$arg,$secs){
  try{
    Remove-Item "$stateFile.cmdresult" -ErrorAction SilentlyContinue
    Set-Content -Path "$stateFile.cmd" -Value "${verb}:${arg}" -Encoding UTF8
    $end=(Get-Date).AddSeconds($secs)
    do{ Start-Sleep -Milliseconds 300; if(Test-Path "$stateFile.cmdresult"){ return (Get-Content "$stateFile.cmdresult" -Raw).Trim() } }while((Get-Date) -lt $end)
    return ''
  }catch{ Say "WARN asking ${verb} failed: $($_.Exception.Message)"; return '' }
}
function AllOf($root,$type){
  try{ return @($root.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,$type)))) }catch{ return @() }
}
function Rect($e){ try{ return $e.Current.BoundingRectangle }catch{ return $null } }

$data=Join-Path $OutDir 'designData'
$state=Join-Path $OutDir 'design.json'
New-Item -ItemType Directory -Force -Path $data | Out-Null
$env:OFAG_TRIAL_BASE=$data
$env:POS_UI_STATE=$state
$p=Start-Process -FilePath $Exe -PassThru
$w=WinOf $p.Id 90
Say "CHECK the app started: $(if($w){'window'}else{'timeout'})"
if(-not $w){ 'VERDICT FAILED' | Set-Content (Join-Path $OutDir 'VERDICT.txt'); exit 1 }
$so=Ask $state 'session' 'owner:PwDesign123456' 40
Say "INFO sign-in: [$so]"
$sb=Ask $state 'seedbiz' '' 60
Say "INFO synthetic stock: [$sb]"
try{ [void][OFAGDESIGN.Win]::SetForegroundWindow([IntPtr]$w.Current.NativeWindowHandle) }catch{}
Start-Sleep -Milliseconds 1200

$results=@()
foreach($size in @(@(1024,680,'1024x680'),@(1440,900,'1440x900'))){
  $cw=$size[0]; $ch=$size[1]; $tag=$size[2]
  $hw=[IntPtr]$w.Current.NativeWindowHandle
  $moved=$false
  try{ $moved=[OFAGDESIGN.Win]::SetWindowPos($hw,[IntPtr]::Zero,0,0,$cw,$ch,0x16) }catch{ Say "WARN SetWindowPos threw: $($_.Exception.Message)" }
  Start-Sleep -Milliseconds 2000
  $r=Rect $w
  $gotW=if($r){ [int][math]::Round($r.Width) } else { -1 }
  $gotH=if($r){ [int][math]::Round($r.Height) } else { -1 }
  Say "MEASURE $tag window: asked ${cw}x${ch}, moved=$moved, the window now reports ${gotW}x${gotH} (outer size includes the title bar)"
  Shot "design-$tag-sell"

  # the row pitch of the stock list on the sell page, measured between the tops of the first two rows
  $rows=@()
  foreach($gridId in @('StockGrid','ProductGrid')){
    $g=$null
    try{ $g=$w.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,$gridId))) }catch{}
    if($g){ $rows=@($g.FindAll($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem)))); if($rows.Count -ge 2){ Say "MEASURE $tag rows read from $gridId"; break } }
  }
  $pitch=-1
  if($rows.Count -ge 2){ $r1=Rect $rows[0]; $r2=Rect $rows[1]; if($r1 -and $r2){ $pitch=[int][math]::Round($r2.Y-$r1.Y) } }
  $rowH=-1
  if($rows.Count -ge 1){ $r0=Rect $rows[0]; if($r0){ $rowH=[int][math]::Round($r0.Height) } }
  Say "MEASURE $tag table rows: $($rows.Count) rows, first row height $rowH, pitch between rows $pitch (standard asks 44)"

  # the smallest button on the screen, because the standard asks for a 32px minimum target in a desktop app
  $btns=AllOf $w ([System.Windows.Automation.ControlType]::Button)
  $heights=@(); foreach($b in $btns){ $br=Rect $b; if($br -and $br.Height -gt 0){ $heights+=[int][math]::Round($br.Height) } }
  $minH=if($heights.Count -gt 0){ ($heights | Measure-Object -Minimum).Minimum } else { -1 }
  $small=@($heights | Where-Object { $_ -lt 32 }).Count
  Say "MEASURE $tag buttons: $($btns.Count) buttons, smallest $minH px tall, $small under the 32px floor (standard asks 32 minimum)"

  # what the app's own layout reader says is cut off on the page that is showing
  Start-Sleep -Milliseconds 800
  $clipped='not read'
  try{ $js=Get-Content $state -Raw | ConvertFrom-Json; $clipped=[string]($js.clipped -join ' | ') }catch{ Say "WARN could not read the state file: $($_.Exception.Message)" }
  if($clipped -eq ''){ $clipped='none' }
  Say "MEASURE $tag clipped cells, as the app reports them: [$clipped]"
  $results+=("$tag window=${gotW}x${gotH} rowHeight=$rowH rowPitch=$pitch smallestButton=$minH buttonsUnder32=$small clipped=[$clipped]")
}

foreach($line in $results){ Say "RESULT $line" }
try{ if(-not $p.HasExited){ Stop-Process -Id $p.Id -Force } }catch{}
"VERDICT MEASURED" | Set-Content -Path (Join-Path $OutDir 'VERDICT.txt') -Encoding UTF8
Say 'VERDICT MEASURED (this is a measurement, not a gate)'
exit 0
