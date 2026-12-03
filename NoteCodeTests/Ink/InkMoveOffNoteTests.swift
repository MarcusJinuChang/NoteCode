//
//  InkMoveOffNoteTests.swift
//  NoteCodeTests
//
//  A lasso selection dragged past the note's edges, in every direction and
//  every mode: the app crashed when a group of strokes was moved out of the
//  note (Marcus, 3 Dec). The drag runs the way the overlay runs it, through
//  the picture, then the capture takes it in.
//

#if canImport(UIKit)

import PaperKit
import PencilKit
import Testing
import UIKit
@testable import NoteCode

extension PageViewTests {

    @Suite("Moving ink off the note", .tags(.ink))
    @MainActor
    struct InkMoveOffNote: PageViewSuite {

        /// How far past each edge a drag takes the group.
        static let drags: [CGSize] = [
            CGSize(width: -2_000, height: 0),
            CGSize(width: 2_000, height: 0),
            CGSize(width: 0, height: -20_000),
            CGSize(width: 0, height: 20_000),
            CGSize(width: -1_500, height: -1_500),
            CGSize(width: 1_500, height: 6_000),
        ]

        /// A group: two short strokes on page 1 and two across the break
        /// into page 2, one drawn each way, so overflow pieces go along.
        private func group(on harness: PageHarness, in layout: PageLayout) -> [PKStroke] {
            let bottom = layout.bodyTop(ofPage: 0) + layout.bodyHeight
            let strokes = [
                Self.stroke(at: bottom - 200),
                Self.stroke(at: bottom - 160),
                Self.verticalStroke(x: 150, from: bottom - 120, to: layout.bodyTop(ofPage: 1) + 40),
                // Drawn upward: its own piece is on page 2, stored after the
                // overflow on page 1.
                Self.verticalStroke(x: 250, from: layout.bodyTop(ofPage: 1) + 60, to: bottom - 100),
            ]
            Self.draw(strokes, on: harness)
            return strokes
        }

        @Test(
            "A group dragged far past any edge of the note is stored, and nothing traps",
            arguments: PageViewMode.allCases
        )
        func dragPastEveryEdge(mode: PageViewMode) async throws {
            let layout = PageLayout(mode: mode)
            let harness = PageHarness(text: Self.severalPages, layout: layout)
            try #require(harness.page.pageCount > 2)
            let selection = harness.page.selection
            var saves = 0
            harness.page.onInkChanged = { _ in saves += 1 }
            _ = group(on: harness, in: layout)
            await harness.page.inkPipeline.settled()

            for drag in Self.drags {
                let area = CGRect(x: 0, y: 0, width: layout.pageSize.width, height: layout.noteHeight(pageCount: harness.page.pageCount))
                #expect(selection.select(.rectangle(area)), "\(mode) \(drag): something to select")
                let count = selection.ids.count
                saves = 0

                selection.beginAdjusting()
                await selection.settled()
                // Thirty frames out, as a finger would go.
                for step in 1...30 {
                    let t = CGFloat(step) / 30
                    selection.previewMove(by: CGSize(width: drag.width * t, height: drag.height * t))
                }
                selection.endAdjusting(actionName: "Move")
                await harness.page.inkPipeline.settled()
                harness.layOut()

                #expect(saves > 0, "\(mode) \(drag): the move is stored")
                #expect(harness.page.canvas.markup.subelements.count >= count, "\(mode) \(drag): nothing lost")
                let frames = harness.page.canvas.markup.subelements.map(\.renderFrame)
                #expect(frames.allSatisfy { !$0.isNull && $0.minX.isFinite && $0.maxY.isFinite }, "\(mode) \(drag)")

                // And back, with the command, so the next drag starts on the note.
                selection.select(ids: Set(harness.page.canvas.markup.subelements.ids))
                selection.move(by: CGSize(width: -drag.width, height: -drag.height))
                await harness.page.inkPipeline.settled()
                harness.layOut()
                selection.clear()
            }

            // A mode switch and back shows the stored ink again from scratch.
            let other = PageViewMode.allCases.first { $0 != mode } ?? mode
            harness.switchTo(PageLayout(mode: other))
            harness.switchTo(layout)
            #expect(!harness.page.canvas.markup.subelements.isEmpty)
        }

        @Test("The page a point is on is found for any point, however far off the note")
        func pageIndexOfAnyPoint() {
            let layout = PageLayout(mode: .print)
            #expect(layout.pageIndex(atY: -50_000) == 0)
            #expect(layout.pageIndex(atY: .infinity) >= 0)
            #expect(layout.pageIndex(atY: -.infinity) == 0)
            #expect(layout.pageIndex(atY: .nan) == 0)
            #expect(layout.convert(y: .infinity, to: PageLayout(mode: .seamless)) != nil)
        }
    }
}

#endif
