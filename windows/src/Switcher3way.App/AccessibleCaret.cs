using System.Reflection;
using System.Runtime.InteropServices;

namespace Switcher3way.App;

/// <summary>
/// Where the text cursor is, for apps that expose no classic Win32 caret — Chrome, Electron, VS Code,
/// WinUI text boxes. Those all publish an accessibility tree, so the caret can be read from it even
/// though <c>GetGUIThreadInfo</c> reports nothing.
///
/// This uses MSAA (<c>AccessibleObjectFromWindow</c> + late-bound IDispatch), the same approach
/// <see cref="SecureField"/> already relies on, rather than the UI Automation COM interfaces: it needs no
/// hand-written vtables and no extra dependency.
///
/// Measured on this machine: **VS Code** answers <c>OBJID_CARET</c> with a real rect (1x20 at the text
/// position) and **Chrome** exposes the caret object as well — the Chromium/Electron family the chip used
/// to mis-place. **WinUI** text boxes answer nothing, because WinUI is a pure UI Automation provider with
/// no MSAA server; those keep falling back to the window anchor, which is what the app's own Settings
/// window does. Reaching them would need real UIA interop.
///
/// Two levels, because providers vary in what they expose:
///   1. <c>OBJID_CARET</c> — the caret itself. Exact, when available.
///   2. the focused element's own rectangle — not the caret, but the right text field, which still puts
///      the chip against the text the user is looking at rather than in a window corner.
/// </summary>
internal static class AccessibleCaret
{
    private const uint OBJID_CARET = 0xFFFFFFF8;
    private const uint OBJID_CLIENT = 0xFFFFFFFC;
    private const int CHILDID_SELF = 0;
    private static readonly Guid IID_IAccessible = new("618736e0-3c3d-11cf-810c-00aa00389b71");

    /// <summary>Screen rectangle of the caret, or null when the app exposes none.</summary>
    public static (int X, int Y, int W, int H)? CaretRect(IntPtr hwnd)
    {
        if (hwnd == IntPtr.Zero) return null;
        return OtherProcess.Ask<(int X, int Y, int W, int H)?>("caret", null, () =>
        {
            object? acc = null;
            try
            {
                var iid = IID_IAccessible;
                if (AccessibleObjectFromWindow(hwnd, OBJID_CARET, ref iid, out acc) != 0 || acc is null)
                    return null;
                var rect = Location(acc, CHILDID_SELF);
                // Providers answer with a caret object even when no text field has focus, reporting
                // (0,0,0x0) — measured in Chrome. A live caret has height and is not at the screen
                // origin; VS Code, for instance, reports a 1x20 rect at the text position.
                return rect is { H: > 0 } && (rect.Value.X != 0 || rect.Value.Y != 0) ? rect : null;
            }
            catch (Exception ex)
            {
                Diagnostics.Log("caret: MSAA caret query failed: " + ex.Message);
                return null;
            }
            finally { OtherProcess.Release(acc); }
        });
    }

    /// <summary>Screen rectangle of the focused element (the text field), or null.</summary>
    public static (int X, int Y, int W, int H)? FocusedRect(IntPtr hwnd)
    {
        if (hwnd == IntPtr.Zero) return null;
        return OtherProcess.Ask<(int X, int Y, int W, int H)?>("focused field", null, () =>
        {
            object? acc = null, focused = null;
            try
            {
                var iid = IID_IAccessible;
                if (AccessibleObjectFromWindow(hwnd, OBJID_CLIENT, ref iid, out acc) != 0 || acc is null)
                    return null;

                // accFocus returns either a child id or the focused object itself.
                object target = acc;
                object childId = CHILDID_SELF;
                focused = Get(acc, "accFocus", null);
                if (focused is int id) childId = id;
                else if (focused is not null && Marshal.IsComObject(focused)) target = focused;

                var rect = Location(target, childId);
                return rect is { W: > 0, H: > 0 } ? rect : null;
            }
            catch (Exception ex)
            {
                Diagnostics.Log("caret: MSAA focus query failed: " + ex.Message);
                return null;
            }
            finally { OtherProcess.Release(focused); OtherProcess.Release(acc); }
        });
    }

    /// <summary>
    /// <c>IAccessible::accLocation</c> through late binding. It returns four by-ref values, so the call
    /// needs a ParameterModifier — otherwise the outputs are silently dropped.
    /// </summary>
    private static (int X, int Y, int W, int H)? Location(object acc, object childId)
    {
        object?[] args = { 0, 0, 0, 0, childId };
        var byRef = new ParameterModifier(5);
        byRef[0] = byRef[1] = byRef[2] = byRef[3] = true;
        try
        {
            acc.GetType().InvokeMember("accLocation", BindingFlags.InvokeMethod, null, acc, args,
                                       new[] { byRef }, null, null);
        }
        catch
        {
            return null;   // provider does not implement it for this object
        }
        if (args[0] is not int x || args[1] is not int y || args[2] is not int w || args[3] is not int h)
            return null;
        return (x, y, w, h);
    }

    private static object? Get(object com, string member, object?[]? args)
    {
        try { return com.GetType().InvokeMember(member, BindingFlags.GetProperty, null, com, args); }
        catch { return null; }
    }

    [DllImport("oleacc.dll")]
    private static extern int AccessibleObjectFromWindow(IntPtr hwnd, uint id, ref Guid iid,
        [MarshalAs(UnmanagedType.IUnknown)] out object? obj);
}

/// <summary>
/// Asking another process a question without staking this one on the answer.
///
/// An accessibility object is a COM proxy into the application that owns the window. Every call on
/// it, <c>Release</c> included, is a call into that process and waits for it. Two things follow, and
/// both froze this app (the "sits in the tray and ignores clicks until ended in Task Manager" reports):
///
///   * Made on the UI thread, such a call blocks the UI thread for as long as the other application
///     takes. COM keeps answering *sent* messages while it waits, so the tray window still looks
///     alive to Windows, but nothing queued runs: no timer, no flyout content, no drawing.
///   * A proxy that is merely dropped is released later by the garbage collector, and the runtime
///     carries that release back to the thread that created the proxy. So an object created on the
///     UI thread reaches into the other process again at a moment nobody chose — measured: minutes
///     later, with the user idle — and if that process is suspended or busy then, the UI thread
///     waits on it for good. The stack of the frozen app was exactly that: an incoming cleanup call,
///     oleacc, an outgoing release, a wait that never ended.
///
/// So the question is asked on a pool thread, never the caller's; every proxy is released there, as
/// soon as it has answered, while the other process is demonstrably responsive; and the caller waits
/// a bounded time and takes a fallback if it runs out. A question that never returns costs one pool
/// thread, not the app.
/// </summary>
internal static class OtherProcess
{
    /// <summary>How long a caller waits. These questions normally answer in a few milliseconds.</summary>
    private const int WaitMs = 250;
    private static int _abandoned;

    public static T Ask<T>(string what, T fallback, Func<T> question)
    {
        // Too many unanswered questions means some application is not answering at all; stop adding
        // threads to the pile until they drain.
        if (Volatile.Read(ref _abandoned) >= 4) return fallback;

        var task = Task.Run(question);
        try
        {
            if (task.Wait(WaitMs)) return task.Result;
        }
        catch (AggregateException ex)
        {
            Diagnostics.Log($"other process: asking for the {what} failed — {ex.InnerException?.Message}");
            return fallback;
        }
        Interlocked.Increment(ref _abandoned);
        task.ContinueWith(_ => Interlocked.Decrement(ref _abandoned), TaskScheduler.Default);
        Diagnostics.LogAlways($"other process: no answer about the {what} within {WaitMs} ms — carrying on without it");
        return fallback;
    }

    /// <summary>Let go of a proxy now, on this thread, rather than leaving it to the collector.</summary>
    public static void Release(object? com)
    {
        if (com is null || !Marshal.IsComObject(com)) return;
        try { Marshal.ReleaseComObject(com); } catch { /* already gone with its process */ }
    }
}
