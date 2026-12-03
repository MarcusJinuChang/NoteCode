//
//  InkNibTests.swift
//  NoteCodeTests
//
//  The hotbar island's tools (docs/plans/ui-upgrade.md, phase 2): which way
//  each points from each dock, and that only the picked one stands up.
//

#if canImport(UIKit)

import SwiftUI
import Testing
@testable import NoteCode

@Suite("Hotbar nibs", .tags(.ink))
@MainActor
struct InkNibTests {

    @Test("Tools point at the page from every dock")
    func pointsAtThePage() {
        #expect(Edge.pageSide(of: .bottom) == .top)
        #expect(Edge.pageSide(of: .left) == .trailing)
        #expect(Edge.pageSide(of: .right) == .leading)
    }

    @Test("A nib pointing at the page is turned toward it")
    func turns() {
        #expect(InkNib.turn(toward: .top).degrees == 0)
        #expect(InkNib.turn(toward: .trailing).degrees == 90)
        #expect(InkNib.turn(toward: .leading).degrees == -90)
    }

    @Test("Only the picked tool is lifted")
    func lift() {
        #expect(InkNib.lift(isSelected: true) == InkNib.raise)
        #expect(InkNib.lift(isSelected: false) == 0)
        #expect(InkNib.raise > 0)
    }

    @Test("Each tool's nib fits its button with the lift")
    func fits() {
        // Tip (12 at most) + barrel + lift, inside the 44pt target.
        #expect(12 + InkNib.barrel + InkNib.raise <= Hotbar.buttonSide)
    }

    @Test("Every tool has a tip shape that closes")
    func tipsClose() {
        let rect = CGRect(x: 0, y: 0, width: 11, height: 12)
        for kind in InkToolKind.allCases {
            let path = NibTip(kind: kind).path(in: rect)
            #expect(!path.isEmpty, "\(kind)")
            #expect(path.boundingRect.maxY <= rect.maxY + 0.01, "\(kind)")
        }
    }
}

#endif
