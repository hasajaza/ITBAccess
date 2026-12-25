# ITB Access - speech and input companion (0.98.0)
#
# Tails mods\ITB_Speech\speech.txt and acts on each new line.
# Line format:  <sequence> TAB <flag> TAB <payload>
#   i = speak, interrupting
#   n = speak, queued
#   x = stop speaking
#   c = click at game coordinates, payload "gameX,gameY,renderW,renderH"
#   p = click wherever the mouse pointer already is
#   m = move the pointer only, no click, payload as for c (hover)
#   t = self test: speak what this companion can and cannot do
#   s = save a screenshot of the game window into the mod folder
#   r = read a region of the screen aloud, using Windows' own OCR
#
# 0.98.0 fix: JAWS is now re-tried continuously rather than being written
# off after one failure. This matters because the game will not start while
# JAWS is running, so the working order is: JAWS off -> launch game ->
# JAWS on. The companion is launched BY the game, so it always starts
# before JAWS exists. Earlier versions saw JAWS fail once, latched onto
# SAPI and never went back.

$ErrorActionPreference = 'SilentlyContinue'

$root    = Split-Path -Parent $MyInvocation.MyCommand.Path
$channel = Join-Path $root 'speech.txt'
$logPath = Join-Path $root 'companion.log'

function Write-Log([string]$msg) {
    $stamp = (Get-Date).ToString('HH:mm:ss.fff')
    Add-Content -Path $logPath -Value "$stamp  $msg"
}

function Get-BlankReason() {
    # 1.34.0: said in words, once per blank capture, so the next log
    # names the cause instead of leaving two to choose from.
    #
    # 22 December, every reading of the whole session:
    #
    #     OCR: the brightest pixel in that box is 0 of 255
    #     PIPS: the brightest pixel on any of those 15 line(s) is 0 of 255
    #
    # while the day before, same laptop, same window geometry, the same
    # boxes read '5', '0', '1' and '3'. Pure black, not dark - so this is
    # not a box in the wrong place, it is the whole picture never
    # arriving.
    try {
        [int]$state = 0
        $hr = [ItbInput]::SHQueryUserNotificationState([ref]$state)
        if ($hr -ne 0) { return "Windows would not say what is on screen (hr $hr)" }
        switch ($state) {
            # 1.35.1: the numbers are QUERY_USER_NOTIFICATION_STATE's, and
            # 1.34.0 had most of them wrong. State 2 is what a full-screen
            # window gives, and it was reported as nothing special.
            1 { return "nobody is at the screen (state 1) - it is locked, a screen saver is on, or another user is signed in" }
            2 { return "a program is running full screen (state 2) - if that is the game, its picture never reaches the desktop, so a capture is black; switching the game to windowed gives the pixels back" }
            3 { return "a Direct3D program is holding the screen exclusively (state 3) - the game is in full screen, and a desktop capture of it is black by design; switching the game to windowed gives the pixels back" }
            4 { return "Windows is in presentation mode (state 4)" }
            5 { return "nothing is running full screen (state 5, the normal one) - so the black is the window presenting past the desktop, which Windows 11's optimizations for windowed games does" }
            6 { return "Windows is in quiet time (state 6), which says nothing about the picture" }
            7 { return "a Windows Store app is running (state 7)" }
            default { return "Windows gave a state with no known meaning (state $state)" }
        }
    } catch {
        return "the screen state could not be asked for: $($_.Exception.Message)"
    }
}

# Only one companion may run. The mod loader loads mods twice - once at the
# main menu and again when a game starts - so the mod asked for a companion
# twice in the 0.28.0 session (14:42:02 and 14:42:28) and both spoke every
# line, which is why two SAPI voices talked over each other.
$script:mutex = New-Object System.Threading.Mutex($false, "Global\ITBAccessSpeechCompanion")
if (-not $script:mutex.WaitOne(0)) {
    Add-Content -Path $logPath -Value "$((Get-Date).ToString('HH:mm:ss.fff'))  another companion is already running - exiting"
    exit
}

Set-Content -Path $logPath -Value "=== ITB companion 1.36.0 started ==="

# ------------------------------------------------------------- win32 glue

$win32 = @'
using System;
using System.Runtime.InteropServices;

public class ItbInput {
    [StructLayout(LayoutKind.Sequential)] public struct RECT {
        public int Left, Top, Right, Bottom;
    }
    [StructLayout(LayoutKind.Sequential)] public struct POINT {
        public int X, Y;
    }

    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr hWnd, out RECT r);
    [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr hWnd, ref POINT p);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT p);
    [DllImport("user32.dll")] public static extern void mouse_event(
        uint dwFlags, uint dx, uint dy, uint dwData, UIntPtr dwExtraInfo);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] public static extern bool SetDllDirectory(string path);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] public static extern IntPtr LoadLibrary(string path);
    [DllImport("kernel32.dll")] public static extern uint GetLastError();
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();

    // 1.34.0: WHICH KIND OF BLACK.
    //
    // A capture that comes back with no pixel above zero has two causes
    // and the picture cannot tell them apart: the game is presenting
    // straight to the display and the desktop never sees its pixels, or
    // the desktop capture itself is dead. Windows already knows which.
    // SHQueryUserNotificationState answers 3, QUNS_RUNNING_D3D_FULL_SCREEN,
    // while a Direct3D program holds the screen exclusively, and
    // something else when it does not.
    [DllImport("shell32.dll")] public static extern int SHQueryUserNotificationState(out int state);

    [DllImport("user32.dll")] public static extern void keybd_event(
        byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);

    public const uint LEFTDOWN = 0x0002;
    public const uint LEFTUP   = 0x0004;
    // 2.13.2: the Customize Squad screen takes a mech OUT of the squad
    // with a right-click, and says so on screen: "Left-click to add a
    // Mech, Right-click to remove a Mech". There was no way to send one.
    public const uint RIGHTDOWN = 0x0008;
    public const uint RIGHTUP   = 0x0010;
    public const uint KEYUP    = 0x0002;

    // 1.31.0: one tap of one key, for pressing the GAME's own hotkey.
    // The mod sends the keycode the game itself has stored for that
    // action, so this presses what the player would press. Nothing is
    // held down: down, a beat, up.
    public static void KeyTap(byte vk) {
        keybd_event(vk, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(40);
        keybd_event(vk, 0, KEYUP, UIntPtr.Zero);
        System.Threading.Thread.Sleep(40);
    }

    public static string ClientInfo(IntPtr hWnd) {
        RECT r;
        if (!GetClientRect(hWnd, out r)) return "";
        POINT p; p.X = 0; p.Y = 0;
        if (!ClientToScreen(hWnd, ref p)) return "";
        return p.X + " " + p.Y + " " + (r.Right - r.Left) + " " + (r.Bottom - r.Top);
    }

    public static string CursorInfo() {
        POINT p;
        if (!GetCursorPos(out p)) return "";
        return p.X + " " + p.Y;
    }

    // A nudge before the press, so a movement event definitely reaches the
    // game and the control is hovered, then a slightly longer press. The
    // options window ignored plain clicks that other screens accepted.
    public static void ClickAt(int x, int y) {
        SetCursorPos(x + 4, y + 4);
        System.Threading.Thread.Sleep(30);
        SetCursorPos(x, y);
        System.Threading.Thread.Sleep(60);
        mouse_event(LEFTDOWN, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(70);
        mouse_event(LEFTUP, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(30);
    }

    public static void RightClickAt(int x, int y) {
        SetCursorPos(x + 4, y + 4);
        System.Threading.Thread.Sleep(30);
        SetCursorPos(x, y);
        System.Threading.Thread.Sleep(60);
        mouse_event(RIGHTDOWN, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(70);
        mouse_event(RIGHTUP, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(30);
    }

    public static void MoveTo(int x, int y) {
        SetCursorPos(x, y);
    }

    /*
        A click that is HELD down for a while before release.

        1.28.0, for the combat HUD's own buttons. UNDO MOVE was clicked
        with ClickAt while the game itself said the move could be undone
        and the mech did not move an inch (13 October, Ctrl L probe), so
        a 70 ms press is evidently not what those controls are waiting
        for. The hover nudge is the same as ClickAt's; only the hold
        differs.
    */
    public static void HoldClick(int x, int y, int ms) {
        SetCursorPos(x + 4, y + 4);
        System.Threading.Thread.Sleep(30);
        SetCursorPos(x, y);
        System.Threading.Thread.Sleep(80);
        mouse_event(LEFTDOWN, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(ms);
        mouse_event(LEFTUP, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(40);
    }

    /*
        Drag from one point to another.

        1.74.0. A weapon is moved out of storage and into a mech's slot by
        dragging it. Clicking the shelf and then clicking the slot does
        nothing at all - a session proved it twice, the log showing both
        clicks landing exactly where they were aimed and a screenshot
        afterwards showing the weapon still on the shelf.

        The button goes down on the source, the pointer travels to the
        destination in steps, and only then does the button come up.
        Travelling in steps matters: an interface that is watching for a
        drag wants to see the pointer move while the button is held, and a
        single jump can be missed entirely.
    */
    public static void DragTo(int x1, int y1, int x2, int y2) {
        SetCursorPos(x1 + 4, y1 + 4);
        System.Threading.Thread.Sleep(40);
        SetCursorPos(x1, y1);
        System.Threading.Thread.Sleep(120);
        mouse_event(LEFTDOWN, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(140);

        int steps = 14;
        for (int i = 1; i <= steps; i++) {
            int cx = x1 + ((x2 - x1) * i) / steps;
            int cy = y1 + ((y2 - y1) * i) / steps;
            SetCursorPos(cx, cy);
            System.Threading.Thread.Sleep(25);
        }

        System.Threading.Thread.Sleep(140);
        mouse_event(LEFTUP, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(60);
    }

    public static void ClickHere() {
        mouse_event(LEFTDOWN, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(40);
        mouse_event(LEFTUP, 0, 0, 0, UIntPtr.Zero);
    }
}
'@

$nvdaSrc = @'
using System;
using System.Runtime.InteropServices;

// The NVDA Controller Client, loaded by path. The file name is irrelevant:
// the three functions are looked up inside whichever library loads, so
// nvdaControllerClient.dll, ...64.dll and ...32.dll all work.
public class ItbNvda {
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr LoadLibrary(string path);
    [DllImport("kernel32.dll", CharSet = CharSet.Ansi)]
    private static extern IntPtr GetProcAddress(IntPtr module, string name);

    private delegate int SpeakFn([MarshalAs(UnmanagedType.LPWStr)] string text);
    private delegate int PlainFn();

    private static SpeakFn _speak;
    private static PlainFn _cancel;
    private static PlainFn _running;

    public static bool Ready { get { return _speak != null; } }

    // Returns "ok", or a plain description of what went wrong.
    public static string Load(string path) {
        IntPtr module = LoadLibrary(path);
        if (module == IntPtr.Zero) {
            int err = Marshal.GetLastWin32Error();
            if (err == 193) return "it is the wrong build for this PowerShell (error 193)";
            if (err == 126) return "a file it depends on is missing (error 126)";
            return "Windows refused to load it, error " + err;
        }

        IntPtr s = GetProcAddress(module, "nvdaController_speakText");
        IntPtr c = GetProcAddress(module, "nvdaController_cancelSpeech");
        IntPtr r = GetProcAddress(module, "nvdaController_testIfRunning");
        if (s == IntPtr.Zero || c == IntPtr.Zero || r == IntPtr.Zero)
            return "it loaded but is not the NVDA controller client";

        _speak   = (SpeakFn)Marshal.GetDelegateForFunctionPointer(s, typeof(SpeakFn));
        _cancel  = (PlainFn)Marshal.GetDelegateForFunctionPointer(c, typeof(PlainFn));
        _running = (PlainFn)Marshal.GetDelegateForFunctionPointer(r, typeof(PlainFn));
        return "ok";
    }

    public static int Running() { return _running(); }
    public static int Cancel()  { return _cancel(); }
    public static int Speak(string text) { return _speak(text); }
}
'@

$script:nvdaReady = $false
$script:nvdaNote  = 'not checked yet'
try {
    Add-Type -TypeDefinition $nvdaSrc -Language CSharp
} catch {
    $script:nvdaNote = "client type failed to compile: $($_.Exception.Message)"
    Write-Log "NVDA $($script:nvdaNote)"
}

$script:clickReady = $false
try {
    Add-Type -TypeDefinition $win32 -Language CSharp
    $script:clickReady = $true
    Write-Log 'win32 input helper compiled'

    # Work in real screen pixels.
    #
    # The 0.38.0 log showed the game window reported as 1280x720 while its
    # picture really covers 1920x1080: the display is scaled to 150% and the
    # game does not declare itself scaling-aware, so Windows reports scaled
    # sizes to anyone who has not said otherwise. Mouse positions were being
    # scaled for us in the same way, which is why clicks landed correctly,
    # but screen capture is never scaled, so pictures came out cropped.
    #
    # Saying we are scaling-aware makes window sizes, mouse positions and
    # captures all use the same real pixels. The click maths is unchanged:
    # it scales by client width over render width, which now reads
    # 1920 / 1280 instead of 1280 / 1280.
    $aware = [ItbInput]::SetProcessDPIAware()
    Write-Log "display scaling awareness set: $aware"
    # So nvdaControllerClient*.dll is found beside this script.
    [void][ItbInput]::SetDllDirectory($root)

    # Any nvdaControllerClient*.dll in this folder is tried, newest naming
    # first. Recent NVDA ships it without the 32 / 64 suffix.
    $bits = if ([IntPtr]::Size -eq 8) { 64 } else { 32 }
    Write-Log "PowerShell is $bits-bit"

    $candidates = @(Get-ChildItem -Path $root -Filter "nvdaControllerClient*.dll" -ErrorAction SilentlyContinue)
    if ($candidates.Count -eq 0) {
        $script:nvdaNote = 'no nvdaControllerClient dll in the mod folder'
        Write-Log "NVDA: $($script:nvdaNote)"
    } else {
        foreach ($file in $candidates) {
            $result = [ItbNvda]::Load($file.FullName)
            Write-Log "NVDA: $($file.Name) -> $result"
            if ($result -eq 'ok') {
                $script:nvdaReady = $true
                $script:nvdaNote  = "using $($file.Name)"
                break
            }
            $script:nvdaNote = "$($file.Name): $result"
        }
        if (-not $script:nvdaReady -and $script:nvdaNote -match '193') {
            $script:nvdaNote += ". Copy the $bits-bit build instead"
        }
    }
} catch {
    Write-Log "Add-Type FAILED: $($_.Exception.Message)"
}

# ----------------------------------------------------------- speech backends

$sapi = $null
try {
    Add-Type -AssemblyName System.Speech
    $sapi = New-Object System.Speech.Synthesis.SpeechSynthesizer
    Write-Log 'SAPI ready'
} catch {
    Write-Log "SAPI not available: $($_.Exception.Message)"
}

$script:jaws        = $null
$script:jawsWorking = $false
$script:nextJawsTry = [DateTime]::MinValue
$script:retrySecs   = 3

# Try to get (or re-get) a working JAWS connection. Cheap and rate limited,
# so it can be called on every utterance.
function TryJaws([string]$text, [bool]$interrupt) {
    if ($script:jaws -eq $null) {
        if ((Get-Date) -lt $script:nextJawsTry) { return $false }
        $script:nextJawsTry = (Get-Date).AddSeconds($script:retrySecs)
        try {
            $script:jaws = New-Object -ComObject FreedomSci.JawsApi
            Write-Log 'JAWS COM object created'
        } catch {
            $script:jaws = $null
            return $false
        }
    }

    $ok = $false
    try { $ok = $script:jaws.SayString($text, $interrupt) } catch { $ok = $false }

    if ($ok) {
        if (-not $script:jawsWorking) {
            $script:jawsWorking = $true
            Write-Log 'JAWS is now answering - speech switched to JAWS'
        }
        return $true
    }

    # Not answering. Drop the object so the next attempt rebuilds it, and
    # wait a moment before trying again.
    if ($script:jawsWorking) {
        $script:jawsWorking = $false
        Write-Log 'JAWS stopped answering - falling back to SAPI, will keep retrying'
    }
    $script:jaws        = $null
    $script:nextJawsTry = (Get-Date).AddSeconds($script:retrySecs)
    return $false
}

$script:nvdaWorking = $false
$script:nextNvdaTry = [DateTime]::MinValue

function TryNvda([string]$text, [bool]$interrupt) {
    if (-not $script:nvdaReady) { return $false }
    if (-not $script:nvdaWorking -and (Get-Date) -lt $script:nextNvdaTry) { return $false }

    try {
        # testIfRunning returns 0 while NVDA is running.
        if ([ItbNvda]::Running() -ne 0) {
            $script:nvdaWorking = $false
            $script:nextNvdaTry = (Get-Date).AddSeconds(3)
            return $false
        }
        if ($interrupt) { [void][ItbNvda]::Cancel() }
        $spoke = ([ItbNvda]::Speak($text) -eq 0)
        if ($spoke -and -not $script:nvdaWorking) {
            $script:nvdaWorking = $true
            Write-Log 'NVDA is answering - speech switched to NVDA'
        }
        return $spoke
    } catch {
        # Usually the DLL is simply not there.
        $script:nvdaReady = $false
        $script:nvdaNote = "call failed: $($_.Exception.Message)"
        Write-Log "NVDA client unavailable: $($_.Exception.Message)"
        return $false
    }
}

function Speak([string]$text, [bool]$interrupt) {
    if ([string]::IsNullOrWhiteSpace($text)) { return }

    if (TryJaws $text $interrupt) { return }
    if (TryNvda $text $interrupt) { return }

    if ($sapi -ne $null) {
        try {
            if ($interrupt) { $sapi.SpeakAsyncCancelAll() }
            $null = $sapi.SpeakAsync($text)
        } catch {
            Write-Log "SAPI speak failed: $($_.Exception.Message)"
        }
    }
}

function StopSpeech() {
    if ($script:jaws -ne $null) { try { $script:jaws.StopSpeech() } catch { } }
    if ($script:nvdaWorking)    { try { [void][ItbNvda]::Cancel() } catch { } }
    if ($sapi -ne $null)        { try { $sapi.SpeakAsyncCancelAll() } catch { } }
}

# ------------------------------------------------------------------ window

function GetWindowInfo() {
    $proc = Get-Process -Name 'Breach' -ErrorAction SilentlyContinue |
            Select-Object -First 1
    if ($proc -eq $null -or $proc.MainWindowHandle -eq 0) { return $null }
    if (-not $script:clickReady) { return $null }

    $info = [ItbInput]::ClientInfo($proc.MainWindowHandle)
    if ([string]::IsNullOrWhiteSpace($info)) { return $null }

    $p = $info -split ' '
    return @{
        OriginX = [double]$p[0]; OriginY = [double]$p[1]
        Width   = [double]$p[2]; Height  = [double]$p[3]
    }
}

# 1.35.0: IS THE GAME FULL SCREEN? ASKED OF THE WINDOW, NOT OF A SETTING.
#
#     "I think you have a problem with full screen it's giving me on when
#      it's really off and off when its full screen"
#
# Settings.fullscreen is not the game's answer. The mod loader keeps it
# itself, in modui/root.lua, and its own comment says why:
#
#     if keycode == Settings.hotkeys[HOTKEY.TOGGLE_FULLSCREEN] then
#         Settings.fullscreen = 1 - Settings.fullscreen
#         -- Game doesn't update settings.lua with new fullscreen status...
#         -- Only writes to the file once the options menu is dismissed.
#
# So every F11 press flips the loader's own copy on the way past, before
# the game has done anything, and the game only writes the real value
# when the options menu closes. Flip a stale copy and it is wrong from
# then on - inverted, and it stays inverted, which is exactly what he
# describes.
#
# The window itself cannot be stale. Full screen in this game is a
# borderless window the size of the display, so the question is whether
# the client area covers the monitor it is sitting on. His own geometry,
# from the same session: 1920x1201 at 0,0 on a 1920x1200 screen is full
# screen, and 1600x900 at 160,90 is not.
function DoFullscreenCheck() {
    try {
        Add-Type -AssemblyName System.Drawing
        Add-Type -AssemblyName System.Windows.Forms
        $w = GetWindowInfo
        if ($w -eq $null) {
            Write-Log 'FULLSCREEN: unknown - the game window could not be found'
            return
        }
        $pt  = New-Object System.Drawing.Point([int]$w.OriginX, [int]$w.OriginY)
        $mon = [System.Windows.Forms.Screen]::FromPoint($pt).Bounds
        $covers = ($w.OriginX -le $mon.X) -and ($w.OriginY -le $mon.Y) -and
                  (($w.OriginX + $w.Width)  -ge ($mon.X + $mon.Width)) -and
                  (($w.OriginY + $w.Height) -ge ($mon.Y + $mon.Height))
        $word = 'no'
        if ($covers) { $word = 'yes' }
        Write-Log ("FULLSCREEN: $word - the game's picture is " +
            "$($w.Width)x$($w.Height) at $($w.OriginX),$($w.OriginY) " +
            "on a $($mon.Width)x$($mon.Height) screen at $($mon.X),$($mon.Y)")
    } catch {
        Write-Log "FULLSCREEN: unknown - $($_.Exception.Message)"
    }
}

# --------------------------------------------- where the pixels come from
#
# 1.36.0: THE GAME'S OWN FRAME, WHEN THE DESKTOP'S IS BLACK.
#
#     "usually full screen should work well and gives me all the info so
#      what happened ?"
#
# In full screen the desktop copy is sometimes pure black. The mod then
# takes the frame from inside the game and leaves the boxes it needs in a
# text file: a bitmap, in base64. "v" names the file, and the ONE request
# after it reads from that instead of from the desktop. Nothing else about
# reading changes: the boxes are enlarged to the size the desktop copy
# would have had, so every measurement further down still holds.
#
# Payload: "file|frameW,frameH|x,y,w,h;x,y,w,h;..." in the frame's pixels.
# The boxes are one under the other in the bitmap, in that order.
$script:pic = $null

function Clear-Picture() {
    if ($script:pic -ne $null) {
        try { $script:pic.Bmp.Dispose() } catch { }
        $script:pic = $null
    }
}

function Load-Picture([string]$payload) {
    Clear-Picture
    try {
        Add-Type -AssemblyName System.Drawing
        $bits = $payload -split '\|'
        if ($bits.Count -lt 3) { Write-Log "PICTURE: bad payload $payload"; return }
        if ($bits[0] -notmatch '^picture\d+\.txt$') { Write-Log "PICTURE: bad name $($bits[0])"; return }

        $text = [System.IO.File]::ReadAllText((Join-Path $root $bits[0]))
        $raw = [Convert]::FromBase64String($text)
        $ms = New-Object System.IO.MemoryStream(,$raw)
        $first = [System.Drawing.Bitmap]::new($ms)
        # A copy, so the stream can be let go.
        $bmp = [System.Drawing.Bitmap]::new($first)
        $first.Dispose()
        $ms.Dispose()

        $size = $bits[1] -split ','
        $boxes = New-Object System.Collections.ArrayList
        [int]$row = 0
        foreach ($one in ($bits[2] -split ';')) {
            $n = $one -split ','
            [void]$boxes.Add(@{ X = [int]$n[0]; Y = [int]$n[1]; W = [int]$n[2]; H = [int]$n[3]; Row = $row })
            $row = $row + [int]$n[3]
        }
        if ($row -ne $bmp.Height) {
            Write-Log "PICTURE: the bitmap is $($bmp.Height) high and the boxes need $row, so it is not used"
            $bmp.Dispose()
            return
        }
        $script:pic = @{ Bmp = $bmp; W = [double]$size[0]; H = [double]$size[1]; Boxes = $boxes }
        Write-Log "PICTURE: $($bits[0]) holds $($boxes.Count) box(es) of the game's own $($size[0])x$($size[1]) frame"
    } catch {
        Write-Log "PICTURE: could not be loaded - $($_.Exception.Message)"
        $script:pic = $null
    }
}

# A piece of the screen, in screen pixels. $w is what GetWindowInfo gave.
function Get-Grab([int]$sx, [int]$sy, [int]$gw, [int]$gh, $w) {
    $out = [System.Drawing.Bitmap]::new($gw, $gh)
    $g = [System.Drawing.Graphics]::FromImage($out)
    if ($script:pic -eq $null) {
        $g.CopyFromScreen($sx, $sy, 0, 0, $out.Size)
        $g.Dispose()
        return $out
    }

    # Screen pixels for one pixel of the frame.
    [double]$ax = [double]$w.Width / $script:pic.W
    [double]$ay = [double]$w.Height / $script:pic.H
    # The middle of the piece, in the frame.
    [double]$mx = ($sx - $w.OriginX + ($gw / 2.0)) / $ax
    [double]$my = ($sy - $w.OriginY + ($gh / 2.0)) / $ay
    # Of the boxes holding it, the one that holds it most centrally: two
    # pip lines can lie close enough for their spare edges to overlap.
    $best = $null
    [double]$bestOff = 0
    foreach ($b in $script:pic.Boxes) {
        if (($mx -lt $b.X) -or ($my -lt $b.Y) -or ($mx -gt ($b.X + $b.W)) -or ($my -gt ($b.Y + $b.H))) { continue }
        [double]$off = [Math]::Abs($mx - $b.X - ($b.W / 2.0)) + [Math]::Abs($my - $b.Y - ($b.H / 2.0))
        if (($best -eq $null) -or ($off -lt $bestOff)) { $best = $b; $bestOff = $off }
    }
    if ($best -eq $null) {
        Write-Log "PICTURE: no box holds screen ($sx,$sy) ${gw}x${gh}"
        $g.Dispose()
        return $out
    }

    # Windows stretches the frame the same way when it shows it.
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::Bilinear
    if (($ax -eq 1.0) -and ($ay -eq 1.0)) {
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
    }
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
    $to = [System.Drawing.RectangleF]::new(
        [float]($best.X * $ax + $w.OriginX - $sx), [float]($best.Y * $ay + $w.OriginY - $sy),
        [float]($best.W * $ax), [float]($best.H * $ay))
    $from = [System.Drawing.RectangleF]::new([float]0, [float]$best.Row, [float]$best.W, [float]$best.H)
    $g.DrawImage($script:pic.Bmp, $to, $from, [System.Drawing.GraphicsUnit]::Pixel)
    $g.Dispose()
    return $out
}

# ----------------------------------------------------------------- actions

function DoClick([string]$payload, [bool]$moveOnly = $false,
                 [bool]$rightButton = $false) {
    if (-not $script:clickReady) {
        Speak 'Click helper did not load' $true
        return
    }

    $bits = $payload -split ','
    if ($bits.Count -lt 4) { Write-Log "bad click payload: $payload"; return }

    $gx = [double]$bits[0]; $gy = [double]$bits[1]
    $gw = [double]$bits[2]; $gh = [double]$bits[3]

    $w = GetWindowInfo
    if ($w -eq $null) {
        Write-Log 'click: no game window'
        Speak 'Cannot find the game window' $true
        return
    }

    $sx = if ($gw -gt 0) { $w.Width  / $gw } else { 1.0 }
    $sy = if ($gh -gt 0) { $w.Height / $gh } else { 1.0 }

    $tx = [int][Math]::Round($w.OriginX + ($gx * $sx))
    $ty = [int][Math]::Round($w.OriginY + ($gy * $sy))

    # 1.70.0: which of the two this was. Moving the pointer and clicking
    # wrote the same word, so a log full of "click:" at shop slots looked
    # like a player buying things when it was only the arrows moving the
    # pointer to make the game draw a tooltip.
    $what = if ($moveOnly) { 'hover' } elseif ($rightButton) { 'right click' }
            else { 'click' }

    Write-Log ("${what}: game($gx,$gy) render(${gw}x${gh}) " +
               "client($($w.Width)x$($w.Height)) " +
               "origin($($w.OriginX),$($w.OriginY)) -> screen($tx,$ty)")

    if ($moveOnly) {
        [ItbInput]::MoveTo($tx, $ty)
    } elseif ($rightButton) {
        [ItbInput]::RightClickAt($tx, $ty)
    } else {
        [ItbInput]::ClickAt($tx, $ty)
    }
}

<#
    Count the game's power pips along a line.

    1.77.0. Reactor power is drawn and nowhere else. The saved record is
    no use - it said the same thing on two days when the screen plainly
    showed two filled pips and then one - so the only honest source is the
    picture, and the picture is simple enough to read exactly.

    Measured on two screenshots of the mech screen:

      reactor pip, filled      (87,255,13) bright green, or
                               (170,165,15) olive
      a pip holding power      (255,246,13) bright yellow
      an empty pip             (13,15,23) nearly black
      nothing drawn there      (73,92,121) the pale blue frame

    So a run of green or olive down the reactor column is a point of power
    the mech has, and a run of bright yellow on an upgrade or weapon row
    is a point being spent. Runs shorter than eight pixels are ignored,
    which is what keeps the yellow letters of "Not Powered" out of the
    count - a pip is about 37 by 16 and a letter is not.

    The payload is "renderW,renderH,n" followed by n lots of
    "x1,y1,x2,y2", all in the game's own coordinates. The answer goes to
    the log as "PIPS: power,spent|power,spent|..." in the same order, for
    the mod to read back.
#>
function PipClass($c) {
    [int]$r = $c.R; [int]$g = $c.G; [int]$b = $c.B
    if (($r -ge 215) -and ($g -ge 195) -and ($b -lt 95)) { return 'spent' }
    if (($g -gt 180) -and ($b -lt 95) -and ($r -lt 200)) { return 'power' }
    if (($r -gt 110) -and ($r -lt 215) -and ($g -gt 100) -and ($b -lt 95)) { return 'power' }

    # 1.78.0: a pip drawn but holding nothing. Its inside is almost black,
    # while a place with no pip at all shows the pale blue of the frame -
    # which is how an empty weapon slot is told from a weapon waiting for
    # power. Measured: an empty pip reads (13,15,23), the frame (73,92,121).
    if (($r -lt 60) -and ($g -lt 60) -and ($b -lt 60)) { return 'hollow' }
    return ''
}

<#
    Every power pip in a region, with where it is.

    1.86.0. The six pip lines were measured off screenshots by hand and
    the 8 October logs show how badly that worked: each line read a single
    run of near-black, which on this screen is as likely to be the panel
    behind the pips as a pip with nothing in it. The artwork rectangles the
    game gave up - power_on.png at (573,471), power_off.png at (450,403) -
    show the lines are only partly aimed, and only the LAST draw of each
    image is recorded, so the game will not simply list them.

    So the screen is swept instead. Every run of a definite pip colour -
    green or olive for power held, bright yellow for power spent - is
    reported with its position in the game's own coordinates. Near-black is
    deliberately NOT reported: it cannot be told from the background, which
    is the whole reason the old reading was wrong.

    Payload: "renderW,renderH,x,y,w,h" in the game's coordinates.
    The answer goes to the log as one PIPMAP line per blob.
#>
function DoPipMap([string]$payload) {
    $step = 'start'
    try {
        $bits = $payload -split ','
        if ($bits.Count -lt 6) { Write-Log "PIPMAP: bad payload $payload"; return }

        $renderW = [double]$bits[0]
        $renderH = [double]$bits[1]

        $step = 'window'
        $w = @(GetWindowInfo)[0]
        if ($w -eq $null) { Write-Log 'PIPMAP: no game window'; return }

        $scaleX = 1.0; if ($renderW -gt 0) { $scaleX = [double]$w.Width  / $renderW }
        $scaleY = 1.0; if ($renderH -gt 0) { $scaleY = [double]$w.Height / $renderH }

        [int]$rx = [Math]::Round($w.OriginX + ([double]$bits[2] * $scaleX))
        [int]$ry = [Math]::Round($w.OriginY + ([double]$bits[3] * $scaleY))
        [int]$rw = [Math]::Round([double]$bits[4] * $scaleX)
        [int]$rh = [Math]::Round([double]$bits[5] * $scaleY)
        if ($rw -lt 8) { $rw = 8 }
        if ($rh -lt 8) { $rh = 8 }

        $step = 'drawing types'
        Add-Type -AssemblyName System.Drawing

        $step = 'capture'
        $grab = Get-Grab $rx $ry $rw $rh $w

        Write-Log "PIPMAP: game ($($bits[2]),$($bits[3])) $($bits[4])x$($bits[5]) -> screen ($rx,$ry) ${rw}x${rh}"

        # A pip is about 46 by 25 on screen. 1.86.0 stepped 4 rows by 2
        # columns over a 930x630 region - about 73,000 GetPixel calls, which
        # took 122 SECONDS and blocked every other command behind it. The
        # step is now 8 by 6, a twelfth of the work, and a pip 46 wide by 25
        # tall is still crossed several times over.
        $step = 'sweep'
        $found = @()
        for ([int]$py = 0; $py -lt $rh; $py += 8) {
            [int]$runStart = -1
            $runClass = ''
            for ([int]$px = 0; $px -lt $rw; $px += 6) {
                $cls = PipClass $grab.GetPixel($px, $py)
                if ($cls -eq 'hollow') { $cls = '' }
                if ($cls -ne $runClass) {
                    if (($runClass -ne '') -and (($px - $runStart) -ge 16)) {
                        $found += ("{0}:{1},{2},{3}" -f $runClass, $runStart, $py, ($px - $runStart))
                    }
                    $runClass = $cls
                    $runStart = $px
                }
            }
            if (($runClass -ne '') -and (($rw - $runStart) -ge 16)) {
                $found += ("{0}:{1},{2},{3}" -f $runClass, $runStart, $py, ($rw - $runStart))
            }
        }
        $grab.Dispose()

        # Reported in the game's coordinates, which is what the mod sets its
        # lines in, so nothing has to be converted by hand afterwards.
        $out = @()
        foreach ($f in $found) {
            $kind, $rest = $f -split ':', 2
            $n = $rest -split ','
            [int]$gx = [Math]::Round(([double]$n[0] / $scaleX) + [double]$bits[2])
            [int]$gy = [Math]::Round(([double]$n[1] / $scaleY) + [double]$bits[3])
            [int]$gw = [Math]::Round([double]$n[2] / $scaleX)
            $out += "$kind at $gx,$gy w$gw"
        }

        if ($out.Count -eq 0) {
            Write-Log "PIPMAP: no pip colour anywhere in that region"
        } else {
            Write-Log ("PIPMAP: " + $out.Count + " run(s): " + ($out -join " | "))
        }
    } catch {
        Write-Log "PIPMAP failed at step '$step': $($_.Exception.Message)"
    }
}

<#
    1.30.0: the colour at a point, for things the game draws but never
    names.

        "the telports are 2 blue and 2 red but the mod doesn't mention
         that"

    Into the Breach marks a teleporter board with four pads, paired by
    colour, and tells the Lua side nothing at all: no custom tile, no
    terrain icon, and none of the teleport getters exist on this
    install. The colour is on the screen and nowhere else.

    This reports the colour and does NOT decide anything. For each
    point it grabs a small box, averages it, and also picks out the
    most saturated pixel in the box - the average survives a pad with
    a dark border, the peak survives a pad that is mostly border. The
    Lua side chooses, so the choice can be argued with in a log
    instead of being buried in PowerShell.

    Payload is the same shape the pip lines use:

        renderW,renderH,count, x1,y1, x2,y2, ...

    in render coordinates, which this converts to window pixels the
    way every other command here does.

    Answer:

        COLOURS: 1=avgRRGGBB/peakRRGGBB 2=... 
#>
function DoColours([string]$payload) {
    $step = 'start'
    try {
        $bits = $payload -split ','
        if ($bits.Count -lt 3) { Write-Log "COLOURS: bad payload $payload"; return }

        $renderW = [double]$bits[0]
        $renderH = [double]$bits[1]
        [int]$count = [int]$bits[2]
        if (($count -lt 1) -or ($bits.Count -lt (3 + $count * 2))) {
            Write-Log "COLOURS: payload holds $($bits.Count) numbers, not enough for $count point(s)"
            return
        }

        $step = 'window'
        $w = @(GetWindowInfo)[0]
        if ($w -eq $null) { Write-Log 'COLOURS: no game window'; return }

        $scaleX = 1.0; if ($renderW -gt 0) { $scaleX = [double]$w.Width  / $renderW }
        $scaleY = 1.0; if ($renderH -gt 0) { $scaleY = [double]$w.Height / $renderH }

        $step = 'drawing types'
        Add-Type -AssemblyName System.Drawing

        # Half a tile across at most, so the box stays on the pad even
        # if the centre is a pixel or two out.
        [int]$half = 7

        $answers = @()
        for ([int]$i = 0; $i -lt $count; $i++) {
            [int]$k = 3 + ($i * 2)
            [int]$px = [Math]::Round($w.OriginX + ([double]$bits[$k]     * $scaleX))
            [int]$py = [Math]::Round($w.OriginY + ([double]$bits[$k + 1] * $scaleY))

            $step = "capture point $i"
            $grab = Get-Grab ($px - $half) ($py - $half) ($half * 2 + 1) ($half * 2 + 1) $w

            [int]$sumR = 0; [int]$sumG = 0; [int]$sumB = 0; [int]$n = 0
            [int]$bestR = 0; [int]$bestG = 0; [int]$bestB = 0; [int]$bestS = -1

            for ([int]$bx = 0; $bx -lt $grab.Width; $bx++) {
                for ([int]$by = 0; $by -lt $grab.Height; $by++) {
                    $c = $grab.GetPixel($bx, $by)
                    $sumR = $sumR + $c.R; $sumG = $sumG + $c.G; $sumB = $sumB + $c.B
                    $n = $n + 1

                    # Saturation as max minus min: no hue maths, and it
                    # picks the most coloured pixel rather than the
                    # brightest, so white highlights do not win.
                    [int]$hi = [Math]::Max($c.R, [Math]::Max($c.G, $c.B))
                    [int]$lo = [Math]::Min($c.R, [Math]::Min($c.G, $c.B))
                    [int]$sat = $hi - $lo
                    if ($sat -gt $bestS) {
                        $bestS = $sat
                        $bestR = $c.R; $bestG = $c.G; $bestB = $c.B
                    }
                }
            }
            $grab.Dispose()

            if ($n -lt 1) { $n = 1 }
            [int]$avgR = [Math]::Round($sumR / $n)
            [int]$avgG = [Math]::Round($sumG / $n)
            [int]$avgB = [Math]::Round($sumB / $n)

            $answers += ("{0}={1:X2}{2:X2}{3:X2}/{4:X2}{5:X2}{6:X2}" -f `
                ($i + 1), $avgR, $avgG, $avgB, $bestR, $bestG, $bestB)

            Write-Log ("COLOURPT {0}: render ({1},{2}) -> screen ({3},{4}) avg {5},{6},{7} peak {8},{9},{10} sat {11}" -f `
                ($i + 1), $bits[$k], $bits[$k + 1], $px, $py,
                $avgR, $avgG, $avgB, $bestR, $bestG, $bestB, $bestS)
        }

        Write-Log ("COLOURS: " + ($answers -join ' '))
    } catch {
        Write-Log "COLOURS: failed at $step - $($_.Exception.Message)"
        Write-Log "COLOURS: "
    }
}

function DoPips([string]$payload) {
    $step = 'start'
    try {
        $bits = $payload -split ','
        if ($bits.Count -lt 3) { Write-Log "PIPS: bad payload $payload"; return }

        $renderW = [double]$bits[0]
        $renderH = [double]$bits[1]
        [int]$count = [int]$bits[2]
        if (($count -lt 1) -or ($bits.Count -lt (3 + $count * 4))) {
            Write-Log "PIPS: payload holds $($bits.Count) numbers, not enough for $count line(s)"
            return
        }

        $step = 'window'
        $w = @(GetWindowInfo)[0]
        if ($w -eq $null) { Write-Log 'PIPS: no game window'; return }

        $scaleX = 1.0; if ($renderW -gt 0) { $scaleX = [double]$w.Width  / $renderW }
        $scaleY = 1.0; if ($renderH -gt 0) { $scaleY = [double]$w.Height / $renderH }

        $step = 'drawing types'
        Add-Type -AssemblyName System.Drawing

        $answers = @()
        # 1.32.0: the brightest pixel seen on ANY line. See the blank
        # check after the loop.
        [int]$maxLum = 0
        for ([int]$i = 0; $i -lt $count; $i++) {
            [int]$k = 3 + ($i * 4)
            [int]$ax = [Math]::Round($w.OriginX + ([double]$bits[$k]     * $scaleX))
            [int]$ay = [Math]::Round($w.OriginY + ([double]$bits[$k + 1] * $scaleY))
            [int]$bx = [Math]::Round($w.OriginX + ([double]$bits[$k + 2] * $scaleX))
            [int]$by = [Math]::Round($w.OriginY + ([double]$bits[$k + 3] * $scaleY))

            [int]$dx = [Math]::Abs($bx - $ax)
            [int]$dy = [Math]::Abs($by - $ay)
            [int]$n = $dx; if ($dy -gt $n) { $n = $dy }

            # 1.84.0: say where this line actually landed on the screen.
            # Every line of the 8 October reading came back "0,0,1" - one
            # run of near-black and nothing else - which says the lines
            # were lying on empty background. Without the screen rectangle
            # in the log there was no way to tell whether the fault was the
            # measurement, the scaling or the walk itself.
            # Written out in single statements with no line continuation and
            # no arithmetic inside the argument list: this file has been
            # broken three times by PowerShell's parsing of clever one-liners.
            # 1.86.0: these are named lineB/C/D, NOT k1/k2/k3.
            #
            # 1.85.0 called the second one $k2, and the pixel walk below
            # already uses $k2 to hold a pip's colour class. [int]$k2 pins
            # the variable to Int32 for the whole scope, so the first
            # "hollow" assigned to it threw "Cannot convert value 'hollow'
            # to type System.Int32" and killed the reading outright - the
            # 18:27 companion log shows it failing at 'capture line 0' on
            # every attempt. A one-character name saved nothing and cost
            # the whole feature.
            [int]$lineB = $k + 1
            [int]$lineC = $k + 2
            [int]$lineD = $k + 3
            $gameFrom = "" + $bits[$k] + "," + $bits[$lineB]
            $gameTo = "" + $bits[$lineC] + "," + $bits[$lineD]
            Write-Log "PIPLINE ${i}: game ($gameFrom)-($gameTo) -> screen ($ax,$ay)-($bx,$by)"

            if ($n -lt 1) { $answers += '0,0,0'; continue }

            # One capture per line, so the screen is read once rather than
            # pixel by pixel across a process boundary.
            $step = "capture line $i"
            [int]$cx = [Math]::Min($ax, $bx)
            [int]$cy = [Math]::Min($ay, $by)
            [int]$cw = $dx + 1
            [int]$ch = $dy + 1
            $grab = Get-Grab $cx $cy $cw $ch $w

            # 1.29.0: WHERE each run sits, not only how many there are.
            #
            #   "the power key on weapon 2 is not working and again I used
            #    jaws ocr and here were the pixels (1079, 545)"
            #
            # Three times now a power press has done nothing and he has
            # found the control himself with the JAWS cursor, somewhere
            # the mod was not aiming. The counts cannot settle that; the
            # positions can. Each run is reported as <class><screen x of
            # its middle>, joined with colons after an @, so the Lua
            # side's "(%d+),(%d+),(%d+)" still reads the counts and never
            # matches the tail.
            [int]$power = 0
            [int]$spent = 0
            [int]$hollow = 0
            [int]$run = 0
            [int]$runFrom = 0
            $cur = ''
            # Plain [string], not an array and no scriptblock helper: a
            # scriptblock called with & cannot append to a local array
            # here, it would write a separate $script: copy and this
            # would ship reporting nothing.
            [string]$spots = ''

            for ([int]$j = 0; $j -le $n; $j++) {
                [int]$px = [int](($ax - $cx) + ((($bx - $ax) * $j) / $n))
                [int]$py = [int](($ay - $cy) + ((($by - $ay) * $j) / $n))
                # $cls, never a numbered name: a numbered one collided
                # with an [int] temporary in 1.85.0 and threw on 'hollow'.
                $pcol = $grab.GetPixel($px, $py)
                [int]$plum = [int](0.299 * $pcol.R + 0.587 * $pcol.G + 0.114 * $pcol.B)
                if ($plum -gt $maxLum) { $maxLum = $plum }
                $cls = PipClass $pcol
                if ($cls -eq $cur) {
                    $run = $run + 1
                } else {
                    if (($cur -ne '') -and ($run -ge 8)) {
                        if ($cur -eq 'power')      { $power  = $power  + 1 }
                        elseif ($cur -eq 'spent')  { $spent  = $spent  + 1 }
                        else                       { $hollow = $hollow + 1 }
                        [int]$midJ = [int](($runFrom + ($j - 1)) / 2)
                        [int]$midX = [int]($ax + ((($bx - $ax) * $midJ) / $n))
                        if ($spots -ne '') { $spots = $spots + ':' }
                        $spots = $spots + $cur.Substring(0, 1) + $midX
                    }
                    $cur = $cls
                    $run = 1
                    $runFrom = $j
                }
            }
            if (($cur -ne '') -and ($run -ge 8)) {
                if ($cur -eq 'power')      { $power  = $power  + 1 }
                elseif ($cur -eq 'spent')  { $spent  = $spent  + 1 }
                else                       { $hollow = $hollow + 1 }
                [int]$midJ = [int](($runFrom + $n) / 2)
                [int]$midX = [int]($ax + ((($bx - $ax) * $midJ) / $n))
                if ($spots -ne '') { $spots = $spots + ':' }
                $spots = $spots + $cur.Substring(0, 1) + $midX
            }
            $grab.Dispose()

            $where = ''
            if ($spots -ne '') { $where = '@' + $spots }
            $answers += "$power,$spent,$hollow$where"
        }

        # 1.32.0: AN ALL-BLACK CAPTURE IS NOT A ROW OF EMPTY PIPS.
        #
        # A pip holding nothing reads (13,15,23) and so does a screen
        # that was never captured, so the scanner called the whole of
        # his 20:28 session hollow: every line "0,0,1", sixteen readings
        # byte for byte the same, and the mod reported "0 free, 0 in
        # use" on a reactor that had just paid for a Health upgrade. One
        # number tells the two apart - a real mech screen has bright
        # artwork somewhere along these lines, a black picture has
        # nothing above 60 anywhere.
        if ($maxLum -lt 60) {
            Write-Log "PIPS: the brightest pixel on any of those $count line(s) is $maxLum of 255 - the screen could not be captured, so no pip was read"
            Write-Log "PIPS: $(Get-BlankReason)"
            Write-Log "PIPS: blank"
            return
        }

        Write-Log ("PIPS: " + ($answers -join '|'))
    } catch {
        Write-Log "PIPS failed at step '$step': $($_.Exception.Message)"
        Write-Log "PIPS: "
    }
}

<#
    Drag from one point to another, both in the game's own coordinates.

    "x1,y1,x2,y2,renderW,renderH". Used for the one thing in this game
    that a click cannot do: moving a weapon between the storage shelf and
    a mech's weapon slot.
#>
function DoHoldClick([string]$payload) {
    if (-not $script:clickReady) {
        Speak 'Click helper did not load' $true
        return
    }

    $bits = $payload -split ','
    if ($bits.Count -lt 5) { Write-Log "bad holdclick payload: $payload"; return }

    $gx = [double]$bits[0]; $gy = [double]$bits[1]
    $ms = [int]$bits[2]
    $gw = [double]$bits[3]; $gh = [double]$bits[4]

    $w = GetWindowInfo
    if ($w -eq $null) {
        Write-Log 'holdclick: no game window'
        Speak 'Cannot find the game window' $true
        return
    }

    $sx = if ($gw -gt 0) { $w.Width  / $gw } else { 1.0 }
    $sy = if ($gh -gt 0) { $w.Height / $gh } else { 1.0 }

    $tx = [int][Math]::Round($w.OriginX + ($gx * $sx))
    $ty = [int][Math]::Round($w.OriginY + ($gy * $sy))

    Write-Log ("holdclick: game($gx,$gy) hold ${ms}ms render(${gw}x${gh}) " +
               "client($($w.Width)x$($w.Height)) -> screen($tx,$ty)")

    [ItbInput]::HoldClick($tx, $ty, $ms)
}

function DoDrag([string]$payload) {
    if (-not $script:clickReady) {
        Speak 'Click helper did not load' $true
        return
    }

    $bits = $payload -split ','
    if ($bits.Count -lt 6) { Write-Log "bad drag payload: $payload"; return }

    $gx1 = [double]$bits[0]; $gy1 = [double]$bits[1]
    $gx2 = [double]$bits[2]; $gy2 = [double]$bits[3]
    $gw  = [double]$bits[4]; $gh  = [double]$bits[5]

    $w = GetWindowInfo
    if ($w -eq $null) {
        Write-Log 'drag: no game window'
        Speak 'Cannot find the game window' $true
        return
    }

    $sx = if ($gw -gt 0) { $w.Width  / $gw } else { 1.0 }
    $sy = if ($gh -gt 0) { $w.Height / $gh } else { 1.0 }

    [int]$tx1 = [Math]::Round($w.OriginX + ($gx1 * $sx))
    [int]$ty1 = [Math]::Round($w.OriginY + ($gy1 * $sy))
    [int]$tx2 = [Math]::Round($w.OriginX + ($gx2 * $sx))
    [int]$ty2 = [Math]::Round($w.OriginY + ($gy2 * $sy))

    Write-Log ("drag: game($gx1,$gy1)->($gx2,$gy2) render(${gw}x${gh}) " +
               "client($($w.Width)x$($w.Height)) -> screen($tx1,$ty1)->($tx2,$ty2)")

    [ItbInput]::DragTo($tx1, $ty1, $tx2, $ty2)
}

function DoClickHere() {
    if (-not $script:clickReady) {
        Speak 'Click helper did not load' $true
        return
    }
    Write-Log "click at current pointer: $([ItbInput]::CursorInfo())"
    [ItbInput]::ClickHere()
}

# Save a picture of the screen, for measuring screens that only appear while
# the pointer is resting somewhere.
#
# 0.37.0 captured a region the size of the game's client rect, which came
# out cut off at the right and bottom: the client rect is reported in the
# game's own units while the capture works in real screen pixels, so the
# two do not match when Windows is scaling the display. The whole screen is
# captured instead, and the sizes are logged so the scaling is known.
function DoScreenshot() {
    try {
        Add-Type -AssemblyName System.Drawing
        Add-Type -AssemblyName System.Windows.Forms

        $screen = [System.Windows.Forms.SystemInformation]::VirtualScreen
        $w = GetWindowInfo
        if ($w -ne $null) {
            Write-Log ("screenshot: game client $($w.Width)x$($w.Height) at $($w.OriginX),$($w.OriginY)")
        }
        Write-Log ("screenshot: screen $($screen.Width)x$($screen.Height) at $($screen.X),$($screen.Y)")

        $bmp = New-Object System.Drawing.Bitmap($screen.Width, $screen.Height)
        $gfx = [System.Drawing.Graphics]::FromImage($bmp)
        $gfx.CopyFromScreen($screen.X, $screen.Y, 0, 0, $bmp.Size)

        $name = "screen_" + (Get-Date).ToString('HHmmss') + ".png"
        $path = Join-Path $root $name
        $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
        $gfx.Dispose(); $bmp.Dispose()

        Write-Log "screenshot saved: $path"
        Speak "Screenshot saved as $name" $true
    } catch {
        Write-Log "screenshot failed: $($_.Exception.Message)"
        Speak 'Screenshot failed' $true
    }
}

<#
    The game's own digits, as pictures.

    1.69.0, from a log that said exactly what was wrong. Aimed properly at
    the shop's price badge, recognition read 2 as "2" and 3 as "3" - and
    read 1 as "panel" five times running, or as nothing at all. Every
    failure in that session was the digit one, every success a two or a
    three. That is not surprising: Windows' recogniser looks for words, and
    a bare vertical stroke with a serif carries no word for it to find.

    It does not have to be recognition. The game draws its numbers in a
    pixel font at a fixed size, so the same digit is the same handful of
    pixels every time, and the picture can simply be compared with a
    picture of each digit. Each glyph is reduced to an 8 by 12 grid - each
    cell set if half of it is ink - and the grid is compared cell by cell.

    1.72.0. The game does not draw its numbers at one size, and it does
    not merely scale them: the shop's price badge, the figures beside the
    star and the reactor icon, the civilian counter and the grid defence
    percentage are four different renderings. Averaging them into one
    pattern per digit fitted none of them - the badge's 2 went from an
    exact match to twenty-three cells wrong. So every rendering keeps its
    own pattern and the nearest one wins, with a digit only accepted when
    the nearest pattern of a DIFFERENT digit is at least three cells
    further away.

    The patterns below were taken from the game itself - the badges in a
    screenshot of the shop and the top bar's own figures - and tested two
    ways. Each sample was classified with its own pattern removed: nothing
    was ever given the wrong digit, and the eight that could not be placed
    were the renderings of which there is only one example. With every
    pattern present all twenty-seven samples were right, and none of the
    hundred and thirty-three letters and symbols in those screenshots was
    mistaken for a digit.

    Six, eight and nine appear nowhere in the screenshots, so they have no
    pattern. They are not guessed at: a digit with no pattern is left to
    recognition, and if that fails too its shape is written to this log,
    which is all anyone needs to add it.

    Flat strings of "digit=pattern", not a table of tables. PowerShell's
    nested arrays have cost this file three separate failures.
#>
$script:DigitShapes = @(
    '0=..####...######.###..#####....####....####....####....####....####....#####..###.######...####..',
    '1=...###...#####..######..######.....###.....###.....###.....###.....###.....###....#####.########',
    '1=...###....####..######..######..######.....###.....###.....###.....###.....###..################',
    '1=...###....####..######..######...#####.....###.....###.....###.....###.....###..################',
    '1=...###....####..######..######...#####.....###.....###.....###.....###.....###...###############',
    '1=...###....####..######..######....####.....###.....###.....###.....###.....###..################',
    '1=...##.....####..######..######..######.....###.....###.....###.....###....####..################',
    '1=...##......###..######..######..######.....###.....###.....###.....###.....###..################',
    '1=....##.....###...#####..######..######.....###.....###.....###.....###.....####.################',
    '2=.#######################......##......##....####...####....###...####...####....################',
    '2=.#######################.......#......##....####...####....###...####...####....################',
    '2=.######.###########...##......##.....###....####...####...####...####...####....################',
    '2=.######.###########...##......##......##....###.....###...####...###....####....################',
    '2=..#####..###############......##.....###....####...####...####...####...####....################',
    '3=.######.################......##.....###....###.....####......##......#####..###########.######.',
    '3=..######.###############.#.....#....####....####....####......##.......####...##########.######.',
    '4=....###....####...#####..###.##.###..##.#######.################.....##......##......##......##.',
    '5=###################.....#######.################......##......##......#####...##########.######.',
    '5=##################......######..#######.......##......##......##......##......##.....##########.',
    # 1.33.0: EIGHT, FROM HIS OWN LOG, EXACTLY AS THE NOTE ABOVE ASKED.
    #
    # "Six, eight and nine appear nowhere in the screenshots, so they
    # have no pattern ... its shape is written to this log, which is
    # all anyone needs to add it."
    #
    # 21 December, the star box at game (362,7), seven times between
    # 22:13:47 and 22:15:18, every one of them identical:
    #
    # OCR: glyph 18x28 matches no digit (nearest '5' at 22, next 25)
    # OCR: glyph shape .######.###########...#####...##########.###
    # ###.###########...#####...#####...#########
    # #.######.
    #
    # Laid out as the 8 by 12 grid it is compared on:
    #
    # .######.    ########    ###...##    ###...##
    # ########    .######.    ########    ###...##
    # ###...##    ###...##    ########    .######.
    #
    # - top loop closed, waist, bottom loop closed, the bottom loop a
    # row deeper than the top, which is how this font draws an eight.
    # The saved squad said 8 reputation at 22:14:27.
    #
    # Twenty-two cells from the nearest rival was never going to be
    # accepted, and it should not have been. With the pattern present
    # each of those seven reads answers 8, and his reputation stops
    # falling back to a saved figure that can be a mission out of date.
    #
    # Six and nine still have none. They are not guessed at here: a
    # digit with no pattern is left to recognition and then written to
    # this log, which is how this one arrived.
    '8=.######.###########...#####...##########.######.###########...#####...#####...##########.######.',
    '7=################......##.....###.....###....###.....###....###....####....###....####....###....',
    '7=################......##.....###.....##.....###.....###.....##....####....###.....###....###....'
)

# One glyph as an 8 by 12 grid. The bounds are worked out with whole
# numbers only: PowerShell's nested arrays have cost this file three
# separate failures, so nothing here is an array of arrays.
function NormaliseGlyph($mask, [int]$gx0, [int]$gy0, [int]$gw, [int]$gh) {
    $sb = New-Object System.Text.StringBuilder
    for ([int]$r = 0; $r -lt 12; $r++) {
        [int]$r0 = [Math]::Floor($r * $gh / 12.0)
        [int]$r1 = [Math]::Floor(($r + 1) * $gh / 12.0)
        if ($r1 -le $r0) { $r1 = $r0 + 1 }
        for ([int]$c = 0; $c -lt 8; $c++) {
            [int]$c0 = [Math]::Floor($c * $gw / 8.0)
            [int]$c1 = [Math]::Floor(($c + 1) * $gw / 8.0)
            if ($c1 -le $c0) { $c1 = $c0 + 1 }
            [int]$cell = 0
            [int]$total = 0
            for ([int]$y = $r0; ($y -lt $r1) -and ($y -lt $gh); $y++) {
                for ([int]$x = $c0; ($x -lt $c1) -and ($x -lt $gw); $x++) {
                    $total = $total + 1
                    if ($mask.GetPixel($gx0 + $x, $gy0 + $y).R -lt 128) { $cell = $cell + 1 }
                }
            }
            if (($total -gt 0) -and (($cell * 2) -ge $total)) {
                [void]$sb.Append('#')
            } else {
                [void]$sb.Append('.')
            }
        }
    }
    return $sb.ToString()
}

<#
    The number between two columns, read glyph by glyph.

    Returns the digits as a string, or nothing at all when any one glyph
    is uncertain - a number half guessed is worse than none, and the
    caller still has recognition to fall back on.
#>
function ReadDigitsByShape($mask, [int]$x0, [int]$x1, [int]$rh) {
    $starts = New-Object System.Collections.ArrayList
    $ends   = New-Object System.Collections.ArrayList
    [int]$run = -1

    for ([int]$x = $x0; $x -le $x1; $x++) {
        [int]$ink = 0
        for ([int]$y = 0; $y -lt $rh; $y++) {
            if ($mask.GetPixel($x, $y).R -lt 128) { $ink = 1; break }
        }
        if ($ink -eq 1) {
            if ($run -lt 0) { $run = $x }
        } elseif ($run -ge 0) {
            [void]$starts.Add($run); [void]$ends.Add($x - 1); $run = -1
        }
    }
    if ($run -ge 0) { [void]$starts.Add($run); [void]$ends.Add($x1) }

    # A price is one or two digits - but the population is four, and
    # refusing it here is the other half of why that box never read.
    #
    # 1.33.0. The guard this replaces was belt and braces; the belt is
    # the test on each glyph further down, where a digit is accepted
    # only when it is within eight cells of a pattern AND at least three
    # cells further from the nearest DIFFERENT digit. That is the test
    # that was measured - none of the hundred and thirty-three letters
    # and symbols in the shop and top-bar screenshots was mistaken for a
    # digit - and it is applied to every group here, with the whole read
    # refused if any one group fails it. Six is enough for any figure
    # this game shows and still refuses a box full of words.
    if (($starts.Count -lt 1) -or ($starts.Count -gt 6)) { return $null }

    $out = ''
    for ([int]$i = 0; $i -lt $starts.Count; $i++) {
        [int]$a = $starts[$i]
        [int]$b = $ends[$i]
        [int]$gy0 = -1
        [int]$gy1 = -1
        for ([int]$y = 0; $y -lt $rh; $y++) {
            [int]$ink = 0
            for ([int]$x = $a; $x -le $b; $x++) {
                if ($mask.GetPixel($x, $y).R -lt 128) { $ink = 1; break }
            }
            if ($ink -eq 1) {
                if ($gy0 -lt 0) { $gy0 = $y }
                $gy1 = $y
            }
        }
        [int]$gw = $b - $a + 1
        [int]$gh = $gy1 - $gy0 + 1
        if (($gw -lt 3) -or ($gh -lt 6)) { return $null }

        $shape = NormaliseGlyph $mask $a $gy0 $gw $gh

        # The nearest pattern of all, then the nearest pattern of a
        # DIFFERENT digit. Two passes, because a digit may have several
        # patterns and the runner-up among its own tells us nothing: what
        # matters is how far away the nearest rival digit is.
        [int]$best = 999
        $pick = '?'
        foreach ($entry in $script:DigitShapes) {
            $name = $entry.Substring(0, 1)
            $t = $entry.Substring(2)
            [int]$d = 0
            for ([int]$k = 0; $k -lt 96; $k++) {
                if ($shape[$k] -ne $t[$k]) { $d = $d + 1 }
            }
            if ($d -lt $best) { $best = $d; $pick = $name }
        }

        [int]$second = 999
        foreach ($entry in $script:DigitShapes) {
            $name = $entry.Substring(0, 1)
            if ($name -eq $pick) { continue }
            $t = $entry.Substring(2)
            [int]$d = 0
            for ([int]$k = 0; $k -lt 96; $k++) {
                if ($shape[$k] -ne $t[$k]) { $d = $d + 1 }
            }
            if ($d -lt $second) { $second = $d }
        }

        # Both tests matter. Close to one pattern is not enough on its own
        # if it is nearly as close to a different digit; a digit with no
        # pattern at all sits far from every one of them.
        if (($best -le 8) -and (($second - $best) -ge 3)) {
            Write-Log "OCR: glyph ${gw}x${gh} is '$pick' (differs in $best cells, next nearest $second)"
            $out = $out + $pick
        } else {
            Write-Log "OCR: glyph ${gw}x${gh} matches no digit (nearest '$pick' at $best, next $second)"
            Write-Log "OCR: glyph shape $shape"
            return $null
        }
    }
    return $out
}

<#
    Read a part of the screen aloud.

    Some numbers in this game are pictures, not text: the shop's prices,
    the health pips, the civilian count. They never reach the mod, so the
    only way to read them is to look at the screen. Windows has an OCR
    engine built in (Windows.Media.Ocr), which needs no install.

    The payload is "x,y,w,h,renderW,renderH" in the game's own
    coordinates, converted here the same way clicks are.
#>
function DoReadRegion([string]$payload) {
    # Each step is logged, so a failure names itself instead of arriving as
    # one unhelpful message at the end. The 0.99.0 session failed with
    # "System.Object[] does not contain a method named op_Multiply" AFTER
    # the coordinates were worked out correctly, which pointed at the
    # New-Object call: "New-Object Bitmap($a * 3, $b * 3)" is parsed
    # ambiguously by PowerShell. Bitmap objects are now made with ::new,
    # and every number is cast before use.
    $step = 'start'
    try {
        $parts = $payload -split ','
        if ($parts.Count -lt 6) { Write-Log "OCR: bad payload $payload"; return }

        $step = 'window'
        $w = @(GetWindowInfo)[0]
        if ($w -eq $null) { Speak 'Cannot find the game window' $true; return }

        $gx = [double]$parts[0]; $gy = [double]$parts[1]
        $gw = [double]$parts[2]; $gh = [double]$parts[3]
        $renderW = [double]$parts[4]; $renderH = [double]$parts[5]

        $winW = [double]$w.Width;   $winH = [double]$w.Height
        $winX = [double]$w.OriginX; $winY = [double]$w.OriginY

        $scaleX = 1.0; if ($renderW -gt 0) { $scaleX = $winW / $renderW }
        $scaleY = 1.0; if ($renderH -gt 0) { $scaleY = $winH / $renderH }

        [int]$rx = [Math]::Round($winX + ($gx * $scaleX))
        [int]$ry = [Math]::Round($winY + ($gy * $scaleY))
        [int]$rw = [Math]::Round($gw * $scaleX)
        [int]$rh = [Math]::Round($gh * $scaleY)
        if ($rw -lt 8) { $rw = 8 }
        if ($rh -lt 8) { $rh = 8 }

        Write-Log "OCR: game ($gx,$gy) ${gw}x${gh} -> screen ($rx,$ry) ${rw}x${rh}"

        $step = 'drawing types'
        Add-Type -AssemblyName System.Drawing
        Add-Type -AssemblyName System.Runtime.WindowsRuntime

        $step = 'capture'
        $grab = Get-Grab $rx $ry $rw $rh $w

        # Recognition ignores a lone character, particularly a pale one on
        # a dark background: saved people (four digits) read perfectly
        # while reputation and cores (one digit each) read as nothing at
        # all. A short number is therefore turned black-on-white and
        # repeated until it looks like a word; a long one is sent exactly
        # as captured, which is how saved people read correctly in 1.01.0
        # and what 1.03.0 broke by treating every figure the same way.
        #
        # A black-on-white copy, used for measuring where the ink is and,
        # when a number is too short to read on its own, for the repeated
        # picture. A number wide enough to read is sent as captured, which
        # is how saved people read correctly in 1.01.0.
        $step = 'mask'
        $mask = [System.Drawing.Bitmap]::new($rw, $rh)
        # 1.32.0: and how bright the brightest pixel was. See the blank
        # check below - this is the one number that tells a box with no
        # figure in it from a screen that was never captured at all.
        [int]$maxLum = 0
        for ($py = 0; $py -lt $rh; $py++) {
            for ($px = 0; $px -lt $rw; $px++) {
                $c = $grab.GetPixel($px, $py)
                $lum = [int](0.299 * $c.R + 0.587 * $c.G + 0.114 * $c.B)
                if ($lum -gt $maxLum) { $maxLum = $lum }
                if ($lum -gt 140) {
                    $mask.SetPixel($px, $py, [System.Drawing.Color]::Black)
                } else {
                    $mask.SetPixel($px, $py, [System.Drawing.Color]::White)
                }
            }
        }

        # 1.32.0: A SCREEN THAT WAS NOT CAPTURED, SAID AS ITSELF.
        #
        #     "reputation and cores are not read now"
        #
        # His 20:28 session: thirty-two reads asked for, thirty-two came
        # back empty, every one of them "ink -1--1" - not one pixel above
        # 140 anywhere in the box. Three different boxes, the whole top
        # strip, the same answer. The pip reading in the same session was
        # byte-for-byte identical sixteen times running, each line one
        # run of near-black, which is what an all-black picture looks
        # like to the pip scanner. The 17:56 session - same companion
        # version, same window geometry, same machine - read '4', '0'
        # and '1000' and moved its pips about.
        #
        # So nothing was wrong with the box, the scaling or the engine:
        # the capture itself came back black, and the mod had no way to
        # say so. "Nothing readable there" sent us looking at the boxes
        # instead. This says the true thing, and keeps the RAW picture -
        # the saved one used to be the black-on-white copy, which for a
        # blank capture is a plain white rectangle and tells nobody
        # anything.
        if ($maxLum -lt 60) {
            $qb = ($parts.Count -ge 8 -and $parts[7].Trim() -eq 'quiet')
            Write-Log "OCR: the brightest pixel in that box is $maxLum of 255 - the screen could not be captured, so nothing was read"
            Write-Log "OCR: $(Get-BlankReason)"
            try {
                $blankKeep = Join-Path $root ("capture_blank_{0}.png" -f (Get-Date -Format 'HHmmss'))
                $grab.Save($blankKeep, [System.Drawing.Imaging.ImageFormat]::Png)
                Write-Log "OCR: the raw picture is saved at $blankKeep"
            } catch {
                Write-Log "OCR: the raw picture could not be saved"
            }
            if (-not $qb) { Speak 'The screen could not be captured' $true }
            Write-Log "OCR: read ''"
            $mask.Dispose()
            $grab.Dispose()
            return
        }

        # Plain numbers only. Nested arrays in PowerShell have now cost
        # three attempts at this - "does not contain a method named
        # op_Multiply", then op_Subtraction - so the ink is measured with
        # four integers and nothing else.
        $step = 'find the digits'
        [int]$firstInk = -1      # first column with any ink
        [int]$iconEnd  = -1      # last column of the leftmost group
        [int]$afterGap = -1      # first column after that group's gap
        [int]$lastInk  = -1      # last column with any ink
        [int]$runGap   = 0

        for ([int]$px = 0; $px -lt $rw; $px++) {
            [int]$ink = 0
            for ([int]$py = 0; $py -lt $rh; $py++) {
                if ($mask.GetPixel($px, $py).R -lt 128) { $ink = 1; break }
            }

            if ($ink -eq 1) {
                if ($firstInk -lt 0) { $firstInk = $px }
                if ($iconEnd -ge 0 -and $afterGap -lt 0 -and $runGap -ge 2) { $afterGap = $px }
                $lastInk = $px
                $runGap = 0
            } else {
                if ($firstInk -ge 0 -and $iconEnd -lt 0 -and $runGap -eq 0) { $iconEnd = $px - 1 }
                $runGap = $runGap + 1
            }
        }

        $digitsOnly = ($parts.Count -ge 7 -and $parts[6].Trim() -eq 'digits')

        # 1.69.0. The reading is always written to the log, which is where
        # the mod now reads it back from; speaking it here as well is a
        # second voice saying the bare figure just before the mod says it
        # in a sentence. A caller that wants the sentence asks for quiet.
        $quiet = ($parts.Count -ge 8 -and $parts[7].Trim() -eq 'quiet')

        [int]$cutL = 0
        [int]$cutR = $rw - 1
        if ($digitsOnly -and $afterGap -gt 0 -and $lastInk -gt $afterGap) {
            $cutL = $afterGap - 2
            $cutR = $lastInk + 2
            if ($cutL -lt 0) { $cutL = 0 }
            if ($cutR -gt ($rw - 1)) { $cutR = $rw - 1 }
        }
        [int]$cutW = $cutR - $cutL + 1

        [int]$copies = 1
        if ($digitsOnly -and $cutW -le ($rh * 1.2)) { $copies = 4 }

        # 1.33.0: A WIDE FIGURE KEEPS ITS NARROWING. THE PEOPLE BOX IS
        # WIDE, AND THAT IS THE WHOLE OF WHY IT NEVER READ.
        #
        # His 21 December session asked for the population eight times
        # and every one came back the same:
        #
        #     OCR: game (1021,7) 147x37 -> screen (1276,9) 184x46
        #     OCR: ink 33-165, icon ends 59, digits from 76,
        #          strip 184 of 184, 1 cop(ies)
        #     OCR: '' holds no figure, discarded
        #
        # The narrowing had already found it: the icon to column 59, the
        # digits from 76 to 165, a strip 94 wide. Then the four-copy test
        # - is the strip no wider than 1.2 times its height - said no,
        # because a four-figure population is twice the width of a one or
        # two digit price, and the line below threw the narrowing away
        # along with it. The engine was handed all 184 columns, people
        # icon included, and answered nothing.
        #
        # The copies are what that test was about and they stay as they
        # were: four small copies side by side is a trick for a glyph too
        # small to recognise alone, and a 94-wide strip neither needs it
        # nor fits it. Widening back to the whole box was never part of
        # that, and only ever cost a reading.
        if ($copies -eq 1 -and -not ($digitsOnly -and $afterGap -gt 0 -and $lastInk -gt $afterGap)) {
            $cutL = 0; $cutR = $rw - 1; $cutW = $rw
        }

        Write-Log "OCR: ink $firstInk-$lastInk, icon ends $iconEnd, digits from $afterGap, strip ${cutW} of ${rw}, $copies cop(ies)"

        # The digits are compared with the game's own before recognition is
        # asked at all: it is exact where this works, it costs no engine
        # call, and it is the only thing that reads a bare 1.
        if ($digitsOnly) {
            $step = 'match the shape'
            [int]$shapeL = $cutL
            [int]$shapeR = $cutR
            if (($afterGap -gt 0) -and ($lastInk -gt $afterGap)) {
                $shapeL = $afterGap
                $shapeR = $lastInk
            }
            $byShape = ReadDigitsByShape $mask $shapeL $shapeR $rh
            if (-not [string]::IsNullOrWhiteSpace($byShape)) {
                $mask.Dispose()
                $grab.Dispose()
                if (-not $quiet) { Speak $byShape $true }
                Write-Log "OCR: read '$byShape'"
                return
            }
        }

        $step = 'enlarge'
        [int]$margin = 40
        [int]$pieceW = $cutW * 4
        [int]$pieceH = $rh * 4
        [int]$gap = 24
        [int]$bigW = ($pieceW * $copies) + ($gap * ($copies - 1)) + ($margin * 2)
        [int]$bigH = $pieceH + ($margin * 2)

        $source = $grab
        if ($copies -gt 1) { $source = $mask }

        $big = [System.Drawing.Bitmap]::new($bigW, $bigH)
        $g2 = [System.Drawing.Graphics]::FromImage($big)
        $g2.Clear([System.Drawing.Color]::White)
        $g2.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor

        $srcRect = [System.Drawing.Rectangle]::new($cutL, 0, $cutW, $rh)
        for ($i = 0; $i -lt $copies; $i++) {
            [int]$dx = $margin + ($i * ($pieceW + $gap))
            $dstRect = [System.Drawing.Rectangle]::new($dx, $margin, $pieceW, $pieceH)
            $g2.DrawImage($source, $dstRect, $srcRect, [System.Drawing.GraphicsUnit]::Pixel)
        }
        $g2.Dispose()
        $mask.Dispose()
        $grab.Dispose()

        $step = 'save'
        $tmp = Join-Path $env:TEMP 'itb_ocr.png'
        $big.Save($tmp, [System.Drawing.Imaging.ImageFormat]::Png)
        $big.Dispose()

        $step = 'winrt types'
        [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime] | Out-Null
        [Windows.Graphics.Imaging.BitmapDecoder, Windows.Graphics.Imaging, ContentType = WindowsRuntime] | Out-Null
        [Windows.Media.Ocr.OcrEngine, Windows.Media.Ocr, ContentType = WindowsRuntime] | Out-Null

        $step = 'await helper'
        $asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
            $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and
            $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]

        $step = 'open file'
        $t1 = $asTaskGeneric.MakeGenericMethod([Windows.Storage.StorageFile]).Invoke(
                $null, @([Windows.Storage.StorageFile]::GetFileFromPathAsync($tmp)))
        $t1.Wait(5000) | Out-Null
        $file = $t1.Result

        $step = 'open stream'
        $t2 = $asTaskGeneric.MakeGenericMethod([Windows.Storage.Streams.IRandomAccessStream]).Invoke(
                $null, @($file.OpenAsync([Windows.Storage.FileAccessMode]::Read)))
        $t2.Wait(5000) | Out-Null
        $stream = $t2.Result

        $step = 'decode'
        $t3 = $asTaskGeneric.MakeGenericMethod([Windows.Graphics.Imaging.BitmapDecoder]).Invoke(
                $null, @([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($stream)))
        $t3.Wait(5000) | Out-Null
        $decoder = $t3.Result

        $step = 'software bitmap'
        $t4 = $asTaskGeneric.MakeGenericMethod([Windows.Graphics.Imaging.SoftwareBitmap]).Invoke(
                $null, @($decoder.GetSoftwareBitmapAsync()))
        $t4.Wait(5000) | Out-Null
        $bitmap = $t4.Result

        $step = 'engine'
        $engine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
        if ($engine -eq $null) {
            Speak 'No text recognition available on this computer' $true
            Write-Log 'OCR: no engine for the current languages'
            return
        }

        $step = 'recognise'
        $t5 = $asTaskGeneric.MakeGenericMethod([Windows.Media.Ocr.OcrResult]).Invoke(
                $null, @($engine.RecognizeAsync($bitmap)))
        $t5.Wait(5000) | Out-Null
        $result = $t5.Result

        $text = ($result.Text -replace '\s+', ' ').Trim()

        # The icon beside a figure comes back as a stray letter - saved
        # people read as "a 2775" - so when a number is what was asked
        # for, the number is what is spoken.
        if ($digitsOnly) {
            $digits = [regex]::Matches($text, '\d+')
            if ($digits.Count -gt 0) {
                $best = ''
                foreach ($m in $digits) { if ($m.Value.Length -ge $best.Length) { $best = $m.Value } }

                # Four copies were read, so a quarter of what came back is
                # the number itself.
                if ($copies -gt 1) {
                    if ($digits.Count -eq $copies) {
                        $best = $digits[0].Value
                    } elseif (($best.Length % $copies) -eq 0) {
                        $best = $best.Substring(0, $best.Length / $copies)
                    }
                }

                Write-Log "OCR: '$text' -> $best"
                $text = $best
            } else {
                # A number was asked for and a word came back. The shop's
                # 1 was read as "panel" five times in one session, and the
                # mod dutifully announced "costs panel". Nothing is a far
                # better answer than a word where a figure belongs.
                Write-Log "OCR: '$text' holds no figure, discarded"
                $text = ''
            }
        }

        if ([string]::IsNullOrWhiteSpace($text)) {
            if (-not $quiet) { Speak 'Nothing readable there' $true }

            # An answer, even an empty one. The mod waits for a line that
            # says "read" before it will speak; without one it has to sit
            # out its whole four seconds of patience before admitting that
            # nothing came back. This is that line.
            Write-Log "OCR: read ''"

            # Keep the picture that could not be read, so it can be looked
            # at rather than guessed about.
            try {
                $keep = Join-Path $root ("ocr_failed_{0}.png" -f (Get-Date -Format 'HHmmss'))
                Copy-Item $tmp $keep -Force
                Write-Log "OCR: nothing read from ($rx,$ry) ${rw}x${rh} - saved $keep"
            } catch {
                Write-Log "OCR: nothing read from ($rx,$ry) ${rw}x${rh}"
            }
        } else {
            if (-not $quiet) { Speak $text $true }
            Write-Log "OCR: read '$text'"
        }
    } catch {
        Speak 'Could not read that part of the screen' $true
        Write-Log "OCR failed at step '$step': $($_.Exception.Message)"
    }
}

<#
    Read a box that has no text and no artwork.

    A checkbox here is drawn as a plain rectangle, not an image: the
    scanner found nothing at the tutorial tips box (1.24.0 log). Its state
    is still plain to see - the square is white when empty and carries a
    dark mark when ticked - so the interior is measured and the two
    outcomes are named by the caller.

    Payload: x,y,w,h,renderW,renderH,percent,highWord,lowWord
    The bright share of the interior is compared with percent: at or above
    it speaks highWord, below it lowWord.
#>
function DoReadBox([string]$payload) {
    try {
        $parts = $payload -split ','
        if ($parts.Count -lt 9) { Write-Log "box: bad payload $payload"; return }

        $w = @(GetWindowInfo)[0]
        if ($w -eq $null) { Speak 'Cannot find the game window' $true; return }

        $gx = [double]$parts[0]; $gy = [double]$parts[1]
        $gw = [double]$parts[2]; $gh = [double]$parts[3]
        $renderW = [double]$parts[4]; $renderH = [double]$parts[5]
        $pct = [double]$parts[6]
        $highWord = $parts[7]; $lowWord = $parts[8]

        $scaleX = 1.0; if ($renderW -gt 0) { $scaleX = [double]$w.Width / $renderW }
        $scaleY = 1.0; if ($renderH -gt 0) { $scaleY = [double]$w.Height / $renderH }

        [int]$rx = [Math]::Round([double]$w.OriginX + ($gx * $scaleX))
        [int]$ry = [Math]::Round([double]$w.OriginY + ($gy * $scaleY))
        [int]$rw = [Math]::Round($gw * $scaleX)
        [int]$rh = [Math]::Round($gh * $scaleY)
        if ($rw -lt 4) { $rw = 4 }
        if ($rh -lt 4) { $rh = 4 }

        Add-Type -AssemblyName System.Drawing
        $grab = Get-Grab $rx $ry $rw $rh $w

        [int]$bright = 0
        [int]$total = 0
        [int]$most = 0
        for ($py = 0; $py -lt $rh; $py++) {
            for ($px = 0; $px -lt $rw; $px++) {
                $c = $grab.GetPixel($px, $py)
                $total = $total + 1
                [int]$sum = $c.R + $c.G + $c.B
                if ($sum -gt $most) { $most = $sum }
                if ($sum -gt 300) { $bright = $bright + 1 }
            }
        }
        $grab.Dispose()

        # 1.36.0: nothing but pure black is a capture that did not happen.
        if ($most -eq 0) {
            Write-Log 'box: blank - the screen could not be captured'
            return
        }

        $share = 0.0
        if ($total -gt 0) { $share = 100.0 * $bright / $total }

        $word = $lowWord
        if ($share -ge $pct) { $word = $highWord }

        Write-Log ("box: ({0},{1}) {2}x{3} bright {4:N1}% -> {5}" -f $rx, $ry, $rw, $rh, $share, $word)
        Speak $word $true
    } catch {
        Write-Log "box read failed: $($_.Exception.Message)"
        Speak 'Could not read that box' $true
    }
}

# 1.31.0: press one key, named by its Windows virtual-key code.
#
# The mod asks for this only to press a key the GAME has told it about -
# its own stored hotkey for arming a weapon - so that an attack goes in
# through the front door the way the player's own keypress does. The
# companion decides nothing here: it taps the number it is given.
function DoKeyTap([string]$payload) {
    $vk = 0
    if (-not [int]::TryParse($payload.Trim(), [ref]$vk)) {
        Write-Log "key tap: '$payload' is not a number"
        return
    }
    if ($vk -lt 1 -or $vk -gt 254) {
        Write-Log "key tap: $vk is out of range"
        return
    }
    [ItbInput]::KeyTap([byte]$vk)
    Write-Log "key tap: virtual key $vk"
}

function DoSelfTest() {
    $parts = @('Companion 0.98.0.')

    if ($script:jawsWorking)     { $parts += 'Speaking through JAWS.' }
    elseif ($script:nvdaWorking) { $parts += 'Speaking through NVDA.' }
    elseif ($sapi -ne $null)     { $parts += 'Speaking through SAPI. Still checking for JAWS and NVDA.' }
    else                         { $parts += 'No speech backend.' }

    if (-not $script:nvdaReady) { $parts += "NVDA: $($script:nvdaNote)." }

    if ($script:clickReady)   { $parts += 'Click helper ready.' }
    else                      { $parts += 'Click helper failed to load.' }

    $w = GetWindowInfo
    if ($w -eq $null) {
        $parts += 'Game window not found.'
    } else {
        $parts += ("Game window client $($w.Width) by $($w.Height), " +
                   "origin $($w.OriginX), $($w.OriginY).")
        $c = [ItbInput]::CursorInfo()
        if (-not [string]::IsNullOrWhiteSpace($c)) {
            $cp = $c -split ' '
            $parts += "Pointer at $($cp[0]), $($cp[1])."
        }
    }

    $msg = ($parts -join ' ')
    Write-Log "self test: $msg"
    Speak $msg $true
}

Speak 'Speech companion running' $true

# --------------------------------------------------------------- tail loop

$offset    = 0
$idleTicks = 0

while ($true) {

    if (-not (Get-Process -Name 'Breach' -ErrorAction SilentlyContinue)) {
        $idleTicks++
        if ($idleTicks -gt 400) {
            Write-Log 'Breach.exe not running - exiting'
            break
        }
    } else {
        $idleTicks = 0
    }

    if (Test-Path $channel) {
        $fs = $null
        try {
            $fs = [System.IO.File]::Open(
                    $channel,
                    [System.IO.FileMode]::Open,
                    [System.IO.FileAccess]::Read,
                    [System.IO.FileShare]::ReadWrite)

            $len = $fs.Length
            if ($len -lt $offset) {
                Write-Log 'channel truncated - resetting offset'
                $offset = 0
            }

            if ($len -gt $offset) {
                $null   = $fs.Seek($offset, [System.IO.SeekOrigin]::Begin)
                $sr     = New-Object System.IO.StreamReader($fs)
                $chunk  = $sr.ReadToEnd()
                $offset = $len
                $sr.Close()

                foreach ($raw in ($chunk -split "`n")) {
                    $line = $raw.TrimEnd("`r")
                    if ($line -eq '') { continue }

                    $parts = $line -split "`t", 3
                    if ($parts.Count -lt 3) { continue }

                    switch ($parts[1]) {
                        'x'     { StopSpeech }
                        'c'     { DoClick $parts[2] }
                        'm'     { DoClick $parts[2] $true }
                        'b'     { DoClick $parts[2] $false $true }
                        'g'     { DoDrag $parts[2] }
                        'h'     { DoHoldClick $parts[2] }
                        'v'     { Load-Picture $parts[2] }
                        'l'     { DoPips $parts[2]; Clear-Picture }
                        'o'     { DoColours $parts[2]; Clear-Picture }
                        'q'     { DoPipMap $parts[2]; Clear-Picture }
                        'p'     { DoClickHere }
                        'f'     { DoFullscreenCheck }
                        't'     { DoSelfTest }
                        's'     { DoScreenshot }
                        'r'     { DoReadRegion $parts[2]; Clear-Picture }
                        'k'     { DoReadBox $parts[2]; Clear-Picture }
                        'y'     { DoKeyTap $parts[2] }
                        'n'     { Speak $parts[2] $false }
                        default { Speak $parts[2] $true }
                    }
                }
            }
        } catch {
        } finally {
            if ($fs -ne $null) { $fs.Close() }
        }
    }

    Start-Sleep -Milliseconds 25
}

Write-Log '=== companion stopped ==='
