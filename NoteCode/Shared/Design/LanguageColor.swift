//
//  LanguageColor.swift
//  NoteCode
//
//  Each code language's colour: a small splash on Home's chips and a code
//  block's header, so a note's languages can be told apart at a glance.
//

import SwiftUI

extension CodeLanguage {
    /// The language's colour, close to the one its community uses where it has
    /// one (Python's gold, Go's cyan, Rust's rust), and apart from the others
    /// that sit beside it on a chip. Always shown beside the language's name,
    /// so it decorates and never carries meaning alone.
    var colorHex: Int {
        switch self {
        case .cpp:        0x3C7BE0
        case .java:       0xE76F00
        case .python:     0xE5A50A
        case .c:          0x6E7F99
        case .javascript: 0xD4B106
        case .rust:       0xB7410E
        case .go:         0x00ADD8
        case .sql:        0x8E5CD9
        }
    }

    var color: Color { Color(hex: colorHex) }
}

/// A rounded tag with a coloured dot and a name in the metadata voice: "● C++".
struct LanguageChip: View {
    let title: String
    let color: Color

    init(language: CodeLanguage) {
        self.init(title: language.displayName, color: language.color)
    }

    init(title: String, color: Color) {
        self.title = title
        self.color = color
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
                .accessibilityHidden(true)
            Text(title)
                .font(Design.meta(.footnote).weight(.medium))
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 26)
        .background(Design.desk, in: Capsule())
    }
}
