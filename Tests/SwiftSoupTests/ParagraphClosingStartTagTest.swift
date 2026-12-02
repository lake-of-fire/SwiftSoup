import XCTest
import SwiftSoup

final class ParagraphClosingStartTagTest: XCTestCase {
    func testSearchDialogAndMainCloseAnOpenParagraph() throws {
        for tag in ["search", "dialog", "main"] {
            let document = try SwiftSoup.parse("<p id='paragraph'>before<\(tag) id='container'>inside</\(tag)>after")
            let paragraph = try XCTUnwrap(document.getElementById("paragraph"), tag)
            let container = try XCTUnwrap(document.getElementById("container"), tag)

            XCTAssertEqual(try paragraph.text(), "before", tag)
            XCTAssertTrue(container.parent() === document.body(), tag)
        }
    }
}
