import Foundation
import Testing
@testable import OmniLensCore

struct YayTests {
    let dir: URL

    init() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("omnilens-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("yay"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("bin"), withIntermediateDirectories: true)
    }

    func link(_ name: String, to target: String) throws -> String {
        let path = dir.appendingPathComponent("bin/\(name)").path
        try FileManager.default.createSymbolicLink(atPath: path, withDestinationPath: target)
        return path
    }

    @Test func linkToYayPyIsFound() throws {
        let script = dir.appendingPathComponent("yay/yay.py")
        try "print('yay')".write(to: script, atomically: true, encoding: .utf8)
        let found = try #require(findYay(candidates: ["/nope/yay", try link("yay", to: script.path)]))
        #expect(found.folder.resolvingSymlinksInPath() == script.deletingLastPathComponent().resolvingSymlinksInPath())
        #expect(found.command.hasSuffix("bin/yay"))
    }

    @Test func danglingLinkIsNotFound() throws {
        #expect(findYay(candidates: [try link("yay", to: dir.appendingPathComponent("gone.py").path)]) == nil)
    }

    @Test func otherProgramCalledYayIsNotFound() throws {
        let other = dir.appendingPathComponent("bin/other-yay")
        try "#!/bin/sh".write(to: other, atomically: true, encoding: .utf8)
        #expect(findYay(candidates: [other.path]) == nil)
    }

    @Test func folderIsNotFound() {
        #expect(findYay(candidates: [dir.appendingPathComponent("yay").path, ""]) == nil)
    }

    @Test func shellOutputKeepsLastPath() {
        #expect(lastPath(in: "Welcome to zsh\n/Users/me/.local/bin/yay\n") == "/Users/me/.local/bin/yay")
        #expect(lastPath(in: "yay not found") == nil)
        #expect(lastPath(in: "") == nil)
    }
}
