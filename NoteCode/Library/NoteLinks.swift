//
//  NoteLinks.swift
//  NoteCode
//
//  `[[Note title]]` links between notes: which note a title names, and which
//  notes link to a note (its backlinks). Titles match without regard to case
//  or the spaces around them, as Obsidian's do.
//

import Foundation
import SwiftData

@MainActor
enum NoteLinks {

    /// How a title is compared.
    nonisolated static func normalised(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespaces).lowercased()
    }

    /// The live note shown with this title. Of several, the one edited last.
    static func note(titled title: String, in context: ModelContext) -> Page? {
        let wanted = normalised(title)
        guard !wanted.isEmpty else { return nil }
        let pages = (try? context.fetch(FetchDescriptor<Page>())) ?? []
        return pages
            .filter { $0.isLive && normalised($0.displayTitle) == wanted }
            .max { $0.modifiedAt < $1.modifiedAt }
    }

    /// The live notes, other than `page`, with a `[[…]]` link to its title,
    /// the one edited last first.
    static func backlinks(to page: Page, in context: ModelContext) -> [Page] {
        let wanted = normalised(page.displayTitle)
        guard !wanted.isEmpty else { return [] }
        let pages = (try? context.fetch(FetchDescriptor<Page>())) ?? []
        return pages
            .filter { other in
                other !== page && other.isLive
                    // Cheap check first: most notes hold no link at all.
                    && other.content.contains("[[")
                    && MarkdownFormatting.noteLinkTitles(in: other.content).contains { normalised($0) == wanted }
            }
            .sorted { $0.modifiedAt > $1.modifiedAt }
    }
}
