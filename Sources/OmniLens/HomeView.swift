import OmniLensCore
import SwiftUI

struct HomeView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header
                YayCheckPanel()
                VStack(alignment: .leading, spacing: 12) {
                    Text("Lenses").font(.title2.bold())
                    Text("Each lens is a small app that runs on yay's brains. Pick one to open it here.")
                        .foregroundStyle(.secondary)
                    ForEach(model.problems) { ProblemPanel(problem: $0) }
                    ForEach(model.lenses) { LensPanel(lens: $0) }
                    if model.lenses.isEmpty, let noLenses {
                        Text(noLenses).fixedSize(horizontal: false, vertical: true).panel()
                    }
                }
                howItWorks
            }
            .padding(32)
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Home")
    }

    private var noLenses: String? {
        switch model.yay {
        case .checking: nil
        case .missing: "Lenses live in yay's folder, so they show here once yay is installed."
        case .found(let yay): "No lenses in \(yay.folder.path) yet. Copy a lens's folder there, with its lens.json, then press Check Again."
        }
    }

    private var header: some View {
        HStack(spacing: 16) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("OmniLens").font(.system(size: 34, weight: .bold, design: .rounded))
                Text("Small AI tools for everyday questions, run on this Mac by yay.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var howItWorks: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("How OmniLens works").font(.title2.bold())
            Point(symbol: "folder", title: "A lens lives in yay's folder",
                  text: "Every folder there with a lens.json is a lens, such as yay/triangulum. To add one, copy its folder in and reopen OmniLens. A lens borrows yay's brain list, LM Studio setup and downloader, so it only adds its own page and tools.")
            Point(symbol: "power", title: "Opening a lens starts it",
                  text: "OmniLens starts a lens's local server the first time you open it, keeps it running while OmniLens is open and stops it when you quit, or if OmniLens crashes. A lens that was already running is reused and left running.")
            Point(symbol: "lock", title: "The thinking stays on this Mac",
                  text: "yay's brains run in LM Studio on this Mac. Anything else a lens sends, such as web searches, is on its panel above, in the words of whoever made the lens.")
            Point(symbol: "checkmark.shield", title: "yay is checked every launch",
                  text: "OmniLens looks for the yay command in \(yayCandidates.joined(separator: ", ")), then on your shell's PATH, and needs yay.py beside it.")
        }
    }
}

private struct Point: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(Theme.accent)
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// The boot check's result, with the details someone fixing an install needs.
struct YayCheckPanel: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            icon.font(.title2).frame(width: 28)
            VStack(alignment: .leading, spacing: 6) {
                switch model.yay {
                case .checking:
                    Text("Checking for yay…").font(.headline)
                    Text("Looking for the yay command and its folder.").foregroundStyle(.secondary)
                case .found(let yay):
                    Text("yay is installed").font(.headline)
                    LabeledContent("Command", value: yay.command)
                    LabeledContent("Lenses run from", value: yay.folder.path)
                case .missing:
                    Text("yay isn't installed").font(.headline)
                    Text("OmniLens found no yay command with yay.py beside it in \(yayCandidates.joined(separator: ", ")) or on your shell's PATH. Lenses can't open without it.")
                        .fixedSize(horizontal: false, vertical: true)
                    Text("To install, link the yay command to yay.py in your yay folder, then check again:")
                        .foregroundStyle(.secondary)
                    Text("chmod +x /path/to/yay/yay.py && mkdir -p ~/.local/bin && ln -s /path/to/yay/yay.py ~/.local/bin/yay")
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                }
            }
            .font(.callout)
            .textSelection(.enabled)
            Spacer(minLength: 0)
            Button("Check Again") { Task { await model.checkYay() } }
                .disabled(model.yay == .checking)
        }
        .panel()
    }

    @ViewBuilder private var icon: some View {
        switch model.yay {
        case .checking: ProgressView().controlSize(.small)
        case .found: Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.found).accessibilityLabel("Found")
        case .missing: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.missing).accessibilityLabel("Missing")
        }
    }
}

/// A folder whose lens couldn't be listed, and what to fix.
private struct ProblemPanel: View {
    let problem: LensProblem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Can't use the folder “\(problem.folder)”", systemImage: "exclamationmark.triangle.fill")
                .font(.headline)
                .foregroundStyle(Theme.missing)
            Text(problem.reason).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
        .panel()
    }
}

/// One lens on the homepage: what it is, every tool in it, the brain behind it, what leaves the Mac, and Open.
struct LensPanel: View {
    @EnvironmentObject var model: AppModel
    let lens: Lens

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(lens.name).font(.title.bold())
                        Text("powered by yay").foregroundStyle(.secondary)
                    }
                    Text(lens.tagline).font(.title3)
                }
                Spacer()
                Button("Open \(lens.name)") { model.page = .lens(lens.id) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!canOpen)
            }
            Text(lens.summary).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Grid(alignment: .topLeading, horizontalSpacing: 28, verticalSpacing: 14) {
                ForEach(Array(stride(from: 0, to: lens.tools.count, by: 2)), id: \.self) { i in
                    GridRow {
                        ToolItem(tool: lens.tools[i])
                        if i + 1 < lens.tools.count { ToolItem(tool: lens.tools[i + 1]) }
                    }
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                Label(lens.brain, systemImage: "bolt")
                Label(lens.privacy, systemImage: "network")
                if !canOpen {
                    Label(reason, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.missing)
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        .panel()
    }

    private var canOpen: Bool {
        if case .found = model.yay { return true }
        return false
    }

    private var reason: String {
        model.yay == .checking ? "Waiting for the yay check to finish." : "\(lens.name) needs yay. Install it, then press Check Again."
    }
}

private struct ToolItem: View {
    let tool: Lens.Tool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(tool.name).font(.headline)
            Text(tool.detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
