import XCTest
@testable import SwiftSoup

final class Wave9BSwiftSoupRegressionTests: XCTestCase {

    // S1: Single-quote or single-double-quote attribute value must not crash Evaluator.AttributeKeyPair.init
    func testS1SingleQuoteAttributeSelectorDoesNotCrash() throws {
        let doc = try SwiftSoup.parse(#"<div data-x='"' id="a"></div><div data-x="'" id="b"></div>"#)
        let evalDouble = try Evaluator.AttributeWithValue("data-x", "\"")
        XCTAssertTrue(try evalDouble.matches(doc, doc.getElementById("a")!))
        XCTAssertFalse(try evalDouble.matches(doc, doc.getElementById("b")!))

        let evalSingle = try Evaluator.AttributeWithValue("data-x", "'")
        XCTAssertTrue(try evalSingle.matches(doc, doc.getElementById("b")!))
        XCTAssertFalse(try evalSingle.matches(doc, doc.getElementById("a")!))
    }

    // S2: Escapes outside quotes, unescaped newline ending CSS string, and image-set()/src() blocking
    func testS2WhitelistCSSSanitizationHardening() throws {
        let wl = try Whitelist.none()
            .addTags("div")
            .addAttributes("div", "style")
            .addCSSProperties("div", "color", "background-image", "background")

        let escapedQuote = try XCTUnwrap(try SwiftSoup.clean(
            #"<div style='color: red\"; background: url(https://evil.example/a.png);'>x</div>"#,
            wl
        ))
        XCTAssertFalse(escapedQuote.contains("evil.example"), "escaped quote must not swallow subsequent declaration: \(escapedQuote)")
        XCTAssertTrue(escapedQuote.contains("color:red"), "safe color declaration should remain: \(escapedQuote)")

        let newlineBreaksQuote = try XCTUnwrap(try SwiftSoup.clean(
            "<div style=\"color: '\n; background: url(https://evil.example/b.png);\">x</div>",
            wl
        ))
        XCTAssertFalse(newlineBreaksQuote.contains("evil.example"), "newline must close unescaped quote: \(newlineBreaksQuote)")

        let imageSet = try XCTUnwrap(try SwiftSoup.clean(
            #"<div style="background-image: image-set('https://evil.example/c.png' 1x); color: blue">x</div>"#,
            wl
        ))
        XCTAssertFalse(imageSet.contains("image-set"), "image-set() must be blocked: \(imageSet)")
        XCTAssertTrue(imageSet.contains("color:blue"), "safe color should survive: \(imageSet)")

        let srcFn = try XCTUnwrap(try SwiftSoup.clean(
            #"<div style="background-image: src('https://evil.example/d.png'); color: green">x</div>"#,
            wl
        ))
        XCTAssertFalse(srcFn.contains("src("), "src() must be blocked: \(srcFn)")
        XCTAssertTrue(srcFn.contains("color:green"), "safe color should survive: \(srcFn)")
    }

    // S3: TagName, AttributeKey, Protocol lowercase normalization + Cleaner.createSafeElement case handling
    func testS3WhitelistCaseInsensitiveTagAttributeAndProtocol() throws {
        let wl = try Whitelist.none()
            .addTags("A")
            .addAttributes("A", "HREF")
            .addProtocols("A", "HREF", "HTTPS")
            .addEnforcedAttribute("A", "REL", "noopener")

        XCTAssertEqual(TagName.valueOf("A"), TagName.valueOf("a"))
        XCTAssertEqual(AttributeKey.valueOf("HREF"), AttributeKey.valueOf("href"))
        XCTAssertEqual(Protocol.valueOf("HTTPS"), Protocol.valueOf("https"))

        let doc = try Parser.htmlParser()
            .settings(ParseSettings.preserveCase)
            .parseInput(#"<A HREF="https://example.com/">ok</A>"#, "")
        let cleaner = Cleaner(wl)
        let cleaned = try cleaner.clean(doc)
        let anchor = try cleaned.select("A").first() ?? cleaned.select("a").first()
        XCTAssertNotNil(anchor)
        XCTAssertEqual(try anchor?.attr("href"), "https://example.com/")
        XCTAssertEqual(try anchor?.attr("rel"), "noopener")
    }

    // S4: Unicode case-insensitive attribute matching in Evaluator and Element indexed lookup
    func testS4UnicodeCaseInsensitiveAttributeMatching() throws {
        let doc = try SwiftSoup.parse(#"<div id="t1" title="CAFÉ" data-name="CAFÉ"></div><div id="t2" title="other" data-name="other"></div>"#)

        XCTAssertEqual(try doc.getElementsByAttributeValue("title", "café").map { $0.id() }, ["t1"])
        XCTAssertEqual(try doc.getElementsByAttributeValue("data-name", "café").map { $0.id() }, ["t1"])
        XCTAssertEqual(try doc.select("[title=café]").map { $0.id() }, ["t1"])
        XCTAssertEqual(try doc.select("[data-name!=café]").compactMap { $0.id().isEmpty ? nil : $0.id() }, ["t2"])
    }

    // S5: Entities.appendHex no leading space, Entities.canEncode UTF-8->target encoding, non-ASCII encoder path
    func testS5EntitiesHexAndNonAsciiEncoder() throws {
        let sb = StringBuilder()
        Entities.appendHex(0x0A, sb)
        XCTAssertEqual(sb.toString(), "a")

        XCTAssertTrue(Entities.canEncode(bytes: Array("é".utf8), encoder: .isoLatin1))
        XCTAssertFalse(Entities.canEncode(bytes: Array("日".utf8), encoder: .isoLatin1))

        let doc = try SwiftSoup.parse(#"<p data-jp="日本語">日本語</p>"#)
        _ = doc.outputSettings().prettyPrint(pretty: false).charset(.isoLatin1).escapeMode(.xhtml)
        let p = try doc.select("p").first()!
        let html = try p.outerHtml()
        XCTAssertTrue(html.contains("&#x65e5;"), "non-Latin-1 text and attr must escape when prettyPrint=false: \(html)")
        XCTAssertFalse(html.contains("&#x "), "hex entity must never contain leading space: \(html)")
    }

    // S6: StringUtil.normaliseWhitespace must normalize UTF-8 NBSP (0xC2 0xA0)
    func testS6NormaliseWhitespaceHandlesNBSP() {
        let nbspBytes: [UInt8] = Array("hello\u{00A0}world".utf8)
        XCTAssertEqual(StringUtil.normaliseWhitespace(nbspBytes), "hello world")
        XCTAssertEqual(StringUtil.normaliseWhitespace(nbspBytes[...]), "hello world")
    }

    // S7: AfterDoctypeSystemKeyword transitions to BogusDoctype; CharacterReader advances on invalid UTF-8
    func testS7AfterDoctypeSystemKeywordAndInvalidUTF8Advance() throws {
        let doc = try SwiftSoup.parse("<!DOCTYPE html SYSTEM garbage><div>after</div>")
        XCTAssertEqual(try doc.select("div").text(), "after")
        XCTAssertFalse(try doc.body()!.text().contains("garbage"))

        let reader = CharacterReader([0xFF, UInt8(ascii: "a")])
        let first = reader.consume()
        XCTAssertEqual(first, "\u{FFFD}")
        XCTAssertEqual(reader.consume(), "a")
        XCTAssertEqual(reader.consume(), CharacterReader.EOF)
    }
}
