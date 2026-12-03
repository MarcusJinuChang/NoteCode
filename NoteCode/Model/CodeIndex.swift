//
//  CodeIndex.swift
//  NoteCode
//
//  Every code block in every note, as a list that can be searched and
//  filtered by language: the Study board's Code library and Home's "Code this
//  week" (docs/plans/ui-upgrade.md, U7). Worked out from the text, never
//  stored, like `NoteInfo`; pure, so it's tested without SwiftUI.
//

import Foundation

/// One code block in one note.
nonisolated struct CodeSnippet: Hashable, Sendable, Identifiable {
    /// The note it's in (`NoteMemory.key(for:)`, so it survives a relaunch).
    var noteID: String
    /// Its place among the note's code blocks, from 0.
    var ordinal: Int
    /// `nil` for a bare fence or a language the app doesn't know.
    var language: CodeLanguage?
    /// The code between the fences.
    var code: String
    /// Where the code starts in the note, in UTF-16 units, to open the note
    /// there.
    var offset: Int

    var id: String { "\(noteID)#\(ordinal)" }

    /// Lines of code, blank ones included.
    var lineCount: Int {
        code.isEmpty ? 0 : code.split(separator: "\n", omittingEmptySubsequences: false).count
    }

    /// The first `lines` lines that aren't blank, for a card.
    func preview(lines: Int = 3) -> String {
        code.split(separator: "\n", omittingEmptySubsequences: true)
            .filter { !$0.allSatisfy(\.isWhitespace) }
            .prefix(lines)
            .joined(separator: "\n")
    }
}

nonisolated enum CodeIndex {

    /// The note's code blocks, in order. Output panels (what a program
    /// printed) and empty blocks are left out: neither is code you wrote.
    static func snippets(in content: String, noteID: String) -> [CodeSnippet] {
        var snippets: [CodeSnippet] = []
        for block in DocumentParser.parse(content) {
            guard let code = block.codeBlock, !code.isOutput else { continue }
            let text = String(content[code.contentRange])
            guard !text.allSatisfy(\.isWhitespace) else { continue }
            snippets.append(CodeSnippet(
                noteID: noteID,
                ordinal: snippets.count,
                language: code.language,
                code: text,
                offset: content.utf16.distance(from: content.startIndex, to: code.contentRange.lowerBound)
            ))
        }
        return snippets
    }

    /// The snippets in `language` (all of them for `nil`) whose code or
    /// note's title holds every word of `query`, ignoring case and accents.
    static func filter(
        _ snippets: [CodeSnippet],
        language: CodeLanguage? = nil,
        query: String = "",
        titles: [String: String] = [:]
    ) -> [CodeSnippet] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        return snippets.filter { snippet in
            if let language, snippet.language != language { return false }
            guard !words.isEmpty else { return true }
            let haystack = snippet.code + "\n" + (titles[snippet.noteID] ?? "")
            return words.allSatisfy {
                haystack.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            }
        }
    }

    /// The languages among `snippets` with how many blocks each, most
    /// first; ties in the hotbar's order. For the filter row.
    static func languages(in snippets: [CodeSnippet]) -> [(language: CodeLanguage, count: Int)] {
        var counts: [CodeLanguage: Int] = [:]
        for snippet in snippets {
            if let language = snippet.language { counts[language, default: 0] += 1 }
        }
        let order = CodeLanguage.allCases
        return counts
            .sorted { $0.value != $1.value ? $0.value > $1.value : (order.firstIndex(of: $0.key) ?? 0) < (order.firstIndex(of: $1.key) ?? 0) }
            .map { (language: $0.key, count: $0.value) }
    }
}
