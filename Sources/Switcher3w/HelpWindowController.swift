import AppKit
import WebKit

/// Built-in help window: shows the user guide, compiled at build time
/// from docs/user-guide*.md into Resources/help/ (see scripts/md2html.py).
/// The language is chosen by the app's interface language on every open;
/// offline by construction — the app never touches the network.
@MainActor
final class HelpWindowController: NSObject, WKNavigationDelegate {
    private var window: NSWindow?
    private var webView: WKWebView?
    /// The guide file last loaded, so that reopening the window does not reload it.
    private var loadedGuide: String?

    func show() {
        if window == nil { buildWindow() }
        window?.title = L10n.menuHelp
        // Reloaded only when the interface language has changed since the last open. A reload
        // on every open put the reader back at the top of the guide each time.
        loadCurrentGuide()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func buildWindow() {
        let web = WKWebView(frame: .zero)
        web.navigationDelegate = self
        webView = web

        let win = KeyClosableWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 820),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        win.contentView = web
        win.minSize = NSSize(width: 420, height: 400)
        // The one resizable window, so the one whose size and place are the user's to keep.
        // Centred only when there is no saved frame: `setFrameAutosaveName` restores one if it
        // exists and saves every later change.
        win.center()
        win.setFrameAutosaveName("Switcher3way.HelpWindow")
        win.isReleasedWhenClosed = false
        window = win
    }

    private func loadCurrentGuide() {
        guard let helpDir = Bundle.main.resourceURL?.appendingPathComponent("help", isDirectory: true) else {
            rslog("help: no resource URL")
            return
        }
        let name = Self.guideFileName(for: L10n.effectiveLanguage)
        guard name != loadedGuide else { return }
        let file = helpDir.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: file.path) else {
            rslog("help: bundled guide missing at \(file.path)")
            return
        }
        // Read access to the whole help/ folder — so cross-language links work
        webView?.loadFileURL(file, allowingReadAccessTo: helpDir)
        loadedGuide = name
    }

    /// The guide exists in en/uk/ru; the other 13 interface languages read the English one.
    static func guideFileName(for lang: String) -> String {
        switch lang {
        case "uk": return "user-guide.uk.html"
        case "ru": return "user-guide.ru.html"
        default:   return "user-guide.en.html"
        }
    }

    // MARK: - WKNavigationDelegate

    // A load that did not finish is forgotten, so the next open tries again. Without this the
    // guide was marked as loaded at the request, and a failure left the window blank until the
    // language changed or the app restarted.
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        forgetLoad("did not start: \(error.localizedDescription)")
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        forgetLoad("failed: \(error.localizedDescription)")
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        forgetLoad("web content process ended")
    }

    private func forgetLoad(_ why: String) {
        rslog("help: load \(why) — will reload on the next open")
        loadedGuide = nil
    }

    /// External links — to the default browser; only file URLs from the bundle
    /// (the guide itself, its anchors, and translations) stay inside the window.
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }
        if url.scheme == "http" || url.scheme == "https" {
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }
}
