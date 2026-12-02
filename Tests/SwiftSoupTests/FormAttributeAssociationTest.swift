import XCTest
@testable import SwiftSoup

final class FormAttributeAssociationTest: XCTestCase {
    func testExplicitFormAttributeAssociatesExternalControlsInTreeOrder() throws {
        let doc = try SwiftSoup.parse("<input id='before' form='target'><form id='target'><input id='inside'></form><input id='after' form='target'>")
        let form = try XCTUnwrap(doc.getElementById("target") as? FormElement)

        XCTAssertEqual(form.elements().array().map { $0.id() }, ["before", "inside", "after"])
    }

    func testExplicitFormAttributeOverridesAncestorForm() throws {
        let doc = try SwiftSoup.parse("<form id='first'><input id='moved' form='second'></form><form id='second'><input id='local'></form>")
        let first = try XCTUnwrap(doc.getElementById("first") as? FormElement)
        let second = try XCTUnwrap(doc.getElementById("second") as? FormElement)

        XCTAssertEqual(first.elements().array().map { $0.id() }, [])
        XCTAssertEqual(second.elements().array().map { $0.id() }, ["moved", "local"])
    }

    func testControlsInsideTemplatesRemainUnassociated() throws {
        let doc = try SwiftSoup.parse("<input id='external' form='target'><form id='target'><template><input id='draft' form='target'></template><input id='live'></form>")
        let form = try XCTUnwrap(doc.getElementById("target") as? FormElement)

        XCTAssertEqual(form.elements().array().map { $0.id() }, ["external", "live"])
    }

    func testFormReferenceSkipsDuplicateIdsInsideTemplateContents() throws {
        let doc = try SwiftSoup.parse("<input id='external' form='target'><template><form id='target'><input id='draft'></form></template><form id='target'><input id='live'></form>")
        let liveForm = try XCTUnwrap(doc.select("body > form").first() as? FormElement)

        XCTAssertEqual(liveForm.elements().array().map { $0.id() }, ["external", "live"])
    }
}
