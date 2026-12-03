//
//  CodeEditingTests.swift
//  NoteCodeTests
//
//  Brackets and quotes that close themselves, ⌘/, and moving and duplicating
//  lines in code. Tables of text in and text out, with ‸ for the caret and
//  ⟦ ⟧ around a selection.
//

#if canImport(UIKit)

import Foundation
import UIKit
import Testing
@testable import NoteCode

@Suite("Editing in code", .tags(.editor))
struct CodeEditingTests {

    // MARK: Helpers

    private static let head = "Prose.\n```"
    private static let tail = "\n```\nAfter.\n"

    /// A note holding `body` in a closed block of `tag`, and the selection
    /// marked in it with ‸ or ⟦ ⟧.
    private static func note(_ body: String, tag: String = "cpp") -> (text: String, selection: NSRange) {
        marked(head + tag + "\n" + body + tail)
    }

    private static func marked(_ source: String) -> (text: String, selection: NSRange) {
        var text = source
        if let caret = text.range(of: "‸") {
            let location = text[..<caret.lowerBound].utf16.count
            text.removeSubrange(caret)
            return (text, NSRange(location: location, length: 0))
        }
        guard let open = text.range(of: "⟦") else { return (text, NSRange(location: 0, length: 0)) }
        let location = text[..<open.lowerBound].utf16.count
        text.removeSubrange(open)
        let close = text.range(of: "⟧")!
        let end = text[..<close.lowerBound].utf16.count
        text.removeSubrange(close)
        return (text, NSRange(location: location, length: end - location))
    }

    private static func ranges(_ text: String) -> [CodeRange] {
        DocumentCache().codeRanges(for: text)
    }

    /// The text after the edit, with its selection marked the same way.
    private static func shown(_ edit: TextEdit, to text: String) -> String {
        let result = NSMutableString(string: edit.applied(to: text))
        if edit.selection.length == 0 {
            result.insert("‸", at: edit.selection.location)
        } else {
            result.insert("⟧", at: NSMaxRange(edit.selection))
            result.insert("⟦", at: edit.selection.location)
        }
        return result as String
    }

    /// Only the block's body of a note, as the tables write it.
    private static func body(_ shown: String, tag: String) -> String {
        String(shown.dropFirst((head + tag + "\n").count).dropLast(tail.count))
    }

    private static func type(_ typed: String, in body: String, tag: String = "cpp") -> String? {
        let (text, selection) = note(body, tag: tag)
        guard let edit = CodeEditing.typingEdit(typed, in: text as NSString, selection: selection, codeRanges: ranges(text))
        else { return nil }
        return Self.body(shown(edit, to: text), tag: tag)
    }

    // MARK: Pairs

    @Test("An opener brings its closer", arguments: [
        ("(", "foo‸", "foo(‸)"),
        ("[", "a = ‸", "a = [‸]"),
        ("{", "int main() ‸", "int main() {‸}"),
        ("(", "foo(‸)", "foo((‸))"),
        ("(", "‸;", "(‸);"),
        ("\"", "s = ‸", "s = \"‸\""),
        ("'", "c = ‸", "c = '‸'"),
    ])
    func pairs(typed: String, body: String, expected: String) {
        #expect(Self.type(typed, in: body) == expected)
    }

    @Test("Not in front of a word, or a quote after a word", arguments: [
        ("(", "‸foo"),
        ("\"", "‸x"),
        ("'", "don‸"),
        ("\"", "\\‸"),
        ("\"", "\"\"‸"),
        ("[", "‸a]"),
    ])
    func noPair(typed: String, body: String) {
        #expect(Self.type(typed, in: body) == nil)
    }

    @Test("Rust's ' isn't paired: it starts a lifetime as often as a character")
    func rustQuote() {
        #expect(Self.type("'", in: "fn f<‸", tag: "rust") == nil)
        #expect(Self.type("(", in: "f‸", tag: "rust") == "f(‸)")
    }

    @Test("A closer in front of the same closer steps over it", arguments: [
        (")", "foo(‸)", "foo()‸"),
        ("]", "a[1‸]", "a[1]‸"),
        ("}", "{‸}", "{}‸"),
        ("\"", "\"abc‸\"", "\"abc\"‸"),
    ])
    func stepsOver(typed: String, body: String, expected: String) {
        let (text, selection) = Self.note(body)
        let edit = CodeEditing.typingEdit(typed, in: text as NSString, selection: selection, codeRanges: Self.ranges(text))
        #expect(edit?.replacement == "")
        #expect(edit?.range.length == 0)
        #expect(edit.map { Self.body(Self.shown($0, to: text), tag: "cpp") } == expected)
    }

    @Test("An opener over a selection on one line wraps it")
    func wraps() {
        #expect(Self.type("(", in: "x = ⟦a + b⟧;") == "x = (⟦a + b⟧);")
        #expect(Self.type("\"", in: "⟦hello⟧") == "\"⟦hello⟧\"")
        #expect(Self.type("(", in: "⟦a\nb⟧") == nil, "a selection over lines is replaced, as before")
    }

    @Test("Nothing outside a block's code lines")
    func onlyInCode() {
        let (prose, caret) = Self.marked("Some text ‸\n```cpp\nx\n```\n")
        #expect(CodeEditing.typingEdit("(", in: prose as NSString, selection: caret, codeRanges: Self.ranges(prose)) == nil)

        let (fence, onFence) = Self.marked("```cpp‸\nx\n```\n")
        #expect(CodeEditing.typingEdit("(", in: fence as NSString, selection: onFence, codeRanges: Self.ranges(fence)) == nil)

        let (output, inOutput) = Self.marked("```output\nresult ‸\n```\n")
        #expect(CodeEditing.typingEdit("(", in: output as NSString, selection: inOutput, codeRanges: Self.ranges(output)) == nil)
    }

    @Test("Backspace between an empty pair takes both", arguments: [
        ("foo(‸)", "foo‸" as String?),
        ("[‸]", "‸"),
        ("\"‸\"", "‸"),
        ("(x‸)", nil),
        ("(‸]", nil),
    ])
    func backspacePair(body: String, expected: String?) {
        let (text, selection) = Self.note(body)
        let edit = CodeEditing.backspaceEdit(in: text as NSString, caret: selection.location, codeRanges: Self.ranges(text))
        #expect(edit.map { Self.body(Self.shown($0, to: text), tag: "cpp") } == expected)
    }

    // MARK: Comments

    private static func comment(_ body: String, tag: String = "cpp") -> String? {
        let (text, selection) = note(body, tag: tag)
        guard let edit = CodeEditing.commentEdit(in: text as NSString, selection: selection, codeRanges: ranges(text))
        else { return nil }
        return Self.body(shown(edit, to: text), tag: tag)
    }

    @Test("⌘/ comments the caret's line in the block's language", arguments: [
        ("cpp", "int x;‸", "// int x;‸"),
        ("python", "    x = 1‸", "    # x = 1‸"),
        ("sql", "SELECT 1‸", "-- SELECT 1‸"),
        ("go", "‸fmt.Println()", "// ‸fmt.Println()"),
    ])
    func comments(tag: String, body: String, expected: String) {
        #expect(Self.comment(body, tag: tag) == expected)
    }

    @Test("⌘/ on commented lines takes the comment off")
    func uncomments() {
        #expect(Self.comment("    // int x;‸") == "    int x;‸")
        #expect(Self.comment("//x‸") == "x‸")
        #expect(Self.comment("# x‸", tag: "python") == "x‸")
    }

    @Test("Several lines comment at their shallowest indent, blank lines left alone")
    func commentsLines() {
        let body = "⟦if (x) {\n    y();\n\n}⟧"
        #expect(Self.comment(body) == "⟦// if (x) {\n//     y();\n\n// }⟧")
        #expect(Self.comment("⟦// a\n// b⟧") == "⟦a\nb⟧")
        // Mixed: some commented, so the whole selection is commented.
        #expect(Self.comment("⟦// a\nb⟧") == "⟦// // a\n// b⟧")
    }

    @Test("⌘/ does nothing in a block with no known language")
    func noLanguage() {
        #expect(Self.comment("x‸", tag: "") == nil)
        #expect(Self.comment("x‸", tag: "ruby") == nil)
    }

    // MARK: Moving and duplicating

    private static func move(_ body: String, up: Bool) -> String? {
        let (text, selection) = note(body)
        guard let edit = CodeEditing.moveEdit(in: text as NSString, selection: selection, up: up, codeRanges: ranges(text))
        else { return nil }
        return Self.body(shown(edit, to: text), tag: "cpp")
    }

    @Test("⌥↑ and ⌥↓ swap the caret's line with its neighbour")
    func moves() {
        #expect(Self.move("a\nb‸\nc", up: true) == "b‸\na\nc")
        #expect(Self.move("a\nb‸\nc", up: false) == "a\nc\nb‸")
        #expect(Self.move("⟦a\nb⟧\nc", up: false) == "c\n⟦a\nb⟧")
    }

    @Test("A line never moves past a fence")
    func staysInBlock() {
        #expect(Self.move("a‸\nb", up: true) == nil)
        #expect(Self.move("a\nb‸", up: false) == nil)
    }

    @Test("⇧⌥↓ copies the lines below themselves")
    func duplicates() {
        let (text, selection) = Self.note("a‸\nb")
        let edit = CodeEditing.duplicateEdit(in: text as NSString, selection: selection, codeRanges: Self.ranges(text))
        #expect(edit.map { Self.body(Self.shown($0, to: text), tag: "cpp") } == "a\na‸\nb")

        let (prose, caret) = Self.marked("Prose‸\n```cpp\nx\n```\n")
        #expect(CodeEditing.duplicateEdit(in: prose as NSString, selection: caret, codeRanges: Self.ranges(prose)) == nil)
    }
}

@Suite("Editing in code, in the editor", .serialized, .tags(.editor))
@MainActor
struct CodeEditingEditorTests {

    private func key(_ harness: EditorHarness, _ text: String) -> Bool {
        harness.coordinator.textView(
            harness.textView, shouldChangeTextIn: harness.textView.selectedRange, replacementText: text
        )
    }

    @Test("Typing ( in a block pairs it, typing ) steps over, and the setting turns it off")
    func typedInEditor() async throws {
        let harness = EditorHarness("Prose\n```cpp\nfoo\n```\n")
        let afterFoo = harness.offset(of: "foo") + 3
        try await harness.caret(at: afterFoo)
        #expect(key(harness, "(") == false)
        #expect(harness.textView.text.contains("\nfoo()\n"))
        #expect(harness.textView.selectedRange == NSRange(location: afterFoo + 1, length: 0))
        #expect(key(harness, ")") == false)
        #expect(harness.textView.text.contains("\nfoo()\n"), "stepping over adds nothing")
        #expect(harness.textView.selectedRange == NSRange(location: afterFoo + 2, length: 0))

        let off = EditorHarness("Prose\n```cpp\nfoo\n```\n")
        off.coordinator.closesBrackets = false
        try await off.caret(at: afterFoo)
        #expect(key(off, "(") == true, "Close Brackets off: the keyboard's own insert")

        try await harness.caret(at: 2)
        #expect(key(harness, "(") == true, "prose is untouched")
    }

    @Test("⌘/ and ⌥↓ are offered in code only, and act on the caret's lines")
    func keyCommands() async throws {
        let harness = EditorHarness("Prose\n```python\nx = 1\ny = 2\n```\n")
        let comment = #selector(DocumentUITextView.toggleCodeComment)
        let down = #selector(DocumentUITextView.moveCodeLinesDown)

        try await harness.caret(at: 2)
        #expect(!harness.textView.canPerformAction(comment, withSender: nil))
        #expect(!harness.textView.canPerformAction(down, withSender: nil))

        try await harness.caret(at: harness.offset(of: "x = 1"))
        #expect(harness.textView.canPerformAction(comment, withSender: nil))
        harness.textView.toggleCodeComment()
        #expect(harness.textView.text.contains("\n# x = 1\ny = 2\n"))
        harness.textView.moveCodeLinesDown()
        #expect(harness.textView.text.contains("\ny = 2\n# x = 1\n```"))
        #expect(!harness.textView.canPerformAction(down, withSender: nil), "the last code line stays above the fence")
    }
}

#endif
