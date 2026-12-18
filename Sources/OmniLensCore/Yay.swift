import Foundation

/// Where yay is installed: the command that was found, and the folder its yay.py lives in (where lenses live too).
public struct YayInstall: Equatable, Sendable {
    public let command: String
    public let folder: URL
    public var script: URL { folder.appendingPathComponent("yay.py") }
}

/// The places yay's own docs install the `yay` command, checked before asking a shell.
public let yayCandidates = ["~/.local/bin/yay", "/opt/homebrew/bin/yay", "/usr/local/bin/yay"]

/// The first candidate that is (or links to) a file sitting next to a yay.py. A dangling link, a folder,
/// or some other program called yay without yay.py beside it does not count, because lenses import yay.py.
public func findYay(candidates: [String]) -> YayInstall? {
    let fm = FileManager.default
    for path in candidates where !path.isEmpty {
        let command = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        let real = command.resolvingSymlinksInPath()
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: real.path, isDirectory: &isDir), !isDir.boolValue else { continue }
        let folder = real.deletingLastPathComponent()
        if fm.fileExists(atPath: folder.appendingPathComponent("yay.py").path) {
            return YayInstall(command: command.path, folder: folder)
        }
    }
    return nil
}

/// The last line of a shell's output that looks like an absolute path: rc files can print other things first.
public func lastPath(in output: String) -> String? {
    output.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.last { $0.hasPrefix("/") }
}
