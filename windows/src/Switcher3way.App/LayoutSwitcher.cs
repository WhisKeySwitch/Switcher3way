using System.Text;

namespace Switcher3way.App;

/// <summary>
/// Switches the FOREGROUND app's keyboard layout (per-thread on Windows) and confirms the change
/// took effect, falling back to <c>AttachThreadInput</c> + <c>ActivateKeyboardLayout</c>. Graduated
/// from the spike.
/// </summary>
internal static class LayoutSwitcher
{
    public enum SwitchPath { None, Primary, Fallback }

    public readonly record struct ForegroundInfo(IntPtr Hwnd, uint ThreadId, uint ProcessId, string Exe);

    public static ForegroundInfo Foreground()
    {
        IntPtr hwnd = Native.GetForegroundWindow();
        uint tid = Native.GetWindowThreadProcessId(hwnd, out uint pid);
        return new ForegroundInfo(hwnd, tid, pid, ExeName(pid));
    }

    /// <summary>
    /// The thread whose keyboard layout decides what the user's keys type into <paramref name="hwnd"/>:
    /// the thread that owns the window holding keyboard focus, which is not always the thread that owns
    /// the top-level window.
    ///
    /// The new Teams is the case that showed it. Its top-level window belongs to <c>ms-teams.exe</c> and
    /// the message box to a WebView2 process, each with its own layout. A layout request posted to the
    /// top-level window does change the layout the user types in — but on the WebView2 thread; the
    /// top-level thread never moves. Reading the top-level thread therefore reported a switch that had
    /// worked as failed, and went on describing a layout the user was no longer typing in: after one
    /// conversion a Ukrainian word typed on the English layout was read as already Ukrainian and left.
    /// </summary>
    public static uint InputThreadOf(IntPtr hwnd)
    {
        uint top = Native.GetWindowThreadProcessId(hwnd, out _);
        var gti = new GUITHREADINFO { cbSize = (uint)System.Runtime.InteropServices.Marshal.SizeOf<GUITHREADINFO>() };
        if (top != 0 && GetGUIThreadInfo(top, ref gti) && gti.hwndFocus != IntPtr.Zero)
        {
            uint focus = Native.GetWindowThreadProcessId(gti.hwndFocus, out _);
            if (focus != 0) return focus;
        }
        return top;
    }

    /// <summary>The thread the user is typing into right now.</summary>
    public static uint InputThread() => InputThreadOf(Native.GetForegroundWindow());

    [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)]
    private struct GUITHREADINFO
    {
        public uint cbSize, flags;
        public IntPtr hwndActive, hwndFocus, hwndCapture, hwndMenuOwner, hwndMoveSize, hwndCaret;
        public int left, top, right, bottom;
    }

    [System.Runtime.InteropServices.DllImport("user32.dll")]
    private static extern bool GetGUIThreadInfo(uint thread, ref GUITHREADINFO gti);

    public static string ExeName(uint pid)
    {
        IntPtr h = Native.OpenProcess(Native.PROCESS_QUERY_LIMITED_INFORMATION, false, pid);
        if (h == IntPtr.Zero) return "<unknown>";
        try
        {
            var sb = new StringBuilder(1024);
            uint size = (uint)sb.Capacity;
            return Native.QueryFullProcessImageName(h, 0, sb, ref size)
                ? System.IO.Path.GetFileName(sb.ToString())
                : "<denied>";
        }
        finally { Native.CloseHandle(h); }
    }

    /// <summary>Switch the foreground window to the layout identified by <paramref name="layoutId"/>.</summary>
    public static SwitchPath SwitchForeground(string layoutId)
    {
        if (!Win32LayoutCatalog.TryParseId(layoutId, out var targetHkl)) return SwitchPath.None;

        var fg = Foreground();
        if (fg.Hwnd == IntPtr.Zero) return SwitchPath.None;

        // Confirm on the thread that holds keyboard focus — the one whose layout the user types in.
        uint input = InputThreadOf(fg.Hwnd);

        // Primary: post the standard input-language change request to the foreground window.
        Native.PostMessage(fg.Hwnd, Native.WM_INPUTLANGCHANGEREQUEST, Native.INPUTLANGCHANGE_FORWARD, targetHkl);
        if (WaitForHkl(input, targetHkl)) return SwitchPath.Primary;

        // Fallback: attach to the foreground input thread and activate the layout there.
        uint self = Native.GetCurrentThreadId();
        if (Native.AttachThreadInput(self, input, true))
        {
            try { Native.ActivateKeyboardLayout(targetHkl, Native.KLF_SETFORPROCESS); }
            finally { Native.AttachThreadInput(self, input, false); }
            if (WaitForHkl(input, targetHkl)) return SwitchPath.Fallback;
        }
        return SwitchPath.None;
    }

    private static bool WaitForHkl(uint threadId, IntPtr targetHkl)
    {
        for (int i = 0; i < 20; i++) // ~200ms
        {
            if (Native.GetKeyboardLayout(threadId) == targetHkl) return true;
            Thread.Sleep(10);
        }
        return Native.GetKeyboardLayout(threadId) == targetHkl;
    }
}
