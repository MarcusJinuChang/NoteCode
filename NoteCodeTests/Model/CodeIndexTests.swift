//
//  CodeIndexTests.swift
//  NoteCodeTests
//
//  Every code block in every note, found, searched and filtered
//  (docs/plans/ui-upgrade.md, U7).
//

import Foundation
import Testing
@testable import NoteCode

@Suite("Code index", .tags(.library))
struct CodeIndexTests {
    private let fence = "```"

    private func note(_ parts: [String]) -> String { parts.joined(separator: "\n") }

    @Test("Each block is found in order, with its language, code and offset")
    func finds() {
        let content = note([
            "# Heaps", "",
            "\(fence)cpp", "void siftDown(int i) {", "}", fence, "",
            "Some prose.", "",
            "\(fence)python", "heapq.heappush(pq, (0, s))", fence,
        ])
        let snippets = CodeIndex.snippets(in: content, noteID: "n1")
        #expect(snippets.map(\.language) == [.cpp, .python])
        #expect(snippets.map(\.ordinal) == [0, 1])
        #expect(snippets[0].code.hasPrefix("void siftDown"))
        #expect(snippets[0].lineCount == 2)
        let start = content.utf16.index(content.utf16.startIndex, offsetBy: snippets[1].offset)
        #expect(content[start...].hasPrefix("heapq"))
        #expect(snippets[1].id == "n1#1")
    }

    @Test("Output panels, empty blocks and prose are left out; a bare fence has no language")
    func leavesOut() {
        let content = note([
            "\(fence)java", "class Main {}", fence,
            "\(fence)output", "42", fence,
            "\(fence)go", "", fence,
            fence, "plain text block", fence,
        ])
        let snippets = CodeIndex.snippets(in: content, noteID: "n")
        #expect(snippets.count == 2)
        #expect(snippets.map(\.language) == [.java, nil])
    }

    @Test("A preview is the first non-blank lines")
    func preview() {
        let snippet = CodeSnippet(noteID: "n", ordinal: 0, language: .c, code: "\n\nint a;\n  \nint b;\nint c;\nint d;", offset: 0)
        #expect(snippet.preview(lines: 3) == "int a;\nint b;\nint c;")
    }

    @Test("Filtering by language, by words in the code or the note's title")
    func filters() {
        let a = CodeSnippet(noteID: "a", ordinal: 0, language: .cpp, code: "priority_queue<int> pq;", offset: 0)
        let b = CodeSnippet(noteID: "b", ordinal: 0, language: .python, code: "import heapq", offset: 0)
        let c = CodeSnippet(noteID: "b", ordinal: 1, language: .cpp, code: "int main() {}", offset: 0)
        let titles = ["a": "Dijkstra", "b": "Heaps in Python"]
        let all = [a, b, c]
        #expect(CodeIndex.filter(all, language: .cpp) == [a, c])
        #expect(CodeIndex.filter(all, query: "HEAP", titles: titles) == [b, c], "the title counts: c is in 'Heaps in Python'")
        #expect(CodeIndex.filter(all, query: "heapq import") == [b], "every word, any order")
        #expect(CodeIndex.filter(all, language: .cpp, query: "dijkstra", titles: titles) == [a])
        #expect(CodeIndex.filter(all, query: "  ", titles: titles) == all)
    }

    @Test("Languages are counted, most first, ties in the hotbar's order")
    func languages() {
        let s = [CodeLanguage.python, .cpp, .python, .java, .cpp].enumerated().map {
            CodeSnippet(noteID: "n", ordinal: $0.offset, language: $0.element, code: "x", offset: 0)
        }
        let counted = CodeIndex.languages(in: s)
        #expect(counted.map(\.language) == [.cpp, .python, .java])
        #expect(counted.map(\.count) == [2, 2, 1])
    }
}
