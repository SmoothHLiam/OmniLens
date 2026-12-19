import Foundation
import Testing
@testable import OmniLensCore

struct LensTests {
    let yay: URL

    init() throws {
        yay = FileManager.default.temporaryDirectory.appendingPathComponent("omnilens-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: yay, withIntermediateDirectories: true)
    }

    /// A lens folder with its script and a lens.json; `change` edits the valid fields, and a nil value removes one.
    func add(_ folder: String, port: Int, _ change: [String: Any?] = [:]) throws {
        var json: [String: Any] = ["id": folder, "name": folder.capitalized, "symbol": "leaf", "tagline": "t", "summary": "s", "brain": "b",
                                   "privacy": "p", "script": "\(folder).py", "port": port, "tools": [["name": "n", "detail": "d"]]]
        for (key, value) in change { json[key] = value }
        try write(folder, String(decoding: JSONSerialization.data(withJSONObject: json), as: UTF8.self))
    }

    func write(_ folder: String, _ manifest: String) throws {
        let dir = yay.appendingPathComponent(folder)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try "".write(to: dir.appendingPathComponent("\(folder).py"), atomically: true, encoding: .utf8)
        try manifest.write(to: dir.appendingPathComponent("lens.json"), atomically: true, encoding: .utf8)
    }

    /// The reason the only folder added was refused.
    func reason() throws -> String {
        let found = findLenses(in: yay)
        #expect(found.lenses.isEmpty)
        return try #require(found.problems.first).reason
    }

    @Test func listsTriangulumAndKeplerThenByName() throws {
        try add("apple", port: 9004, ["name": "Zebra"])
        try add("pear", port: 9003, ["name": "banana"])
        try add("kepler", port: 9002)
        try add("triangulum", port: 9001)
        try FileManager.default.createDirectory(at: yay.appendingPathComponent("plans"), withIntermediateDirectories: true)
        let found = findLenses(in: yay)
        #expect(found.lenses.map(\.id) == ["triangulum", "kepler", "pear", "apple"])
        #expect(found.lenses.first?.script == "triangulum/triangulum.py")
        #expect(found.problems.isEmpty)
    }

    @Test func aBadLensDoesNotHideTheOthers() throws {
        try add("good", port: 9001)
        try write("bad", "{")
        let found = findLenses(in: yay)
        #expect(found.lenses.map(\.id) == ["good"])
        #expect(found.problems.map(\.folder) == ["bad"])
    }

    @Test func invalidJSONSaysWhere() throws {
        try write("haiku", "{\n  \"id\": \"haiku\"\n  \"name\": \"Haiku\"\n}")
        let reason = try reason()
        #expect(reason.contains("isn't valid JSON") && reason.contains("line 3"), "\(reason)")
    }

    @Test(arguments: ["id", "name", "symbol", "tagline", "summary", "brain", "privacy", "script", "port", "tools"])
    func missingFieldIsNamed(field: String) throws {
        try add("haiku", port: 9001, [field: nil as Any?])
        #expect(try reason() == "lens.json is missing “\(field)”.")
    }

    @Test func missingToolFieldIsNamed() throws {
        try add("haiku", port: 9001, ["tools": [["name": "n", "detail": "d"], ["name": "n"]]])
        #expect(try reason().contains("tools number 2 detail"))
    }

    @Test func wrongTypeIsNamed() throws {
        try add("haiku", port: 9001, ["port": "9001"])
        #expect(try reason().contains("“port”"))
    }

    @Test(arguments: [0, 80, 1023, 65536, -1])
    func portOutOfRange(port: Int) throws {
        try add("haiku", port: port)
        #expect(try reason().contains("out of range"))
    }

    @Test func blankNameIsRefused() throws {  // an empty name would pass the page title check for any server
        try add("haiku", port: 9001, ["name": " "])
        #expect(try reason().contains("“name”"))
    }

    @Test func idCannotLeaveTheLogFolder() throws {
        try add("haiku", port: 9001, ["id": "../haiku"])
        #expect(try reason().contains("id"))
    }

    @Test func noToolsIsRefused() throws {
        try add("haiku", port: 9001, ["tools": [Any]()])
        #expect(try reason().contains("“tools”"))
    }

    @Test func scriptMustExistInsideTheFolder() throws {
        try add("haiku", port: 9001, ["script": "gone.py"])
        #expect(try reason().contains("isn't in this folder"))
        try "".write(to: yay.appendingPathComponent("outside.py"), atomically: true, encoding: .utf8)
        try add("haiku", port: 9001, ["script": "../outside.py"])
        #expect(try reason().contains("outside this folder"))
        try FileManager.default.createSymbolicLink(at: yay.appendingPathComponent("haiku/link.py"), withDestinationURL: yay.appendingPathComponent("outside.py"))
        try add("haiku", port: 9001, ["script": "link.py"])
        #expect(try reason().contains("outside this folder"))
    }

    @Test func linkedLensFolderWorks() throws {
        try add("real", port: 9001)
        let elsewhere = yay.appendingPathComponent("more/real")
        try FileManager.default.createDirectory(at: elsewhere.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: yay.appendingPathComponent("real"), to: elsewhere)
        try FileManager.default.createSymbolicLink(at: yay.appendingPathComponent("linked"), withDestinationURL: elsewhere)
        #expect(findLenses(in: yay).lenses.map(\.script) == ["linked/real.py"])
    }

    @Test func duplicateIdAndPortAreRefused() throws {
        try add("triangulum", port: 9001)
        try add("copy", port: 9005, ["id": "triangulum"])
        try add("haiku", port: 9001)
        let found = findLenses(in: yay)
        #expect(found.lenses.map(\.script) == ["triangulum/triangulum.py"])
        #expect(found.problems.map(\.folder) == ["copy", "haiku"])
        #expect(found.problems.first?.reason.contains("id") == true)
        #expect(found.problems.last?.reason.contains("port, 9001") == true)
    }

    @Test func unreadableYayFolderIsReported() {
        let found = findLenses(in: yay.appendingPathComponent("gone"))
        #expect(found.lenses.isEmpty && found.problems.count == 1)
    }
}
