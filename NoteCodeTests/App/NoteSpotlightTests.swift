//
//  NoteSpotlightTests.swift
//  NoteCodeTests
//
//  What a note becomes in the Spotlight index, and the requests Shortcuts
//  leaves for a window.
//

import Foundation
import Testing
@testable import NoteCode

@Suite("Spotlight and Shortcuts", .tags(.library))
struct NoteSpotlightTests {

    private static func entry(_ content: String, title: String = "Graphs") -> SpotlightEntry {
        SpotlightEntry(key: "k", title: title, content: content, modified: .distantPast)
    }

    @Test("The summary is the prose without marks, fences or the title again")
    func summary() {
        let content = "# Graphs\nBFS visits by **layers**.\n```python\nfrom collections import deque\n```\n- uses a `deque`\n> quoted"
        #expect(Self.entry(content).summary == "BFS visits by layers. from collections import deque uses a deque quoted")
    }

    @Test("A long note's summary stops with an ellipsis")
    func longSummary() {
        let content = String(repeating: "word ", count: 200)
        let summary = Self.entry(content, title: "x").summary
        #expect(summary.hasSuffix("…"))
        #expect(summary.count <= SpotlightEntry.summaryLength + 1)
    }

    @Test("The languages of the code are the keywords, and all the text is searchable")
    func keywords() {
        let content = "Intro\n```cpp\nint x;\n```\n```python\ny = 1\n```\n```ruby\nputs 1\n```"
        let entry = Self.entry(content)
        #expect(entry.keywords == ["C++", "Python"], "a tag the app doesn't know isn't a keyword")
        #expect(entry.text == content)
    }

    @Test("A request is taken once")
    @MainActor
    func requestTakenOnce() {
        let requests = AppRequests()
        requests.pending = .newNote
        #expect(requests.take() == .newNote)
        #expect(requests.take() == nil)
        #expect(requests.pending == nil)
    }
}
