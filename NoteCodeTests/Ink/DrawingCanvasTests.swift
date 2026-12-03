//
//  DrawingCanvasTests.swift
//  NoteCodeTests
//

#if canImport(UIKit)

import PaperKit
import PencilKit
import Testing
import UIKit
@testable import NoteCode

@Suite("Drawing canvas", .tags(.ink))
@MainActor
struct DrawingCanvasTests {

    @Test("Ink undo is the canvas's own, not the text view's")
    func inkUndoIsSeparate() {
        let harness = InkHarness()

        // Left to UIKit these would be the same object: `undoManager` walks
        // the responder chain, and the canvas's runs through the text view.
        #expect(harness.canvas.undoManager !== harness.textView.undoManager)
        #expect(harness.canvas.controller.view.undoManager === harness.canvas.undoManager)
    }

    @Test("The canvas doesn't scroll or zoom itself")
    func noScrollingOfItsOwn() {
        let harness = InkHarness()

        #expect(!harness.canvas.controller.scrollConfiguration.isScrollEnabled)
        #expect(harness.canvas.controller.zoomRange == 1...1)
    }

    @Test("PaperKit's own scroll view leaves two-finger drags to the text view")
    func noTwoFingerDragsOfItsOwn() throws {
        let harness = InkHarness()
        let pans = harness.canvas.paperKitPans
        try #require(!pans.isEmpty)

        // PaperKit switches its pan on after a lasso selection is dragged
        // (simulator, 25 September), so being off is no protection.
        for pan in pans {
            pan.isEnabled = true
        }
        harness.canvas.renderScale = 1.5
        harness.canvas.allowsFingerDrawing = false
        harness.canvas.allowsFingerDrawing = true
        harness.window.layoutIfNeeded()

        #expect(pans.allSatisfy { $0.allowedTouchTypes.isEmpty })
    }

    @Test("Nothing of PaperKit's scrolls, pinches or shows a bar inside the page, even after it turns them back on")
    func noScrollLayerOfItsOwn() throws {
        let harness = InkHarness()
        let views = harness.canvas.paperKitScrollViews
        try #require(!views.isEmpty)

        // As PaperKit leaves them after a drag of its own.
        for view in views {
            view.showsVerticalScrollIndicator = true
            view.showsHorizontalScrollIndicator = true
            view.bounces = true
            view.pinchGestureRecognizer?.isEnabled = true
            view.panGestureRecognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        }
        harness.canvas.setNeedsLayout()
        harness.window.layoutIfNeeded()

        for view in views {
            #expect(!view.showsVerticalScrollIndicator && !view.showsHorizontalScrollIndicator)
            #expect(!view.bounces)
            #expect(view.pinchGestureRecognizer?.isEnabled != true, "a pinch here took two fingers from the note's pan")
            #expect(view.panGestureRecognizer.allowedTouchTypes.isEmpty)
        }
    }

    @Test("The canvas is transparent")
    func transparent() {
        let harness = InkHarness()

        #expect(harness.canvas.backgroundColor == .clear)
        #expect(!harness.canvas.isOpaque)
        #expect(harness.canvas.controller.view.backgroundColor == .clear)
        #expect(harness.canvas.controller.contentView?.backgroundColor == .clear)
    }

    @Test("A finger draws too, until the canvas is locked to the Pencil")
    func fingerDrawing() {
        let harness = InkHarness()

        #expect(harness.canvas.allowsFingerDrawing)
        // PencilKit's policy is what decides. PaperKit's `directTouchMode`
        // read `.drawing` all along while this sat at `.default` and a finger
        // never drew (23 September); this test used to check only that.
        #expect(harness.canvas.pencilKitDrawingPolicy == .anyInput)

        harness.canvas.allowsFingerDrawing = false
        #expect(harness.canvas.pencilKitDrawingPolicy == .pencilOnly)

        // Never left to PaperKit: automatic means a finger draws only while a
        // tool picker is up, and the hotbar replaced the picker.
        #expect(!harness.canvas.controller.directTouchAutomaticallyDraws)
    }

    @Test("A change on the canvas reaches the page")
    func changesReachThePage() {
        let harness = InkHarness()
        var told = 0
        harness.canvas.onMarkupChanged = { told += 1 }

        harness.canvas.controller.delegate?.paperMarkupViewControllerDidChangeMarkup(harness.canvas.controller)

        #expect(told == 1)
    }

    @Test("Text owns input until the toggle hands it over")
    func inputStartsOff() {
        #expect(!InkHarness().canvas.isUserInteractionEnabled)
    }

    @Test("The markup's bounds follow the note's, whatever the view covers")
    func markupBoundsFollowTheNote() {
        let harness = InkHarness()
        let note = CGSize(width: 816, height: 4224)

        harness.canvas.noteSize = note
        harness.canvas.cover(CGRect(x: 0, y: 1200, width: 816, height: 600))

        // PaperKit places content against the markup's bounds, not the view's.
        // The view covers only the screen; the ink spans the note.
        #expect(harness.canvas.markup.bounds == CGRect(origin: .zero, size: note))
        #expect(harness.canvas.frame == CGRect(x: 0, y: 1200, width: 816, height: 600))
        #expect(harness.canvas.controller.contentVisibleFrame == harness.canvas.frame)
    }

    @Test("A change on the canvas tells the hotbar to look at undo again")
    func changeRefreshesUndo() {
        let harness = InkHarness()
        var told = 0
        harness.canvas.onUndoDidChange = { told += 1 }

        harness.canvas.controller.delegate?.paperMarkupViewControllerDidChangeMarkup(harness.canvas.controller)

        // PaperKit registers a stroke on ink's stack before it calls the
        // delegate. Without this the arrow stayed dim after every stroke.
        #expect(told == 1)
    }

    @Test("The tool the hotbar picks reaches the canvas")
    func toolReachesTheCanvas() {
        let harness = InkHarness()

        harness.canvas.tool = InkToolState(kind: .highlighter, highlighter: InkingSettings(color: .blue)).pencilKitTool

        #expect((harness.canvas.tool as? PKInkingTool)?.inkType == .marker)
    }
}

#endif
