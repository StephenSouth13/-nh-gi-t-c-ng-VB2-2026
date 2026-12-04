# Ghi khung hình cửa sổ VS Code (chỉ cửa sổ, PrintWindow) đến khi có tệp dừng
param([int]$hwnd, [string]$dir, [int]$fps = 5)
Add-Type -TypeDefinition @'
using System;using System.Drawing;using System.Drawing.Imaging;using System.Runtime.InteropServices;
public class Cap{
 [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
 [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint f);
 [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
 public struct RECT{public int L,T,R,B;}
 public static Bitmap Grab(IntPtr h){ RECT r; GetWindowRect(h,out r); int w=r.R-r.L,ht=r.B-r.T; var bmp=new Bitmap(w,ht,PixelFormat.Format24bppRgb); using(var g=Graphics.FromImage(bmp)){ var dc=g.GetHdc(); PrintWindow(h,dc,2); g.ReleaseHdc(dc);} return bmp; }
}
'@ -ReferencedAssemblies System.Drawing
[Cap]::SetProcessDPIAware() | Out-Null
New-Item -ItemType Directory -Force $dir | Out-Null
$enc = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | ? MimeType -eq 'image/jpeg'
$ep = New-Object System.Drawing.Imaging.EncoderParameters 1
$ep.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter([System.Drawing.Imaging.Encoder]::Quality, [long]88)
$t0 = [DateTimeOffset]::Now.ToUnixTimeMilliseconds(); "$t0" | Set-Content "$dir\..\t0.txt"
$i = 0; $last = $null
while (-not (Test-Path "$dir\..\dung.txt")) {
  $b = [Cap]::Grab([IntPtr]$hwnd); $f = "$dir\f{0:D6}.jpg" -f $i; $b.Save($f, $enc, $ep); $b.Dispose(); $last = $f; $i++
  $target = $t0 + $i * (1000 / $fps)
  while ([DateTimeOffset]::Now.ToUnixTimeMilliseconds() -gt $target + (1000/$fps)) { Copy-Item $last ("$dir\f{0:D6}.jpg" -f $i); $i++; $target = $t0 + $i * (1000 / $fps) }
  $w = $target - [DateTimeOffset]::Now.ToUnixTimeMilliseconds(); if ($w -gt 0) { Start-Sleep -Milliseconds $w }
}
"frames $i"
