# Windows input helpers for GUI-only remote desktop automation.
# Dot-source this file, inspect the visible windows, foreground the intended one,
# then send short chunks of text or explicit key chords.

if (-not ('RemoteDesktopSyncNative' -as [type])) {
    Add-Type @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

public static class RemoteDesktopSyncNative
{
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }

    [StructLayout(LayoutKind.Sequential)]
    public struct KEYBDINPUT
    {
        public ushort wVk;
        public ushort wScan;
        public uint dwFlags;
        public uint time;
        public IntPtr dwExtraInfo;
    }

    [StructLayout(LayoutKind.Explicit, Size = 40)]
    public struct INPUT
    {
        [FieldOffset(0)] public uint type;
        [FieldOffset(8)] public KEYBDINPUT ki;
    }

    public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern uint SendInput(uint nInputs, INPUT[] pInputs, int cbSize);

    [DllImport("user32.dll")]
    public static extern uint MapVirtualKey(uint uCode, uint uMapType);

    [DllImport("user32.dll")]
    public static extern bool SetForegroundWindow(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll")]
    public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);

    [DllImport("user32.dll")]
    public static extern bool SetCursorPos(int x, int y);

    [DllImport("user32.dll")]
    public static extern void mouse_event(uint dwFlags, uint dx, uint dy, uint dwData, UIntPtr dwExtraInfo);

    [DllImport("user32.dll")]
    public static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);

    [DllImport("user32.dll")]
    public static extern int GetWindowTextLength(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern bool IsWindowVisible(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);

    private const uint INPUT_KEYBOARD = 1;
    private const uint KEYEVENTF_KEYUP = 0x0002;
    private const uint KEYEVENTF_UNICODE = 0x0004;

    private static INPUT UnicodeKey(char c, bool up)
    {
        INPUT input = new INPUT();
        input.type = INPUT_KEYBOARD;
        input.ki.wScan = (ushort)c;
        input.ki.dwFlags = KEYEVENTF_UNICODE | (up ? KEYEVENTF_KEYUP : 0);
        return input;
    }

    private static INPUT VirtualKey(ushort vk, bool up)
    {
        INPUT input = new INPUT();
        input.type = INPUT_KEYBOARD;
        input.ki.wVk = vk;
        input.ki.wScan = (ushort)MapVirtualKey(vk, 0);
        input.ki.dwFlags = up ? KEYEVENTF_KEYUP : 0;
        return input;
    }

    public static uint SendText(string text)
    {
        List<INPUT> inputs = new List<INPUT>();
        foreach (char c in text)
        {
            inputs.Add(UnicodeKey(c, false));
            inputs.Add(UnicodeKey(c, true));
        }
        if (inputs.Count == 0) return 0;
        return SendInput((uint)inputs.Count, inputs.ToArray(), Marshal.SizeOf(typeof(INPUT)));
    }

    public static uint SendKey(ushort vk)
    {
        INPUT[] inputs = { VirtualKey(vk, false), VirtualKey(vk, true) };
        return SendInput((uint)inputs.Length, inputs, Marshal.SizeOf(typeof(INPUT)));
    }

    public static uint SendChord(ushort[] modifiers, ushort vk)
    {
        List<INPUT> inputs = new List<INPUT>();
        foreach (ushort modifier in modifiers) inputs.Add(VirtualKey(modifier, false));
        inputs.Add(VirtualKey(vk, false));
        inputs.Add(VirtualKey(vk, true));
        for (int i = modifiers.Length - 1; i >= 0; i--) inputs.Add(VirtualKey(modifiers[i], true));
        return SendInput((uint)inputs.Count, inputs.ToArray(), Marshal.SizeOf(typeof(INPUT)));
    }
}
"@
}

function Get-RemoteScreen {
    Add-Type -AssemblyName System.Windows.Forms
    return @([System.Windows.Forms.Screen]::AllScreens | ForEach-Object {
        [pscustomobject]@{
            DeviceName = $_.DeviceName
            Primary = $_.Primary
            X = $_.Bounds.X
            Y = $_.Bounds.Y
            Width = $_.Bounds.Width
            Height = $_.Bounds.Height
        }
    })
}

function Get-RemoteWindow {
    param([string]$TitlePattern = '*')

    $script:RemoteDesktopSyncWindows = New-Object System.Collections.Generic.List[object]
    $callback = [RemoteDesktopSyncNative+EnumWindowsProc] {
        param([IntPtr]$hWnd, [IntPtr]$lParam)
        if ([RemoteDesktopSyncNative]::IsWindowVisible($hWnd)) {
            $length = [RemoteDesktopSyncNative]::GetWindowTextLength($hWnd)
            if ($length -gt 0) {
                $builder = New-Object Text.StringBuilder ($length + 1)
                [void][RemoteDesktopSyncNative]::GetWindowText($hWnd, $builder, $builder.Capacity)
                $title = $builder.ToString()
                if (-not [string]::IsNullOrWhiteSpace($title)) {
                    $rect = New-Object RemoteDesktopSyncNative+RECT
                    [void][RemoteDesktopSyncNative]::GetWindowRect($hWnd, [ref]$rect)
                    $script:RemoteDesktopSyncWindows.Add([pscustomobject]@{
                        Handle = $hWnd
                        Title = $title
                        X = $rect.Left
                        Y = $rect.Top
                        Width = $rect.Right - $rect.Left
                        Height = $rect.Bottom - $rect.Top
                    })
                }
            }
        }
        return $true
    }
    [void][RemoteDesktopSyncNative]::EnumWindows($callback, [IntPtr]::Zero)
    return @($script:RemoteDesktopSyncWindows | Where-Object { $_.Title -like $TitlePattern } | Sort-Object Title)
}

function Set-RemoteWindowForeground {
    param([Parameter(Mandatory = $true)]$Window)

    [void][RemoteDesktopSyncNative]::ShowWindow($Window.Handle, 9)
    Start-Sleep -Milliseconds 120
    [void][RemoteDesktopSyncNative]::SetForegroundWindow($Window.Handle)
    Start-Sleep -Milliseconds 300
    $foreground = [RemoteDesktopSyncNative]::GetForegroundWindow()
    if ($foreground.ToInt64() -ne $Window.Handle.ToInt64()) {
        throw "Could not foreground window '$($Window.Title)'. Foreground handle is $($foreground.ToInt64())."
    }
}

function Send-RemoteText {
    param(
        [Parameter(Mandatory = $true)][string]$Text,
        [ValidateRange(1, 500)][int]$ChunkSize = 20,
        [ValidateRange(0, 5000)][int]$ChunkDelayMs = 120
    )

    $offset = 0
    while ($offset -lt $Text.Length) {
        $length = [Math]::Min($ChunkSize, $Text.Length - $offset)
        if ($length -gt 1 -and [char]::IsHighSurrogate($Text[$offset + $length - 1])) {
            $length--
        }
        $chunk = $Text.Substring($offset, $length)
        $sent = [RemoteDesktopSyncNative]::SendText($chunk)
        if ($sent -eq 0) {
            throw "SendInput rejected text chunk at offset $offset."
        }
        $offset += $length
        if ($ChunkDelayMs -gt 0) { Start-Sleep -Milliseconds $ChunkDelayMs }
    }
}

function Send-RemoteKey {
    param([Parameter(Mandatory = $true)][int]$VirtualKey)
    $sent = [RemoteDesktopSyncNative]::SendKey([ushort]$VirtualKey)
    if ($sent -eq 0) { throw "SendInput rejected virtual key $VirtualKey." }
}

function Send-RemoteChord {
    param(
        [Parameter(Mandatory = $true)][int[]]$Modifiers,
        [Parameter(Mandatory = $true)][int]$Key
    )
    $mods = [ushort[]]($Modifiers | ForEach-Object { [ushort]$_ })
    $sent = [RemoteDesktopSyncNative]::SendChord($mods, [ushort]$Key)
    if ($sent -eq 0) { throw "SendInput rejected chord." }
}

function Invoke-RemoteClick {
    param(
        [Parameter(Mandatory = $true)][int]$X,
        [Parameter(Mandatory = $true)][int]$Y,
        [ValidateSet('Left', 'Right')][string]$Button = 'Left'
    )
    if (-not [RemoteDesktopSyncNative]::SetCursorPos($X, $Y)) {
        throw "Could not move cursor to $X,$Y."
    }
    Start-Sleep -Milliseconds 120
    if ($Button -eq 'Right') {
        [RemoteDesktopSyncNative]::mouse_event(0x0008, 0, 0, 0, [UIntPtr]::Zero)
        Start-Sleep -Milliseconds 60
        [RemoteDesktopSyncNative]::mouse_event(0x0010, 0, 0, 0, [UIntPtr]::Zero)
    }
    else {
        [RemoteDesktopSyncNative]::mouse_event(0x0002, 0, 0, 0, [UIntPtr]::Zero)
        Start-Sleep -Milliseconds 60
        [RemoteDesktopSyncNative]::mouse_event(0x0004, 0, 0, 0, [UIntPtr]::Zero)
    }
}

function Save-RemoteScreenshot {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        $Window,
        [string]$WindowTitle,
        [int]$X,
        [int]$Y,
        [int]$Width,
        [int]$Height
    )

    Add-Type -AssemblyName System.Drawing
    if ($WindowTitle) {
        $Window = Get-RemoteWindow -TitlePattern $WindowTitle | Select-Object -First 1
        if ($null -eq $Window) { throw "No visible window matches '$WindowTitle'." }
    }
    if ($null -ne $Window) {
        $X = $Window.X
        $Y = $Window.Y
        $Width = $Window.Width
        $Height = $Window.Height
    }
    if ($Width -le 0 -or $Height -le 0) {
        $screen = Get-RemoteScreen | Where-Object Primary | Select-Object -First 1
        $X = $screen.X
        $Y = $screen.Y
        $Width = $screen.Width
        $Height = $screen.Height
    }

    $bitmap = New-Object Drawing.Bitmap $Width, $Height
    $graphics = [Drawing.Graphics]::FromImage($bitmap)
    try {
        $graphics.CopyFromScreen($X, $Y, 0, 0, $bitmap.Size)
        $fullPath = [IO.Path]::GetFullPath($Path)
        $parent = Split-Path -Parent $fullPath
        if ($parent) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
        $bitmap.Save($fullPath, [Drawing.Imaging.ImageFormat]::Png)
        return $fullPath
    }
    finally {
        $graphics.Dispose()
        $bitmap.Dispose()
    }
}