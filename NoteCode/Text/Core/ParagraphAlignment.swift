//
//  ParagraphAlignment.swift
//  NoteCode
//
//  A paragraph or heading set centred, right or justified, written as a tag
//  at the end of its line: `Title {.center}`. Pure: no UIKit.
//

import Foundation

/// How a paragraph or heading lines up, when not on the left.
///
/// **The format** is Pandoc's attribute syntax, a class in braces at the end
/// of the line: `{.center}`, `{.right}`, `{.justify}`. It is Markdown other
/// apps leave as text rather than hide, but it reads as what it means there,
/// it keeps the line one line (an HTML `<p align>` would need a closing tag
/// and would turn off Markdown inside it in most readers), and it can't be
/// mistaken for prose. Left is no tag at all.
///
/// The tag is an inline marker (`InlineNode.Kind.alignment`), so it takes no
/// room on the page, the caret steps over it and search leaves it out, all
/// through the paths every other marker takes. Only a paragraph's or a
/// heading's tag counts: a list item, a quote or code keeps it as text.
nonisolated enum ParagraphAlignment: String, CaseIterable, Hashable, Sendable {
    case center
    case right
    case justify

    /// What is written at the line's end.
    var tag: String { "{.\(rawValue)}" }

    var title: String {
        switch self {
        case .center:  "Centre"
        case .right:   "Right"
        case .justify: "Justify"
        }
    }

    var systemImage: String {
        switch self {
        case .center:  "text.aligncenter"
        case .right:   "text.alignright"
        case .justify: "text.justify"
        }
    }

    /// The tag ending `range` of `text`, before its line terminator, with
    /// the spaces in front of it: the marker that goes, and what it says.
    /// `nil` when the line doesn't end in one, or holds nothing else.
    static func trailingTag(in text: String, range: Range<String.Index>) -> (alignment: ParagraphAlignment, range: Range<String.Index>)? {
        var end = range.upperBound
        while end > range.lowerBound {
            let previous = text.index(before: end)
            guard text[previous].isNewline else { break }
            end = previous
        }
        // `{.justify}`, the longest, is 10 characters; a tag must end in `}`.
        guard end > range.lowerBound, text[text.index(before: end)] == "}" else { return nil }
        for alignment in allCases {
            let tag = alignment.tag
            guard let start = text.index(end, offsetBy: -tag.count, limitedBy: range.lowerBound),
                  text[start..<end] == tag
            else { continue }
            var lower = start
            while lower > range.lowerBound {
                let previous = text.index(before: lower)
                guard text[previous] == " " || text[previous] == "\t" else { break }
                lower = previous
            }
            // A line that is only a tag stays as typed, or it would vanish.
            guard lower > range.lowerBound else { return nil }
            return (alignment, lower..<end)
        }
        return nil
    }
}
