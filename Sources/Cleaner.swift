//
//  Cleaner.swift
//  SwiftSoup
//
//  Created by Nabil Chatbi on 15/10/16.
//

import Foundation

open class Cleaner {
    fileprivate let headWhitelist: Whitelist?
    fileprivate let bodyWhitelist: Whitelist

    /// Create a new cleaner, that sanitizes documents' `<head>` and  `<body>` using the supplied whitelist.
    /// - Parameters:
    ///   - headWhitelist: Whitelist to clean the head with
    ///   - bodyWhitelist: Whitelist to clean the body with
    public init(headWhitelist: Whitelist?, bodyWhitelist: Whitelist) {
        self.headWhitelist = headWhitelist
        self.bodyWhitelist = bodyWhitelist
    }

    /// Create a new cleaner, that sanitizes documents' `<body>` using the supplied whitelist.
    /// - Parameter whitelist: Whitelist to clean the body with
    convenience init(_ whitelist: Whitelist) {
        self.init(headWhitelist: nil, bodyWhitelist: whitelist)
    }

    /// Creates a new, clean document, from the original dirty document, containing only elements allowed by the whitelist.
    /// The original document is not modified. Only elements from the dirt document's `<body>` are used.
    /// - Parameter dirtyDocument: Untrusted base document to clean.
    /// - Returns: A cleaned document.
	public func clean(_ dirtyDocument: Document) throws -> Document {
		let clean = Document.createShell(dirtyDocument.getBaseUri())
        if let headWhitelist, let dirtHead = dirtyDocument.head(), let cleanHead = clean.head() { // frameset documents won't have a head. the clean doc will have empty head.
            try copySafeNodes(dirtHead, cleanHead, whitelist: headWhitelist)
        }
        if let dirtBody = dirtyDocument.body(), let cleanBody = clean.body() { // frameset documents won't have a body. the clean doc will have empty body.
            try copySafeNodes(dirtBody, cleanBody, whitelist: bodyWhitelist)
        }
		return clean
	}

    /// Determines if the input document is valid, against the whitelist. It is considered valid if all the tags and attributes
    /// in the configured sections are allowed by their whitelists. The body is checked;
    /// the head is checked only when a head whitelist was supplied. Missing sections
    /// have no nodes to validate, matching the sections processed by ``clean(_:)``.
    ///
    /// This method can be used as a validator for user input forms. An invalid document will still be cleaned successfully
    /// using the ``clean(_:)`` document. If using as a validator, it is recommended to still clean the document
    /// to ensure enforced attributes are set correctly, and that the output is tidied.
    /// - Parameter dirtyDocument: document to test
    /// - Returns: true if no tags or attributes need to be removed; false if they do
	public func isValid(_ dirtyDocument: Document) throws -> Bool {
        let clean = Document.createShell(dirtyDocument.getBaseUri())
        var numDiscarded = 0
        if let headWhitelist, let source = dirtyDocument.head(), let destination = clean.head() {
            numDiscarded += try copySafeNodes(source, destination, whitelist: headWhitelist)
        }
        if let source = dirtyDocument.body(), let destination = clean.body() {
            numDiscarded += try copySafeNodes(source, destination, whitelist: bodyWhitelist)
        }
        return numDiscarded == 0
	}

    @discardableResult
    fileprivate func copySafeNodes(_ source: Element, _ dest: Element, whitelist: Whitelist) throws -> Int {
		let cleaningVisitor = Cleaner.CleaningVisitor(source, dest, whitelist)
		try NodeTraversor(cleaningVisitor).traverse(source)
		return cleaningVisitor.numDiscarded
	}
}

extension Cleaner {
	fileprivate final class CleaningVisitor: NodeVisitor {
		private(set) var numDiscarded = 0

		private let root: Element
		private var destination: Element? // current element to append nodes to
		private var pushedDepths: [Int] = []

        private let whitelist: Whitelist

		public init(_ root: Element, _ destination: Element, _ whitelist: Whitelist) {
			self.root = root
			self.destination = destination
            self.whitelist = whitelist
		}

		@inline(__always)
		private func appendDirect(_ child: Node, to parent: Element?) {
			guard let parent else { return }
			parent.childNodes.append(child)
			child.setSiblingIndex(parent.childNodes.count - 1)
			child.setParentNodeBulk(parent)
		}

		private func canCopyElement(_ sourceEl: Element) -> Bool {
			guard whitelist.isSafeTag(sourceEl.tagNameUTF8()) else {
				return false
			}
			switch sourceEl.elementNamespace {
			case .html, .other:
				return true
			case .svg:
				return sourceEl.tagNameNormal() == "svg" || destination?.elementNamespace == .svg
			case .mathml:
				return sourceEl.tagNameNormal() == "math" || destination?.elementNamespace == .mathml
			}
		}

		private func containsASCIICaseInsensitive(_ haystack: [UInt8], _ needle: [UInt8]) -> Bool {
			guard !needle.isEmpty, haystack.count >= needle.count else { return false }
			let limit = haystack.count - needle.count
			for start in 0...limit {
				var matched = true
				for offset in 0..<needle.count {
					let b = haystack[start + offset]
					let lower = (b >= 0x41 && b <= 0x5A) ? (b &+ 0x20) : b
					if lower != needle[offset] {
						matched = false
						break
					}
				}
				if matched { return true }
			}
			return false
		}

		private func isSafeRawTextContent(_ bytes: [UInt8], sourceParent: Node?, for dest: Element) -> Bool {
			guard let parentEl = sourceParent as? Element,
			      parentEl.elementNamespace == dest.elementNamespace,
			      parentEl.tagNameNormal() == dest.tagNameNormal() else {
				return false
			}
			let tagName = dest.tagNameNormal()
			let closeNeedle = Array(("</" + tagName).utf8)
			if containsASCIICaseInsensitive(bytes, closeNeedle) {
				return false
			}
			if tagName == "script" {
				if containsASCIICaseInsensitive(bytes, Array("<!--".utf8)) ||
				   containsASCIICaseInsensitive(bytes, Array("<script".utf8)) {
					return false
				}
			}
			return true
		}

		public func head(_ source: Node, _ depth: Int) throws {
			if let sourceEl = source as? Element {
				if canCopyElement(sourceEl) { // safe, clone and copy safe attrs
					let meta = try createSafeElement(sourceEl)
					let destChild = meta.el
					appendDirect(destChild, to: destination)

					numDiscarded += meta.numAttribsDiscarded
					destination = destChild
					pushedDepths.append(depth)
				} else if source != root { // not a safe tag, so don't add. don't count root against discarded.
					numDiscarded += 1
				}
			} else if let sourceText = source as? TextNode {
				let wholeText = sourceText.getWholeTextUTF8()
				if let dest = destination, dest.serializesAsRawText(),
				   !isSafeRawTextContent(wholeText, sourceParent: source.parent(), for: dest) {
					numDiscarded += 1
				} else {
					let destText = TextNode(wholeText, source.getBaseUriUTF8())
					appendDirect(destText, to: destination)
				}
			} else if let sourceData = source as? DataNode {
				let wholeData = sourceData.getWholeDataUTF8()
				if let sourceParent = sourceData.parent() as? Element,
				   let dest = destination,
				   whitelist.isSafeTag(sourceParent.nodeNameUTF8()),
				   dest.elementNamespace == sourceParent.elementNamespace,
				   dest.tagNameNormal() == sourceParent.tagNameNormal(),
				   (!dest.serializesAsRawText() || isSafeRawTextContent(wholeData, sourceParent: sourceParent, for: dest)) {
					let destData = DataNode(wholeData, source.getBaseUriUTF8())
					appendDirect(destData, to: dest)
				} else {
					numDiscarded += 1
				}
			} else { // else, we don't care about comments, xml proc instructions, etc
				numDiscarded += 1
			}
		}

		public func tail(_ source: Node, _ depth: Int) throws {
			if source is Element, pushedDepths.last == depth {
				// would have descended, so pop destination stack
				pushedDepths.removeLast()
				destination = destination?.parent()
			}
		}

        private func createSafeElement(_ sourceEl: Element) throws -> ElementMeta {
            let sourceTag = sourceEl.tagName()
            let normalizedTag = sourceTag.lowercased()
            let destAttrs = Attributes()
            var numDiscarded = 0

            if let sourceAttrs = sourceEl.getAttributes() {
                for sourceAttr in sourceAttrs {
                    if let destAttr = try whitelist.safeAttribute(normalizedTag, sourceEl, sourceAttr) {
                        destAttrs.put(attribute: destAttr)
                    } else {
                        numDiscarded += 1
                    }
                }
            }
            let enforcedAttrs = try whitelist.getEnforcedAttributes(normalizedTag)
            destAttrs.addAll(incoming: enforcedAttrs)

            let dest = try Element(Tag.valueOf(sourceTag.utf8Array), sourceEl.getBaseUriUTF8(), destAttrs)
            dest.elementNamespace = sourceEl.elementNamespace
            return ElementMeta(dest, numDiscarded)
        }
	}
}

extension Cleaner {
	fileprivate struct ElementMeta {
		let el: Element
		let numAttribsDiscarded: Int

		init(_ el: Element, _ numAttribsDiscarded: Int) {
			self.el = el
			self.numAttribsDiscarded = numAttribsDiscarded
		}
	}
}
