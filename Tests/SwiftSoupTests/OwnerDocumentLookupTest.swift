import XCTest
@testable import SwiftSoup

final class OwnerDocumentLookupTest: XCTestCase {
    func testLookupFollowsReparentingAndDetachment() throws {
        let first = try SwiftSoup.parse("<main><p>one</p></main>")
        let second = try SwiftSoup.parse("<section></section>")
        let paragraph = try XCTUnwrap(first.getElementsByTag("p").first())
        let text = paragraph.childNode(0)
        XCTAssertTrue(first.ownerDocument() === first)
        XCTAssertTrue(text.ownerDocument() === first)
        try XCTUnwrap(second.body()).appendChild(paragraph)
        XCTAssertTrue(paragraph.ownerDocument() === second)
        XCTAssertTrue(text.ownerDocument() === second)
        try paragraph.remove()
        XCTAssertNil(paragraph.ownerDocument())
        XCTAssertNil(text.ownerDocument())
    }

    func testAncestorOverrideIsNotBypassed() throws {
        let physical = Document("")
        let logical = Document("")
        let ancestor = RedirectElement(try Tag.valueOf("section"), "")
        ancestor.redirect = logical
        try physical.appendChild(ancestor)
        let paragraph = try ancestor.appendElement("p")
        try paragraph.text("value")
        XCTAssertTrue(paragraph.ownerDocument() === logical)
        XCTAssertTrue(paragraph.childNode(0).ownerDocument() === logical)
        XCTAssertTrue(paragraph.getOutputSettings() === logical.outputSettings())
        ancestor.redirect = nil
        XCTAssertNil(paragraph.ownerDocument())
        XCTAssertNil(paragraph.childNode(0).ownerDocument())
    }

    func testDocumentOverrideIsNotBypassedFromChild() throws {
        let logical = Document("")
        let physical = RedirectDocument("")
        physical.redirect = logical
        let child = try physical.appendElement("div")
        XCTAssertTrue(child.ownerDocument() === logical)
        XCTAssertTrue(child.getOutputSettings() === logical.outputSettings())
    }

    func testOutputSettingsRemainLiveAndClonesUseTheirOwnDocument() throws {
        let doc = try SwiftSoup.parse("<div><p>text</p></div>")
        let paragraph = try XCTUnwrap(doc.getElementsByTag("p").first())
        XCTAssertTrue(paragraph.getOutputSettings() === doc.outputSettings())
        let replacement = OutputSettings().prettyPrint(pretty: false).syntax(syntax: .xml)
        doc.outputSettings(replacement)
        XCTAssertTrue(paragraph.getOutputSettings() === replacement)
        let clone = doc.copy() as! Document
        let cloned = try XCTUnwrap(clone.getElementsByTag("p").first())
        XCTAssertTrue(cloned.ownerDocument() === clone)
        XCTAssertTrue(cloned.getOutputSettings() === clone.outputSettings())
        XCTAssertFalse(cloned.getOutputSettings() === replacement)
        XCTAssertEqual(try paragraph.outerHtml(), try cloned.outerHtml())
    }

    func testDetachedDefaultsAreFreshAndMatchDocumentDefaults() throws {
        let detached = try Element(Tag.valueOf("p"), "")
        let first = detached.getOutputSettings()
        let second = detached.getOutputSettings()
        let reference = Document("").outputSettings()
        XCTAssertFalse(first === second)
        XCTAssertEqual(first.prettyPrint(), reference.prettyPrint())
        XCTAssertEqual(first.syntax(), reference.syntax())
        XCTAssertEqual(first.indentAmount(), reference.indentAmount())
        XCTAssertEqual(first.charset(), reference.charset())
        first.prettyPrint(pretty: !reference.prettyPrint())
        XCTAssertEqual(detached.getOutputSettings().prettyPrint(), reference.prettyPrint())
    }

    func testTwoStepCrossDocumentMovePreservesOriginalSourceBuffer() throws {
        let sourceHTML = "<div><p data-k=\"orig\"><span>hello &amp; world</span></p></div>"
        let targetHTML = "<section><article>XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX</article></section>"

        // 1. remove() then appendChild()
        do {
            let oldDoc = try SwiftSoup.parse(sourceHTML)
            let newDoc = try SwiftSoup.parse(targetHTML)
            newDoc.outputSettings().prettyPrint(pretty: false)

            let paragraph = try XCTUnwrap(oldDoc.select("p").first())
            let span = try XCTUnwrap(paragraph.select("span").first())
            let text = span.childNode(0)

            try paragraph.remove()
            try XCTUnwrap(newDoc.body()).appendChild(paragraph)

            XCTAssertEqual(try paragraph.outerHtml(), "<p data-k=\"orig\"><span>hello &amp; world</span></p>")
            XCTAssertEqual(try span.outerHtml(), "<span>hello &amp; world</span>")
            XCTAssertEqual(paragraph.sourceSliceUTF8().map { String(decoding: $0, as: UTF8.self) }, "<p data-k=\"orig\"><span>hello &amp; world</span></p>")
            XCTAssertEqual(span.sourceSliceUTF8().map { String(decoding: $0, as: UTF8.self) }, "<span>hello &amp; world</span>")
            XCTAssertEqual(text.sourceSliceUTF8().map { String(decoding: $0, as: UTF8.self) }, "hello &amp; world")
        }

        // 2. replaceChild() detaches old node, then appendChild() to another document
        do {
            let oldDoc = try SwiftSoup.parse(sourceHTML)
            let newDoc = try SwiftSoup.parse(targetHTML)
            newDoc.outputSettings().prettyPrint(pretty: false)

            let div = try XCTUnwrap(oldDoc.select("div").first())
            let paragraph = try XCTUnwrap(div.select("p").first())
            let span = try XCTUnwrap(paragraph.select("span").first())
            let replacement = try Element(Tag.valueOf("b"), "")
            try div.replaceChild(paragraph, replacement)
            try XCTUnwrap(newDoc.body()).appendChild(paragraph)

            XCTAssertEqual(try paragraph.outerHtml(), "<p data-k=\"orig\"><span>hello &amp; world</span></p>")
            XCTAssertEqual(try span.outerHtml(), "<span>hello &amp; world</span>")
            XCTAssertEqual(paragraph.sourceSliceUTF8().map { String(decoding: $0, as: UTF8.self) }, "<p data-k=\"orig\"><span>hello &amp; world</span></p>")
            XCTAssertEqual(span.sourceSliceUTF8().map { String(decoding: $0, as: UTF8.self) }, "<span>hello &amp; world</span>")
        }

        // 3. Element.empty() detaches children, then appendChild() to another document
        do {
            let oldDoc = try SwiftSoup.parse(sourceHTML)
            let newDoc = try SwiftSoup.parse(targetHTML)
            newDoc.outputSettings().prettyPrint(pretty: false)

            let div = try XCTUnwrap(oldDoc.select("div").first())
            let paragraph = try XCTUnwrap(div.select("p").first())
            let span = try XCTUnwrap(paragraph.select("span").first())
            div.empty()
            try XCTUnwrap(newDoc.body()).appendChild(paragraph)

            XCTAssertEqual(try paragraph.outerHtml(), "<p data-k=\"orig\"><span>hello &amp; world</span></p>")
            XCTAssertEqual(try span.outerHtml(), "<span>hello &amp; world</span>")
            XCTAssertEqual(paragraph.sourceSliceUTF8().map { String(decoding: $0, as: UTF8.self) }, "<p data-k=\"orig\"><span>hello &amp; world</span></p>")
            XCTAssertEqual(span.sourceSliceUTF8().map { String(decoding: $0, as: UTF8.self) }, "<span>hello &amp; world</span>")
        }

        // 4. Intermediate adoption into a detached element, then appendChild() to another document
        do {
            let oldDoc = try SwiftSoup.parse(sourceHTML)
            let newDoc = try SwiftSoup.parse(targetHTML)
            newDoc.outputSettings().prettyPrint(pretty: false)

            let paragraph = try XCTUnwrap(oldDoc.select("p").first())
            let span = try XCTUnwrap(paragraph.select("span").first())
            let wrapper = try Element(Tag.valueOf("aside"), "")
            try wrapper.appendChild(paragraph)
            try XCTUnwrap(newDoc.body()).appendChild(wrapper)

            XCTAssertEqual(try paragraph.outerHtml(), "<p data-k=\"orig\"><span>hello &amp; world</span></p>")
            XCTAssertEqual(try span.outerHtml(), "<span>hello &amp; world</span>")
            XCTAssertEqual(span.sourceSliceUTF8().map { String(decoding: $0, as: UTF8.self) }, "<span>hello &amp; world</span>")
        }
    }

    func testDocumentDeinitPreservesSourceBufferForRetainedSubtrees() throws {
        let sourceHTML = "<div><section><p data-k=\"orig\"><span>hello &amp; world</span></p></section><aside>dead</aside></div>"
        let targetHTML = "<main><article>XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX</article></main>"

        // 1. Direct child retained across Document.deinit
        do {
            var retainedDiv: Element!
            weak var weakDoc: Document?
            do {
                let oldDoc = try SwiftSoup.parse(sourceHTML)
                weakDoc = oldDoc
                retainedDiv = try XCTUnwrap(oldDoc.select("div").first())
            }
            XCTAssertNil(weakDoc)
            XCTAssertNil(retainedDiv.parentNode)
            let span = try XCTUnwrap(retainedDiv.select("span").first())
            let text = try XCTUnwrap(span.childNode(0) as? TextNode)
            XCTAssertEqual(span.sourceSliceUTF8().map { String(decoding: $0, as: UTF8.self) }, "<span>hello &amp; world</span>")
            XCTAssertEqual(text.originalHTML(), "hello &amp; world")

            let newDoc = try SwiftSoup.parse(targetHTML)
            newDoc.outputSettings().prettyPrint(pretty: false)
            try XCTUnwrap(newDoc.body()).appendChild(retainedDiv)
            XCTAssertEqual(try span.outerHtml(), "<span>hello &amp; world</span>")
            XCTAssertEqual(span.sourceSliceUTF8().map { String(decoding: $0, as: UTF8.self) }, "<span>hello &amp; world</span>")
        }

        // 2. Deep descendant retained across Document.deinit after selectorResultCache is populated
        do {
            var retainedSpan: Element!
            weak var weakDoc: Document?
            weak var weakDeadSibling: Element?
            weak var weakCachedSection: Element?
            do {
                let oldDoc = try SwiftSoup.parse(sourceHTML)
                weakDoc = oldDoc
                // Populate selectorResultCache (twice to pass doorkeeper admission)
                _ = try oldDoc.select("section")
                _ = try oldDoc.select("section")
                _ = try oldDoc.select("aside")
                _ = try oldDoc.select("aside")
                weakCachedSection = try oldDoc.select("section").first()
                weakDeadSibling = try oldDoc.select("aside").first()
                retainedSpan = try XCTUnwrap(oldDoc.select("span").first())
            }
            XCTAssertNil(weakDoc)
            XCTAssertNil(weakDeadSibling, "Dead cached sibling must deallocate cleanly with Document")
            XCTAssertNil(weakCachedSection, "Unretained cached ancestor must deallocate cleanly with Document")
            XCTAssertNil(retainedSpan.parentNode)

            let text = try XCTUnwrap(retainedSpan.childNode(0) as? TextNode)
            XCTAssertEqual(retainedSpan.sourceSliceUTF8().map { String(decoding: $0, as: UTF8.self) }, "<span>hello &amp; world</span>")
            XCTAssertEqual(text.originalHTML(), "hello &amp; world")

            let newDoc = try SwiftSoup.parse(targetHTML)
            newDoc.outputSettings().prettyPrint(pretty: false)
            try XCTUnwrap(newDoc.body()).appendChild(retainedSpan)
            XCTAssertEqual(try retainedSpan.outerHtml(), "<span>hello &amp; world</span>")
            XCTAssertEqual(retainedSpan.sourceSliceUTF8().map { String(decoding: $0, as: UTF8.self) }, "<span>hello &amp; world</span>")
            XCTAssertEqual(text.originalHTML(), "hello &amp; world")
        }
    }

    private final class RedirectElement: Element {
        var redirect: Document?
        override func ownerDocument() -> Document? { redirect }
    }

    private final class RedirectDocument: Document {
        var redirect: Document?
        override func ownerDocument() -> Document? { redirect }
    }
}
