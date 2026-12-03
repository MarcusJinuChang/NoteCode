//
//  MarkdownFormatting+Alignment.swift
//  NoteCode
//
//  Setting a paragraph's or heading's alignment: the tag at the end of each
//  touched line (`ParagraphAlignment`) written, replaced or taken off. Pure,
//  like the rest of `MarkdownFormatting`.
//

import Foundation

nonisolated extension MarkdownFormatting {

    /// Lines the touched paragraphs and headings up as `alignment`, or on
    /// the left for `nil`: each one's tag is replaced, or written at its
    /// end, or taken off. Other lines (blank, code, lists, quotes) are left
    /// as they are. `nil` when nothing changes.
    ///
    /// The selection keeps to the same characters; an end that was inside a
    /// tag stands at the end of the line's words.
    static func setAlignment(
        _ alignment: ParagraphAlignment?, in text: String, selection: NSRange, codeRanges: [CodeRange]
    ) -> TextEdit? {
        let ns = text as NSString
        let touched = lines(touching: selection, in: ns)
        guard let first = touched.first, let last = touched.last else { return nil }

        struct Placement {
            var start: Int
            /// Where the line's words end, before any tag.
            var wordsEnd: Int
            var end: Int
            var newStart: Int
        }
        var placements: [Placement] = []
        var rewritten: [String] = []
        var newStart = first.location
        var changed = false

        for line in touched {
            let lineText = ns.substring(with: line)
            var wordsEnd = NSMaxRange(line)
            var result = lineText
            if !isCode(line.location, in: codeRanges), !isBlank(lineText),
               let block = DocumentParser.parse(lineText).first, isAlignable(block) {
                if let tag = block.inlines.first(where: { $0.kind.alignment != nil }) {
                    wordsEnd = line.location + NSRange(tag.range, in: lineText).location
                }
                result = ns.substring(with: NSRange(location: line.location, length: wordsEnd - line.location))
                    + (alignment.map { " " + $0.tag } ?? "")
                if result != lineText { changed = true }
            }
            placements.append(Placement(start: line.location, wordsEnd: wordsEnd, end: NSMaxRange(line), newStart: newStart))
            rewritten.append(result)
            newStart += (result as NSString).length + 1
        }
        guard changed else { return nil }

        func moved(_ offset: Int) -> Int {
            guard let placement = placements.last(where: { $0.start <= offset }) else { return offset }
            if offset > placement.end {
                // Past the last touched line: shifted by everything before it.
                let last = placements[placements.count - 1]
                let newEnd = last.newStart + (rewritten[rewritten.count - 1] as NSString).length
                return offset - last.end + newEnd
            }
            return placement.newStart + min(offset, placement.wordsEnd) - placement.start
        }

        let start = moved(selection.location)
        let end = moved(NSMaxRange(selection))
        return TextEdit(
            range: NSRange(location: first.location, length: NSMaxRange(last) - first.location),
            replacement: rewritten.joined(separator: "\n"),
            selection: NSRange(location: start, length: max(end - start, 0))
        )
    }

    /// Whether a line can take an alignment: a paragraph or a heading, not
    /// a list item, a quote, a rule, a formula or code.
    static func isAlignable(_ block: BlockNode) -> Bool {
        switch block.kind {
        case .paragraph, .heading: true
        default: false
        }
    }
}
