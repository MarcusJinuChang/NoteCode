//
//  DocumentStylerTests.swift
//  NoteCodeTests
//

#if canImport(UIKit)

import Testing
import UIKit
@testable import NoteCode

@Suite("Document styling", .tags(.editor))
@MainActor
struct DocumentStylerTests {

    /// prose\n```cpp\nint x;\n```\nafter
    private nonisolated static let source = "prose\n```cpp\nint x;\n```\nafter"

    private func styledTextView(_ source: String = DocumentStylerTests.source) -> UITextView {
        let textView = DocumentTextView.makeConfiguredTextView()
        textView.text = source
        DocumentStyler.applyStyling(to: textView)
        return textView
    }

    private func font(_ textView: UITextView, at offset: Int) -> UIFont? {
        textView.textStorage.attribute(.font, at: offset, effectiveRange: nil) as? UIFont
    }

    @Test("Prose is styled with the body font")
    func proseUsesBodyFont() {
        let textView = styledTextView()
        #expect(font(textView, at: 0) == DocumentStyler.proseFont)
    }

    @Test("An alignment tag lines its paragraph or heading up, and nothing else")
    func alignment() {
        let source = "# Title {.center}\nwords {.right}\nplain\nlong {.justify}"
        let textView = styledTextView(source)
        func alignment(of line: String) -> NSTextAlignment? {
            let offset = (source as NSString).range(of: line).location
            return (textView.textStorage.attribute(.paragraphStyle, at: offset, effectiveRange: nil) as? NSParagraphStyle)?.alignment
        }
        #expect(alignment(of: "# Title") == .center)
        #expect(alignment(of: "words") == .right)
        // Left is no paragraph style of its own, or the natural one.
        #expect([nil, .natural, .left].contains(alignment(of: "plain")))
        #expect(alignment(of: "long") == .justified)
        // The heading keeps its own line height: only the alignment changed.
        let heading = textView.textStorage.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        let plainHeading = DocumentStyler.headingAttributes(level: 1)[.paragraphStyle] as? NSParagraphStyle
        #expect(heading?.minimumLineHeight == plainHeading?.minimumLineHeight ?? NSParagraphStyle.default.minimumLineHeight)
    }

    @Test("Strikethrough strikes the content and leaves the markers alone")
    func strikethroughStrikesContent() {
        let textView = styledTextView("a ~~gone~~ b")
        let storage = textView.textStorage

        func struck(_ offset: Int) -> Bool {
            storage.attribute(.strikethroughStyle, at: offset, effectiveRange: nil) as? Int == NSUnderlineStyle.single.rawValue
        }

        #expect(struck(("a ~~" as NSString).length))
        #expect(!struck(("a " as NSString).length))       // opening marker
        #expect(!struck(("a ~~gone" as NSString).length)) // closing marker
        #expect(!struck(0))
    }

    /// Setting attributes is an edit even when they're the ones already
    /// there, and with page breaks TextKit then lays out everything below it
    /// again — a second full layout on every keystroke, before restyling
    /// compared first.
    @Test("Restyling text that's already styled leaves the storage alone")
    func restyleWithoutChangeIsNotAnEdit() {
        let textView = styledTextView("# Heading\nprose with **bold** and `code`\n- item\n```cpp\nint x;\n```\nafter")
        var edits = 0
        let observer = NotificationCenter.default.addObserver(
            forName: NSTextStorage.didProcessEditingNotification,
            object: textView.textStorage,
            queue: nil
        ) { _ in edits += 1 }
        defer { NotificationCenter.default.removeObserver(observer) }

        // Everything, from scratch, over styling that's already right.
        DocumentStyler.applyStyling(to: textView)

        #expect(edits == 0)
        #expect(font(textView, at: 2) == DocumentStyler.headingFont(level: 1))
    }

    @Test("Removing the markers removes the strike")
    func strikethroughClearsOnRestyle() {
        let textView = styledTextView("a ~~gone~~ b")
        textView.text = "a gone b"
        DocumentStyler.applyStyling(to: textView)

        #expect(textView.textStorage.attribute(.strikethroughStyle, at: 2, effectiveRange: nil) == nil)
    }

    @Test("Code is styled with the monospaced font")
    func codeUsesMonospacedFont() {
        let textView = styledTextView()

        // Offset of "int x;" — after "prose\n```cpp\n".
        let offset = ("prose\n```cpp\n" as NSString).length
        #expect(font(textView, at: offset) == DocumentStyler.codeFont)
    }

    @Test("The fence lines themselves are styled as part of the block")
    func fenceLinesAreStyledAsCode() {
        let textView = styledTextView()

        let openingFence = ("prose\n" as NSString).length
        #expect(font(textView, at: openingFence) == DocumentStyler.codeFont)
    }

    @Test("Prose after a closing fence returns to the body font")
    func proseAfterBlockIsNotCode() {
        let textView = styledTextView()

        let offset = ("prose\n```cpp\nint x;\n```\n" as NSString).length
        #expect(font(textView, at: offset) == DocumentStyler.proseFont)
    }

    @Test("Nothing carries a glyph-level background colour")
    func noGlyphBackgrounds() {
        let textView = styledTextView()
        let storage = textView.textStorage

        // The code panel is drawn by CodeBlockLayoutFragment, not by a
        // .backgroundColor attribute — that one paints per glyph and leaves a
        // ragged right edge. If this starts failing, the two are fighting.
        let codeOffset = ("prose\n```cpp\n" as NSString).length

        #expect(storage.attribute(.backgroundColor, at: 0, effectiveRange: nil) == nil)
        #expect(storage.attribute(.backgroundColor, at: codeOffset, effectiveRange: nil) == nil)
    }

    @Test("Fence lines are dimmed like other markdown markers")
    func fenceLinesAreDimmed() {
        let textView = styledTextView()
        let storage = textView.textStorage

        // Opening fence, then the code itself.
        let fenceOffset = ("prose\n" as NSString).length
        let codeOffset = ("prose\n```cpp\n" as NSString).length

        #expect(storage.attribute(.foregroundColor, at: fenceOffset, effectiveRange: nil) as? UIColor == DocumentStyler.markerColor)
        #expect(storage.attribute(.foregroundColor, at: codeOffset, effectiveRange: nil) as? UIColor == .label)
    }

    @Test("An unclosed fence styles everything after it as code")
    func unclosedFenceStylesToEnd() {
        let textView = styledTextView("notes\n```py\nprint(1)")

        let lastOffset = ("notes\n```py\nprint(1)" as NSString).length - 1
        #expect(font(textView, at: lastOffset) == DocumentStyler.codeFont)
    }

    @Test("Typing attributes follow the caret across a fence boundary")
    func typingAttributesFollowCaret() {
        let textView = styledTextView()
        let blocks = DocumentParser.parse(Self.source)

        // Caret inside the code block.
        textView.selectedRange = NSRange(location: ("prose\n```cpp\n" as NSString).length, length: 0)
        DocumentStyler.applyTypingAttributes(to: textView, source: textView.text, blocks: blocks)
        #expect(textView.typingAttributes[.font] as? UIFont == DocumentStyler.codeFont)

        // Caret back in the prose above it.
        textView.selectedRange = NSRange(location: 0, length: 0)
        DocumentStyler.applyTypingAttributes(to: textView, source: textView.text, blocks: blocks)
        #expect(textView.typingAttributes[.font] as? UIFont == DocumentStyler.proseFont)
    }

    @Test("A caret just past a closing fence types prose, not code")
    func caretAfterBlockTypesProse() {
        let textView = styledTextView()
        let blocks = DocumentParser.parse(Self.source)

        textView.selectedRange = NSRange(location: ("prose\n```cpp\nint x;\n```\n" as NSString).length, length: 0)
        DocumentStyler.applyTypingAttributes(to: textView, source: textView.text, blocks: blocks)

        #expect(textView.typingAttributes[.font] as? UIFont == DocumentStyler.proseFont)
    }

    @Test("Styling an empty document does not crash")
    func emptyDocument() {
        let textView = styledTextView("")
        #expect(textView.textStorage.length == 0)
    }
}

#endif
