import XCTest
import SwiftSoup

final class UnicodeNamedReferenceBoundaryTest: XCTestCase {
    func testNonAsciiCharactersTerminateHtmlEntityNames() throws {
        for suffix in ["é", "١", "日本語"] {
            let doc = try SwiftSoup.parse("<p title='&amp\(suffix)'>&amp\(suffix)</p>")
            let paragraph = try XCTUnwrap(doc.select("p").first())
            XCTAssertEqual(try paragraph.attr("title"), "&\(suffix)", suffix)
            XCTAssertEqual(try paragraph.text(), "&\(suffix)", suffix)
        }
    }

    func testXmlEntityBoundariesRemainUnchanged() throws {
        let doc = try SwiftSoup.parseXML("<root title='&ampé'>&ampé</root>")
        let root = try XCTUnwrap(doc.select("root").first())
        XCTAssertEqual(try root.attr("title"), "&ampé")
        XCTAssertEqual(try root.text(), "&ampé")
    }
}
