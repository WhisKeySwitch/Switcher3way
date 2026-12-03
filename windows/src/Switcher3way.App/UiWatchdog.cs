using Microsoft.UI.Dispatching;

namespace Switcher3way.App;

/// <summary>
/// Notices when the UI thread stops answering, and says so in the log whether or not debug logging is
/// on. Partner Center reports hangs on this app with no failure name ("Uncategorized"), and the user
/// sees only an unresponsive tray icon; without a line of our own, a hang leaves no evidence at all.
///
/// A background thread posts a no-op to the UI thread every second and checks how long ago the last
/// one ran. It writes one line when the UI thread has been silent for <see cref="StallMs"/>, and one
/// when it answers again, with how long it was gone. Nothing is written while the app is healthy.
/// Time the whole machine spent asleep is not counted as a stall.
/// </summary>
internal sealed class UiWatchdog : IDisposable
{
    private const int TickMs = 1000;
    private const long StallMs = 5000;      // the same threshold Windows uses to call a window hung
    private const long SuspendGapMs = 4000; // our own tick arriving this late means the PC was asleep

    private readonly DispatcherQueue _ui;
    private long _lastPong = Environment.TickCount64;
    private volatile bool _stop;

    public UiWatchdog(DispatcherQueue ui)
    {
        _ui = ui;
        new Thread(Run) { IsBackground = true, Name = "ui-watchdog" }.Start();
    }

    private void Run()
    {
        long stalledSince = 0;
        long lastTick = Environment.TickCount64;
        while (!_stop)
        {
            try
            {
                if (!_ui.TryEnqueue(() => Interlocked.Exchange(ref _lastPong, Environment.TickCount64)))
                    return; // the UI thread's queue is shut down: the app is exiting
            }
            catch { return; }

            Thread.Sleep(TickMs);
            long now = Environment.TickCount64;

            if (now - lastTick > SuspendGapMs)
            {
                // Sleep or hibernate: nothing ran, the UI thread included. Start counting afresh.
                Interlocked.Exchange(ref _lastPong, now);
                stalledSince = 0;
            }
            lastTick = now;

            long silent = now - Interlocked.Read(ref _lastPong);
            if (stalledSince == 0 && silent >= StallMs)
            {
                stalledSince = now - silent;
                Diagnostics.LogAlways($"ui: the UI thread has not responded for {silent / 1000} s");
            }
            else if (stalledSince != 0 && silent < TickMs * 2)
            {
                Diagnostics.LogAlways($"ui: responding again after {(now - stalledSince) / 1000} s");
                stalledSince = 0;
            }
        }
    }

    public void Dispose() => _stop = true;
}
