import XCTest
@testable import SwiftSoup

final class DocumentTitleNamespaceTest: XCTestCase {
    func testSvgTitleIsNotUsedAsTheHtmlDocumentTitle() throws {
        let doc = try SwiftSoup.parse("<svg><title id='graphic'>Graphic</title></svg>")

        XCTAssertEqual("", try doc.title())
        try doc.title("Page")

        XCTAssertEqual("Page", try doc.head()?.select("title").text())
        XCTAssertEqual("Graphic", try doc.getElementById("graphic")?.text())
    }
}
