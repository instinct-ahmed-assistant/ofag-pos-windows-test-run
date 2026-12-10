# l216: try to set the runner display scale for processes started AFTER this step, then prove it by reading the system DPI in a NEW process.
# Untested until a run shows it. If the readback does not match, this script exits 1 so the scaled run cannot pass by accident at 100%.
# l446 (Main, 12:39 AM): 100 was not in the set, so the dpi (100) job of run 47936431183 died at this step before any app launched:
# 'The argument "100" does not belong to the set "125,150"'. The runner's own default is 96 DPI, which IS 100 percent, so the case is:
# if a new process already reads the wanted DPI, pass without touching the override; otherwise set the override that corresponds to the
# wanted DPI ((dpi-96)/24: 0 for 100, 1 for 125, 2 for 150) and prove it in a new process. 125 and 150 keep the values they had.
param([Parameter(Mandatory=$true)][ValidateSet(100,125,150)][int]$Scale)
$ErrorActionPreference='Continue'
$want=[int](96*$Scale/100); $steps=[int](($want-96)/24)
$src=@'
using System;using System.Runtime.InteropServices;
public static class DpiX{
 [DllImport("user32.dll",SetLastError=true)] public static extern bool SystemParametersInfo(uint a,int b,IntPtr c,uint d);
 [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
 [DllImport("user32.dll")] public static extern uint GetDpiForSystem();
}
'@
Add-Type -TypeDefinition $src
function ReadDpi(){ $child=@"
`$s=@'
$src
'@
Add-Type -TypeDefinition `$s; [void][DpiX]::SetProcessDPIAware(); [DpiX]::GetDpiForSystem()
"@
  $o=& pwsh -NoProfile -Command $child 2>&1; return ($o | Select-Object -Last 1) }
$cur=ReadDpi
Write-Host "INFO dpi: before = $cur (want $want for $Scale%)"
$ok=$false
if([string]$cur -eq [string]$want){
  $ok=$true
  Write-Host "PASS dpi: a new process already reads $want DPI, which is $Scale%, so no override is needed"
}
foreach($v in @($steps,-$steps,($steps+1),-($steps+1))){
  if($ok){ break }
  $r=[DpiX]::SystemParametersInfo(0x009F,$v,[IntPtr]::Zero,1); Start-Sleep -Seconds 3; $got=ReadDpi
  Write-Host "INFO dpi: SPI_SETLOGICALDPIOVERRIDE($v) returned $r; new-process system DPI = $got"
  if([string]$got -eq [string]$want){ $ok=$true; break }
}
if(-not $ok){
  # registry fallback (normally needs a sign-out, so it may not take effect in this session)
  Set-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name LogPixels -Value $want -Type DWord -ErrorAction SilentlyContinue
  Set-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name Win8DpiScaling -Value 1 -Type DWord -ErrorAction SilentlyContinue
  Start-Sleep -Seconds 2; $got=ReadDpi; Write-Host "INFO dpi: after registry fallback, new-process system DPI = $got"
  if([string]$got -eq [string]$want){ $ok=$true }
}
# l493 (Main, 12:31 PM): the app's compact layout needs a 1024x700 DIP window. At 125 percent that needs a work area of at least
# 1280x875 physical px, and the runner's default screen is 1024x768 - which is why the l493 run at 125 recorded an 819x614 DIP
# screen and a 655x459 DIP window, 369 DIP under the floor. The screen is set here, before any app launches, and proved in a NEW
# process. If the work area at this scale is under the floor this step exits 1, so a run that cannot hold the compact window can
# never pass by accident. POS_WINDOW_FLOOR=measure-under-floor leaves the runner's own screen alone and only records the numbers,
# for the separate measurement named «تحت الحد الأدنى»; it decides nothing.
$floorMode='enforce'; if($env:POS_WINDOW_FLOOR -eq 'measure-under-floor'){ $floorMode='measure' }
$minDipW=1024; $minDipH=700
if($floorMode -eq 'enforce'){
  if(Get-Command Set-DisplayResolution -ErrorAction SilentlyContinue){
    try{ Set-DisplayResolution -Width 1920 -Height 1080 -Force -ErrorAction Stop; Write-Host 'INFO screen: Set-DisplayResolution 1920x1080 returned ok' }
    catch{ Write-Host "WARN screen: Set-DisplayResolution failed: $($_.Exception.Message)" }
  } else { Write-Host 'WARN screen: Set-DisplayResolution is not available on this runner, so the screen stays as it is' }
} else { Write-Host 'INFO screen: POS_WINDOW_FLOOR=measure-under-floor, so the runner screen is left as it is (the «تحت الحد الأدنى» measurement)' }
Start-Sleep -Seconds 3
$screenChild=@'
Add-Type -AssemblyName System.Windows.Forms
$s=[System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$wa=[System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
"{0}x{1} {2}x{3}" -f $s.Width,$s.Height,$wa.Width,$wa.Height
'@
$so=& pwsh -NoProfile -Command $screenChild 2>&1; $sline=([string]($so | Select-Object -Last 1)).Trim()
Write-Host "INFO screen: new-process screen workarea = $sline"
$scrW=0;$scrH=0;$dipW=0;$dipH=0
try{ $sp=($sline -split '\s+'); $sb=($sp[0] -split 'x'); $wb=($sp[1] -split 'x'); $scrW=[int]$sb[0]; $scrH=[int]$sb[1]; $dipW=[int]$wb[0]; $dipH=[int]$wb[1] }catch{ Write-Host "WARN screen: could not read the new-process screen line [$sline]" }
# l496 (Main, 1:14 PM): the readback is ALREADY DIP, and dividing it again was my bug. The child is a plain pwsh + WinForms
# process, so it is DPI-unaware and Windows virtualises the screen for it: on the 1920x1080 screen at 120 DPI it reported
# 1536x864, which is 1920/1.25. The first version of this check then multiplied by 100/125 a second time (1536 -> 1228,
# 824 -> 659) and refused run 48531418508 whose screen was in fact big enough. The readback is now compared to the floor as
# it comes, and the physical size is printed beside it so the conversion is visible in the log rather than hidden in code.
$physW=[int][math]::Floor($dipW*$Scale/100); $physH=[int][math]::Floor($dipH*$Scale/100)
Write-Host "INFO screen: at $Scale% the work area is $dipW x $dipH DIP (about $physW x $physH physical) against the app's floor of $minDipW x $minDipH DIP"
$screenOk=($dipW -ge $minDipW -and $dipH -ge $minDipH)
if($screenOk){ Write-Host "PASS screen: the work area at $Scale% holds the compact window ($dipW x $dipH DIP >= $minDipW x $minDipH DIP)" }
elseif($floorMode -eq 'measure'){
  Write-Host "INFO screen: [تحت الحد الأدنى] the work area at $Scale% is $dipW x $dipH DIP, under the $minDipW x $minDipH DIP floor - this is the under-the-floor measurement and it decides nothing" }
else { Write-Host "WINDOW-FLOOR-NOT-MET: the work area at $Scale% is $dipW x $dipH DIP, under the $minDipW x $minDipH DIP the compact layout needs, so this run cannot judge the compact layout"; exit 1 }
Add-Type -AssemblyName System.Windows.Forms
$b=[System.Windows.Forms.SystemInformation]::VirtualScreen; Write-Host "INFO dpi: virtual screen $($b.Width)x$($b.Height)"
if($ok){ Write-Host "PASS dpi: system DPI is $want ($Scale%) for new processes" } else { Write-Host "DPI-NOT-APPLIED: the runner display scale could not be set to $Scale%; this run is NOT a scaled run"; exit 1 }
