import XCTest
@testable import SwiftSoup

final class NamedReferenceAttributeTerminatorTest: XCTestCase {
    func testHyphenAndUnderscoreDoNotBlockLegacyNamedReferences() throws {
        let doc = try SwiftSoup.parse("<p title='&amp-tail &lt_tail &copy-suffix'>&amp-tail &lt_tail &copy-suffix</p><p id='equals' title='&amp=value'></p>")
        XCTAssertEqual(try doc.select("p").first()?.attr("title"), "&-tail <_tail ©-suffix")
        XCTAssertEqual(try doc.select("p").first()?.text(), "&-tail <_tail ©-suffix")
        XCTAssertEqual(try doc.getElementById("equals")?.attr("title"), "&amp=value")
    }
}
