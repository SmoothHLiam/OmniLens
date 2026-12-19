import Foundation

/// A sub-app powered by yay: a local web app in its own folder inside yay's folder, described by that folder's lens.json.
/// OmniLens starts it and shows its page.
public struct Lens: Identifiable, Hashable, Sendable, Decodable {
    public let id: String  // also names its log file
    public let name: String
    public let symbol: String  // SF Symbol for the sidebar
    public let tagline: String
    public let summary: String
    public let brain: String
    public let privacy: String
    public fileprivate(set) var script: String  // lens.json gives it inside the lens's folder; findLenses makes it a path inside yay's folder
    public let port: Int
    public let tools: [Tool]

    public struct Tool: Hashable, Sendable, Decodable {
        public let name: String
        public let detail: String
    }

    public var url: URL { URL(string: "http://127.0.0.1:\(port)/")! }
}

/// A folder OmniLens couldn't list a lens from, and why, in words for the homepage.
public struct LensProblem: Identifiable, Equatable, Sendable {
    public let folder: String
    public let reason: String
    public var id: String { folder }
}

/// Every folder directly inside yay's folder that has a lens.json: the usable lenses, Triangulum and Kepler first and then by name,
/// and what is wrong with the rest.
public func findLenses(in yayFolder: URL) -> (lenses: [Lens], problems: [LensProblem]) {
    let fm = FileManager.default
    let folders: [String]
    do {
        folders = try fm.contentsOfDirectory(atPath: yayFolder.path).sorted()
    } catch {  // macOS can refuse this, e.g. when yay is in Documents and access was denied
        return ([], [LensProblem(folder: yayFolder.lastPathComponent, reason: "OmniLens can't look for lenses here: \(error.localizedDescription)")])
    }
    var found: [(folder: String, lens: Lens)] = []
    var problems: [LensProblem] = []
    for name in folders {
        let folder = yayFolder.appendingPathComponent(name)
        let manifest = folder.appendingPathComponent("lens.json")
        guard fm.fileExists(atPath: manifest.path) else { continue }
        do {
            var lens = try JSONDecoder().decode(Lens.self, from: Data(contentsOf: manifest))
            if let reason = flaw(in: lens, folder: folder) {
                problems.append(LensProblem(folder: name, reason: reason))
            } else {
                lens.script = "\(name)/\(lens.script)"
                found.append((name, lens))
            }
        } catch {
            problems.append(LensProblem(folder: name, reason: explain(error)))
        }
    }

    // by folder, not id: a copy of Triangulum that kept its id must not push the original out
    let first = ["triangulum", "kepler"]
    let rank = { first.firstIndex(of: $0) ?? first.count }
    found.sort {
        let (a, b) = (rank($0.folder), rank($1.folder))
        if a != b { return a < b }
        let byName = $0.lens.name.localizedStandardCompare($1.lens.name)
        return byName == .orderedSame ? $0.folder < $1.folder : byName == .orderedAscending
    }

    var kept: [(folder: String, lens: Lens)] = []
    for (folder, lens) in found {
        if let other = kept.first(where: { $0.lens.id == lens.id }) {
            problems.append(LensProblem(folder: folder, reason: "Its id, “\(lens.id)”, is already used by the lens in \(other.folder). Give it its own id in lens.json."))
        } else if let other = kept.first(where: { $0.lens.port == lens.port }) {
            problems.append(LensProblem(folder: folder, reason: "Its port, \(lens.port), is already used by the lens in \(other.folder). Give it its own port, in lens.json and in its script."))
        } else {
            kept.append((folder, lens))
        }
    }
    return (kept.map(\.lens), problems)
}

/// What stops a well-formed lens.json from being used, or nil if nothing does.
private func flaw(in lens: Lens, folder: URL) -> String? {
    let texts = [("id", lens.id), ("name", lens.name), ("symbol", lens.symbol), ("tagline", lens.tagline), ("summary", lens.summary),
                 ("brain", lens.brain), ("privacy", lens.privacy), ("script", lens.script)]
    if let blank = texts.first(where: { $0.1.allSatisfy(\.isWhitespace) }) {
        return "“\(blank.0)” in lens.json is empty."
    }
    if lens.id.wholeMatch(of: /[a-z0-9_-]+/) == nil {
        return "The id “\(lens.id)” can only have lowercase letters a to z, digits, hyphens and underscores."
    }
    if !(1024...65535).contains(lens.port) {
        return "The port \(lens.port) is out of range: use one from 1024 to 65535."
    }
    if lens.tools.isEmpty {
        return "“tools” in lens.json is empty: list at least one."
    }
    let script = folder.appendingPathComponent(lens.script).resolvingSymlinksInPath()
    var isDir: ObjCBool = false
    guard FileManager.default.fileExists(atPath: script.path, isDirectory: &isDir), !isDir.boolValue else {
        return "Its script, \(lens.script), isn't in this folder."
    }
    if !script.path.hasPrefix(folder.resolvingSymlinksInPath().path + "/") {
        return "Its script, \(lens.script), is outside this folder."
    }
    return nil
}

/// Why lens.json couldn't be read, naming the field or the line to fix.
private func explain(_ error: Error) -> String {
    func field(_ path: [any CodingKey]) -> String {
        path.map { key in key.intValue.map { "number \($0 + 1)" } ?? key.stringValue }.joined(separator: " ")
    }
    switch error {
    case DecodingError.keyNotFound(let key, let context):
        return "lens.json is missing “\(field(context.codingPath + [key]))”."
    case DecodingError.typeMismatch(_, let context), DecodingError.valueNotFound(_, let context):
        return "“\(field(context.codingPath))” in lens.json is the wrong kind of value. \(context.debugDescription)"
    case DecodingError.dataCorrupted(let context):
        let detail = (context.underlyingError as NSError?)?.userInfo[NSDebugDescriptionErrorKey] as? String
        return "lens.json isn't valid JSON. \(detail ?? context.debugDescription)"
    default:
        return "lens.json couldn't be read: \(error.localizedDescription)"
    }
}
