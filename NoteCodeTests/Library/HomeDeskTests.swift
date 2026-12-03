//
//  HomeDeskTests.swift
//  NoteCodeTests
//
//  The December 2026 redesign's Home: notebook covers, Continue's chips and
//  the line of facts under the date (docs/plans/ui-upgrade.md, phase 1).
//

import Foundation
import Testing
@testable import NoteCode

@Suite("Home as a desk", .tags(.library))
@MainActor
struct HomeDeskTests {

    @Test("A cover's name and count are 4.5:1 or better on it, in every colour",
          arguments: FolderColor.allCases)
    func coverLabelContrast(color: FolderColor) {
        let ratio = FolderColor.contrast(color.coverLabel, color.cover)
        #expect(ratio >= 4.5, "\(color.title): \(ratio):1")
    }

    @Test("Yellow takes dark lettering; the rest keep white")
    func coverLabelChoice() {
        #expect(FolderColor.yellow.coverLabelIsDark)
        for color in FolderColor.allCases where color != .yellow {
            #expect(!color.coverLabelIsDark, "\(color.title)")
        }
    }

    @Test("The contrast sum can fail: white on the orange swatch is under 4.5:1")
    func contrastCanFail() {
        #expect(FolderColor.contrast(0xFFFFFF, FolderColor.orange.base) < 4.5)
    }

    @Test("Continue lists each language once, in the order the note uses them")
    func languagesOnce() {
        let facts = ContinueFact.languages([.cpp, .python, .cpp, .java, .python])
        #expect(facts == [.language(.cpp), .language(.python), .language(.java)])
    }

    @Test("No two languages share a colour")
    func languageColoursDiffer() {
        let colours = CodeLanguage.allCases.map(\.colorHex)
        #expect(Set(colours).count == colours.count)
    }

    @Test("The facts line counts notes, folders and this week's edits")
    func factsLine() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let day: TimeInterval = 86_400
        let dates = [now - 1 * day, now - 3 * day, now - 10 * day]
        #expect(HomeDeskFacts.line(noteDates: dates, folderCount: 2, now: now)
                == "3 notes · 2 folders · 2 edited this week")
        #expect(HomeDeskFacts.line(noteDates: [now - 30 * day], folderCount: 0, now: now) == "1 note",
                "nothing this week and no folders: just the count")
        #expect(HomeDeskFacts.line(noteDates: [now - day], folderCount: 1, now: now)
                == "1 note · 1 folder · 1 edited this week")
    }
}
