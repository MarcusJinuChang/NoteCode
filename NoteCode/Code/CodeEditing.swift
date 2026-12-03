//
//  CodeEditing.swift
//  NoteCode
//
//  The editing a code editor does beyond indentation: brackets and quotes
//  that close themselves, ⌘/ to comment lines, and moving or duplicating
//  lines. Pure, like `CodeIndent`: text and a selection in, an edit out.
//

import Foundation

/// Code-editor conveniences inside a code block's own lines.
///
/// Every function answers `nil` outside a block's code lines (prose, a fence
/// line, an output block), so the keystroke goes on as it would have.
/// Each edit is applied through `replace(_:withText:)`, so it is one undo
/// step and restyles like typed text.
nonisolated enum CodeEditing {

    // MARK: Pairs

    /// The brackets and quotes that close themselves, and their closers.
    static let pairs: [Character: Character] = [
        "(": ")", "[": "]", "{": "}", "\"": "\"", "'": "'",
    ]

    private static let closers: Set<Character> = [")", "]", "}"]
    private static let quotes: Set<Character> = ["\"", "'"]

    /// What typing one character does in code, or `nil` for the ordinary
    /// insert.
    ///
    /// - An opener with nothing but space, a closer, `,` or `;` after it is
    ///   typed with its closer, and the caret lands between them.
    /// - A quote is paired the same way, but not after a letter, a digit, a
    ///   backslash or another quote (`don't`, `\"`, the third `"` of a
    ///   Python docstring), and `'` never in Rust, where it starts a
    ///   lifetime as often as a character.
    /// - A closer or a quote typed in front of the same character steps
    ///   over it, so typing through `()` leaves `()`.
    /// - An opener or quote typed over a selection wraps it, and keeps it
    ///   selected.
    static func typingEdit(
        _ typed: String,
        in text: NSString,
        selection: NSRange,
        codeRanges: [CodeRange]
    ) -> TextEdit? {
        guard typed.count == 1, let character = typed.first,
              selection.location >= 0, NSMaxRange(selection) <= text.length,
              let (block, _) = CodeIndent.block(
                  holding: selection.location...NSMaxRange(selection), in: text, codeRanges: codeRanges
              )
        else { return nil }

        let rustQuote = character == "'" && block.language == .rust

        // A selection on one line is wrapped. One running over lines is
        // replaced, as typing over it always did.
        if selection.length > 0 {
            guard let closer = pairs[character], !rustQuote else { return nil }
            let selected = text.substring(with: selection)
            guard !selected.contains("\n") else { return nil }
            return TextEdit(
                range: selection,
                replacement: String(character) + selected + String(closer),
                selection: NSRange(location: selection.location + 1, length: selection.length)
            )
        }

        let caret = selection.location
        let next = char(in: text, at: caret)
        let previous = caret > 0 ? char(in: text, at: caret - 1) : nil

        // Step over the closer that is already there.
        if (closers.contains(character) || quotes.contains(character)), next == character {
            return TextEdit(
                range: NSRange(location: caret, length: 0),
                replacement: "",
                selection: NSRange(location: caret + 1, length: 0)
            )
        }

        guard let closer = pairs[character], !rustQuote else { return nil }

        // Only where the pair can't be mistaken for the start of something
        // already typed.
        let freeAfter = next.map { $0.isWhitespace || closers.contains($0) || $0 == "," || $0 == ";" } ?? true
        guard freeAfter else { return nil }
        if quotes.contains(character), let previous {
            if previous.isLetter || previous.isNumber || previous == "\\" || previous == "_" || quotes.contains(previous) {
                return nil
            }
        }

        return TextEdit(
            range: selection,
            replacement: String(character) + String(closer),
            selection: NSRange(location: caret + 1, length: 0)
        )
    }

    /// Backspace between an opener and its closer, with nothing between
    /// them, deletes both: `(‸)` goes in one press, as it came in one.
    static func backspaceEdit(in text: NSString, caret: Int, codeRanges: [CodeRange]) -> TextEdit? {
        guard caret > 0, caret < text.length,
              CodeIndent.block(holding: caret...caret, in: text, codeRanges: codeRanges) != nil,
              let previous = char(in: text, at: caret - 1),
              let next = char(in: text, at: caret),
              pairs[previous] == next
        else { return nil }
        let range = NSRange(location: caret - 1, length: 2)
        return TextEdit(range: range, replacement: "", selection: NSRange(location: caret - 1, length: 0))
    }

    // MARK: Comments

    /// ⌘/: comments out every line the selection touches with the block's
    /// line comment, or takes it off again when every line already has it.
    ///
    /// The marker goes at the shallowest indent of the lines, so a commented
    /// block stays aligned, with one space after it. Blank lines are left
    /// alone. `nil` for a block in a language with no line comment the app
    /// knows (a bare fence, an unknown tag), and outside code.
    static func commentEdit(in text: NSString, selection: NSRange, codeRanges: [CodeRange]) -> TextEdit? {
        guard selection.location >= 0, NSMaxRange(selection) <= text.length else { return nil }
        let touched = MarkdownFormatting.lines(touching: selection, in: text)
        guard let first = touched.first, let last = touched.last,
              let (block, _) = CodeIndent.block(holding: first.location...last.location, in: text, codeRanges: codeRanges),
              let marker = block.language?.lineComment
        else { return nil }

        let lines = touched.map { text.substring(with: $0) }
        let filled = lines.filter { !MarkdownFormatting.isBlank($0) }
        guard !filled.isEmpty else { return nil }

        func indent(of line: String) -> String { String(line.prefix { $0 == " " || $0 == "\t" }) }
        let commented = filled.allSatisfy { $0.dropFirst(indent(of: $0).count).hasPrefix(marker) }

        var rewritten: [String] = []
        var deltas: [Int] = []
        if commented {
            for line in lines {
                guard !MarkdownFormatting.isBlank(line) else {
                    rewritten.append(line)
                    deltas.append(0)
                    continue
                }
                let lead = indent(of: line)
                var rest = line.dropFirst(lead.count).dropFirst(marker.count)
                var removed = marker.count
                if rest.first == " " {
                    rest = rest.dropFirst()
                    removed += 1
                }
                rewritten.append(lead + rest)
                deltas.append(-removed)
            }
        } else {
            // The shallowest indent, in characters of the lines' own
            // whitespace, so tabs and spaces each line up with themselves.
            let column = filled.map { indent(of: $0).count }.min() ?? 0
            let inserted = marker + " "
            for line in lines {
                guard !MarkdownFormatting.isBlank(line) else {
                    rewritten.append(line)
                    deltas.append(0)
                    continue
                }
                let lead = line.prefix(column)
                rewritten.append(lead + inserted + line.dropFirst(column))
                deltas.append((inserted as NSString).length)
            }
        }
        guard deltas.contains(where: { $0 != 0 }) else { return nil }

        // The caret moves with its line's text, and a selection keeps the
        // lines it held.
        let start = selection.length > 0 && selection.location == first.location
            ? first.location
            : max(first.location, selection.location + deltas[0])
        let end = max(start, NSMaxRange(selection) + deltas.reduce(0, +))
        return TextEdit(
            range: NSRange(location: first.location, length: NSMaxRange(last) - first.location),
            replacement: rewritten.joined(separator: "\n"),
            selection: NSRange(location: start, length: end - start)
        )
    }

    // MARK: Moving and duplicating lines

    /// ⌥↑ and ⌥↓: the lines the selection touches swap with the line above
    /// or below, and the selection goes with them. Only inside the block's
    /// code lines: a line never moves past a fence. `nil` at the block's
    /// first or last line.
    static func moveEdit(in text: NSString, selection: NSRange, up: Bool, codeRanges: [CodeRange]) -> TextEdit? {
        guard selection.location >= 0, NSMaxRange(selection) <= text.length else { return nil }
        let touched = MarkdownFormatting.lines(touching: selection, in: text)
        guard let first = touched.first, let last = touched.last else { return nil }
        let moving = text.substring(with: NSRange(location: first.location, length: NSMaxRange(last) - first.location))

        if up {
            guard first.location > 0 else { return nil }
            let neighbour = line(in: text, at: first.location - 1)
            guard CodeIndent.block(holding: neighbour.location...last.location, in: text, codeRanges: codeRanges) != nil
            else { return nil }
            let above = text.substring(with: neighbour)
            let shift = (above as NSString).length + 1
            return TextEdit(
                range: NSRange(location: neighbour.location, length: NSMaxRange(last) - neighbour.location),
                replacement: moving + "\n" + above,
                selection: NSRange(location: selection.location - shift, length: selection.length)
            )
        } else {
            guard NSMaxRange(last) < text.length else { return nil }
            let neighbour = line(in: text, at: NSMaxRange(last) + 1)
            guard CodeIndent.block(holding: first.location...neighbour.location, in: text, codeRanges: codeRanges) != nil
            else { return nil }
            let below = text.substring(with: neighbour)
            let shift = (below as NSString).length + 1
            return TextEdit(
                range: NSRange(location: first.location, length: NSMaxRange(neighbour) - first.location),
                replacement: below + "\n" + moving,
                selection: NSRange(location: selection.location + shift, length: selection.length)
            )
        }
    }

    /// ⇧⌥↓: the lines the selection touches are copied below themselves,
    /// and the selection moves to the copy.
    static func duplicateEdit(in text: NSString, selection: NSRange, codeRanges: [CodeRange]) -> TextEdit? {
        guard selection.location >= 0, NSMaxRange(selection) <= text.length else { return nil }
        let touched = MarkdownFormatting.lines(touching: selection, in: text)
        guard let first = touched.first, let last = touched.last,
              CodeIndent.block(holding: first.location...last.location, in: text, codeRanges: codeRanges) != nil
        else { return nil }
        let copied = text.substring(with: NSRange(location: first.location, length: NSMaxRange(last) - first.location))
        let shift = (copied as NSString).length + 1
        return TextEdit(
            range: NSRange(location: NSMaxRange(last), length: 0),
            replacement: "\n" + copied,
            selection: NSRange(location: selection.location + shift, length: selection.length)
        )
    }

    // MARK: Helpers

    /// The line holding `location`, without its terminator.
    private static func line(in text: NSString, at location: Int) -> NSRange {
        var start = 0, end = 0, contentsEnd = 0
        text.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: location, length: 0))
        return NSRange(location: start, length: contentsEnd - start)
    }

    /// The character at a UTF-16 offset, or `nil` past the end. Brackets
    /// and quotes are one unit each, which is all this is asked about.
    private static func char(in text: NSString, at location: Int) -> Character? {
        guard location >= 0, location < text.length else { return nil }
        return Character(UnicodeScalar(text.character(at: location)) ?? " ")
    }
}
