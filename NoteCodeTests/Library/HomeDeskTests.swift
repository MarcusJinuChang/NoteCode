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

    // MARK: This week

    @Test("This week has seven days ending today, oldest first, each counted")
    func weekDays() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let hour: TimeInterval = 3_600
        let today = calendar.startOfDay(for: now)
        let dates = [
            now - hour,                 // today, unless now is just past midnight
            today + 60,                 // today, a minute in
            today - 60,                 // yesterday, a minute to midnight
            today - 6 * 86_400 + 60,    // the first day shown
            today - 7 * 86_400 + 60,    // a day too old
            now + 600,                  // ahead of the clock: today
        ]
        let days = HomeWeek.days(noteDates: dates, now: now, calendar: calendar)
        #expect(days.count == 7)
        #expect(days.last?.date == today)
        #expect(days.first?.date == calendar.date(byAdding: .day, value: -6, to: today))
        let todays = calendar.isDate(now - hour, inSameDayAs: now) ? 3 : 2
        #expect(days[6].count == todays)
        #expect(days[0].count == 1)
        #expect(days[5].count == (todays == 3 ? 1 : 2), "yesterday")
        #expect(days.reduce(0) { $0 + $1.count } == 5, "the day too old is left out")
    }

    @Test("An empty week has seven empty days and flat bars")
    func emptyWeek() {
        let days = HomeWeek.days(noteDates: [], now: .now)
        #expect(days.count == 7 && days.allSatisfy { $0.count == 0 })
        #expect(HomeWeek.heights(days) == Array(repeating: 0, count: 7))
    }

    @Test("Bars are shares of the busiest day")
    func heights() {
        let start = Date(timeIntervalSince1970: 0)
        let days = [2, 4, 0, 1, 0, 0, 4].map { HomeWeek.Day(date: start, count: $0) }
        #expect(HomeWeek.heights(days) == [0.5, 1, 0, 0.25, 0, 0, 1])
    }

    @Test("This week's languages: most blocks first, ties in the hotbar's order, three at most")
    func weekLanguages() {
        let fence = "```"
        func note(_ blocks: [String]) -> NoteInfo {
            NoteInfo(content: blocks.map { "\(fence)\($0)\nx\n\(fence)\n" }.joined(separator: "\n"))
        }
        let notes = [
            note(["python", "python", "cpp"]),
            note(["java", "cpp", "go", "rust"]),
            note([""]),
        ]
        let counts = HomeWeek.languages(in: notes)
        #expect(counts.map(\.language) == [.cpp, .python, .java])
        #expect(counts.map(\.blocks) == [2, 2, 1])
        #expect(HomeWeek.languages(in: []).isEmpty)
    }
}
