import Foundation
@testable import MockServer
import Testing

@Suite struct DemoFolderTests {
    @Test func oldDemosGoAndNothingElse() throws {
        let f = FileManager.default, tmp = f.temporaryDirectory.appending(path: "needle-test-\(UUID().uuidString)"); defer { try? f.removeItem(at: tmp) }
        for n in ["needle-demo-old", "needle-demo-new", "other"] { try f.createDirectory(at: tmp.appending(path: n), withIntermediateDirectories: true) }
        for n in ["needle-demo-old", "other"] { try f.setAttributes([.modificationDate: Date.now - 200_000], ofItemAtPath: tmp.appending(path: n).path) }
        DemoFolder.clear(in: tmp, before: .now - 100_000)
        #expect(try Set(f.contentsOfDirectory(atPath: tmp.path)) == ["needle-demo-new", "other"])
    }
}
