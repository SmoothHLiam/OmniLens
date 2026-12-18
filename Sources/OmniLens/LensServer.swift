import AppKit
import OmniLensCore
import UniformTypeIdentifiers
import WebKit

/// Runs one lens: starts its local server with yay's Python (or reuses one already serving it), and keeps its web view,
/// so what you typed is still there after a trip to Home.
@MainActor
final class LensServer: ObservableObject {
    enum State: Equatable {
        case idle, starting, running
        case failed(String)
    }

    @Published private(set) var state: State = .idle
    let lens: Lens
    let webView: WKWebView
    private let links: LinkPolicy
    private var process: Process?  // only set when OmniLens started the server itself, so it never stops one it didn't start
    private var run = 0  // which launch an exit belongs to, so a late exit from an older run is ignored
    let logURL: URL

    init(lens: Lens) {
        self.lens = lens
        links = LinkPolicy(lens: lens)
        webView = WKWebView()
        webView.navigationDelegate = links
        webView.uiDelegate = links
        logURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/OmniLens/\(lens.id).log")
    }

    /// Called each time the lens is shown. A server OmniLens reused (not started) can go away unseen, so it is checked again.
    func start(yay: YayInstall) {
        if state == .running && process == nil {
            Task {
                if await !isServing(), state == .running, process == nil {
                    state = .idle
                    start(yay: yay)
                }
            }
            return
        }
        guard state == .idle || isFailed else { return }
        state = .starting
        Task { await launch(yay: yay) }
    }

    func stop() {
        let p = process
        process = nil  // first, so the exit handler knows this stop was asked for
        p?.terminate()
    }

    private var isFailed: Bool {
        if case .failed = state { return true }
        return false
    }

    private func launch(yay: YayInstall) async {
        if await isServing() { return ready() }
        let script = yay.folder.appendingPathComponent(lens.script)
        guard FileManager.default.fileExists(atPath: script.path) else {
            return state = .failed("\(lens.name) isn't in yay's folder: OmniLens looked for \(script.path).")
        }
        let p = Process()
        do {
            try FileManager.default.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: logURL.path, contents: nil)
            let log = try FileHandle(forWritingTo: logURL)
            p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            p.arguments = ["python3", "-u", script.path]
            var env = ProcessInfo.processInfo.environment
            env["OMNILENS_PID"] = String(getpid())  // the lens exits if OmniLens dies without quitting (crash, force quit)
            env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:" + (env["PATH"] ?? "")  // a Mac app doesn't get the shell's PATH
            p.environment = env
            p.currentDirectoryURL = script.deletingLastPathComponent()
            p.standardOutput = log
            p.standardError = log
            p.standardInput = FileHandle.nullDevice
            run += 1
            let thisRun = run
            p.terminationHandler = { [weak self] ended in
                let why = ended.terminationReason == .uncaughtSignal ? "was killed (signal \(ended.terminationStatus))" : "stopped (exit code \(ended.terminationStatus))"
                Task { @MainActor in self?.exited(run: thisRun, why: why) }
            }
            try p.run()
            try? log.close()  // the server has its own copy
        } catch {
            return state = .failed("Couldn't start \(lens.name): \(error.localizedDescription)")
        }
        process = p
        for _ in 0..<80 {  // 20 seconds
            try? await Task.sleep(for: .milliseconds(250))
            guard process === p else { return }  // it exited (the exit handler has said why) or was stopped
            if await isServing() { return ready() }
        }
        stop()
        state = .failed("\(lens.name) didn't answer within 20 seconds.\n\n\(logTail())")
    }

    private func exited(run ended: Int, why: String) {
        guard process != nil, ended == run else { return }  // stopped on purpose, or an older run
        process = nil
        state = .failed("\(lens.name) \(why).\n\n\(logTail())")
    }

    /// Only reached from a fresh launch or a reused server after a failure, so the page shown is always reloaded from the live server.
    private func ready() {
        state = .running
        webView.load(URLRequest(url: lens.url))
    }

    /// True only if the lens's own page answers on its port, so some other server there is never shown as the lens.
    private func isServing() async -> Bool {
        let request = URLRequest(url: lens.url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 1)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return false }
        return String(decoding: data, as: UTF8.self).contains("<title>\(lens.name)")
    }

    private func logTail() -> String {
        let text = (try? String(contentsOf: logURL, encoding: .utf8)) ?? ""
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).suffix(12).joined(separator: "\n")
        return lines.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "It wrote nothing to its log." : lines
    }
}

/// The lens's own pages load in the web view; every other link (sources, tool sites) opens in the default browser.
@MainActor
final class LinkPolicy: NSObject, WKNavigationDelegate, WKUIDelegate {
    let lens: Lens

    init(lens: Lens) {
        self.lens = lens
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = navigationAction.request.url else { return .cancel }
        if url.host == lens.url.host && url.port == lens.port || url.scheme == "about" {
            return .allow
        }
        NSWorkspace.shared.open(url)
        return .cancel
    }

    // WebKit can kill a page's process (memory pressure, a crash): load it again instead of leaving a blank pane
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }

    // <input type="file"> does nothing in a macOS web view without this. Only images: Kepler's picture tool is the one file input.
    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo) async -> [URL]? {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.png, .jpeg, .gif, .webP]
        let response = if let window = webView.window { await panel.beginSheetModal(for: window) } else { panel.runModal() }
        return response == .OK ? panel.urls : nil
    }

    // target="_blank" links ask for a new window: open them in the browser instead
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url {
            NSWorkspace.shared.open(url)
        }
        return nil
    }
}
