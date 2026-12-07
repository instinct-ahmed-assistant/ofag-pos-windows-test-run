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
Add-Type -AssemblyName System.Windows.Forms
$b=[System.Windows.Forms.SystemInformation]::VirtualScreen; Write-Host "INFO dpi: virtual screen $($b.Width)x$($b.Height)"
if($ok){ Write-Host "PASS dpi: system DPI is $want ($Scale%) for new processes" } else { Write-Host "DPI-NOT-APPLIED: the runner display scale could not be set to $Scale%; this run is NOT a scaled run"; exit 1 }
