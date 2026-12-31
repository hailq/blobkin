using System.Diagnostics;
using System.Runtime.InteropServices;
using Avalonia;
using Avalonia.Controls;
using Blobkin.Core;
using Microsoft.Win32;

namespace Blobkin;

/// <summary>Everything only Windows can do. On a Mac, where Blobkin is only tried out, most of it does nothing.</summary>
static class Here
{
    static bool Windows => OperatingSystem.IsWindows();

    /// <summary>Tests decide these themselves, whatever the computer is set to.</summary>
    public static (bool? Calm, bool? Fahrenheit) Pretended;

    // MARK: The computer

    /// <summary>Like "HH:mm" or "h:mm tt", from the settings of Windows.</summary>
    public static string TimeFormat
    {
        get
        {
            if (!OperatingSystem.IsWindows()) return "HH:mm";
            using var key = Registry.CurrentUser.OpenSubKey(@"Control Panel\International");
            return key?.GetValue("sShortTime") is string { Length: > 0 } f && f.All(c => "Hhmst: .'".Contains(c)) && f.Contains('m') ? f : "HH:mm";
        }
    }

    /// <summary>Someone switched off animations in Windows, or saves the battery.</summary>
    public static bool Calm
    {
        get
        {
            if (Pretended.Calm is { } calm) return calm;
            if (!Windows) return false;
            var on = 1;
            if (SystemParametersInfo(0x1042, 0, ref on, 0) && on == 0) return true;
            return GetSystemPowerStatus(out var p) && p.Saver == 1;
        }
    }

    /// <summary>Set to US units in Windows. Britain measures some things its own way, but its weather is in Celsius.</summary>
    public static bool Fahrenheit
    {
        get
        {
            if (Pretended.Fahrenheit is { } f) return f;
            if (!OperatingSystem.IsWindows()) return false;
            using var key = Registry.CurrentUser.OpenSubKey(@"Control Panel\International");
            return key?.GetValue("iMeasure") is "1";
        }
    }

    /// <summary>Milliseconds since the last key or movement.</summary>
    public static double Idle
    {
        get
        {
            var last = new LastInput { Size = 8 };
            return Windows && GetLastInputInfo(ref last) ? unchecked((uint)Environment.TickCount - last.Time) : 0;
        }
    }

    /// <summary>The lock screen, or a password question, covers everything. Nobody else may open that desktop.</summary>
    public static bool Locked
    {
        get
        {
            if (!Windows) return false;
            var desktop = OpenInputDesktop(0, false, 1);
            if (desktop == 0) return true;
            CloseDesktop(desktop);
            return false;
        }
    }

    /// <summary>Where the window in use is, unless it is one of Blobkin's own or the desktop. Only its place, not what it shows.</summary>
    public static Area? WindowInUse
    {
        get
        {
            if (!Windows || GetForegroundWindow() is not (not 0 and var w) || IsIconic(w)) return null;
            GetWindowThreadProcessId(w, out var id);
            var name = new char[32];
            if (id == Environment.ProcessId || new string(name, 0, GetClassName(w, name, name.Length)) is "Progman" or "WorkerW") return null;
            // The visible frame, without the shadow around it.
            if (DwmGetWindowAttribute(w, 9, out var r, 16) != 0 && !GetWindowRect(w, out r)) return null;
            return r.Right - r.Left > 100 && r.Bottom - r.Top > 100 ? new(r.Left, r.Top, r.Right - r.Left, r.Bottom - r.Top) : null;
        }
    }

    /// <summary>A presentation, a game or a film fills the screen.</summary>
    public static bool Busy => Windows && SHQueryUserNotificationState(out var state) == 0 && state is 2 or 3 or 4;

    /// <summary>How many pixels an icon in the tray has.</summary>
    public static int TraySize => Windows && GetSystemMetrics(49) is >= 16 and <= 256 and var n ? n : 44;

    public static void Ding() { if (Windows) MessageBeep(0x40); }

    public static void Browse(string link)
    {
        try { Process.Start(new ProcessStartInfo(link) { UseShellExecute = true })?.Dispose(); }
        catch (Exception e) when (e is System.ComponentModel.Win32Exception or InvalidOperationException) { } // nothing can open it
    }

    // MARK: Open at login

    const string Run = @"Software\Microsoft\Windows\CurrentVersion\Run", Approved = @"Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run";

    public static bool CanOpenAtLogin => Windows;
    public static bool OpensAtLogin
    {
        get
        {
            if (!OperatingSystem.IsWindows()) return false;
            using var run = Registry.CurrentUser.OpenSubKey(Run);
            using var approved = Registry.CurrentUser.OpenSubKey(Approved);
            // Someone can also switch it off in the Task Manager, which writes an odd first number.
            return run?.GetValue("Blobkin") is string && !(approved?.GetValue("Blobkin") is byte[] { Length: > 0 } b && b[0] % 2 == 1);
        }
        set
        {
            if (!OperatingSystem.IsWindows()) return;
            using var run = Registry.CurrentUser.CreateSubKey(Run);
            using var approved = Registry.CurrentUser.OpenSubKey(Approved, true);
            approved?.DeleteValue("Blobkin", false);
            if (value) run.SetValue("Blobkin", $"\"{Environment.ProcessPath}\""); else run.DeleteValue("Blobkin", false);
        }
    }

    // MARK: Only once

    static EventWaitHandle? knock;
    /// <summary>True for the first Blobkin. A second one only asks the first to open its window.</summary>
    public static bool First(Action open)
    {
        if (!Windows) return true;
        knock = new EventWaitHandle(false, EventResetMode.AutoReset, @"Local\Blobkin.Open", out var first);
        if (!first) { AllowSetForegroundWindow(-1); knock.Set(); return false; }
        ThreadPool.RegisterWaitForSingleObject(knock, (_, _) => open(), null, -1, false);
        return true;
    }

    // MARK: Windows that float

    /// <summary>Never takes the keyboard, and stays out of Alt+Tab.</summary>
    public static void Float(Window w)
    {
        if (Windows) Win32Properties.AddWindowStylesCallback(w, (style, extra) => (style, extra | NoActivate | ToolWindow));
    }

    /// <summary>Lets the mouse reach what is behind the window, or not.</summary>
    public static void PassThrough(Window w, bool on)
    {
        if (!Windows || w.TryGetPlatformHandle() is not { } h) return;
        var now = GetWindowLongPtr(h.Handle, -20);
        SetWindowLongPtr(h.Handle, -20, on ? now | Transparent | Layered : now & ~Transparent);
        if (on) SetLayeredWindowAttributes(h.Handle, 0, 255, 2);
    }
    public static bool CanPassThrough => Windows;
    public static PixelPoint? Pointer => Windows && GetCursorPos(out var p) ? new PixelPoint(p.X, p.Y) : null;

    // MARK: "Show me"

    static readonly HashSet<string> terminals = new(StringComparer.OrdinalIgnoreCase)
    {
        "WindowsTerminal", "WindowsTerminalPreview", "conhost", "OpenConsole", "cmd", "powershell", "pwsh", "mintty", "Code", "Code - Insiders", "Cursor", "Windsurf", "Zed",
        "wezterm-gui", "alacritty", "warp", "Hyper", "Tabby", "idea64", "webstorm64", "pycharm64", "rider64", "devenv",
    };

    /// <summary>The window used last among those of some programs. Windows lists them from front to back.</summary>
    static nint Front(Predicate<string> program)
    {
        nint found = 0;
        EnumWindows((w, _) =>
        {
            if (!IsWindowVisible(w) || GetWindowTextLength(w) == 0) return true;
            GetWindowThreadProcessId(w, out var id);
            try { using var p = Process.GetProcessById(id); if (program(p.ProcessName)) found = w; }
            catch (Exception e) when (e is ArgumentException or InvalidOperationException) { } // just closed
            return found == 0;
        }, 0);
        return found;
    }

    static bool Knows(string protocol)
    {
        if (!OperatingSystem.IsWindows()) return false;
        using var key = Registry.ClassesRoot.OpenSubKey(protocol);
        return key?.GetValue("URL Protocol") is not null;
    }
    static nint Window(Session s) => s.Place switch
    {
        Place.ClaudeApp => Front(p => p.Equals("claude", StringComparison.OrdinalIgnoreCase)),
        Place.CodexApp => Front(p => p.Equals("codex", StringComparison.OrdinalIgnoreCase)),
        Place.Terminal => Front(terminals.Contains),
        _ => 0,
    };

    static readonly Dictionary<Place, (bool Can, long At)> known = [];
    /// <summary>Whether the app a session runs in can be brought forward. Remembered for a moment, because this is asked often.</summary>
    public static bool CanShow(Session s)
    {
        if (!Windows || s.Place is not { } place) return false;
        if (known.TryGetValue(place, out var k) && Environment.TickCount64 - k.At < 5000) return k.Can;
        var can = place == Place.ClaudeApp && Knows("claude") || place == Place.CodexApp && Knows("codex") || Window(s) != 0;
        known[place] = (can, Environment.TickCount64);
        return can;
    }

    public static void Show(Session s)
    {
        if (!Windows) return;
        if (Doorway.Link(s) is { } link && Knows("codex")) { Browse(link); return; }
        if (Window(s) is not 0 and var w)
        {
            if (IsIconic(w)) ShowWindow(w, 9);
            SetForegroundWindow(w);
        }
        else if (s.Place == Place.ClaudeApp) Browse("claude://");
        else if (s.Place == Place.CodexApp) Browse("codex://");
    }

    // MARK: Windows itself

    const nint Transparent = 0x20, Layered = 0x80000;
    const uint ToolWindow = 0x80, NoActivate = 0x08000000;

    delegate bool EachWindow(nint window, nint extra);
    [StructLayout(LayoutKind.Sequential)] struct Spot { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] struct Power { public byte Line, Battery, Percent, Saver; public int Left, Full; }

    [StructLayout(LayoutKind.Sequential)] struct LastInput { public uint Size, Time; }
    [StructLayout(LayoutKind.Sequential)] struct Frame { public int Left, Top, Right, Bottom; }

    [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LastInput last);
    [DllImport("user32.dll")] static extern nint OpenInputDesktop(uint flags, bool inherit, uint access);
    [DllImport("user32.dll")] static extern bool CloseDesktop(nint desktop);
    [DllImport("user32.dll")] static extern nint GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool GetWindowRect(nint w, out Frame r);
    [DllImport("user32.dll", EntryPoint = "GetClassNameW", CharSet = CharSet.Unicode)] static extern int GetClassName(nint w, [Out] char[] name, int length);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(nint w, int what, out Frame r, int size);
    [DllImport("user32.dll", EntryPoint = "SystemParametersInfoW")] static extern bool SystemParametersInfo(uint action, uint a, ref int b, uint c);
    [DllImport("kernel32.dll")] static extern bool GetSystemPowerStatus(out Power p);
    [DllImport("shell32.dll")] static extern int SHQueryUserNotificationState(out int state);
    [DllImport("user32.dll")] static extern int GetSystemMetrics(int index);
    [DllImport("user32.dll")] static extern bool MessageBeep(uint type);
    [DllImport("user32.dll")] static extern bool AllowSetForegroundWindow(int process);
    [DllImport("user32.dll")] static extern bool GetCursorPos(out Spot p);
    [DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW")] static extern nint GetWindowLongPtr(nint w, int index);
    [DllImport("user32.dll", EntryPoint = "SetWindowLongPtrW")] static extern nint SetWindowLongPtr(nint w, int index, nint value);
    [DllImport("user32.dll")] static extern bool SetLayeredWindowAttributes(nint w, uint color, byte opacity, uint flags);
    [DllImport("user32.dll")] static extern bool EnumWindows(EachWindow each, nint extra);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(nint w);
    [DllImport("user32.dll")] static extern bool IsIconic(nint w);
    [DllImport("user32.dll", EntryPoint = "GetWindowTextLengthW")] static extern int GetWindowTextLength(nint w);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(nint w, out int process);
    [DllImport("user32.dll")] static extern bool ShowWindow(nint w, int how);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(nint w);
}
