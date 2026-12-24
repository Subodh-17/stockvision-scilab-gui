param(
    [Parameter(Mandatory=$true)][string]$OutPath,
    [string]$TitleMatch = "StockVision V3 -- Quantitative",
    [int]$TimeoutMs = 15000
)

Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms
Add-Type @"
using System;
using System.Text;
using System.Runtime.InteropServices;

public class WinCap {
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }

    public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hWnd);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hwnd, IntPtr hdcBlt, uint nFlags);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);

    // Match the start of the full title: editors and browsers may also show "StockVision".
    public static IntPtr FindByTitle(string prefix) {
        IntPtr found = IntPtr.Zero;
        EnumWindows((hWnd, lParam) => {
            if (!IsWindowVisible(hWnd)) return true;
            StringBuilder sb = new StringBuilder(512);
            GetWindowText(hWnd, sb, sb.Capacity);
            string title = sb.ToString();
            if (!string.IsNullOrEmpty(title) && title.StartsWith(prefix, StringComparison.OrdinalIgnoreCase)) {
                if (IsIconic(hWnd)) { ShowWindow(hWnd, 9); System.Threading.Thread.Sleep(400); }   // minimised windows report no usable size
                RECT r;
                if (GetWindowRect(hWnd, out r) && (r.Right - r.Left) > 400 && (r.Bottom - r.Top) > 300) {
                    found = hWnd;
                    return false;
                }
            }
            return true;
        }, IntPtr.Zero);
        return found;
    }
}
"@

$sw = [System.Diagnostics.Stopwatch]::StartNew()
$hwnd = [IntPtr]::Zero
while ($sw.ElapsedMilliseconds -lt $TimeoutMs) {
    $hwnd = [WinCap]::FindByTitle($TitleMatch)
    if ($hwnd -ne [IntPtr]::Zero) { break }
    Start-Sleep -Milliseconds 150
}
if ($hwnd -eq [IntPtr]::Zero) {
    Write-Error "Window matching '$TitleMatch' not found within ${TimeoutMs}ms"
    exit 1
}

[void][WinCap]::ShowWindow($hwnd, 9)
[void][WinCap]::SetForegroundWindow($hwnd)
Start-Sleep -Milliseconds 500

$rect = New-Object WinCap+RECT
[void][WinCap]::GetWindowRect($hwnd, [ref]$rect)
$w = $rect.Right - $rect.Left
$h = $rect.Bottom - $rect.Top
if ($w -le 0 -or $h -le 0) {
    Write-Error "Invalid window dimensions: ${w}x${h}"
    exit 2
}

$bmp = New-Object System.Drawing.Bitmap($w, $h)
$gfx = [System.Drawing.Graphics]::FromImage($bmp)
try {
    $hdc = $gfx.GetHdc()
    $pwOk = [WinCap]::PrintWindow($hwnd, $hdc, 2)
    $gfx.ReleaseHdc($hdc)
    if (-not $pwOk) {
        $gfx.CopyFromScreen($rect.Left, $rect.Top, 0, 0, $bmp.Size)
    }
} finally {
    $gfx.Dispose()
}

# Detect nearly blank PrintWindow capture (some Java Swing surfaces return solid white/black)
$pxSample = 0
$nonBg = 0
$c0 = $bmp.GetPixel([int]($w / 2), [int]($h / 2))
for ($sy = 1; $sy -le 8; $sy++) {
    for ($sx = 1; $sx -le 8; $sx++) {
        $px = $bmp.GetPixel([int]($w * $sx / 9), [int]($h * $sy / 9))
        $pxSample++
        if ([Math]::Abs($px.R - $c0.R) + [Math]::Abs($px.G - $c0.G) + [Math]::Abs($px.B - $c0.B) -gt 12) {
            $nonBg++
        }
    }
}
if ($nonBg -lt 4) {
    $gfx2 = [System.Drawing.Graphics]::FromImage($bmp)
    try {
        [void][WinCap]::SetForegroundWindow($hwnd)
        Start-Sleep -Milliseconds 250
        $gfx2.CopyFromScreen($rect.Left, $rect.Top, 0, 0, $bmp.Size)
    } finally {
        $gfx2.Dispose()
    }
}

$dir = Split-Path -Parent $OutPath
if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
$bmp.Save($OutPath, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Write-Host ("CAPTURED=" + $OutPath + " SIZE=" + $w + "x" + $h)
exit 0
