# Temporary: can this runner be put on a screen big enough for a 1024x700 DIP window at 125 percent?
Add-Type -AssemblyName System.Windows.Forms
function Show($t){ $s=[System.Windows.Forms.Screen]::PrimaryScreen; Write-Host "PROBE $t screen=$($s.Bounds.Width)x$($s.Bounds.Height) workarea=$($s.WorkingArea.Width)x$($s.WorkingArea.Height)" }
Show 'before'
Write-Host "PROBE Set-DisplayResolution available: $([bool](Get-Command Set-DisplayResolution -ErrorAction SilentlyContinue))"
Write-Host "PROBE qres present: $(Test-Path C:\Windows\qres.exe)"
Write-Host "PROBE AppliedDPI: $((Get-ItemProperty 'HKCU:\Control Panel\Desktop\WindowMetrics' -ErrorAction SilentlyContinue).AppliedDPI)"
if(Get-Command Set-DisplayResolution -ErrorAction SilentlyContinue){
  try{ Set-DisplayResolution -Width 1920 -Height 1080 -Force -ErrorAction Stop; Write-Host 'PROBE Set-DisplayResolution returned ok' }
  catch{ Write-Host "PROBE Set-DisplayResolution failed: $($_.Exception.Message)" }
  Start-Sleep -Seconds 3; Show 'after-setdisplayresolution'
}
$code=@'
using System;
using System.Runtime.InteropServices;
public class Disp {
  [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Ansi)]
  public struct DEVMODE {
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string dmDeviceName;
    public short dmSpecVersion, dmDriverVersion, dmSize, dmDriverExtra;
    public int dmFields;
    public int dmPositionX, dmPositionY, dmDisplayOrientation, dmDisplayFixedOutput;
    public short dmColor, dmDuplex, dmYResolution, dmTTOption, dmCollate;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string dmFormName;
    public short dmLogPixels;
    public int dmBitsPerPel, dmPelsWidth, dmPelsHeight, dmDisplayFlags, dmDisplayFrequency;
    public int dmICMMethod, dmICMIntent, dmMediaType, dmDitherType, dmReserved1, dmReserved2, dmPanningWidth, dmPanningHeight;
  }
  [DllImport("user32.dll")] public static extern int EnumDisplaySettings(string dev, int mode, ref DEVMODE dm);
  [DllImport("user32.dll")] public static extern int ChangeDisplaySettings(ref DEVMODE dm, int flags);
  public static int Set(int w, int h) {
    DEVMODE dm = new DEVMODE(); dm.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
    if (EnumDisplaySettings(null, -1, ref dm) == 0) return -1;
    dm.dmPelsWidth = w; dm.dmPelsHeight = h; dm.dmFields = 0x80000 | 0x100000;
    return ChangeDisplaySettings(ref dm, 0);
  }
  public static string Current() {
    DEVMODE dm = new DEVMODE(); dm.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
    if (EnumDisplaySettings(null, -1, ref dm) == 0) return "enum failed";
    return dm.dmPelsWidth + "x" + dm.dmPelsHeight;
  }
}
'@
try{ Add-Type -TypeDefinition $code -ErrorAction Stop }catch{ Write-Host "PROBE Add-Type failed: $($_.Exception.Message)" }
try{ Write-Host "PROBE devmode before: $([Disp]::Current())" }catch{}
try{ $r=[Disp]::Set(1920,1080); Write-Host "PROBE ChangeDisplaySettings returned $r" }catch{ Write-Host "PROBE ChangeDisplaySettings threw: $($_.Exception.Message)" }
Start-Sleep -Seconds 3; Show 'after-changedisplaysettings'
try{ Write-Host "PROBE devmode after: $([Disp]::Current())" }catch{}
$wa=[System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
Write-Host ("PROBE at 125 percent the work area would be {0}x{1} DIP" -f [int]($wa.Width*100/120), [int]($wa.Height*100/120))
