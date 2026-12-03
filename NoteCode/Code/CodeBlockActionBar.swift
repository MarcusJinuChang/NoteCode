//
//  CodeBlockActionBar.swift
//  NoteCode
//
//  The run and copy buttons that sit in a code block's top-right corner.
//

#if canImport(UIKit)

import UIKit

/// Two buttons in a code block's header, at its right end.
///
/// The header is the opening fence's line, which is nearly always short — a
/// fence and a language tag — so its right-hand end is free, and the buttons
/// cost the code itself no room at all. Since step 10 the header is taller
/// than a line of code (`CodeBlockRoom.headerHeight`), so they sit inside it
/// rather than overhanging the lines above and below.
final class CodeBlockActionBar: UIView {

    var onRun: (() -> Void)?
    var onCopy: (() -> Void)?

    /// How long the copy button shows its checkmark before going back.
    static let copiedShown: TimeInterval = 1.2

    /// Side of one square button.
    static let buttonSide: CGFloat = 32

    static let spacing: CGFloat = 4

    /// Gap between the copy button and the right edge of the panel.
    static let margin: CGFloat = 8

    /// How wide the Run pill is: the play glyph and "Run" (3 Dec 2026,
    /// docs/plans/ui-upgrade.md U2; it was a square glyph like copy's).
    static let runWidth: CGFloat = 64

    /// How tall the Run pill is, inside the bar's height.
    static let runHeight: CGFloat = 26

    static var size: CGSize {
        CGSize(width: runWidth + spacing + buttonSide, height: buttonSide)
    }

    /// Size when the run button is hidden — an untagged fence has nowhere to
    /// run to, so the block gets copy alone rather than a button that can't work.
    static var copyOnlySize: CGSize {
        CGSize(width: buttonSide, height: buttonSide)
    }

    /// The block's main action, so it is the accent's filled pill rather
    /// than one glyph among two.
    private let runButton = RunPill()

    private let copyButton = CodeBlockActionBar.makeButton(
        systemName: "doc.on.doc",
        tint: .secondaryLabel,
        label: "Copy code block",
        identifier: "codeBlockCopy"
    )

    /// Restores the copy button's icon after the tick shown on a successful copy.
    private var resetCopyIcon: DispatchWorkItem?

    override init(frame: CGRect) {
        super.init(frame: frame)

        addSubview(runButton)
        addSubview(copyButton)

        runButton.addTarget(self, action: #selector(runTapped), for: .touchUpInside)
        copyButton.addTarget(self, action: #selector(copyTapped), for: .touchUpInside)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Copy is square at the right end; Run is the pill to its left, centred
    /// on the bar's height.
    override func layoutSubviews() {
        super.layoutSubviews()
        copyButton.frame = CGRect(x: bounds.maxX - Self.buttonSide, y: bounds.minY, width: Self.buttonSide, height: bounds.height)
        runButton.frame = CGRect(
            x: copyButton.frame.minX - Self.spacing - Self.runWidth,
            y: bounds.midY - Self.runHeight / 2,
            width: Self.runWidth,
            height: Self.runHeight
        )
    }

    /// - Parameters:
    ///   - showsRun: false for a block whose fence carries no language the app
    ///     knows, or one it can't run (SQL), since `CodeDestination` has
    ///     nowhere to send it.
    ///   - isOutput: the block is a console, which has its own
    ///     copy-button colour (the same as a code block's).
    func configure(showsRun: Bool, isOutput: Bool = false) {
        runButton.isHidden = !showsRun
        let tint: UIColor = isOutput ? CodeOutputPanel.controlColor : .secondaryLabel
        if copyTint != tint {
            copyTint = tint
            copyButton.tintColor = tint
        }
    }

    /// The copy button's resting colour, which the tick returns to.
    private var copyTint: UIColor = .secondaryLabel

    /// Confirms a copy on the button itself.
    ///
    /// Worth the few lines: copying puts nothing on screen, and without this
    /// the only way to find out whether the tap registered is to go and paste
    /// somewhere.
    func acknowledgeCopy() {
        resetCopyIcon?.cancel()
        copyButton.setImage(Self.icon("checkmark"), for: .normal)
        copyButton.tintColor = .systemGreen

        let reset = DispatchWorkItem { [weak self] in
            self?.copyButton.setImage(Self.icon("doc.on.doc"), for: .normal)
            self?.copyButton.tintColor = self?.copyTint
        }
        resetCopyIcon = reset
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.copiedShown, execute: reset)
    }

    @objc private func runTapped() {
        Haptics.run()
        onRun?()
    }

    @objc private func copyTapped() { onCopy?() }

    // MARK: Building

    private static func icon(_ systemName: String) -> UIImage? {
        UIImage(
            systemName: systemName,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        )
    }

    private static func makeButton(systemName: String, tint: UIColor, label: String, identifier: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setImage(icon(systemName), for: .normal)
        button.tintColor = tint
        button.accessibilityLabel = label
        button.accessibilityIdentifier = identifier
        // The pointer lifts the button, instead of showing the text view's
        // I-beam over it.
        button.isPointerInteractionEnabled = true
        return button
    }

    // MARK: Geometry

    /// Where the bar sits, in the text view's content coordinates.
    ///
    /// Right-aligned against the panel rather than against the text, because
    /// the panel is what the student sees as the block's edge — the text on the
    /// fence line stops after the language tag. Vertically it centres on the
    /// header.
    ///
    /// - Parameters:
    ///   - panelRight: the panel's right edge. The panel spans the text
    ///     column and the room beside it, not the glyphs, so this comes from
    ///     the text container — see `CodeBlockRoom`.
    ///   - lineFrame: the block's header (`CodeBlockRoom.header`), already
    ///     moved into content coordinates.
    static func frame(size: CGSize, panelRight: CGFloat, lineFrame: CGRect) -> CGRect {
        CGRect(
            x: panelRight - margin - size.width,
            y: lineFrame.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
    }
}

/// Run as a filled pill in the accent: the play glyph and the word. Its label
/// is white, or black when the reader's accent is too pale to carry white
/// (`AccentPalette.labelOnFillIsBlack`, as `accentFill` does in SwiftUI).
final class RunPill: UIButton {

    override init(frame: CGRect) {
        super.init(frame: frame)
        var configuration = UIButton.Configuration.filled()
        configuration.cornerStyle = .capsule
        configuration.image = UIImage(
            systemName: "play.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .bold)
        )
        configuration.imagePadding = 4
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 12)
        configuration.attributedTitle = AttributedString(
            String(localized: "Run"),
            attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 13, weight: .semibold)])
        )
        self.configuration = configuration
        accessibilityLabel = String(localized: "Run code block")
        accessibilityIdentifier = "codeBlockRun"
        isPointerInteractionEnabled = true
        applyColours()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func tintColorDidChange() {
        super.tintColorDidChange()
        applyColours()
    }

    private func applyColours() {
        configuration?.baseBackgroundColor = tintColor
        configuration?.baseForegroundColor = Self.labelIsBlack(on: tintColor) ? .black : .white
    }

    /// Whether `fill` is too pale for white lettering.
    static func labelIsBlack(on fill: UIColor) -> Bool {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard fill.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return false }
        let hex = (Int(red * 255) << 16) | (Int(green * 255) << 8) | Int(blue * 255)
        return AccentPalette.labelOnFillIsBlack(hex)
    }
}

#endif
