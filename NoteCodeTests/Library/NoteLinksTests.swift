//
//  NoteLinksTests.swift
//  NoteCodeTests
//
//  Which note a `[[title]]` names, and a note's backlinks.
//

import Foundation
import SwiftData
import Testing
@testable import NoteCode

@Suite("Note links", .serialized, .tags(.library))
@MainActor
struct NoteLinksTests {

    /// The container, which the test keeps: a context whose container has
    /// been freed traps on the first insert.
    private static func container() throws -> ModelContainer {
        try ModelContainer(for: NoteSchema.current, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    @discardableResult
    private static func note(_ content: String, in context: ModelContext, modified: Date = .now, deleted: Bool = false) -> Page {
        let page = Page()
        page.content = content
        page.modifiedAt = modified
        if deleted { page.deletedAt = .now }
        context.insert(page)
        return page
    }

    @Test("A title finds its note whatever the case and spaces, the newest of several, and never a deleted one")
    func findsByTitle() throws {
        let container = try Self.container()
        let context = container.mainContext
        let old = Self.note("Heaps\nold", in: context, modified: .distantPast)
        let new = Self.note("Heaps\nnew", in: context, modified: .now)
        Self.note("Tries\ngone", in: context, deleted: true)
        #expect(NoteLinks.note(titled: "  heaps ", in: context) === new)
        #expect(NoteLinks.note(titled: "Heaps", in: context) !== old)
        #expect(NoteLinks.note(titled: "Tries", in: context) == nil)
        #expect(NoteLinks.note(titled: "", in: context) == nil)
    }

    @Test("Backlinks are the live notes that link to the title, not the note itself")
    func backlinks() throws {
        let container = try Self.container()
        let context = container.mainContext
        let target = Self.note("Dijkstra\nshortest paths [[Dijkstra]]", in: context)
        let a = Self.note("Graphs\nsee [[dijkstra]]", in: context, modified: .distantPast)
        let b = Self.note("Exam\n- [[Dijkstra]] and [[BFS]]", in: context, modified: .now)
        Self.note("Code\n```\n[[Dijkstra]]\n```", in: context)
        Self.note("Gone\n[[Dijkstra]]", in: context, deleted: true)
        Self.note("Other\nno links", in: context)
        #expect(NoteLinks.backlinks(to: target, in: context).map(\.displayTitle) == [b.displayTitle, a.displayTitle])
    }
}
