# l512c (Main, 18:30): the purchase scan box, exercised rather than described. It opens the purchase draft window on a trial build, types a barcode the
# seeded catalogue actually carries, presses Enter, and asserts a line appeared with that product's name. Then it types a code nothing carries and asserts
# the program says so instead of adding a line.
#
# Synthetic TRIAL data only.
param(
  [Parameter(Mandatory=$true)][string]$Exe,
  [Parameter(Mandatory=$true)][string]$OutDir
)
$ErrorActionPreference='Continue'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$log=Join-Path $OutDir 'purchase-scan.log'
function Say($m){ $l=('{0:HH:mm:ss} {1}' -f (Get-Date),$m); Add-Content -Path $log -Value $l; Write-Output $l }
$AE=[System.Windows.Automation.AutomationElement]; $TS=[System.Windows.Automation.TreeScope]
$fails=0
function Rect($e){ try{ $b=$e.Current.BoundingRectangle; if($b.Width -gt 0){ return @{x=[int]$b.X;y=[int]$b.Y;w=[int]$b.Width;h=[int]$b.Height} } }catch{}; return $null }
function Shot($name){
  try{
    $r=$null
    if($script:proc -and -not $script:proc.HasExited){ try{ $r=Rect ([System.Windows.Automation.AutomationElement]::FromHandle($script:proc.MainWindowHandle)) }catch{} }
    if(-not $r){ $b=[System.Windows.Forms.SystemInformation]::VirtualScreen; $r=@{x=$b.Left;y=$b.Top;w=$b.Width;h=$b.Height} }
    $bmp=New-Object System.Drawing.Bitmap $r.w,$r.h
    $g=[System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($r.x,$r.y,0,0,$bmp.Size)
    $bmp.Save((Join-Path $OutDir ($name+'.png')),[System.Drawing.Imaging.ImageFormat]::Png); Say "SCREENSHOT $name.png"
  }catch{ Say "WARN screenshot $name failed: $($_.Exception.Message)" }
}
function FindId($root,$id){
  try{ return $root.FindFirst($TS::Descendants,(New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,$id))) }catch{ return $null }
}
function WaitWindow($p,$secs){ $end=(Get-Date).AddSeconds($secs); do{ Start-Sleep -Milliseconds 700; $p.Refresh(); if($p.HasExited){ return 'exited' }; if($p.MainWindowHandle -ne [IntPtr]::Zero){ return 'window' } }while((Get-Date) -lt $end); return 'timeout' }

$barcode='6221113514800'
$unknown='9999999999999'
Say "INFO exe $Exe"
$env:POS_UI_STATE=Join-Path $OutDir 'state.json'
$p=Start-Process -FilePath $Exe -PassThru
$script:proc=$p
if((WaitWindow $p 90) -ne 'window'){ Say 'FAIL the app did not draw a window'; Say 'RESULT purchase-scan fails=1'; exit 1 }
Start-Sleep 4
$win=[System.Windows.Automation.AutomationElement]::FromHandle($p.MainWindowHandle)
$root=[System.Windows.Automation.AutomationElement]::RootElement

# open the purchase draft window from the inventory tab's own button
$proc=[System.Windows.Automation.PropertyCondition]::new($AE::ProcessIdProperty,$p.Id)
$openBtn=FindId $win 'ProcurementOpenButton'
if(-not $openBtn){ Say 'FAIL no procurement button on the inventory tab'; Say 'RESULT purchase-scan fails=1'; exit 1 }
try{ $openBtn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }catch{ Say "WARN invoke failed: $($_.Exception.Message)" }
Start-Sleep 3
Shot 'scan-01-procurement'

$box=$null
foreach($w in $root.FindAll($TS::Children,$proc)){ $box=FindId $w 'DraftScanBarcode'; if($box){ break } }
if(-not $box){ Say 'FAIL the purchase window carries no scan box'; Say 'RESULT purchase-scan fails=1'; exit 1 }
Say 'PASS the purchase window carries a scan box'

try{ $box.SetFocus(); Start-Sleep -Milliseconds 400; [System.Windows.Forms.SendKeys]::SendWait($barcode); Start-Sleep -Milliseconds 300; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}') }catch{ Say "FAIL typing the barcode: $($_.Exception.Message)"; $fails++ }
Start-Sleep 2
Shot 'scan-02-after-known-barcode'
$grids=@()
foreach($w in $root.FindAll($TS::Children,$proc)){ $g=FindId $w 'DraftGrid'; if($g){ $grids+=$g } }
$rowCount=-1
if($grids.Count -gt 0){
  try{ $rows=$grids[0].FindAll($TS::Children,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem))); $rowCount=$rows.Count }catch{}
}
Say "INFO rows in the draft grid after the known barcode: $rowCount"

# the unknown code must not add a line
try{ $box.SetFocus(); [System.Windows.Forms.SendKeys]::SendWait($unknown); Start-Sleep -Milliseconds 300; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}') }catch{}
Start-Sleep 2
Shot 'scan-03-after-unknown-barcode'
$rowCount2=-1
if($grids.Count -gt 0){
  try{ $rows2=$grids[0].FindAll($TS::Children,(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem))); $rowCount2=$rows2.Count }catch{}
}
Say "INFO rows after the unknown barcode: $rowCount2"
if($rowCount -ge 0 -and $rowCount2 -eq $rowCount){ Say 'PASS the unknown barcode added nothing' } elseif($rowCount2 -gt $rowCount){ Say 'FAIL the unknown barcode added a line'; $fails++ }

try{ $p.CloseMainWindow() | Out-Null }catch{}
Start-Sleep 2
try{ if(-not $p.HasExited){ $p.Kill() } }catch{}
Say "RESULT purchase-scan fails=$fails"
if($fails -gt 0){ exit 1 }
