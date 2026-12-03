//
//  PaperSetup.swift
//  NoteCode
//
//  Paper behind a note's text and ink: dots, grid or lined, per note. Back
//  for the December 2026 redesign (docs/plans/ui-upgrade.md U3), built to
//  docs/design/paper-styles.md, which kept the design when the first version
//  was removed for 1.0 on 31 Oct.
//

import CoreGraphics
import Foundation

/// What is printed on a note's pages.
nonisolated enum PaperStyle: String, CaseIterable, Sendable {
    case blank, dots, grid, lined

    var title: String {
        switch self {
        case .blank: String(localized: "Blank")
        case .dots:  String(localized: "Dots")
        case .grid:  String(localized: "Grid")
        case .lined: String(localized: "Lined")
        }
    }

    var systemImage: String {
        switch self {
        case .blank: "doc"
        case .dots:  "circle.grid.3x3"
        case .grid:  "squareshape.split.3x3"
        case .lined: "line.3.horizontal"
        }
    }
}

/// How far apart the lines or dots are, in page points. 16 and 24 divide the
/// page body's 960 exactly, and so does 32.
nonisolated enum PaperSpacing: String, CaseIterable, Sendable {
    case fine, standard, wide

    static let `default` = PaperSpacing.standard

    var points: CGFloat {
        switch self {
        case .fine:     16
        case .standard: 24
        case .wide:     32
        }
    }

    var title: String {
        switch self {
        case .fine:     String(localized: "Fine")
        case .standard: String(localized: "Standard")
        case .wide:     String(localized: "Wide")
        }
    }
}

/// How strongly the pattern is printed.
nonisolated enum PaperStrength: String, CaseIterable, Sendable {
    case light, standard, strong

    static let `default` = PaperStrength.standard

    var title: String {
        switch self {
        case .light:    String(localized: "Light")
        case .standard: String(localized: "Standard")
        case .strong:   String(localized: "Strong")
        }
    }

    var index: Int {
        switch self {
        case .light: 0
        case .standard: 1
        case .strong: 2
        }
    }
}

/// A note's paper: the style, spacing and strength together, stored as one
/// string in `Page.paperStyle` ("grid", "dots/fine", "lined/standard/strong"),
/// with trailing defaults left out. `nil` is Blank. An unknown style reads as
/// Blank and an unknown spacing or strength as the default, so a later build's
/// value never breaks this one.
nonisolated struct PaperSetup: Equatable, Sendable {
    var style: PaperStyle = .blank
    var spacing: PaperSpacing = .default
    var strength: PaperStrength = .default

    static let blank = PaperSetup()

    init(style: PaperStyle = .blank, spacing: PaperSpacing = .default, strength: PaperStrength = .default) {
        self.style = style
        self.spacing = spacing
        self.strength = strength
    }

    init(stored: String?) {
        let parts = (stored ?? "").split(separator: "/").map(String.init)
        guard let first = parts.first, let style = PaperStyle(rawValue: first), style != .blank else {
            self = .blank
            return
        }
        self.style = style
        self.spacing = parts.count > 1 ? PaperSpacing(rawValue: parts[1]) ?? .default : .default
        self.strength = parts.count > 2 ? PaperStrength(rawValue: parts[2]) ?? .default : .default
    }

    /// What goes in `Page.paperStyle`: `nil` for Blank, whatever spacing was
    /// chosen, and the shortest string that reads back the same.
    var stored: String? {
        guard style != .blank else { return nil }
        var parts = [style.rawValue, spacing.rawValue, strength.rawValue]
        if strength == .default {
            parts.removeLast()
            if spacing == .default { parts.removeLast() }
        }
        return parts.joined(separator: "/")
    }

    // MARK: Drawing

    /// The pattern's opacity over the page: slate in light, white in dark.
    /// Dots are 2pt and look fainter than a 1pt line, so they get more.
    func alpha(isDark: Bool) -> CGFloat {
        let lines: [CGFloat] = isDark ? [0.08, 0.12, 0.20] : [0.12, 0.18, 0.28]
        let dots: [CGFloat] = isDark ? [0.22, 0.32, 0.48] : [0.30, 0.42, 0.60]
        return (style == .dots ? dots : lines)[strength.index]
    }

    /// The pattern's colour before its alpha: slate #64748B in light, white
    /// in dark.
    static func baseRGB(isDark: Bool) -> (red: CGFloat, green: CGFloat, blue: CGFloat) {
        isDark ? (1, 1, 1) : (0x64 / 255.0, 0x74 / 255.0, 0x8B / 255.0)
    }

    /// The stroke: 1pt for rules, 2pt for dots (round dashes of no length).
    var lineWidth: CGFloat { style == .dots ? 2 : 1 }

    /// The pattern for one page body `size` big, from the body's top left. A
    /// line on the body's edge is left out, so the first is one spacing in.
    /// Dots are rows to be stroked with round caps and the dash `[0, spacing]`.
    func path(in size: CGSize) -> CGPath {
        let path = CGMutablePath()
        let step = spacing.points
        guard style != .blank, step > 0, size.width > 0, size.height > 0 else { return path }
        let rows = Self.positions(upTo: size.height, step: step)
        switch style {
        case .blank:
            break
        case .lined, .grid:
            for y in rows {
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
            }
            if style == .grid {
                for x in Self.positions(upTo: size.width, step: step) {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                }
            }
        case .dots:
            // From the first column to just past the last, so the dash
            // pattern puts a dot on every column and none on the edge.
            let columns = Self.positions(upTo: size.width, step: step)
            guard let first = columns.first, let last = columns.last else { break }
            for y in rows {
                path.move(to: CGPoint(x: first, y: y))
                path.addLine(to: CGPoint(x: last + step / 2, y: y))
            }
        }
        return path
    }

    /// The dash a dots row is stroked with; none for rules.
    var dashPattern: [CGFloat]? {
        style == .dots ? [0, spacing.points] : nil
    }

    /// step, 2·step, … short of `length`.
    static func positions(upTo length: CGFloat, step: CGFloat) -> [CGFloat] {
        guard step > 0 else { return [] }
        var result: [CGFloat] = []
        var value = step
        while value < length - 0.5 {
            result.append(value)
            value += step
        }
        return result
    }
}
