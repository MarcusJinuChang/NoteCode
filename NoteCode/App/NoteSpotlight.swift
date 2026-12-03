//
//  NoteSpotlight.swift
//  NoteCode
//
//  Notes in the system's search: every live note is put in this device's
//  Spotlight index, with its title, its text and the languages of its code,
//  and a result opens the note. Nothing leaves the device: the index is the
//  system's own, on this iPad or iPhone.
//

import CoreSpotlight
import Foundation
import SwiftData
import UniformTypeIdentifiers

/// What Spotlight is told about one note. Pure, so what a note becomes in
/// the index is a table in a test.
nonisolated struct SpotlightEntry: Equatable, Sendable {
    /// `NoteMemory.key(for:)`: how a result finds its note again.
    var key: String
    var title: String
    /// The first words of the note, without Markdown's marks or fences, for
    /// the line under the title.
    var summary: String
    /// Everything Spotlight matches on: the note's text, code included.
    var text: String
    /// The languages of its code blocks, so "python" finds a note with Python in it.
    var keywords: [String]
    var modified: Date

    /// How long the summary may get.
    static let summaryLength = 240

    init(key: String, title: String, content: String, modified: Date) {
        self.key = key
        self.title = title
        self.text = content
        self.modified = modified
        self.summary = Self.summary(of: content, title: title)
        self.keywords = NoteInfo(content: content).code.compactMap { $0.language?.displayName }
    }

    /// The note's prose and code as plain lines: fence lines go, as do a
    /// heading's hashes, a list's bullet and a quote's `>`; the first line
    /// goes too when it is the title already shown above it.
    static func summary(of content: String, title: String) -> String {
        var lines: [String] = []
        for raw in content.split(separator: "\n", omittingEmptySubsequences: true) {
            var line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") || line.hasPrefix("$$") { continue }
            for marker in ["#", ">"] {
                while line.hasPrefix(marker) { line = String(line.dropFirst()).trimmingCharacters(in: .whitespaces) }
            }
            for bullet in ["- [ ] ", "- [x] ", "- ", "* ", "+ "] where line.hasPrefix(bullet) {
                line = String(line.dropFirst(bullet.count))
                break
            }
            line = line.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "")
            if line.isEmpty { continue }
            if lines.isEmpty, line == title { continue }
            lines.append(line)
            if lines.joined(separator: " ").count >= summaryLength { break }
        }
        let joined = lines.joined(separator: " ")
        guard joined.count > summaryLength else { return joined }
        return String(joined.prefix(summaryLength)).trimmingCharacters(in: .whitespaces) + "…"
    }
}

/// Keeps the Spotlight index in step with the notes.
///
/// **The whole set, each time**, rather than an update per edit: on launch
/// and when the app goes to the background, the notes' domain is cleared and
/// every live note indexed again. A few hundred notes take well under a
/// second, nothing in the editor has to know Spotlight exists, and a note
/// deleted, restored or renamed anywhere is right by the next pass.
@MainActor
enum NoteSpotlight {

    /// The domain every note's item is in, so clearing takes only ours.
    static let domain = "notes"

    /// Whether Settings › Notes › Show in Spotlight is on.
    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: SettingKeys.Notes.spotlight.name) as? Bool
            ?? SettingKeys.Notes.spotlight.defaultValue
    }

    /// The entries for every live note in `context`. Notes too new to have
    /// a settled ID are left for the next pass.
    static func entries(in context: ModelContext) -> [SpotlightEntry] {
        let pages = (try? context.fetch(FetchDescriptor<Page>())) ?? []
        return pages.compactMap { page in
            guard page.isLive, let key = NoteMemory.key(for: page.persistentModelID) else { return nil }
            return SpotlightEntry(key: key, title: page.displayTitle, content: page.content, modified: page.modifiedAt)
        }
    }

    /// Clears the notes' items and, when the setting is on, indexes every
    /// live note again.
    static func reindex(in context: ModelContext, index: CSSearchableIndex = .default()) async {
        guard CSSearchableIndex.isIndexingAvailable() else { return }
        let entries = isEnabled ? entries(in: context) : []
        try? await index.deleteSearchableItems(withDomainIdentifiers: [domain])
        guard !entries.isEmpty else { return }
        try? await index.indexSearchableItems(entries.map(item(for:)))
    }

    static func item(for entry: SpotlightEntry) -> CSSearchableItem {
        let attributes = CSSearchableItemAttributeSet(contentType: .text)
        attributes.title = entry.title
        attributes.contentDescription = entry.summary
        attributes.textContent = entry.text
        attributes.keywords = entry.keywords
        attributes.contentModificationDate = entry.modified
        let item = CSSearchableItem(uniqueIdentifier: entry.key, domainIdentifier: domain, attributeSet: attributes)
        // Kept until the next pass replaces it; the default is a month.
        item.expirationDate = .distantFuture
        return item
    }

    /// The note a Spotlight result names, if it is still live.
    static func note(forKey key: String, in context: ModelContext) -> Page? {
        let pages = (try? context.fetch(FetchDescriptor<Page>())) ?? []
        // Found by key, never by decoding it (`NoteMemory.lastOpenedKey`).
        return pages.first { $0.isLive && NoteMemory.key(for: $0.persistentModelID) == key }
    }
}
