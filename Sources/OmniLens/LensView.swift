import AppKit
import OmniLensCore
import SwiftUI
import WebKit

/// An open lens: starts it if needed, then shows its page. Starting, failed and missing-yay states each say what to do.
struct LensView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var server: LensServer

    var body: some View {
        Group {
            if case .found(let yay) = model.yay {
                switch server.state {
                case .idle, .starting:
                    ProgressView("Starting \(server.lens.name)…")
                case .running:
                    WebView(webView: server.webView)
                case .failed(let why):
                    failed(why, yay: yay)
                }
            } else if model.yay == .checking {
                ProgressView("Checking for yay…")
            } else {
                ContentUnavailableView {
                    Label("\(server.lens.name) needs yay", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("OmniLens couldn't find yay on this Mac. Home has the details and how to install it.")
                } actions: {
                    Button("Check Again") { Task { await model.checkYay() } }
                    Button("Go Home") { model.page = .home }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(server.lens.name)
        .task(id: model.yay) {
            if case .found(let yay) = model.yay { server.start(yay: yay) }
        }
    }

    private func failed(_ why: String, yay: YayInstall) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("\(server.lens.name) isn't running", systemImage: "exclamationmark.triangle.fill")
                .font(.title2.bold())
                .foregroundStyle(Theme.missing)
            ScrollView {
                Text(why)
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 280)
            HStack {
                Button("Try Again") { server.start(yay: yay) }.buttonStyle(.borderedProminent)
                Button("Show Log") { NSWorkspace.shared.activateFileViewerSelecting([server.logURL]) }
            }
        }
        .padding(32)
        .frame(maxWidth: 680)
    }
}

/// Shows the lens's long-lived web view; SwiftUI only hosts it, so its page survives switching to Home and back.
struct WebView: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context: Context) -> WKWebView { webView }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}
