import XCTest
@testable import SwiftSoup

final class DocumentNormalizeForeignContentTest: XCTestCase {
    func testNormalizationKeepsForeignHeadElementsInsideSvg() throws {
        let doc = Document("")
        let html = try doc.appendElement("html")
        let svg = try html.appendElement("svg")
        svg.elementNamespace = .svg
        let foreignHead = try svg.appendElement("head")
        foreignHead.elementNamespace = .svg
        try foreignHead.appendElement("title").text("SVG title")
        let htmlHead = try html.appendElement("head")
        try htmlHead.appendElement("title").text("Page title")
        try html.appendElement("body")

        try doc.normalise()

        XCTAssertTrue(svg.parent() === html)
        XCTAssertTrue(foreignHead.parent() === svg)
        XCTAssertTrue(htmlHead.parent() === html)
        XCTAssertEqual(try foreignHead.select("title").text(), "SVG title")
        XCTAssertEqual(try htmlHead.select("title").text(), "Page title")
    }
}
