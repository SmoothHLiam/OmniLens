import AppKit
import OmniLensCore
import SwiftUI

@main
struct OmniLensApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        Window("OmniLens", id: "main") {
            RootView()
                .environmentObject(model)
                .tint(Theme.accent)
                .frame(minWidth: 900, minHeight: 620)
                .task {
                    delegate.model = model
                    await model.checkYay()  // the boot check
                }
        }
        .defaultSize(width: 1240, height: 820)
    }
}

/// Stops the lens servers OmniLens started when it quits, and quits when its one window closes.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var model: AppModel?

    func applicationWillTerminate(_ notification: Notification) {
        model?.stopAll()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        NavigationSplitView {
            List(selection: $model.page) {
                Label("Home", systemImage: "house").tag(Page.home)
                Section("Lenses") {
                    ForEach(model.lenses) { lens in
                        Label(lens.name, systemImage: lens.symbol).tag(Page.lens(lens.id))
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
        } detail: {
            switch model.page {
            case .lens(let id):
                if let server = model.servers[id] {
                    LensView(server: server).id(id)  // one view per lens, so its .task runs when you switch lenses
                } else {
                    HomeView()  // its folder went away between checks
                }
            case .home, nil:
                HomeView()
            }
        }
    }
}
