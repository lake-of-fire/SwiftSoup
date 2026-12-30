import Foundation
import XCTest
@testable import SwiftSoup

final class Wave13SwiftSoupRegressionTests: XCTestCase {
    func testSS1CleanerBlocksForeignRawTextBreakoutAndPreservesNamespace() throws {
        let input = "<svg><style>&lt;/style&gt;&lt;b&gt;injected&lt;/b&gt;</style></svg>"

        let styleOnly = try Whitelist.none().addTags("style")
        let cleaned1 = try SwiftSoup.clean(input, styleOnly) ?? ""
        let reparsed1 = try SwiftSoup.parseBodyFragment(cleaned1)
        XCTAssertEqual(try reparsed1.select("b").count, 0)

        let svgAndStyle = try Whitelist.none().addTags("svg", "style")
        let cleaned2 = try SwiftSoup.clean(input, svgAndStyle) ?? ""
        let reparsed2 = try SwiftSoup.parseBodyFragment(cleaned2)
        XCTAssertEqual(try reparsed2.select("b").count, 0)
        XCTAssertEqual(try reparsed2.select("svg > style").first()?.namespace(), .svg)
    }

    func testSS2InlineCSSWhitelistRejectsCRLFAndCombiningMarkSmuggling() throws {
        let whitelist = try Whitelist.none()
            .addTags("div")
            .addCSSProperties("div", "color")

        let crlfHtml = "<div style=\"color: '&#13;&#10;; position: fixed; behavior: foo\">x</div>"
        let cleanedCRLF = try SwiftSoup.clean(crlfHtml, whitelist) ?? ""
        XCTAssertFalse(cleanedCRLF.contains("position"))
        XCTAssertFalse(cleanedCRLF.contains("behavior"))

        let combiningHtml = "<div style=\"color: 'x'\u{0301}; position: fixed\">x</div>"
        let cleanedCombining = try SwiftSoup.clean(combiningHtml, whitelist) ?? ""
        XCTAssertFalse(cleanedCombining.contains("position"))
    }

    func testSS3BasicWhitelistEnforcesProtocolsOnQCite() throws {
        let html = "<q cite=\"javascript:void(0)\">quote</q>"
        XCTAssertFalse(try SwiftSoup.isValid(html, Whitelist.basic()))
        XCTAssertEqual(try SwiftSoup.clean(html, Whitelist.basic()), "<q>quote</q>")
        XCTAssertFalse(try SwiftSoup.isValid(html, Whitelist.basicWithImages()))
    }

    func testSS4NullByteInTagNameDoesNotSpoofKnownTagId() throws {
        let doc = try SwiftSoup.parse("<x\u{0}script><p>inside</p></x\u{0}script>")
        XCTAssertEqual(try doc.select("script").count, 0)
        XCTAssertEqual(try doc.select("p").text(), "inside")

        let doc2 = try SwiftSoup.parse("<div>a</x\u{0}div><span>b</span></div>")
        XCTAssertEqual(try doc2.select("div > span").text(), "b")

        let doc3 = try SwiftSoup.parse("<body><x\u{0}body id=\"pwn\"></body>")
        XCTAssertEqual(doc3.body()?.id(), "")
    }

    func testSS5RawtextScriptAndRcdataEndTagEdgeCases() throws {
        let docScript = try SwiftSoup.parse("<script></script</script><p>after</p>")
        XCTAssertEqual(try docScript.select("script").first()?.data(), "</script")
        XCTAssertEqual(try docScript.select("p").text(), "after")

        let docStyle = try SwiftSoup.parse("<style></style</style><p>after</p>")
        XCTAssertEqual(try docStyle.select("style").first()?.data(), "</style")
        XCTAssertEqual(try docStyle.select("p").text(), "after")

        let docUpperOpen = try SwiftSoup.parse("<script><!--<SCRIPT></script>var x=1;--></script><p>after</p>")
        XCTAssertEqual(try docUpperOpen.select("script").first()?.data(), "<!--<SCRIPT></script>var x=1;-->")
        XCTAssertEqual(try docUpperOpen.select("p").text(), "after")

        let docUpperClose = try SwiftSoup.parse("<script><!--<script></SCRIPT></script><p>after</p>")
        XCTAssertEqual(try docUpperClose.select("script").first()?.data(), "<!--<script></SCRIPT>")
        XCTAssertEqual(try docUpperClose.select("p").text(), "after")

        let docDoubleEof = try SwiftSoup.parse("<script><!--<script")
        XCTAssertEqual(try docDoubleEof.select("script").first()?.data(), "<!--<script")

        let docTitleEof = try SwiftSoup.parse("<title>x</title")
        XCTAssertEqual(try docTitleEof.title(), "x</title")
        let docTextareaEof = try SwiftSoup.parse("<textarea>x</textarea")
        XCTAssertEqual(try docTextareaEof.select("textarea").text(), "x</textarea")
    }

    func testSS6TemplateColFollowedByOtherContentDoesNotCorruptStack() throws {
        let doc = try SwiftSoup.parse("<template><col>x</template><p id=\"after\">after</p>")
        let after = try XCTUnwrap(doc.select("#after").first())
        XCTAssertEqual(after.parent()?.tagName(), "body")
        XCTAssertEqual(try after.text(), "after")
        XCTAssertEqual(try doc.select("template > col").count, 1)
    }

    func testSS7ResetInsertionModeRespectsNamespaceAndTdFragmentContext() throws {
        let svgSelect = try SwiftSoup.parse("<svg><select><foreignObject><select></select><p>hello</p></foreignObject></select></svg>")
        XCTAssertEqual(try svgSelect.select("foreignObject > p").text(), "hello")

        let svgTr = try SwiftSoup.parse("<svg><tr><foreignObject><select></select><p>hello</p></foreignObject></tr></svg>")
        XCTAssertEqual(try svgTr.select("foreignObject > p").text(), "hello")

        let tableDoc = try SwiftSoup.parse("<table><tr><td id=\"c\"></td></tr></table>")
        let td = try XCTUnwrap(tableDoc.select("#c").first())
        try td.html("</td><p>hello</p>")
        XCTAssertEqual(try td.select("p").text(), "hello")
    }

    func testSS8EndTemplateClosesHtmlTemplateNotForeignTemplate() throws {
        let doc = try SwiftSoup.parse("<template id=\"outer\"><svg><template id=\"svg-t\"><foreignObject><div></template><p id=\"after\">after</p>")
        let after = try XCTUnwrap(doc.select("#after").first())
        XCTAssertEqual(after.parent()?.tagName(), "body")
    }

    func testSS9PreserveCaseWithBytesMatchesStringParsing() throws {
        let html = "<DIV><P>one</P><TEMPLATE><P>two</P></TEMPLATE></DIV>"
        let parser1 = Parser.htmlParser().settings(ParseSettings.preserveCase)
        let docFromString = try parser1.parseInput(html, "")

        let bytes = Array(html.utf8)
        let builder = HtmlTreeBuilder()
        let docFromBytes = try bytes.withUnsafeBufferPointer { buf in
            try builder.parse(buf, owner: nil, [], ParseErrorList.noTracking(), ParseSettings.preserveCase)
        }
        XCTAssertEqual(try docFromBytes.body()?.html(), try docFromString.body()?.html())
    }

    func testSS10WhitespaceBetweenSlashAndGreaterThanIsNotSelfClosing() throws {
        let htmlDoc = try SwiftSoup.parse("<svg / ><rect></svg>")
        XCTAssertEqual(try htmlDoc.select("svg > rect").count, 1)

        let xmlDoc = try SwiftSoup.parse("<a / >hello</a>", "", Parser.xmlParser())
        XCTAssertEqual(try xmlDoc.select("a").text(), "hello")
    }
}
