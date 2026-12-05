import XCTest
@testable import SettleSession

final class TypeBufferTests: XCTestCase {
    func testTypingAndBackspace() {
        var b = TypeBuffer()
        for ch in ["r", "e", "l", "x"] { b.apply(TypeBuffer.key(fromCharacters: ch)!) }
        XCTAssertEqual(b.text, "relx")
        // Backspace as delivered by macOS (DEL 0x7F) and as BS (0x08).
        XCTAssertEqual(TypeBuffer.key(fromCharacters: "\u{7F}"), .backspace)
        XCTAssertEqual(TypeBuffer.key(fromCharacters: "\u{08}"), .backspace)
        b.apply(TypeBuffer.key(fromCharacters: "\u{7F}")!)
        XCTAssertEqual(b.text, "rel")
        b.apply(.characters("ax"))
        XCTAssertEqual(b.text, "relax")
    }

    func testBackspaceOnEmptyIsNoop() {
        var b = TypeBuffer()
        XCTAssertEqual(b.apply(.backspace), .none)
        XCTAssertEqual(b.text, "")
    }

    func testReturnSubmitsOrStarts() {
        var b = TypeBuffer()
        XCTAssertEqual(TypeBuffer.key(fromCharacters: "\r"), .submit)
        XCTAssertEqual(b.apply(.submit), .startSession)
        b.apply(.characters("can't focus"))
        XCTAssertEqual(b.apply(.submit), .submit("can't focus"))
        XCTAssertEqual(b.text, "")
    }

    func testEscClears() {
        var b = TypeBuffer(text: "abc")
        XCTAssertEqual(TypeBuffer.key(fromCharacters: "\u{1B}"), .clear)
        b.apply(.clear)
        XCTAssertEqual(b.text, "")
    }

    func testIgnoresArrowsAndLeadingSpaces() {
        XCTAssertNil(TypeBuffer.key(fromCharacters: "\u{F700}"))   // up arrow
        var b = TypeBuffer()
        b.apply(.characters(" "))
        XCTAssertEqual(b.text, "")
        b.apply(.characters("a"))
        b.apply(.characters(" "))
        XCTAssertEqual(b.text, "a ")
    }

    func testMaxLength() {
        var b = TypeBuffer()
        b.apply(.characters(String(repeating: "x", count: 200)))
        XCTAssertEqual(b.text.count, TypeBuffer.maxLength)
    }
}
