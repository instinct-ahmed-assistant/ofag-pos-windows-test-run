# l369: render an XPS that the app itself wrote to PNG, one file per page. Runs in an STA
# apartment (pwsh -STA -File) because WPF rendering needs one. Prints PAGE lines, or ERROR.
param([Parameter(Mandatory=$true)][string]$In,[Parameter(Mandatory=$true)][string]$Out)
$ErrorActionPreference='Stop'
try{
  Add-Type -AssemblyName PresentationCore
  Add-Type -AssemblyName PresentationFramework
  Add-Type -AssemblyName ReachFramework
  Add-Type -AssemblyName WindowsBase
  $p=(Resolve-Path -LiteralPath $In).Path
  $doc=[System.Windows.Xps.Packaging.XpsDocument]::new($p,[System.IO.FileAccess]::Read)
  try{
    $seq=$doc.GetFixedDocumentSequence()
    $pag=$seq.DocumentPaginator
    $n=$pag.PageCount
    $dpi=150.0
    for($i=0;$i -lt $n;$i++){
      $page=$pag.GetPage($i)
      $sz=$page.Size
      $w=[int][math]::Ceiling($sz.Width/96.0*$dpi)
      $h=[int][math]::Ceiling($sz.Height/96.0*$dpi)
      $rt=New-Object System.Windows.Media.Imaging.RenderTargetBitmap($w,$h,$dpi,$dpi,[System.Windows.Media.PixelFormats]::Pbgra32)
      $rt.Render($page.Visual)
      $enc=New-Object System.Windows.Media.Imaging.PngBitmapEncoder
      $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($rt))
      $path=$(if($n -eq 1){$Out}else{[System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($Out),([System.IO.Path]::GetFileNameWithoutExtension($Out)+"-p$($i+1).png"))})
      $fs=[System.IO.File]::Open($path,[System.IO.FileMode]::Create)
      try{ $enc.Save($fs) } finally { $fs.Dispose() }
      Write-Output "PAGE $path ${w}x${h}"
    }
  } finally { $doc.Close() }
  exit 0
}catch{ Write-Output ("ERROR " + $_.Exception.Message); exit 1 }
