import Foundation
import OmniLensCore

enum YayStatus: Equatable {
    case checking
    case found(YayInstall)
    case missing
}

enum Page: Hashable {
    case home
    case lens(String)
}

@MainActor
final class AppModel: ObservableObject {
    @Published var yay: YayStatus = .checking
    @Published var page: Page? = .home
    @Published private(set) var lenses: [Lens] = []
    @Published private(set) var problems: [LensProblem] = []
    private(set) var servers: [String: LensServer] = [:]

    /// The boot check: run when OmniLens opens, and again from "Check again". Finding yay also finds the lenses in its folder.
    func checkYay() async {
        yay = .checking
        // off the main thread: reading yay's folder can wait on macOS asking for access to it
        let (install, found) = await Task.detached {
            let install = locateYay()
            return (install, install.map { findLenses(in: $0.folder) })
        }.value
        if let found {
            show(found.lenses)
            problems = found.problems
        }
        yay = install.map(YayStatus.found) ?? .missing
    }

    /// Lenses that haven't changed keep their server and page; the rest are stopped.
    private func show(_ found: [Lens]) {
        let old = servers
        servers = Dictionary(uniqueKeysWithValues: found.map { lens in
            (lens.id, old[lens.id].flatMap { $0.lens == lens ? $0 : nil } ?? LensServer(lens: lens))
        })
        for (id, server) in old where servers[id] !== server { server.stop() }
        lenses = found
    }

    func stopAll() {
        servers.values.forEach { $0.stop() }
    }
}

/// yay's usual install places first; only if none has it, ask the person's own shell (a Mac app doesn't get the shell's PATH).
/// OMNILENS_YAY replaces both with one path, so the missing case can be tried without touching the real install.
nonisolated func locateYay() -> YayInstall? {
    if let only = ProcessInfo.processInfo.environment["OMNILENS_YAY"] {
        return findYay(candidates: [only])
    }
    if let found = findYay(candidates: yayCandidates) {
        return found
    }
    return shellYay().flatMap { findYay(candidates: [$0]) }
}

/// `command -v yay` in an interactive login zsh, so PATH set in .zshrc counts. Gives up after 5 seconds.
nonisolated func shellYay() -> String? {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/zsh")
    p.arguments = ["-lic", "command -v yay"]
    // a file, not a pipe: a background job started by an rc file could hold a pipe open forever
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("omnilens-which-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: file) }
    guard FileManager.default.createFile(atPath: file.path, contents: nil), let out = try? FileHandle(forWritingTo: file) else { return nil }
    p.standardOutput = out
    p.standardError = FileHandle.nullDevice
    p.standardInput = FileHandle.nullDevice
    do { try p.run() } catch { return nil }
    try? out.close()
    let pid = p.processIdentifier
    let timeout = DispatchWorkItem { kill(pid, SIGKILL) }  // a slow or stuck rc file must not hang the check
    DispatchQueue.global().asyncAfter(deadline: .now() + 5, execute: timeout)
    p.waitUntilExit()
    timeout.cancel()
    return lastPath(in: (try? String(contentsOf: file, encoding: .utf8)) ?? "")
}
