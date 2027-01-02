using System.Runtime.InteropServices;
using Switcher3way.Core;

namespace Switcher3way.App;

/// <summary>
/// Global low-level keyboard hook + word buffer. Buffers letters/digits/OEM keys into the current
/// word (recording shift + caps), detects boundaries, and raises events. Ignores its
/// own synthesized input (tagged via <c>dwExtraInfo</c>) and swallows the control keys. Graduated from
/// the spike.
/// </summary>
internal sealed class KeyboardMonitor
{
    private readonly SettingsManager _settings;
    public KeyboardMonitor(SettingsManager settings) => _settings = settings;

    private readonly List<TypedKey> _current = new();
    private readonly List<TypedKey> _prev = new();
    private readonly object _lock = new();

    private IntPtr _hook, _mouseHook, _winEventHook;
    private Native.LowLevelKeyboardProc? _proc, _mouseProc; // keep the delegates alive
    private Native.WinEventProc? _winEventProc;
    private IntPtr _bufferHwnd; // the foreground window the current buffer belongs to

    // Double-tap trigger state (e.g. the default double Ctrl).
    private bool _triggerHeld, _otherBetween;
    private long _lastTapMs;
    private const long DoubleTapMs = 350;

    /// <summary>A word finished at a boundary: the keys, the boundary char (' ', '\n', '\t'), and
    /// whether that boundary is an Enter this monitor is holding back (see <see cref="HoldsEnterAfterAWord"/>).
    /// When it is, the Enter is not in the text yet, and the handler must see that
    /// <see cref="EndHold(long)"/> is called for this word on every path.</summary>
    public event Action<IReadOnlyList<TypedKey>, char, bool>? WordCompleted;
    /// <summary>The manual trigger (whatever key the settings name) was pressed.</summary>
    public event Action? TriggerPressed;
    /// <summary>Any real keystroke (not the trigger) — used to reset an in-progress manual cycle.</summary>
    public event Action? Typed;
    /// <summary>The foreground window changed (for per-app layout memory). Carries the new hwnd.</summary>
    public event Action<IntPtr>? ForegroundChanged;
    /// <summary>A hard reset of the phrase (arrows / click / app switch / backspace into a prior word).</summary>
    public event Action? PhraseReset;
    /// <summary>A boundary space arrived with no pending word (double space) — keeps phrase math exact.</summary>
    public event Action? ExtraSpace;

    // Abort guard for in-flight rewrites: a real keystroke while a rewrite is armed aborts it, so a
    // longer multi-word correction can't be corrupted by concurrent typing.
    private volatile bool _rewriting;
    private volatile bool _aborted;
    /// <summary>Arm the abort guard around a rewrite (clears the aborted flag).</summary>
    public void ArmRewrite() { _aborted = false; _rewriting = true; }
    /// <summary>Disarm the abort guard once the rewrite finished.</summary>
    public void DisarmRewrite() => _rewriting = false;
    /// <summary>True if a real keystroke arrived since the rewrite was armed.</summary>
    public bool RewriteAborted => _aborted;

    // ---- Holding the user's keys back while a rewrite is in flight ---------------------------
    //
    // A rewrite takes 100-300 ms and people do not stop typing for it. A key that arrives in the
    // middle lands in the middle: the erase has removed the old word, the user's letter drops into
    // the gap, and whatever is typed next — the replacement, or the original being put back — goes in
    // *after* it. Aborting cannot fix that, because the letter is already in the document. Measured
    // in Notepad, "Lj,hbq" then "ltym" typed 80 ms after the space came out as "lLj,   день", and a
    // user sent the same thing from Telegram.
    //
    // So for the length of an automatic rewrite the hook swallows the user's keys and queues them,
    // and they are sent again, in order, once the rewrite and the layout switch are done. Nothing
    // can land mid-rewrite, and the queued letters arrive in the layout the word was converted to.
    //
    // Everything is held, key-ups and modifiers included: letting a Shift-up through ahead of the
    // letter it was held for would change what that letter is.
    private readonly record struct HeldKey(uint Vk, uint Scan, uint Flags, bool HeldEnter = false, bool Shift = false);
    private readonly Queue<HeldKey> _held = new();
    private readonly object _drainLock = new();
    private bool _holding;                     // guarded by _lock
    private Timer? _holdDeadline;
    private long _holdBegan;                   // Stopwatch timestamp; guarded by _lock
    private int _heldPresses;                  // key presses queued in this hold; guarded by _lock
    private long _keySeq, _boundarySeq;        // guarded by _lock
    private long _holdSeq;                     // the boundary the current hold belongs to; guarded by _lock
    private int _holdId;                       // counts holds, so an old deadline cannot end a new one; guarded by _lock

    // ---- Holding the Enter that ends a word ---------------------------------------------------
    //
    // A word sent with Enter used to be past saving: the Enter had reached the application, the
    // rewrite cannot type a line break back, and pressing Enter again would send a chat message
    // twice. So the Enter is not let through. With a word buffered it is swallowed here and put at
    // the head of the same queue that holds keys during a rewrite; the word is reported, decided,
    // and rewritten if it needs it, and the Enter is sent on once, by the same drain, ahead of
    // anything typed behind it. Nothing types a line break and nothing is pressed twice.
    //
    // Shift+Enter stays Shift+Enter without any help: the Shift press went through before the hold
    // and its release is queued behind the Enter, so the system still has Shift down when the
    // Enter is sent. The recorded Shift state is a second guard for the case where it does not.
    //
    // A lost Enter is a message never sent and a doubled one is a message sent twice, so there is
    // one way out (the drain) and it is bounded: an Enter nobody has started rewriting for is sent
    // on after EnterCapMs whatever the decision is doing.
    /// <summary>Off restores the old path exactly: the Enter goes straight through and a word it
    /// ends is never converted.</summary>
    internal const bool HoldsEnterAfterAWord = true;
    /// <summary>
    /// The same for a Tab that ends a word. Tab leaves the field (or accepts a completion, or
    /// indents), so a word ended by it was as far past saving as one ended by Enter, and it is held
    /// by the same queue, the same single way out and the same limit. Everything below that says
    /// "Enter" in a name means either key. Off restores the old path for Tab alone.
    /// </summary>
    internal const bool HoldsTabAfterAWord = true;
    /// <summary>Longest an Enter waits for a decision. A rewrite that has begun by then keeps
    /// <see cref="MaxHoldMs"/> instead, and the Enter goes after it.</summary>
    private const int EnterCapMs = 1500;
    private bool _enterHold;                   // this hold began with a held Enter; guarded by _lock
    private bool _enterClaimed;                // a rewrite has begun inside it; guarded by _lock
    private long _expiredSeq = -1;             // boundary whose Enter was sent on undecided; guarded by _lock
    private string _enterReason = "decided";   // why the Enter was released; guarded by _lock
    private bool _heldIsTab;                   // the held key is a Tab, for the log; guarded by _lock
    /// <summary>Longest the keyboard is ever held. No rewrite takes this long; a stuck one must not
    /// take the keyboard with it.</summary>
    private const int MaxHoldMs = 4000;
    /// <summary>Pause after each replayed key press. The receiving application drops events that
    /// arrive faster than it reads them — the same finding as the rewrite's own pacing.</summary>
    private const int ReplayGapMs = 10;

    /// <summary>
    /// Identifies the moment the most recent word was finished. Read it inside the
    /// <see cref="WordCompleted"/> handler; <see cref="TryBeginHold"/> uses it to tell whether the
    /// user has typed anything since.
    /// </summary>
    public long LastBoundarySeq { get { lock (_lock) return _boundarySeq; } }

    /// <summary>
    /// Start holding the user's keys, but only if nothing has been typed since the boundary that
    /// <paramref name="boundarySeq"/> names. If something has, it is already on screen after the word,
    /// the erase count no longer describes what precedes the caret, and the caller must not rewrite.
    /// The check and the start of the hold are one step, so no key can slip between them.
    /// </summary>
    public bool TryBeginHold(long boundarySeq)
    {
        lock (_lock)
        {
            // This word's Enter has already been sent on (the limit, a click, a focus change). It
            // is in the text or on its way there, and erasing the word's length would erase it.
            if (boundarySeq == _expiredSeq) return false;
            if (_keySeq != boundarySeq) return false;
            if (_holding)
            {
                // A rewrite beginning inside an Enter's hold takes it over: from here the rewrite's
                // own limit applies, and the Enter goes after the rewrite.
                if (_enterHold && !_enterClaimed) { _enterClaimed = true; StartDeadlineLocked(MaxHoldMs); }
                return true;
            }
            BeginHoldLocked(boundarySeq);
            StartDeadlineLocked(MaxHoldMs);
            return true;
        }
    }

    /// <summary>Start a hold. Caller holds <see cref="_lock"/>.</summary>
    private void BeginHoldLocked(long boundarySeq)
    {
        _holding = true;
        _holdSeq = boundarySeq;
        _holdId++;
        _holdBegan = System.Diagnostics.Stopwatch.GetTimestamp();
        _heldPresses = 0;
        _enterHold = false;
        _enterClaimed = false;
        _enterReason = "decided";
    }

    /// <summary>(Re)start the limit on the current hold. Caller holds <see cref="_lock"/>.</summary>
    private void StartDeadlineLocked(int ms)
    {
        _holdDeadline?.Dispose();
        int id = _holdId;
        _holdDeadline = new Timer(_ =>
        {
            lock (_lock)
            {
                // A timer that was replaced or outlived its hold must not end somebody else's.
                if (!_holding || _holdId != id) return;
                if (ms == EnterCapMs)
                {
                    if (_enterClaimed) return;   // a rewrite began; its own limit is running
                    _expiredSeq = _holdSeq;
                    _enterReason = "no decision in time";
                }
            }
            Diagnostics.LogAlways(ms == EnterCapMs
                ? $"enter: no decision after {EnterCapMs} ms — sending the held Enter or Tab on, the word stays as typed"
                : $"hold: still holding the keyboard after {MaxHoldMs} ms — releasing it");
            Drain();
        }, null, ms, Timeout.Infinite);
    }

    /// <summary>
    /// Swallow an Enter that ends a buffered word and start its hold. False means the Enter is not
    /// held and takes the ordinary path: nothing buffered, focus moved, auto-fix off, or the Enter
    /// is itself a replay of a held key (it was typed during a rewrite and is not held twice).
    /// </summary>
    private bool TryHoldEnter(Native.KBDLLHOOKSTRUCT data, bool replayed)
    {
        bool tab = data.vkCode == 0x09;
        if (replayed) return false;
        // The constant is the build's switch and the setting is the user's (Settings, Auto-fix).
        if (!(tab ? HoldsTabAfterAWord && _settings.ConvertOnTab
                  : HoldsEnterAfterAWord && _settings.ConvertOnEnter && data.vkCode == 0x0D)) return false;
        // Nobody would decide the word, so nobody would release the Enter.
        if (!(_settings.EffectivelyEnabled && _settings.AutoFix)) return false;
        // Ctrl+Enter, Alt+Enter, Alt+Tab and Ctrl+Tab never get here (a command chord clears the
        // buffer); with AltGr both are down at once, and that is nobody's way of sending a message.
        if ((Native.GetAsyncKeyState((int)Native.VK_CONTROL) & 0x8000) != 0
            || (Native.GetAsyncKeyState((int)Native.VK_MENU) & 0x8000) != 0) return false;
        bool shift = (Native.GetAsyncKeyState((int)Native.VK_SHIFT) & 0x8000) != 0;

        List<TypedKey> finished;
        lock (_lock)
        {
            if (_holding || _current.Count == 0) return false;
            // Focus moved since the word was typed: CompleteWord drops the buffer, as it always has.
            if (_bufferHwnd != IntPtr.Zero && Native.GetForegroundWindow() != _bufferHwnd) return false;
            finished = new List<TypedKey>(_current);
            _prev.Clear(); _prev.AddRange(_current); _current.Clear();
            _boundarySeq = _keySeq;             // the Enter itself is already counted
            BeginHoldLocked(_boundarySeq);
            _enterHold = true;
            _heldIsTab = tab;
            _held.Enqueue(new HeldKey(data.vkCode, data.scanCode, data.flags, HeldEnter: true, Shift: shift));
            _heldPresses = 1;
            StartDeadlineLocked(EnterCapMs);
        }
        Diagnostics.Log($"  {(tab ? "tab" : "enter")}: held until the word is decided");
        WordCompleted?.Invoke(finished, tab ? '\t' : '\n', true);
        return true;
    }

    /// <summary>
    /// Send a held Enter on now, undecided, because the text it belonged to is no longer where the
    /// caret is (a click, a focus change). The word is dropped: <see cref="TryBeginHold"/> refuses
    /// its rewrite from here on. Does nothing once a rewrite has begun; that hold ends with it.
    /// </summary>
    private void ReleaseHeldEnter(string reason)
    {
        lock (_lock)
        {
            if (!_holding || !_enterHold || _enterClaimed) return;
            _expiredSeq = _holdSeq;
            _enterReason = reason;
        }
        // Not on the hook thread: the drain sleeps between keys.
        ThreadPool.QueueUserWorkItem(_ => Drain());
    }

    /// <summary>The finished word cannot be converted by the trigger any more (its Enter has
    /// submitted it). Call while the hold is still on, so no key can be buffered in between.</summary>
    public void ForgetWords()
    {
        lock (_lock) { _current.Clear(); _prev.Clear(); _bufferHwnd = IntPtr.Zero; }
    }

    /// <summary>
    /// Stop holding and send the queued keys on, in the order they were typed, if the hold belongs
    /// to the word whose boundary <paramref name="boundarySeq"/> names. The decision of an earlier
    /// word, finishing late, must not send a later word's Enter on before that word is decided.
    /// Safe to call more than once: the keys are sent once.
    /// </summary>
    public void EndHold(long boundarySeq)
    {
        lock (_lock) { if (_holding && _holdSeq != boundarySeq) return; }
        Drain();
    }

    /// <summary>The one way out of a hold: every path that releases held keys ends here.</summary>
    private void Drain()
    {
        lock (_drainLock)
        {
            int sent = 0;
            bool enter, wasTab; string reason;
            // What the typist paid: from the moment their keys stopped reaching the screen to the
            // moment the first of them is sent on. The replay that follows is counted apart, because
            // it grows with how much they typed and is not time spent waiting for the rewrite.
            long began, releasing = System.Diagnostics.Stopwatch.GetTimestamp();
            int presses;
            while (true)
            {
                HeldKey k;
                lock (_lock)
                {
                    // Keys typed while the queue drains join the back of it, so the order holds; the
                    // hold ends only at the instant the queue is found empty.
                    if (_held.Count == 0)
                    {
                        if (!_holding) return;
                        _holding = false;
                        _holdDeadline?.Dispose();
                        _holdDeadline = null;
                        began = _holdBegan;
                        presses = _heldPresses;
                        enter = _enterHold; reason = _enterReason; wasTab = _heldIsTab;
                        _enterHold = false; _enterClaimed = false;
                        break;
                    }
                    k = _held.Dequeue();
                }
                bool up = (k.Flags & Native.LLKHF_UP) != 0;
                // The held Enter was pressed with Shift and the system no longer has Shift down:
                // without it this would send a message that was meant to get a new line.
                bool wrapShift = k.HeldEnter && k.Shift
                                 && (Native.GetAsyncKeyState((int)Native.VK_SHIFT) & 0x8000) == 0;
                uint flags = (up ? Native.KEYEVENTF_KEYUP : 0)
                           | ((k.Flags & Native.LLKHF_EXTENDED) != 0 ? Native.KEYEVENTF_EXTENDEDKEY : 0);
                // VK_PACKET carries a character rather than a key (on-screen keyboards, other tools'
                // Unicode injection); it has to go back the way it came.
                var input = new Native.INPUT
                {
                    type = Native.INPUT_KEYBOARD,
                    ki = k.Vk == Native.VK_PACKET
                        ? new Native.KEYBDINPUT { wVk = 0, wScan = (ushort)k.Scan, dwFlags = flags | Native.KEYEVENTF_UNICODE,
                                                  time = 0, dwExtraInfo = Native.ReplayInputTag }
                        : new Native.KEYBDINPUT { wVk = (ushort)k.Vk, wScan = (ushort)k.Scan, dwFlags = flags,
                                                  time = 0, dwExtraInfo = Native.ReplayInputTag },
                };
                if (wrapShift)
                {
                    // Tagged as our own, so the hook does not read the Shift as a trigger tap.
                    Native.INPUT ShiftKey(uint f) => new()
                    {
                        type = Native.INPUT_KEYBOARD,
                        ki = new Native.KEYBDINPUT { wVk = (ushort)Native.VK_SHIFT, wScan = 0, dwFlags = f,
                                                     time = 0, dwExtraInfo = Native.OwnInputTag },
                    };
                    Native.SendInput(3, new[] { ShiftKey(0), input, ShiftKey(Native.KEYEVENTF_KEYUP) },
                                     Marshal.SizeOf<Native.INPUT>());
                }
                else Native.SendInput(1, new[] { input }, Marshal.SizeOf<Native.INPUT>());
                sent++;
                if (!up) Thread.Sleep(ReplayGapMs);
            }
            // A count, never the keys: this log must not be able to reconstruct what was typed.
            if (sent > 0) Diagnostics.Log($"  hold: sent on {sent} key event(s) typed during the "
                                          + (enter ? $"hold, the {(wasTab ? "Tab" : "Enter")} first" : "rewrite"));
            long held = (long)System.Diagnostics.Stopwatch.GetElapsedTime(began, releasing).TotalMilliseconds;
            long replay = (long)System.Diagnostics.Stopwatch.GetElapsedTime(releasing).TotalMilliseconds;
            Diagnostics.Log($"  hold: {held} ms, {presses} key(s) queued" + (sent > 0 ? $", {replay} ms to send them on" : ""));
            if (enter) Diagnostics.Log($"  {(wasTab ? "tab" : "enter")}: sent on after {held} ms ({reason})");
        }
    }

    /// <summary>Thread-safe snapshot of the current (in-progress) and previous (completed) words.</summary>
    public (IReadOnlyList<TypedKey> Current, IReadOnlyList<TypedKey> Prev) Snapshot()
    {
        lock (_lock)
        {
            // If focus moved since the buffer was filled (e.g. Alt+Tab, no click), it's stale.
            if (_bufferHwnd != IntPtr.Zero && Native.GetForegroundWindow() != _bufferHwnd)
            {
                _current.Clear(); _prev.Clear(); _bufferHwnd = IntPtr.Zero;
                return (Array.Empty<TypedKey>(), Array.Empty<TypedKey>());
            }
            return (new List<TypedKey>(_current), new List<TypedKey>(_prev));
        }
    }

    /// <summary>Installs the hook and runs the message pump (blocks — call on a dedicated STA thread).</summary>
    public void Run()
    {
        IntPtr hmod = Native.GetModuleHandle(null);
        _proc = HookCallback;
        _hook = Native.SetWindowsHookEx(Native.WH_KEYBOARD_LL, _proc, hmod, 0);
        _mouseProc = MouseCallback;
        _mouseHook = Native.SetWindowsHookEx(Native.WH_MOUSE_LL, _mouseProc, hmod, 0); // clears buffer on clicks
        _winEventProc = WinEventCallback;
        _winEventHook = Native.SetWinEventHook(Native.EVENT_SYSTEM_FOREGROUND, Native.EVENT_SYSTEM_FOREGROUND,
            IntPtr.Zero, _winEventProc, 0, 0, Native.WINEVENT_OUTOFCONTEXT); // foreground change → per-app memory
        if (_hook == IntPtr.Zero) { Console.WriteLine("Failed to install WH_KEYBOARD_LL hook."); return; }
        while (Native.GetMessage(out var msg, IntPtr.Zero, 0, 0) > 0)
        {
            Native.TranslateMessage(ref msg);
            Native.DispatchMessage(ref msg);
        }
        Native.UnhookWindowsHookEx(_hook);
        if (_mouseHook != IntPtr.Zero) Native.UnhookWindowsHookEx(_mouseHook);
        if (_winEventHook != IntPtr.Zero) Native.UnhookWinEvent(_winEventHook);
    }

    private void WinEventCallback(IntPtr hHook, uint ev, IntPtr hwnd, int idObject, int idChild, uint thread, uint time)
    {
        if (hwnd == IntPtr.Zero) return;
        ClearBuffer("foreground change");                  // app switch → the buffer is stale (unsafe cursor context)
        ForegroundChanged?.Invoke(hwnd);
    }

    // A mouse click may move the caret or select text → the word buffer no longer matches the
    // caret, so discard it (mirrors the macOS "reset on mouse" guard). This is what stops F9 from
    // deleting a selection after you click.
    private IntPtr MouseCallback(int nCode, IntPtr wParam, IntPtr lParam)
    {
        if (nCode >= 0)
        {
            uint msg = (uint)wParam;
            if (msg is Native.WM_LBUTTONDOWN or Native.WM_RBUTTONDOWN or Native.WM_MBUTTONDOWN or Native.WM_XBUTTONDOWN)
                ClearBuffer("mouse click");
        }
        return Native.CallNextHookEx(_mouseHook, nCode, wParam, lParam);
    }

    private void ClearBuffer(string reason = "?")
    {
        Diagnostics.Log($"  buf: cleared ({reason})");
        lock (_lock) { _current.Clear(); _prev.Clear(); _bufferHwnd = IntPtr.Zero; }
        // The caret may have left the word a held Enter was waiting on.
        if (reason is "mouse click" or "foreground change") ReleaseHeldEnter(reason);
        Typed?.Invoke();        // also end any in-progress manual cycle
        PhraseReset?.Invoke();  // click / app switch ends the phrase
    }

    private IntPtr HookCallback(int nCode, IntPtr wParam, IntPtr lParam)
    {
        if (nCode >= 0)
        {
            uint msg = (uint)wParam;
            var data = Marshal.PtrToStructure<Native.KBDLLHOOKSTRUCT>(lParam);
            // Ignore only what *we* synthesized, identified by the tag we stamp into dwExtraInfo — not
            // everything carrying LLKHF_INJECTED. That broader test also excluded Remote Desktop, virtual
            // machines, remote-support tools, keyboard remappers and the on-screen keyboard, so the app
            // was inert wherever input did not come from a directly attached keyboard: keystrokes never
            // reached the buffer, the trigger press was invisible, and it looked dead.
            bool ours = data.dwExtraInfo == Native.OwnInputTag;
            if (!ours)
            {
                bool down = msg == Native.WM_KEYDOWN || msg == Native.WM_SYSKEYDOWN;
                lock (_lock)
                {
                    // Held keys come back through here tagged as replays, and must not be held again.
                    if (_holding && data.dwExtraInfo != Native.ReplayInputTag)
                    {
                        _held.Enqueue(new HeldKey(data.vkCode, data.scanCode, data.flags));
                        if (down) _heldPresses++;
                        return (IntPtr)1;
                    }
                    if (down && KeyClassifier.Classify(data.vkCode) != KeyKind.Modifier) _keySeq++;
                }
                if (msg == Native.WM_KEYDOWN || msg == Native.WM_SYSKEYDOWN)
                { if (HandleKeyDown(data, data.dwExtraInfo == Native.ReplayInputTag)) return (IntPtr)1; }   // swallow control keys
                else if (msg == Native.WM_KEYUP || msg == Native.WM_SYSKEYUP)
                { HandleKeyUp(data); }
            }
        }
        return Native.CallNextHookEx(_hook, nCode, wParam, lParam);
    }

    /// <summary>Returns true if the key is a control key to swallow.</summary>
    private bool HandleKeyDown(Native.KBDLLHOOKSTRUCT data, bool replayed)
    {
        uint vk = data.vkCode;

        if (_settings.TriggerDoubleTap)
        {
            if (NormVk(vk) == (uint)_settings.TriggerKey)
            {
                if (!_triggerHeld) // ignore auto-repeat while held
                {
                    _triggerHeld = true;
                    long now = Environment.TickCount64;
                    if (_lastTapMs != 0 && now - _lastTapMs <= DoubleTapMs && !_otherBetween)
                    {
                        _lastTapMs = 0;
                        TriggerPressed?.Invoke();
                    }
                    else { _lastTapMs = now; }
                    _otherBetween = false;
                }
                return false; // never swallow a modifier
            }
            _otherBetween = true; // any non-trigger key breaks the double-tap sequence
        }
        else if (vk == (uint)_settings.TriggerKey)
        {
            TriggerPressed?.Invoke();
            return true; // swallow the dedicated trigger key
        }

        var kind = KeyClassifier.Classify(vk);

        // A Ctrl/Alt chord is a command, not typing — Ctrl+A selects, Ctrl+V pastes, Ctrl+Z undoes,
        // Ctrl+X cuts, Alt+Tab leaves — and every one of those changes the text or the selection, so
        // nothing buffered still describes what sits at the caret. Buffering the letter instead is how
        // "Ctrl+A, then the trigger" replaced an entire document with one word: the 'a' became the word
        // to convert, and the rewrite's first backspace erased everything that was selected. Alt+Tab was
        // worse in a quieter way: Tab is a word boundary, so leaving an app finished the word.
        // AltGr arrives as Ctrl+Alt and does produce characters, so it is typing, not a command.
        if (kind != KeyKind.Modifier)
        {
            Typed?.Invoke();              // any real keystroke ends a manual cycle
            if (_rewriting) _aborted = true; // ...and aborts an in-flight rewrite

            bool ctrl = (Native.GetAsyncKeyState((int)Native.VK_CONTROL) & 0x8000) != 0;
            bool alt = (Native.GetAsyncKeyState((int)Native.VK_MENU) & 0x8000) != 0;
            if (ctrl ^ alt) { ClearBuffer("command chord"); return false; }
        }

        switch (kind)
        {
            case KeyKind.Letter:
            case KeyKind.Character:
                bool shift = (Native.GetAsyncKeyState((int)Native.VK_SHIFT) & 0x8000) != 0;
                // GetKeyState, not GetAsyncKeyState: only the first reports whether Caps Lock is on.
                // The low bit of GetAsyncKeyState means "pressed since the last call", so it was set
                // for exactly one key after any Caps Lock press, on or off, and never otherwise
                // (measured January 2027, 18 keys). Under Caps Lock a wrong-layout "GHBDTN" was
                // rewritten as "Привет"; after switching it off the next word lost its capital; and
                // on one user's machine the bit came up after Shift, which refused the two-capitals
                // correction as "Caps Lock is on".
                bool caps = (Native.GetKeyState((int)Native.VK_CAPITAL) & 0x0001) != 0;
                int n;
                lock (_lock)
                {
                    _current.Add(new TypedKey((int)vk, shift, caps));
                    _bufferHwnd = Native.GetForegroundWindow();
                    n = _current.Count;
                }
                // Length only, never the key itself. This runs on the hook for every keystroke, long
                // before anything knows whether the focused field is a password — logging vk codes here
                // meant that switching on "debug logging" wrote down everything typed, including
                // credentials, in trivially decodable form. The buffer length is what the reset guards
                // actually need to be diagnosable; the conversion decision logs the word, and that path
                // is already blocked for password fields.
                Diagnostics.Log($"  buf: +1 (len={n})");
                break;
            case KeyKind.Boundary:
                if (TryHoldEnter(data, replayed)) return true;   // Enter or Tab swallowed; sent on after the decision
                CompleteWord(vk);
                break;
            case KeyKind.Backspace:
                bool intoPrev;
                lock (_lock)
                {
                    if (_current.Count > 0) { _current.RemoveAt(_current.Count - 1); intoPrev = false; }
                    else intoPrev = true;
                }
                // Backspacing past the start of the word edits the *finished* one, so its recorded form
                // is now one character longer than what is on screen. Keeping it meant the trigger
                // erased that phantom character too, eating whatever preceded it.
                if (intoPrev) ClearBuffer("backspaced into an earlier word");
                break;
            case KeyKind.Modifier:
                break;
            case KeyKind.Reset:
                // Arrows / Home / End / PageUp-Down / Ins / Del moved the caret, so BOTH buffers are
                // stale — not just the word in progress. Clearing only `_current` left the last
                // *finished* word eligible for the trigger, which then erased that word's length at the
                // new caret position: select a line with Shift+Home, tap the trigger, and it erased the
                // selection plus two characters of the line above it. Whatever is buffered is only ever
                // safe to rewrite while the caret has not moved since it was typed.
                ClearBuffer("caret moved");  // also ends the phrase
                break;
        }
        return false;
    }

    private void HandleKeyUp(Native.KBDLLHOOKSTRUCT data)
    {
        if (_settings.TriggerDoubleTap && NormVk(data.vkCode) == (uint)_settings.TriggerKey)
            _triggerHeld = false;
    }

    /// <summary>Map left/right modifier virtual keys to their generic code (LShift/RShift → Shift, …).</summary>
    private static uint NormVk(uint vk) => vk switch
    {
        0xA0 or 0xA1 => 0x10, // Shift
        0xA2 or 0xA3 => 0x11, // Ctrl
        0xA4 or 0xA5 => 0x12, // Alt
        _ => vk,
    };

    private void CompleteWord(uint boundaryVk)
    {
        List<TypedKey>? finished = null;
        bool extraSpace = false, focusMoved = false;
        lock (_lock)
        {
            if (_current.Count == 0)
            {
                extraSpace = boundaryVk == 0x20; // double space → note it for phrase math
            }
            // Focus moved since the word was typed → caret no longer matches the buffer; drop it.
            else if (_bufferHwnd != IntPtr.Zero && Native.GetForegroundWindow() != _bufferHwnd)
            {
                Diagnostics.Log($"  buf: dropped at boundary — focus moved (buf hwnd {_bufferHwnd:X}, fg {Native.GetForegroundWindow():X})");
                _current.Clear(); _prev.Clear(); _bufferHwnd = IntPtr.Zero; focusMoved = true;
            }
            else
            {
                finished = new List<TypedKey>(_current);
                _prev.Clear(); _prev.AddRange(_current); _current.Clear();
                _boundarySeq = _keySeq; // the boundary key itself is already counted
            }
        }
        // Fire outside the lock (handlers may re-enter the monitor's public surface).
        if (extraSpace) { ExtraSpace?.Invoke(); return; }
        // Enter or Tab straight after a space: there is no word to report, but the phrase is over all
        // the same. Without this the phrase memory carried across the line break: its language went
        // on deciding short words on the next line, and a phrase correction would have counted back
        // over a newline as if it were a space.
        if (finished is null && !focusMoved && boundaryVk != 0x20) { PhraseReset?.Invoke(); return; }
        if (focusMoved || finished is null) return;
        char boundary = boundaryVk switch { 0x0D => '\n', 0x09 => '\t', _ => ' ' };
        WordCompleted?.Invoke(finished, boundary, false);
    }
}
