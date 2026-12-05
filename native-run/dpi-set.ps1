# l216: try to set the runner display scale (125 or 150 percent) for processes started AFTER this step, then prove it by reading the system DPI in a NEW process.
# Untested until a run shows it. If the readback does not match, this script exits 1 so the scaled run cannot pass by accident at 100%.
param([Parameter(Mandatory=$true)][ValidateSet(125,150)][int]$Scale)
$ErrorActionPreference='Continue'
$want=[int](96*$Scale/100); $steps=if($Scale -eq 125){1}else{2}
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
Write-Host "INFO dpi: before = $(ReadDpi) (want $want for $Scale%)"
$ok=$false
foreach($v in @($steps,-$steps,($steps+1),-($steps+1))){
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
