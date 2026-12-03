//
//  DrawingCanvas.swift
//  NoteCode
//
//  The ink layer: PaperKit's canvas, in a view of NoteCode's own.
//

#if canImport(UIKit)

import PaperKit
import PencilKit
import UIKit

/// PaperKit's canvas, wrapped so the page can treat ink as one more subview.
///
/// **Why a wrapper.** PaperKit's canvas is a view *controller*, and
/// `PaperMarkupViewController` is declared `public`, not `open`, so nothing
/// outside PaperKit can subclass it. Undo is what needs overriding: the
/// controller's `undoManager` walks the responder chain, which here runs
/// through the text view, so ink would register on the text editor's stack —
/// measured on the simulator, 18 September. This view sits between the two and
/// vends a manager of its own, which `NoteEditor` can then route the hotbar's
/// arrows to.
///
/// **Why PaperKit.** Shapes, arrows, images and text boxes come with it, each
/// selectable and resizable, and its strokes are PencilKit's. See
/// docs/archive/phase-drawing-layer.md.
@MainActor
final class DrawingCanvas: UIView {

    let controller: PaperMarkupViewController

    /// Ink's own undo stack, kept off the text view's.
    private let inkUndoManager = UndoManager()

    override var undoManager: UndoManager? { inkUndoManager }

    /// The ink as it is shown, in the current mode's coordinates.
    ///
    /// The note's stored ink lives in `PageView.ink`, in print coordinates.
    var markup: PaperMarkup {
        get { controller.markup ?? PaperMarkup(bounds: CGRect(origin: .zero, size: noteSize)) }
        set {
            show { controller.markup = newValue }
            fitMarkupToNote()
        }
    }

    /// Whether the ink on the canvas is being put there by the app.
    private var isShowingInk = false

    /// Runs a change the app is making, rather than the reader.
    ///
    /// PaperKit calls its delegate **twice, synchronously** for one assignment
    /// to `markup` (measured 19 September). Left alone, showing stored ink
    /// would look exactly like someone drawing it by hand, and the page would
    /// convert what it had just shown straight back into storage.
    private func show(_ change: () -> Void) {
        let wasShowing = isShowingInk
        isShowingInk = true
        change()
        isShowingInk = wasShowing
    }

    /// What a stroke lays down. Set from the hotbar through `NoteEditor`.
    var tool: any PKTool {
        get { controller.drawingTool }
        set { controller.drawingTool = newValue }
    }

    /// Whether a finger draws, as the Pencil always does.
    ///
    /// On by default. The page has a hard toggle between typing and drawing,
    /// so a finger in ink mode is there to draw; someone who wants to scroll
    /// a page of notes leaves ink mode or locks the canvas to the Pencil.
    /// Off, a finger scrolls and selects instead, which is what you want with
    /// a Pencil in hand and a palm on the page.
    var allowsFingerDrawing = true {
        didSet {
            guard allowsFingerDrawing != oldValue else { return }
            applyTouchMode()
        }
    }

    /// Whether a touch at a point of the note, in note coordinates, is the
    /// canvas's. `nil` takes every touch.
    ///
    /// `PageView` leaves out the space seamless doesn't have
    /// (`PageLayout.takesInk`) — print layout's surround and top and bottom
    /// margins, the rest of compressed's strip — so a touch there goes past
    /// the canvas to the text view and scrolls the note. That decides only
    /// where a stroke may *start*: a touch belongs to the view it began on
    /// until it lifts, so a stroke can still be drawn on across that space.
    /// What it leaves there is hidden by `PageCoverView`, and left out of
    /// the stored pieces (`InkPages`).
    var takesTouch: ((CGPoint) -> Bool)?

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        guard super.point(inside: point, with: event) else { return false }
        guard let takesTouch, let superview else { return true }
        // The superview is the text view, whose content is the note.
        return takesTouch(convert(point, to: superview))
    }

    /// Puts `after` on the canvas as the reader's own change: told to the
    /// delegate (so `InkCapture` takes it in and it is saved) and undoable as
    /// one step.
    ///
    /// The Select tool's commands go through here (docs/design/object-system.md).
    /// Assigning a markup registers no undo of its own (pages.md), so the
    /// action restores the markup as it was, and registers its own inverse for
    /// redo. A markup is a value, so keeping both costs a copy-on-write.
    func replaceMarkup(with after: PaperMarkup, actionName: String) {
        let before = markup
        controller.markup = after
        registerReplacement(from: before, to: after, actionName: actionName)
        releaseTwoFingerDrags()
    }

    private func registerReplacement(from before: PaperMarkup, to after: PaperMarkup, actionName: String) {
        inkUndoManager.registerUndo(withTarget: self) { canvas in
            canvas.controller.markup = before
            canvas.registerReplacement(from: after, to: before, actionName: actionName)
        }
        if !inkUndoManager.isUndoing && !inkUndoManager.isRedoing {
            inkUndoManager.setActionName(actionName)
        }
        onUndoDidChange?()
    }

    /// Shows `preview` without telling anyone, for a drag in progress: the
    /// stored ink and its record of what was shown stay as they were, so
    /// the one change that follows is the net move.
    func showPreview(_ preview: PaperMarkup) {
        show { controller.markup = preview }
    }

    // MARK: A drag shown as a picture

    /// The selection drawn once, standing in for it while it is dragged or
    /// scaled (docs/design/object-system.md, O2). Moving a layer costs the
    /// same at 5,000 strokes as at 5; assigning a whole markup 30 times a
    /// second does not.
    ///
    /// A sibling of the canvas in the text view's content, whose coordinates
    /// are the note's, directly above it and below the page covers. It used
    /// to be the canvas's own subview, framed in note coordinates, but the
    /// canvas's points are the part of the note on screen times
    /// `renderScale` (`cover(_:)`): scrolled down or at any scale but 1 the
    /// picture was drawn away from the ink it stood for, shrunk, and the
    /// selection seemed to jump on touch-down (Marcus, 21 Nov).
    private var picture: UIImageView?

    /// Whether a snapshot is up, with the originals hidden behind it.
    var isShowingSnapshot: Bool { picture != nil }

    /// Where the snapshot is, in note coordinates. For tests.
    var snapshotFrame: CGRect? { picture?.frame }

    /// The selection drawn into a picture, ready to stand in for it. Drawn
    /// ahead of a drag (`InkSelection` draws one as soon as something is
    /// selected), so the drag can show it on the first touch rather than
    /// leave the ink standing still while it draws.
    struct Picture {
        let image: CGImage
        /// Where it goes, in note coordinates.
        let area: CGRect
        let scale: CGFloat
    }

    /// The scale a picture is drawn at now: the screen's, times the page's.
    var pictureScale: CGFloat { min(traitCollection.displayScale, 4) * max(renderScale, 1) }

    /// Draws `selected` into a picture over `area`, or `nil` when there's
    /// nothing there or it would be too large to keep.
    func drawPicture(of selected: PaperMarkup, over area: CGRect) async -> Picture? {
        let area = area.intersection(selected.bounds)
        let scale = pictureScale
        guard !area.isNull, area.width > 0, area.height > 0,
              area.width * area.height * scale * scale < 16_000_000,
              let image = await Self.render(selected, over: area, scale: scale)
        else { return nil }
        return Picture(image: image, area: area, scale: scale)
    }

    /// Puts `picture` over the canvas and swaps the canvas to `remaining`
    /// (the note without the selection), in one step. Returns whether it
    /// did; the caller keeps previewing the whole markup when not.
    @discardableResult
    func showPicture(_ picture: Picture, remaining: @autoclosure () -> PaperMarkup) -> Bool {
        guard self.picture == nil, let note = superview else { return false }
        let view = UIImageView(image: UIImage(cgImage: picture.image, scale: picture.scale, orientation: .up))
        view.frame = picture.area
        view.isUserInteractionEnabled = false
        // Over the canvas while PaperKit redraws it without the selection,
        // which can show the page empty for a moment.
        let still = holdStill()
        note.insertSubview(view, aboveSubview: still ?? self)
        self.picture = view
        showPreview(remaining())
        return true
    }

    /// Draws `selected` into a picture over `area` and puts it over the
    /// canvas, and swaps the canvas to `remaining` (the note without the
    /// selection), in one step. Returns whether it did; the caller keeps
    /// previewing the whole markup when not.
    ///
    /// Drawing takes a moment, and the drag may be over by the time it's
    /// done. `isCurrent` is asked before anything changes, and when it says
    /// no nothing does: swapping to `remaining` after the drag had ended
    /// hid the selection for good.
    func showSnapshot(
        of selected: PaperMarkup, over area: CGRect, isCurrent: () -> Bool,
        remaining: @autoclosure () -> PaperMarkup
    ) async -> Bool {
        guard picture == nil, let drawn = await drawPicture(of: selected, over: area) else { return false }
        guard isCurrent() else { return false }
        return showPicture(drawn, remaining: remaining())
    }

    /// Moves the picture as `transform` (in note coordinates) would move the
    /// ink it shows.
    func transformSnapshot(_ transform: CGAffineTransform) {
        guard let view = picture else { return }
        let c = view.center
        // A layer transforms about its centre: T(p) = centre + M(p - centre).
        view.transform = CGAffineTransform(translationX: c.x, y: c.y)
            .concatenating(transform)
            .concatenating(CGAffineTransform(translationX: -c.x, y: -c.y))
    }

    /// Ends the snapshot but leaves the picture where it is for a moment,
    /// over a still of the canvas, while the canvas is given the markup the
    /// drag ended with and PaperKit redraws it: taken down at once, the
    /// moved ink blinked out and the page flashed on release.
    func releaseSnapshot() {
        guard let view = picture else { return }
        picture = nil
        holdStill()
        Self.retire(view)
    }

    /// How long a still stays over the canvas after its markup is
    /// replaced. PaperKit says nothing when it has finished drawing (its
    /// delegate has no such call), so this is a time, as
    /// `PageInkPipeline.redrawTimes` are. **Unverified on device.**
    static let redrawHold: TimeInterval = 0.25

    /// Puts a still of the canvas as it is on screen over it, taken down
    /// after `redrawHold`, so replacing the whole markup doesn't show
    /// PaperKit's tiles being redrawn. Returns it, for what goes above.
    @discardableResult
    func holdStill() -> UIView? {
        guard window != nil, let note = superview,
              let still = snapshotView(afterScreenUpdates: false)
        else { return nil }
        still.isUserInteractionEnabled = false
        // The still is the canvas's own points; placed as the canvas is.
        still.bounds = CGRect(origin: .zero, size: bounds.size)
        still.center = center
        still.transform = transform
        note.insertSubview(still, aboveSubview: self)
        Self.retire(still)
        return still
    }

    private static func retire(_ view: UIView) {
        UIView.animate(
            withDuration: 0.1, delay: redrawHold, options: [.beginFromCurrentState],
            animations: { view.alpha = 0 },
            completion: { _ in view.removeFromSuperview() })
    }

    private static func render(_ markup: PaperMarkup, over area: CGRect, scale: CGFloat) async -> CGImage? {
        let width = Int((area.width * scale).rounded(.up))
        let height = Int((area.height * scale).rounded(.up))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        // UIKit's way up, as NotePDF.bitmap has it.
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: -area.minX, y: -area.minY)
        await markup.draw(in: context, frame: markup.bounds)
        return context.makeImage()
    }

    /// Whether PaperKit may keep a selection of its own. Never, except for
    /// the one shape or image the reader chose to Edit
    /// (`beginPaperKitEdit`); a selection it makes otherwise is let go of.
    private(set) var allowsPaperKitSelection = false

    /// Takes PaperKit's views out of the touch path, for as long as the Select
    /// tool owns the page: PaperKit then can't select, highlight or drag
    /// anything, whatever its tool. The canvas's own view stays as it is.
    var suspendsPaperKitInput = false {
        didSet {
            guard suspendsPaperKitInput != oldValue, !allowsPaperKitSelection else { return }
            controller.view.isUserInteractionEnabled = !suspendsPaperKitInput
        }
    }

    /// Hands one shape or image to PaperKit's own selection, with its
    /// handles, for what the Select tool doesn't do: rotating, a text box's
    /// text, a line's ends. The lasso is PaperKit's tool until it ends.
    func beginPaperKitEdit(_ id: MarkupOrderedSet.ElementID) {
        allowsPaperKitSelection = true
        controller.view.isUserInteractionEnabled = true
        controller.drawingTool = PKLassoTool()
        controller.selection = [id]
    }

    func endPaperKitEdit() {
        guard allowsPaperKitSelection else { return }
        allowsPaperKitSelection = false
        controller.selection = []
        controller.view.isUserInteractionEnabled = !suspendsPaperKitInput
        // PaperKit switches its scroll view's pan back on after a drag of
        // its own selection.
        releaseTwoFingerDrags()
    }

    /// Lets go of whatever PaperKit has selected.
    ///
    /// The selection belongs to the controller, not to the tool, so changing
    /// tool leaves it up (`NoteEditor.inkTool`). Does nothing when nothing is
    /// selected: assigning the property reaches the delegate.
    func clearPaperKitSelection() {
        guard !controller.selection.isEmpty else { return }
        controller.selection = []
    }

    /// Called when ink's undo stack gains or loses something the hotbar's
    /// arrows should reflect.
    var onUndoDidChange: (() -> Void)?

    /// Called after the reader changes what's on the canvas: a stroke drawn,
    /// erased, or moved. Ink the app puts there itself changes nothing the
    /// page doesn't already know, so `PageView` measures against what it last
    /// showed rather than trusting this to mean "the reader did something".
    var onMarkupChanged: (() -> Void)?

    /// True from the moment the reader puts the pen or a finger down to draw
    /// until PaperKit reports the change it made, so the app can keep from
    /// replacing the markup mid-stroke (`PageInkPipeline.redrawCutPieces`).
    /// A touch that changes nothing may leave it set until the next change;
    /// what waits on it waits only so long.
    private(set) var isDrawing = false

    init(pageSize: CGSize) {
        let frame = CGRect(origin: .zero, size: pageSize)
        controller = PaperMarkupViewController(
            markup: PaperMarkup(bounds: frame),
            supportedFeatureSet: .latest
        )
        super.init(frame: frame)
        noteSize = pageSize

        // Transparent all the way down, or the canvas paints over every word
        // underneath. The controller's own background is opaque by default,
        // and its `contentView` is what it draws the page onto.
        backgroundColor = .clear
        isOpaque = false
        controller.view.backgroundColor = .clear
        controller.view.isOpaque = false
        controller.contentView = {
            let view = UIView()
            view.backgroundColor = .clear
            view.isOpaque = false
            return view
        }()

        // A drawing surface, not a second scroll view competing for the pan:
        // the text view scrolls both layers, and `PageView` handles zoom as a
        // transform.
        controller.scrollConfiguration.isScrollEnabled = false
        controller.zoomRange = 1...1

        applyTouchMode()
        controller.delegate = self

        controller.view.frame = bounds
        controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(controller.view)

        // Text owns input until the toggle hands it over.
        isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: Undo

    /// Forgets what ink undo was holding.
    ///
    /// Called when the page replaces what's on the canvas. Each action on that
    /// stack restores a stroke to where it sat in the mode it was drawn in, so
    /// after a switch to print layout, undoing a stroke drawn in seamless
    /// would drop it a page short of its words. The stored ink in
    /// `PageView.ink` is what survives a mode change; the stack isn't.
    func forgetUndo() {
        guard inkUndoManager.canUndo || inkUndoManager.canRedo else { return }
        inkUndoManager.removeAllActions()
        onUndoDidChange?()
    }

    // MARK: Input

    /// Who may draw.
    ///
    /// PaperKit's drawing recognisers take the Pencil on their own. What this
    /// settles is the finger. Left automatic, PaperKit decides: a finger draws
    /// only while a `PKToolPicker` is up and the system's "Draw with Finger"
    /// setting allows it. The hotbar replaced the picker, so that rule would
    /// mean a finger never draws, whatever the app wants.
    ///
    /// Turning the automatic rule off and asking for `.drawing` isn't enough
    /// on its own, though an earlier note here said it was. Measured in the
    /// app on 23 September: PencilKit's canvas inside PaperKit kept its
    /// drawing policy at `.default`, its drawing recognisers accepted only the
    /// Pencil, and a finger landed on the selection view above them. Setting
    /// before or after the view loaded, and toggling, changed none of that.
    /// Setting that canvas's own `drawingPolicy` — the property `PKCanvasView`
    /// makes public — opens the recognisers to a finger and moves the hit
    /// test onto them, and a finger draws.
    private func applyTouchMode() {
        controller.directTouchAutomaticallyDraws = false
        controller.directTouchMode = allowsFingerDrawing ? .drawing : .selection
        releaseTwoFingerDrags()

        let policy: PKCanvasViewDrawingPolicy = allowsFingerDrawing ? .anyInput : .pencilOnly
        guard let pencilKitCanvas = Self.pencilKitCanvas(in: controller.view),
              pencilKitCanvas.responds(to: NSSelectorFromString("setDrawingPolicy:"))
        else {
            // PencilKit's insides moved. The Pencil still draws; a finger
            // doesn't, which is where this started.
            return
        }
        pencilKitCanvas.setValue(policy.rawValue, forKey: "drawingPolicy")
    }

    /// Leaves two-finger drags to the text view, which scrolls the note.
    ///
    /// PaperKit's canvas sits on a scroll view of its own, with scrolling off
    /// (`scrollConfiguration`). Its pan wants two fingers, and once a lasso
    /// selection had been dragged, PaperKit switched it on and left it on: it
    /// took every two-finger drag on the canvas with nowhere to scroll it, so
    /// in ink mode, with a finger drawing, nothing scrolled the note. Allowed
    /// no touches at all, it stays out of the way whether PaperKit has it on
    /// or not, and two fingers scroll the note and draw nothing (simulator,
    /// 25 September; switching it off lasted only until the next drag).
    ///
    /// Found by walking the view tree, since PaperKit doesn't expose the
    /// scroll view; `UIScrollView` and its pan are public API.
    ///
    /// Its pinch too, and its indicators (Marcus, 3 Dec: a scroll bar
    /// showed inside the page, and a drag begun on the page sometimes
    /// stopped). Zoom is pinned (`renderScale`), so the pinch has nothing
    /// to zoom, but it still claimed two fingers that landed on the page
    /// and the note's own pan, on `PageView`, lost them: the scroll stopped
    /// dead. Nothing of PaperKit's scrolls, bounces or shows a bar; the note
    /// has one scroller, the text view's pan, and one indicator, at the
    /// window's edge (`PageScrollIndicator`). PaperKit builds these views
    /// lazily and turns things back on, so this runs again on every layout
    /// of the canvas and after anything that hands PaperKit a markup.
    private func releaseTwoFingerDrags() {
        for scrollView in Self.scrollViews(in: controller.view) {
            Self.quiet(scrollView)
        }
    }

    private static func quiet(_ scrollView: UIScrollView) {
        if scrollView.panGestureRecognizer.allowedTouchTypes != [] {
            scrollView.panGestureRecognizer.allowedTouchTypes = []
        }
        if let pinch = scrollView.pinchGestureRecognizer, pinch.isEnabled {
            pinch.isEnabled = false
        }
        if scrollView.showsVerticalScrollIndicator { scrollView.showsVerticalScrollIndicator = false }
        if scrollView.showsHorizontalScrollIndicator { scrollView.showsHorizontalScrollIndicator = false }
        if scrollView.bounces { scrollView.bounces = false }
        if scrollView.bouncesZoom { scrollView.bouncesZoom = false }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        releaseTwoFingerDrags()
    }

    private static func scrollViews(in view: UIView) -> [UIScrollView] {
        let own = (view as? UIScrollView).map { [$0] } ?? []
        return own + view.subviews.flatMap(scrollViews(in:))
    }

    /// PaperKit's own scroll views' pans. For tests.
    var paperKitPans: [UIPanGestureRecognizer] {
        Self.scrollViews(in: controller.view).map(\.panGestureRecognizer)
    }

    /// PaperKit's own scroll views. For tests.
    var paperKitScrollViews: [UIScrollView] {
        Self.scrollViews(in: controller.view)
    }

    /// PencilKit's canvas view inside PaperKit's, found by class name.
    ///
    /// Not public API, so looked up rather than assumed, and the setter is
    /// checked before it's used.
    private static func pencilKitCanvas(in view: UIView) -> UIView? {
        if NSStringFromClass(type(of: view)) == "PKTiledView" { return view }
        for subview in view.subviews {
            if let found = pencilKitCanvas(in: subview) { return found }
        }
        return nil
    }

    /// PencilKit's drawing policy, as the canvas has it now. For tests.
    var pencilKitDrawingPolicy: PKCanvasViewDrawingPolicy? {
        guard let pencilKitCanvas = Self.pencilKitCanvas(in: controller.view),
              let raw = pencilKitCanvas.value(forKey: "drawingPolicy") as? UInt
        else { return nil }
        return PKCanvasViewDrawingPolicy(rawValue: raw)
    }

    // MARK: What's on screen

    /// The whole note, which the markup spans.
    ///
    /// The canvas view itself only ever covers what's on screen — see
    /// `show(_:)` — but ink is kept in note coordinates, top to bottom.
    var noteSize: CGSize = .zero {
        didSet {
            guard noteSize != oldValue else { return }
            fitMarkupToNote()
        }
    }

    /// The zoom PaperKit draws ink at, which `PageView` sets to the scale
    /// the page is shown at, up to the same cap as text.
    ///
    /// The canvas sits inside the text view, whose transform scales the page
    /// to fit. PaperKit draws finished ink into tiles at the screen's density,
    /// so under a 1.25x page every tile was stretched a quarter and ink was
    /// visibly softer than in Notes (on the iPad, 25 September; the tiles'
    /// scale read 2.0 on a 2x screen). Zooming PaperKit itself, and shrinking
    /// the canvas by the same factor so the two cancel, has it draw the tiles
    /// at the density they're shown at. Where the canvas sits on the note
    /// doesn't change — see `cover(_:)` and `fitMarkupToNote()`.
    var renderScale: CGFloat = 1 {
        didSet {
            guard renderScale != oldValue, renderScale > 0 else { return }
            controller.zoomRange = renderScale...renderScale
            controller.scrollConfiguration.zoomScale = renderScale
            fitMarkupToNote()
            cover(covered)
        }
    }

    /// The part of the note the canvas was last told to cover.
    private var covered: CGRect = .zero

    /// The part of the note on screen, in note coordinates.
    var coveredPart: CGRect { covered }

    /// Runs one of PaperKit's inserts so what it adds lands around `centre`.
    ///
    /// PaperKit puts new content at the middle of the visible frame it has
    /// (probed in `InkInsertTests`, which is also where it says that the
    /// insert tells the delegate once, registers one undo and selects what it
    /// added). The page may want it somewhere else — in a page's body
    /// rather than in a margin print layout hides — so the frame is moved
    /// for the length of the insert and put back. Nothing else reads it in
    /// between; the page sets it on its next layout pass in any case.
    func inserting(around centre: CGPoint, _ insert: () -> Void) {
        let real = controller.contentVisibleFrame
        controller.contentVisibleFrame = real.offsetBy(dx: centre.x - real.midX, dy: centre.y - real.midY)
        insert()
        controller.contentVisibleFrame = real
    }

    /// Covers `visible`, part of the note, and draws the ink that falls there.
    ///
    /// The canvas used to be as tall as the note. PencilKit sizes the buffer a
    /// stroke is drawn into from its canvas's bounds, and past 16,384 pixels
    /// Metal refuses the texture: the first stroke on a nine-page note, 9,237
    /// points tall at 2x, crashed the app (simulator, 23 September) — a little
    /// under eight pages in seamless, and on the iPad the Pencil as much as a
    /// finger. Sized to the screen, the buffer is the screen's size however
    /// long the note is.
    ///
    /// The view stays a subview of the text view's content, so it scrolls with
    /// the text. It's moved to where the text view is scrolled to on each
    /// layout pass, and PaperKit is told which part of the note it's over.
    /// Both happen in the text view's layout, before anything is drawn, so
    /// the ink never lags the words.
    ///
    /// Its own points are `renderScale` times the note's: a transform of the
    /// inverse brings it back to `visible` in the text view's coordinates,
    /// and PaperKit, zoomed by `renderScale`, draws that much of the note
    /// across it.
    ///
    /// - Parameter visible: in note coordinates, within `noteSize`.
    func cover(_ visible: CGRect) {
        covered = visible
        let size = CGSize(width: visible.width * renderScale, height: visible.height * renderScale)
        let resized = bounds.size != size
        if resized {
            bounds.size = size
        }
        let shrink = CGAffineTransform(scaleX: 1 / renderScale, y: 1 / renderScale)
        if transform != shrink {
            transform = shrink
        }
        let middle = CGPoint(x: visible.midX, y: visible.midY)
        if center != middle {
            center = middle
        }
        // PaperKit centres the frame it's given in its viewport as it
        // stands. Until layout reaches its scroll view, that's the old
        // size: a canvas cut from 1,056 to 600 points showed 1,200 at
        // 972 (unit test, 23 September), ink half the difference off.
        if resized {
            layoutIfNeeded()
        }
        if controller.contentVisibleFrame != visible {
            controller.contentVisibleFrame = visible
        }
    }

    /// Keeps the markup's bounds on the note's, times `renderScale`.
    ///
    /// PaperKit positions content against the markup's bounds, not the view's.
    /// Resizing the view alone shifted what was drawn until the markup was
    /// assigned again (simulator, 18 September), and the note gains or loses
    /// a page as it's written.
    ///
    /// Zoomed, PaperKit sizes its content as the markup's bounds *divided* by
    /// the zoom, in the markup's own coordinates. Given the note's size at
    /// 1.25x, it took the note to be 816 points wide where it drew 1,020,
    /// centred it, and every element landed 81.6 points right of its words
    /// (unit test, 25 September). Bounds of the note's size times the zoom
    /// put a shape at exactly its note coordinates at 1x, 1.25x and 3x. Only
    /// the canvas's copy has these bounds; stored ink keeps the note's.
    private func fitMarkupToNote() {
        let bounds = CGRect(
            origin: .zero,
            size: CGSize(width: noteSize.width * renderScale, height: noteSize.height * renderScale)
        )
        guard noteSize.width > 0, noteSize.height > 0,
              var markup = controller.markup, markup.bounds != bounds
        else { return }
        markup.bounds = bounds
        show { controller.markup = markup }
    }

    // MARK: Lifecycle

    /// Adopts the controller into whichever view controller is hosting the
    /// page, once there is one.
    ///
    /// PaperKit's canvas is a view controller and wants a parent for trait and
    /// appearance callbacks. The page is built inside a `UIViewRepresentable`,
    /// which has no controller to offer, so the nearest one up the responder
    /// chain — SwiftUI's own hosting controller — adopts it. The canvas works
    /// uncontained too; this is about lifecycle, not about drawing.
    override func didMoveToWindow() {
        super.didMoveToWindow()

        guard window != nil else { return }
        // PencilKit's canvas can be rebuilt as the controller settles in, and
        // the drawing policy lives on it.
        applyTouchMode()
        #if DEBUG
        SelectionProbe.attach(to: self)
        #endif

        guard controller.parent == nil, let parent = nearestViewController() else { return }
        parent.addChild(controller)
        controller.didMove(toParent: parent)
    }

    private func nearestViewController() -> UIViewController? {
        var responder: UIResponder? = next
        while let current = responder {
            if let controller = current as? UIViewController { return controller }
            responder = current.next
        }
        return nil
    }
}

// MARK: - Changes

extension DrawingCanvas: PaperMarkupViewController.Delegate {

    func paperMarkupViewControllerDidChangeMarkup(_ paperMarkupViewController: PaperMarkupViewController) {
        isDrawing = false
        guard !isShowingInk else { return }
        onMarkupChanged?()
        // PaperKit has registered the change on ink's stack by now (measured
        // 23 September), and nothing else tells the hotbar: its undo arrow
        // stayed dim after a stroke.
        onUndoDidChange?()
    }

    func paperMarkupViewControllerDidChangeSelection(_ paperMarkupViewController: PaperMarkupViewController) {
        #if DEBUG
        probeDelegate("PaperKit selection changed")
        #endif
        // The app's selection is the Select tool's. Whatever PaperKit selects
        // on its own (a tap on a cluster of strokes) is let go of at once.
        guard !allowsPaperKitSelection, !paperMarkupViewController.selection.isEmpty else { return }
        paperMarkupViewController.selection = []
    }

    func paperMarkupViewControllerDidBeginDrawing(_ paperMarkupViewController: PaperMarkupViewController) {
        isDrawing = true
        #if DEBUG
        probeDelegate("PaperKit began drawing")
        #endif
    }
}

#endif
