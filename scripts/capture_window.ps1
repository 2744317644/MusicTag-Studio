param(
  [string]$Exe = "E:\Code\MusicTag\dist\MusicTagStudio-0.1.0-windows-x64\music_tag_studio.exe",
  [string]$Out = "E:\Code\MusicTag\docs\screenshots\windows-phase3.png",
  [int]$WaitSeconds = 8
)

Add-Type -AssemblyName System.Drawing
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class WinCap {
  [StructLayout(LayoutKind.Sequential)]
  public struct RECT { public int Left, Top, Right, Bottom; }
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int command);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
}
"@

[WinCap]::SetProcessDPIAware() | Out-Null
$process = Start-Process -FilePath $Exe -WorkingDirectory (Split-Path $Exe) -PassThru
try {
  Start-Sleep -Seconds $WaitSeconds
  $process.Refresh()
  $handle = $process.MainWindowHandle
  if ($handle -eq [IntPtr]::Zero) { throw "No visible main window" }
  # Bring the app to the foreground; never capture whatever else happens to be on screen.
  [WinCap]::ShowWindow($handle, 9) | Out-Null
  [WinCap]::SetForegroundWindow($handle) | Out-Null
  Start-Sleep -Milliseconds 1200
  $foreground = [WinCap]::GetForegroundWindow()
  if ($foreground -ne $handle) {
    throw "MusicTag Studio is not the foreground window; refusing to capture the wrong app"
  }
  $rect = New-Object WinCap+RECT
  [WinCap]::GetWindowRect($handle, [ref]$rect) | Out-Null
  $width = $rect.Right - $rect.Left
  $height = $rect.Bottom - $rect.Top
  $bitmap = New-Object System.Drawing.Bitmap $width, $height
  $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
  $graphics.CopyFromScreen($rect.Left, $rect.Top, 0, 0, $bitmap.Size)
  $directory = Split-Path $Out
  New-Item -ItemType Directory -Force -Path $directory | Out-Null
  $bitmap.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
  $graphics.Dispose()
  $bitmap.Dispose()
  Write-Output "saved $Out ($width x $height), title=$($process.MainWindowTitle)"
}
finally {
  if (-not $process.HasExited) { Stop-Process -Id $process.Id -Force }
}
