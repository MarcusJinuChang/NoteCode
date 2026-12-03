//
//  HomeDesk.swift
//  NoteCode
//
//  The pieces of Home drawn as things on a desk (the December 2026 redesign,
//  docs/plans/ui-upgrade.md, phase 1): folders as notebook covers, and a
//  note's first page with the sheets after it peeking out behind.
//

import Foundation
import SwiftUI

// MARK: - Covers

nonisolated extension FolderColor {
    /// The colour of the folder's notebook cover on Home. The swatch itself
    /// where white lettering reads on it at 4.5:1, a deeper shade of it where
    /// it doesn't (orange, green); yellow keeps its swatch and takes dark
    /// lettering instead (`coverLabelIsDark`). `HomeDeskTests` checks every one.
    var cover: Int {
        switch self {
        case .orange: 0xB85900
        case .green:  0x1E7F3E
        default:      base
        }
    }

    /// Whether the cover's name and count are dark rather than white: true
    /// where white would be under 4.5:1 on `cover`.
    var coverLabelIsDark: Bool {
        FolderColor.contrast(0xFFFFFF, cover) < 4.5
    }

    /// The lettering on the cover.
    var coverLabel: Int { coverLabelIsDark ? 0x1F1A0E : 0xFFFFFF }

    /// WCAG relative luminance of a 24-bit sRGB value.
    static func luminance(_ hex: Int) -> Double {
        let channels = [(hex >> 16) & 0xFF, (hex >> 8) & 0xFF, hex & 0xFF].map { byte -> Double in
            let c = Double(byte) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
    }

    /// The WCAG contrast ratio between two colours.
    static func contrast(_ a: Int, _ b: Int) -> Double {
        let (hi, lo) = (max(luminance(a), luminance(b)), min(luminance(a), luminance(b)))
        return (hi + 0.05) / (lo + 0.05)
    }
}

/// A folder as a notebook lying on the desk: a coloured cover with a darker
/// spine down its left edge, the folder's symbol pressed faintly into the
/// corner, and its name and note count at the foot (Noteshelf's covers, with
/// none of the leather).
struct NotebookCover: View {
    let color: FolderColor
    let symbol: String
    let name: String
    let noteCount: Int

    /// The cover is a book: square at the spine, rounded at the fore-edge.
    static let shape = UnevenRoundedRectangle(
        topLeadingRadius: 4, bottomLeadingRadius: 4,
        bottomTrailingRadius: 12, topTrailingRadius: 12,
        style: .continuous
    )

    /// How wide the spine's shading is.
    static let spine: CGFloat = 12

    var body: some View {
        let label = Color(hex: color.coverLabel)
        let cover = Color(hex: color.cover)
        ZStack(alignment: .bottomLeading) {
            // The cover, lit from the top left.
            Self.shape
                .fill(cover)
                .overlay {
                    Self.shape.fill(
                        LinearGradient(
                            colors: [.white.opacity(0.18), .clear, .black.opacity(0.10)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        )
                    )
                }
                // The spine: a shadowed strip, and the crease where the cover bends.
                .overlay(alignment: .leading) {
                    ZStack(alignment: .trailing) {
                        LinearGradient(
                            colors: [.black.opacity(0.28), .black.opacity(0.08)],
                            startPoint: .leading, endPoint: .trailing
                        )
                        Rectangle()
                            .fill(.white.opacity(0.22))
                            .frame(width: 1)
                    }
                    .frame(width: Self.spine)
                }
                .clipShape(Self.shape)

            // The symbol, pressed into the top corner.
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(label.opacity(0.28))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(14)

            VStack(alignment: .leading, spacing: 3) {
                Text(name)
                    .font(.headline)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                Text("^[\(noteCount) note](inflect: true)")
                    .font(Design.meta(.caption))
                    .opacity(0.85)
            }
            .foregroundStyle(label)
            .padding(.leading, Self.spine + 10)
            .padding([.trailing, .bottom], 12)
        }
        .aspectRatio(0.78, contentMode: .fit)
        .paperShadow()
    }
}

/// A notebook cover small enough for a list row: the cover's colour with its
/// spine shaded, the same book as Home's, so a folder looks the same in the
/// sidebar as on the desk.
struct NotebookMini: View {
    let color: FolderColor
    var height: CGFloat = 24

    var body: some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: 1.5, bottomLeadingRadius: 1.5,
            bottomTrailingRadius: 4, topTrailingRadius: 4,
            style: .continuous
        )
        shape
            .fill(Color(hex: color.cover))
            .overlay(alignment: .leading) {
                LinearGradient(colors: [.black.opacity(0.28), .black.opacity(0.06)], startPoint: .leading, endPoint: .trailing)
                    .frame(width: height * 0.2)
            }
            .clipShape(shape)
            .frame(width: height * 0.78, height: height)
            .paperShadow(lift: 0.3)
            .accessibilityHidden(true)
    }
}

/// The New Folder cover: an empty outline where a notebook would go.
struct BlankNotebookCover: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        NotebookCover.shape
            .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
            .foregroundStyle(HomePalette.separator)
            .overlay {
                Label("New Folder", systemImage: "plus")
                    .font(.headline)
                    .foregroundStyle(Color(hex: FolderColor.orange.symbol(isDark: colorScheme == .dark)))
            }
            .aspectRatio(0.78, contentMode: .fit)
            .contentShape(NotebookCover.shape)
    }
}

// MARK: - Paper

/// A note's first page on the desk, with up to two more sheets fanned out
/// behind it when the note runs longer, so a five-page note looks thicker than
/// a one-page one.
struct PaperStack: View {
    let page: Page
    /// How many sheets show behind the first: 0, 1 or 2.
    var sheetsBehind: Int = 0

    /// The two sheets' turns, in degrees, and how far they are nudged.
    private static let fan: [(angle: Double, x: CGFloat, y: CGFloat)] = [
        (3.2, 6, 2), (-2.4, -5, 4),
    ]

    var body: some View {
        ZStack {
            ForEach(0..<min(max(sheetsBehind, 0), Self.fan.count), id: \.self) { index in
                let fan = Self.fan[index]
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.white)
                    .modifier(PaperTone())
                    .overlay {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
                    }
                    .rotationEffect(.degrees(fan.angle))
                    .offset(x: fan.x, y: fan.y)
                    .paperShadow(lift: 0.6)
            }
            NoteThumbnailView(page: page)
                .paperShadow()
        }
        .accessibilityHidden(true)
    }

    /// A blank sheet in the colour the thumbnail's paper is shown in.
    private struct PaperTone: ViewModifier {
        @Environment(\.colorScheme) private var colorScheme
        func body(content: Content) -> some View {
            if NoteThumbnail.isShownDark(colorScheme: colorScheme) {
                content.colorInvert().hueRotation(.degrees(180))
            } else {
                content
            }
        }
    }
}

// MARK: - Continue's chips

/// A chip on the Continue card: a language the note has code in, or its ink.
enum ContinueFact: Hashable {
    case language(CodeLanguage)
    case ink

    var title: String {
        switch self {
        case .language(let language): language.displayName
        case .ink: String(localized: "Ink")
        }
    }

    var color: Color {
        switch self {
        case .language(let language): language.color
        case .ink: Color(hex: FolderColor.orange.base)
        }
    }

    /// Each language once, in the order the note first uses it.
    static func languages(_ languages: [CodeLanguage]) -> [ContinueFact] {
        var seen = Set<CodeLanguage>()
        return languages.filter { seen.insert($0).inserted }.map { .language($0) }
    }
}

// MARK: - The desk's facts

/// The line under Home's date: how many notes and folders there are, and how
/// many notes were edited in the past seven days. Pure, so a test can hand it
/// dates.
nonisolated enum HomeDeskFacts {
    static func line(noteDates: [Date], folderCount: Int, now: Date, calendar: Calendar = .current) -> String {
        var parts = [count(noteDates.count, "note", "notes")]
        if folderCount > 0 {
            parts.append(count(folderCount, "folder", "folders"))
        }
        if let weekAgo = calendar.date(byAdding: .day, value: -7, to: now) {
            let recent = noteDates.filter { $0 > weekAgo && $0 <= now }.count
            if recent > 0 {
                parts.append("\(recent) edited this week")
            }
        }
        return parts.joined(separator: " · ")
    }

    private static func count(_ n: Int, _ one: String, _ many: String) -> String {
        "\(n) \(n == 1 ? one : many)"
    }
}
