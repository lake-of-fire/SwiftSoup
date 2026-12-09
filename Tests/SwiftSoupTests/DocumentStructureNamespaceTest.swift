import XCTest
@testable import SwiftSoup

final class DocumentStructureNamespaceTest: XCTestCase {
    func testHeadAndBodyAccessorsPreferHTMLStructureOverForeignNamesakes() throws {
        let doc = Document("")
        let svg = try doc.appendElement("svg")
        svg.elementNamespace = .svg
        let foreignHead = try svg.appendElement("head")
        foreignHead.elementNamespace = .svg
        let foreignBody = try svg.appendElement("body")
        foreignBody.elementNamespace = .svg

        let html = try doc.appendElement("html")
        let htmlHead = try html.appendElement("head")
        let htmlBody = try html.appendElement("body")

        XCTAssertTrue(doc.head() === htmlHead)
        XCTAssertTrue(doc.body() === htmlBody)
        XCTAssertFalse(doc.head() === foreignHead)
        XCTAssertFalse(doc.body() === foreignBody)
    }
}
