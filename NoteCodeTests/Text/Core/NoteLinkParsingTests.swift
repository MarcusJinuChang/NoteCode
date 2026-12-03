//
//  NoteLinkParsingTests.swift
//  NoteCodeTests
//
//  `[[Note title]]` links: read as a link pair with no destination, found on
//  a line for a tap, and listed for backlinks.
//

import Foundation
import Testing
@testable import NoteCode

@Suite("Note links: reading", .tags(.pure))
struct NoteLinkParsingTests {

    private static func nodes(_ line: String) -> [InlineNode] {
        InlineParser.parse(line, in: line.startIndex..<line.endIndex)
    }

    private static func markers(_ line: String) -> [String] {
        nodes(line).filter { $0.kind.isMarker }.map { String(line[$0.range]) }
    }

    @Test("[[title]] is a link pair with no destination, its title drawn as a link")
    func reads() {
        let line = "See [[Graph notes]] later"
        #expect(Self.markers(line) == ["[[", "]]"])
        let nodes = Self.nodes(line)
        let title = nodes.first { $0.kind == .text && line[$0.range] == "Graph notes" }
        #expect(title?.attributes.link == true)
        #expect(title?.destination == nil)
        #expect(nodes.filter { $0.kind.isMarker }.allSatisfy { $0.destination == nil })
    }

    @Test("Not a note link", arguments: ["[[ ]]", "[[]]", "[[a]b]]", "[[a", "[[a]", "[a]]", "[[a\nb]]"])
    func notALink(line: String) {
        #expect(!Self.markers(line).contains("[["))
    }

    @Test("A Markdown link still reads as one, beside a note link")
    func markdownLinkUnchanged() {
        #expect(Self.markers("[site](https://a.b) and [[Note]]") == ["[", "](https://a.b)", "[[", "]]"])
    }

    @Test("Nothing in a title is read as Markdown, and code isn't a link")
    func titleIsText() {
        #expect(Self.markers("[[a *b* c]]") == ["[[", "]]"])
        #expect(Self.markers("`[[x]]`") == ["`", "`"])
    }

    @Test("A tap finds the title on its line, outside code only")
    func onLine() {
        let text = "Intro [[Dijkstra]] and [[ BFS ]]\n```cpp\n[[x]]\n```\n" as NSString
        let ranges = DocumentCache().codeRanges(for: text as String)
        let links = MarkdownFormatting.noteLinks(onLineAt: 2, in: text, codeRanges: ranges)
        #expect(links.map(\.title) == ["Dijkstra", "BFS"])
        #expect(text.substring(with: links[0].text) == "Dijkstra")
        let inCode = MarkdownFormatting.noteLinks(onLineAt: text.range(of: "[[x]]").location + 2, in: text, codeRanges: ranges)
        #expect(inCode.isEmpty)
    }

    @Test("A note's link titles, each once, none from code or Markdown links")
    func titles() {
        let content = "# T\n- see [[Heaps]] and [[heaps]]\n> [[Tries]]\n[web](x.com)\n```\n[[Code]]\n```\n"
        #expect(MarkdownFormatting.noteLinkTitles(in: content) == ["Heaps", "Tries"])
    }
}
