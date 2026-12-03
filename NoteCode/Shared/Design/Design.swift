//
//  Design.swift
//  NoteCode
//
//  The design tokens of the December 2026 redesign ("lab notebook": paper on
//  a desk, code and ink on the same page). Every screen draws its desk, cards,
//  springs and metadata type from here, so the redesign can't drift screen by
//  screen. The plan is docs/plans/ui-upgrade.md.
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The redesign's shared values.
enum Design {

    // MARK: Colour

    /// The desk: what shows around the paper on Home, behind the note list and
    /// beside a note's page. A warm grey rather than the system's blue-grey
    /// (#F2F2F7), so white paper reads as paper lying on something. Dark is a
    /// warm near-black, a step above the black page, as the system grey was.
    static let deskLight = 0xECE8E1
    static let deskDark = 0x1C1B19

    /// A card on the desk: Home's Continue card, the empty Home's panel.
    static let cardLight = 0xFCFBF8
    static let cardDark = 0x2A2926

    /// The dots printed on the desk, an engineering pad's grid.
    static let deskDotLight = 0xD5CFC4
    static let deskDotDark = 0x34322E

#if canImport(UIKit)
    static let deskUIColor = dynamic(light: deskLight, dark: deskDark)
    static let cardUIColor = dynamic(light: cardLight, dark: cardDark)
    static let deskDotUIColor = dynamic(light: deskDotLight, dark: deskDotDark)

    /// A colour that is `light` or `dark` with the appearance. Increase
    /// Contrast leaves the desk alone: the page's own edge carries the contrast.
    static func dynamic(light: Int, dark: Int) -> UIColor {
        UIColor { traits in
            AccentPalette.uiColor(traits.userInterfaceStyle == .dark ? dark : light)
        }
    }

    static var desk: Color { Color(uiColor: deskUIColor) }
    static var card: Color { Color(uiColor: cardUIColor) }
    static var deskDot: Color { Color(uiColor: deskDotUIColor) }
#else
    static var desk: Color { Color(hex: deskLight) }
    static var card: Color { Color(hex: cardLight) }
    static var deskDot: Color { Color(hex: deskDotLight) }
#endif

    // MARK: Type

    /// The metadata voice: page numbers, dates, counts and language names, set
    /// in SF Mono so they read as the app's own annotations rather than prose.
    static func meta(_ style: Font.TextStyle = .caption) -> Font {
        .system(style, design: .monospaced)
    }

    // MARK: Motion

    /// Things that answer a touch: a card pressed, a tool picked.
    static let snappy = Animation.spring(response: 0.28, dampingFraction: 0.82)

    /// Things that arrive: a sheet onto the desk, a result unrolling.
    static let gentle = Animation.spring(response: 0.5, dampingFraction: 0.86)

    /// `animation`, or none when the reader asked for less motion.
    static func motion(_ animation: Animation, reduce: Bool) -> Animation? {
        reduce ? nil : animation
    }

    // MARK: Paper

    /// A page lying on the desk: a tight contact shadow and a soft ambient
    /// one. Dark mode keeps only a little of either, since black swallows them.
    struct PaperShadow: ViewModifier {
        var lift: CGFloat = 1
        @Environment(\.colorScheme) private var colorScheme

        func body(content: Content) -> some View {
            let dark = colorScheme == .dark
            content
                .shadow(color: .black.opacity(dark ? 0.35 : 0.10), radius: 1 * lift, y: 0.5 * lift)
                .shadow(color: .black.opacity(dark ? 0.30 : 0.14), radius: 10 * lift, y: 6 * lift)
        }
    }
}

extension View {
    /// Lifts the view off the desk the way a sheet of paper lies on it.
    func paperShadow(lift: CGFloat = 1) -> some View {
        modifier(Design.PaperShadow(lift: lift))
    }
}

/// A card that sinks a little under the finger and springs back, so a tap on
/// Home feels like pressing on paper rather than a flat highlight.
struct PressableCardStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .brightness(configuration.isPressed ? -0.02 : 0)
            .animation(Design.motion(Design.snappy, reduce: reduceMotion), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressableCardStyle {
    static var pressableCard: PressableCardStyle { PressableCardStyle() }
}

/// The desk with its dot grid: Home's, the note list's and the title
/// screen's backdrop. 24pt apart, 1.1pt in radius.
struct DeskBackground: View {
    var spacing: CGFloat = 24

    var body: some View {
        Canvas { context, size in
            let radius: CGFloat = 1.1
            let color = Design.deskDot
            var y = spacing / 2
            while y < size.height {
                var x = spacing / 2
                while x < size.width {
                    context.fill(
                        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                        with: .color(color)
                    )
                    x += spacing
                }
                y += spacing
            }
        }
        .background(Design.desk)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
