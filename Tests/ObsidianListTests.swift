import Foundation
import Testing
@testable import ASMOCore

struct ObsidianListTests {
    @Test func vaultsLastOpenedFirst() {
        let json = #"{"vaults":{"a":{"path":"/Users/a/Old","ts":1},"b":{"path":"/Users/a/笔记","ts":9,"open":true},"c":{"ts":3}},"frame":"hidden"}"#
        #expect(ObsidianList.paths(Data(json.utf8)) == ["/Users/a/笔记", "/Users/a/Old"])
    }

    @Test func nothingReadable() {
        #expect(ObsidianList.paths(Data("{}".utf8)).isEmpty)
        #expect(ObsidianList.paths(Data("not json".utf8)).isEmpty)
    }
}
