//
//  PaperTests.swift
//  NoteCodeTests
//
//  Paper styles, back for the redesign (docs/plans/ui-upgrade.md U3,
//  docs/design/paper-styles.md): the stored string, the pattern, and the
//  layers that sit on each page's body.
//

import CoreGraphics
import Testing
@testable import NoteCode

#if canImport(UIKit)
import UIKit
#endif

@Suite("Paper")
struct PaperSetupTests {

    @Test("The stored string leaves trailing defaults out and reads back the same")
    func roundTrip() {
        let cases: [(PaperSetup, String?)] = [
            (.blank, nil),
            (PaperSetup(style: .grid), "grid"),
            (PaperSetup(style: .dots, spacing: .fine), "dots/fine"),
            (PaperSetup(style: .lined, spacing: .standard, strength: .strong), "lined/standard/strong"),
            (PaperSetup(style: .blank, spacing: .wide, strength: .strong), nil),
        ]
        for (setup, stored) in cases {
            #expect(setup.stored == stored)
            if setup.style != .blank {
                #expect(PaperSetup(stored: stored) == setup)
            }
        }
    }

    @Test("A later build's values read as Blank or the default, never a failure")
    func unknownValues() {
        #expect(PaperSetup(stored: "hexagons") == .blank)
        #expect(PaperSetup(stored: "grid/huge/loud") == PaperSetup(style: .grid))
        #expect(PaperSetup(stored: "") == .blank)
        #expect(PaperSetup(stored: nil) == .blank)
    }

    @Test("Rules start one spacing in and stop short of the edge")
    func positions() {
        #expect(PaperSetup.positions(upTo: 96, step: 24) == [24, 48, 72])
        #expect(PaperSetup.positions(upTo: 100, step: 24) == [24, 48, 72, 96])
        #expect(PaperSetup.positions(upTo: 10, step: 24).isEmpty)
    }

    @Test("Blank draws nothing; grid draws both directions")
    func patterns() {
        let size = CGSize(width: 96, height: 96)
        #expect(PaperSetup.blank.path(in: size).isEmpty)
        let lined = PaperSetup(style: .lined).path(in: size).boundingBoxOfPath
        #expect(lined.minY == 24 && lined.maxY == 72 && lined.width == 96)
        let grid = PaperSetup(style: .grid).path(in: size).boundingBoxOfPath
        #expect(grid == CGRect(x: 0, y: 0, width: 96, height: 96))
        #expect(PaperSetup(style: .dots).dashPattern == [0, 24])
        #expect(PaperSetup(style: .grid).dashPattern == nil)
    }

    @Test("Dots are stronger than rules at every strength, in both appearances")
    func alphas() {
        for strength in PaperStrength.allCases {
            for isDark in [false, true] {
                let dots = PaperSetup(style: .dots, strength: strength).alpha(isDark: isDark)
                let rules = PaperSetup(style: .grid, strength: strength).alpha(isDark: isDark)
                #expect(dots > rules)
            }
        }
    }
}

#if canImport(UIKit)
@Suite("Paper layers")
@MainActor
struct PaperLayerTests {

    @Test("One layer per page body, at the body, in every mode", arguments: PageViewMode.allCases)
    func layersFollowBodies(mode: PageViewMode) {
        let layout = PageLayout(orientation: .portrait, mode: mode)
        let view = PageDecorationView()
        view.update(layout: layout, pageCount: 3, height: 4000)
        #expect(view.paperFrames.isEmpty, "blank paper draws no layers")
        view.paper = PaperSetup(style: .grid)
        #expect(view.paperFrames.count == 3)
        for (index, frame) in view.paperFrames.enumerated() {
            #expect(frame.minY == layout.bodyTop(ofPage: index))
            #expect(frame.height == layout.bodyHeight)
            #expect(frame.width == layout.pageSize.width)
        }
        view.paper = .blank
        #expect(view.paperFrames.isEmpty)
    }
}
#endif
