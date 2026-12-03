//
//  ParagraphAlignmentTests.swift
//  NoteCodeTests
//
//  A paragraph's or heading's `{.center}`, `{.right}` or `{.justify}`: read
//  as a hidden marker, and written, replaced and taken off by Alignment.
//

import Foundation
import Testing
@testable import NoteCode

@Suite("Paragraph alignment", .tags(.pure))
struct ParagraphAlignmentTests {

    private func block(_ line: String) -> BlockNode? {
        DocumentParser.parse(line).first
    }

    @Test("A tag ending a paragraph or heading is its alignment, and a marker with the spaces before it")
    func reads() throws {
        #expect(block("Title {.center}\n")?.alignment == .center)
        #expect(block("# Title {.right}")?.alignment == .right)
        #expect(block("words  {.justify}\n")?.alignment == .justify)
        #expect(block("Title{.center}")?.alignment == .center, "no space needed")

        let line = "Title {.center}\n"
        let nodes = try #require(block(line)).inlines
        let marker = try #require(nodes.first { $0.kind.alignment != nil })
        #expect(String(line[marker.range]) == " {.center}")
        #expect(nodes.last.map { String(line[$0.range]) } == "\n", "the line's end stays text after it")
        // Contiguous and covering the content, as every line's nodes are.
        #expect(nodes.first?.range.lowerBound == line.startIndex)
        #expect(nodes.last?.range.upperBound == line.endIndex)
    }

    @Test("Not an alignment", arguments: [
        "{.center}",                    // nothing else on the line: it would vanish
        "Title {.middle}",              // not a tag the app knows
        "Title {.center} and more",     // not at the end
        "- item {.center}",             // a list item keeps it as text
        "> quote {.center}",            // so does a quote
        "Title `{.center}`",            // code
    ])
    func notAnAlignment(_ line: String) {
        #expect(block(line)?.alignment == nil)
    }

    @Test("Formatting before the tag still reads, and nothing pairs across it")
    func formattingBefore() throws {
        let line = "**Bold** title {.center}"
        let nodes = try #require(block(line)).inlines
        #expect(nodes.contains { $0.kind == .opening(.strong) })
        #expect(nodes.contains { $0.kind == .closing(.strong) })
        #expect(block(line)?.alignment == .center)
    }

    @Test("The tag takes no room, so a centred line lays out as its words")
    func collapses() {
        let source = "Title {.center}\nnext"
        let runs = MarkdownLayout.runs(for: DocumentParser.parse(source), in: source)
        #expect(runs.contains { $0.range == NSRange(location: 5, length: 10) && $0.kind == .joiners })
    }

    @Test("The caret stands at the end of the words, never inside the tag")
    func caretStops() {
        let text = "Title {.center}" as NSString
        for offset in 6...text.length {
            #expect(MarkdownFormatting.caretStop(for: offset, direction: 0, in: text, codeRanges: []) == 5, "\(offset)")
        }
    }

    @Test("The caret's formatting has the line's alignment, and whether it can take one")
    func caretFormatting() {
        let centred = MarkdownFormatting.formatting(at: NSRange(location: 2, length: 0), in: "# Title {.center}" as NSString, codeRanges: [])
        #expect(centred.alignment == .center)
        #expect(centred.canAlign)
        let item = MarkdownFormatting.formatting(at: NSRange(location: 3, length: 0), in: "- item" as NSString, codeRanges: [])
        #expect(item.alignment == nil)
        #expect(!item.canAlign)
    }

    @Test("Setting it writes, replaces and takes off the tag, and keeps the caret on its letter")
    func sets() throws {
        func set(_ alignment: ParagraphAlignment?, _ text: String, caret: Int) throws -> String {
            let edit = try #require(MarkdownFormatting.setAlignment(alignment, in: text, selection: NSRange(location: caret, length: 0), codeRanges: []))
            return edit.applied(to: text) + " @\(edit.selection.location),\(edit.selection.length)"
        }
        #expect(try set(.center, "Title\nnext", caret: 2) == "Title {.center}\nnext @2,0")
        #expect(try set(.right, "Title {.center}\nnext", caret: 5) == "Title {.right}\nnext @5,0")
        #expect(try set(nil, "# Title {.center}", caret: 9) == "# Title @7,0", "a caret inside the tag goes to the words' end")
        #expect(MarkdownFormatting.setAlignment(.center, in: "Title {.center}", selection: NSRange(location: 1, length: 0), codeRanges: []) == nil, "nothing to change")
        #expect(MarkdownFormatting.setAlignment(nil, in: "Title", selection: NSRange(location: 1, length: 0), codeRanges: []) == nil)
    }

    @Test("Over several lines: every paragraph and heading, and nothing else")
    func severalLines() throws {
        let text = "# One\n\n- item\nTwo {.right}\n> quote\nafter"
        let selection = NSRange(location: 0, length: (text as NSString).range(of: "> quote").location)
        let edit = try #require(MarkdownFormatting.setAlignment(.center, in: text, selection: selection, codeRanges: []))
        #expect(edit.applied(to: text) == "# One {.center}\n\n- item\nTwo {.center}\n> quote\nafter")
        let applied = edit.applied(to: text) as NSString
        #expect(applied.substring(with: edit.selection).hasPrefix("# One"))
        #expect(applied.substring(with: edit.selection).hasSuffix("Two {.center}\n"))
    }

    @Test("Return keeps a centred line centred: at its end the tag stays put, in its words both halves keep it")
    func returnKey() throws {
        let end = try #require(MarkdownFormatting.returnEdit(in: "Title {.center}" as NSString, caret: 5, rendered: true, codeRanges: []))
        #expect(end.applied(to: "Title {.center}") == "Title {.center}\n", "the new line starts on the left")
        let middle = try #require(MarkdownFormatting.returnEdit(in: "Two words {.center}" as NSString, caret: 4, rendered: true, codeRanges: []))
        #expect(middle.applied(to: "Two words {.center}") == "Two  {.center}\nwords {.center}")
        #expect(MarkdownFormatting.returnEdit(in: "Title {.center}" as NSString, caret: 0, rendered: true, codeRanges: []) == nil, "at the start, a plain Return")
    }

    @Test("A line in code is left as it is")
    func code() {
        let text = "```\nTitle\n```"
        let code = DocumentCache().codeRanges(for: text)
        #expect(MarkdownFormatting.setAlignment(.center, in: text, selection: NSRange(location: 5, length: 0), codeRanges: code) == nil)
    }

    @Test("Search leaves the tag out, as it does a run's")
    func leftOut() {
        #expect(SpanStyle.maskingTags(in: "Heaps {.center}").contains("center") == false)
        #expect(SpanStyle.maskingTags(in: "- item {.center}").contains("center"), "a list item's is text")
    }
}
