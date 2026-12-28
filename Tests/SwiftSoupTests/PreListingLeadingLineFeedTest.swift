import XCTest
import SwiftSoup

final class PreListingLeadingLineFeedTest: XCTestCase {
    func testInitialLineFeedIsIgnoredForPreAndListing() throws {
        for tag in ["pre", "listing"] {
            for newline in ["\n", "\r", "\r\n"] {
                for trackSource in [false, true] {
                    let parser = Parser.htmlParser().settings(ParseSettings(false, false, trackSource))
                    let doc = try parser.parseInput("<\(tag) id='target'>\(newline)first\nsecond</\(tag)>", "")
                    doc.outputSettings().prettyPrint(pretty: false)
                    let target = try XCTUnwrap(doc.getElementById("target"))
                    XCTAssertEqual(try target.text(trimAndNormaliseWhitespace: false), "first\nsecond", "\(tag), \(newline.debugDescription)")

                    let serialized = try target.outerHtml()
                    let reparsed = try SwiftSoup.parse(serialized)
                    XCTAssertEqual(try XCTUnwrap(reparsed.select(tag).first()).text(trimAndNormaliseWhitespace: false),
                                   "first\nsecond", "serialize \(tag), \(newline.debugDescription)")
                }
            }
        }
    }

    func testOnlyTheImmediatelyFollowingCharacterTokenIsChecked() throws {
        let doc = try SwiftSoup.parse("<pre id='target'><!-- comment -->\nfirst</pre>")
        let target = try XCTUnwrap(doc.getElementById("target"))
        XCTAssertEqual(try target.text(trimAndNormaliseWhitespace: false), "\nfirst")
    }
}
