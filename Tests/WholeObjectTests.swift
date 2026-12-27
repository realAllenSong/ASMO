import Foundation
import Testing
@testable import ASMOCore

/// The end of a request is told from the request itself: the end of the connection's writing sometimes never arrives.
struct WholeObjectTests {
    @Test func aWholeRequestIsRecognised() {
        #expect(WholeObject.isWhole(Data(#"{"cmd":"day","day":"2026-12-27"}"#.utf8)))
        #expect(WholeObject.isWhole(Data("{\"cmd\":\"ping\"}\n".utf8)))
        #expect(WholeObject.isWhole(Data("{}".utf8)))
    }

    @Test func everyPieceBeforeTheEndIsNot() {
        let whole = Data(#"{"cmd":"add","tasks":[{"title":"买菜 {1}","subtasks":[{"title":"}"}]}]}"#.utf8)
        for length in 0..<whole.count { #expect(!WholeObject.isWhole(whole.prefix(length)), "\(length) bytes") }
        #expect(WholeObject.isWhole(whole))
    }

    @Test func nonsenseIsNot() {
        for text in ["", "}", "[]", "hello}", "{\"cmd\": }"] { #expect(!WholeObject.isWhole(Data(text.utf8))) }
    }
}
