//
//  DocumentParser.swift
//  NoteCode
//
//  Pure document parsing. No UIKit, no SwiftUI, no TextKit — this file turns a
//  string into a list of block nodes and nothing else, so it stays cheap to
//  unit-test (see AGENTS.md, "Conventions").
//

import Foundation

nonisolated enum DocumentParser {

    /// Splits `text` into block nodes.
    ///
    /// Prose becomes one paragraph block per source line; a fenced region
    /// becomes a single code block spanning all of its lines. An unterminated
    /// fence deliberately produces a code block running to the end of the
    /// document — otherwise nothing would highlight until the user typed the
    /// closing fence, which AGENTS.md rules out.
    /// The most lines a `$$` block can take, both `$$` lines included. A
    /// `$$` that doesn't close within them is text.
    static let maxMathLines = 50

    /// `held` is the start of a line being typed as a fence (`heldFence`):
    /// inside a block, that line does not close it, as it would not have a
    /// keystroke earlier.
    static func parse(_ text: String, holdingOpen held: String.Index? = nil) -> [BlockNode] {
        var blocks: [BlockNode] = []

        // `split` hands back Substrings whose indices point back into `text`,
        // so line boundaries double as document offsets for free.
        //
        // Splitting on `\.isNewline` rather than the literal "\n" matters: Swift
        // stores CRLF as a *single* Character (one grapheme cluster), so
        // `split(separator: "\n")` silently fails to break CRLF documents apart
        // and the whole file parses as one line.
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)

        var fences = FenceScanner(text: text, held: held)
        let maths = MathScanner(text: text, lines: lines)
        // The lines a math block has taken, which are not read on their own.
        var mathEnd = 0

        for (offset, line) in lines.enumerated() {
            if offset < mathEnd { continue }
            let lineStart = line.startIndex
            // Start of the next line, i.e. this line including its terminator.
            let lineEnd = offset + 1 < lines.count ? lines[offset + 1].startIndex : text.endIndex

            switch fences.read(line, from: lineStart, to: lineEnd) {
            case .inside, .opened:
                continue
            case .closed(let block):
                blocks.append(block)
            case .outside:
                if let math = maths.block(at: offset) {
                    blocks.append(math.block)
                    mathEnd = math.end
                } else {
                    // A trailing empty line sits at the very end of the string and
                    // spans nothing. Emitting it would add a zero-length block.
                    guard lineStart < lineEnd else { continue }
                    blocks.append(proseBlock(text, line: line, from: lineStart, to: lineEnd))
                }
            }
        }

        // An unterminated fence runs to the end of the document.
        if let block = fences.finish() { blocks.append(block) }

        return blocks
    }

    // MARK: Private

    /// Finds the fenced code blocks, a line at a time. It holds the open
    /// fence, and the position of the next block among code blocks.
    private struct FenceScanner {
        enum Reading {
            /// Not in a block, and this line doesn't open one.
            case outside
            /// This line opens a block.
            case opened
            /// In a block, and this line doesn't close it.
            case inside
            /// This line closes the block, which is done.
            case closed(BlockNode)
        }

        let text: String
        /// The start of the line that doesn't close a block (`parse`).
        let held: String.Index?
        private var open: (start: String.Index, contentStart: String.Index, info: String, backticks: Int)?
        /// Position of the next code block among code blocks, in document order.
        private var ordinal = 0

        init(text: String, held: String.Index?) {
            self.text = text
            self.held = held
        }

        mutating func read(_ line: Substring, from lineStart: String.Index, to lineEnd: String.Index) -> Reading {
            let fence = DocumentParser.fenceInfo(line)

            if let open {
                // Inside a block: only a bare fence of at least the opening
                // width closes it. A tagged fence is just code content.
                guard let fence, fence.info.isEmpty, fence.backticks >= open.backticks, lineStart != held else {
                    return .inside
                }
                let block = codeBlock(open, contentEnd: lineStart, end: lineEnd, isClosed: true)
                self.open = nil
                return .closed(block)
            }
            guard let fence else { return .outside }
            open = (start: lineStart, contentStart: lineEnd, info: fence.info, backticks: fence.backticks)
            return .opened
        }

        /// The block an unterminated fence makes, running to the document's end.
        mutating func finish() -> BlockNode? {
            guard let open else { return nil }
            self.open = nil
            return codeBlock(open, contentEnd: text.endIndex, end: text.endIndex, isClosed: false)
        }

        private mutating func codeBlock(
            _ open: (start: String.Index, contentStart: String.Index, info: String, backticks: Int),
            contentEnd: String.Index,
            end: String.Index,
            isClosed: Bool
        ) -> BlockNode {
            let contentRange = open.contentStart..<contentEnd
            defer { ordinal += 1 }
            return BlockNode(
                kind: .code(
                    CodeBlock(
                        id: CodeBlockID(ordinal: ordinal, code: String(text[contentRange])),
                        language: DocumentParser.language(from: open.info),
                        infoString: open.info,
                        isClosed: isClosed,
                        contentRange: contentRange
                    )
                ),
                range: open.start..<end,
                contentRange: contentRange
            )
        }
    }

    /// Finds `$$` blocks.
    ///
    /// The line starts with `$$`. If it also ends with one, with something
    /// between, that is the whole block (`$$ x $$`); if it ends with none, the
    /// block runs to the first line that ends with `$$`, in at most
    /// `maxMathLines` lines and not past a fence (a fence below would
    /// otherwise be swallowed). `$$x$$ and more` is neither, so it is a
    /// paragraph with a display formula in it. Nothing but blanks between is
    /// no formula either.
    private struct MathScanner {
        let text: String
        let lines: [Substring]

        /// A `$$` block starting at line `offset`, and the offset of the line
        /// after it, or `nil` where the line isn't one.
        func block(at offset: Int) -> (block: BlockNode, end: Int)? {
            let first = lines[offset]
            guard first.hasPrefix("$$") else { return nil }
            let contentStart = text.index(first.startIndex, offsetBy: 2)

            // `$$` alone, or `$$$`, ends in `$$` but with the opening's own.
            if let closer = closing(of: first), closer.lowerBound >= contentStart {
                return block(from: first, contentStart: contentStart, closing: closer, ending: offset)
            }
            if let closer = closing(of: first), closer.lowerBound < contentStart, first.count > 2 { return nil }

            let last = min(lines.count, offset + DocumentParser.maxMathLines)
            for index in (offset + 1)..<max(offset + 1, last) {
                let line = lines[index]
                if DocumentParser.fenceInfo(line) != nil { return nil }
                if let closer = closing(of: line) {
                    return block(from: first, contentStart: contentStart, closing: closer, ending: index)
                }
            }
            return nil
        }

        /// The `$$` that ends `line`, past trailing blanks, unless escaped.
        private func closing(of line: Substring) -> Range<String.Index>? {
            var end = line.endIndex
            while end > line.startIndex, line[text.index(before: end)] == " " || line[text.index(before: end)] == "\t" {
                end = text.index(before: end)
            }
            let start = line.index(end, offsetBy: -2, limitedBy: line.startIndex)
            guard let start, line[start..<end] == "$$" else { return nil }
            if start > line.startIndex, line[text.index(before: start)] == "\\" { return nil }
            return start..<end
        }

        private func block(
            from first: Substring,
            contentStart: String.Index,
            closing closer: Range<String.Index>,
            ending lastOffset: Int
        ) -> (block: BlockNode, end: Int)? {
            let contentRange = contentStart..<closer.lowerBound
            guard text[contentRange].contains(where: { !$0.isWhitespace }) else { return nil }
            let lastEnd = lastOffset + 1 < lines.count ? lines[lastOffset + 1].startIndex : text.endIndex
            let math = MathBlock(
                openingRange: first.startIndex..<contentStart,
                closingRange: closer,
                contentRange: contentRange,
                contentHash: CodeBlockID.hash(String(text[contentRange]))
            )
            return (BlockNode(kind: .math(math), range: first.startIndex..<lastEnd, contentRange: contentRange), lastOffset + 1)
        }
    }

    /// One source line of prose: a heading if it starts with `#`, otherwise a
    /// paragraph. Either way its content is scanned for inline spans.
    private static func proseBlock(
        _ text: String,
        line: Substring,
        from start: String.Index,
        to end: String.Index
    ) -> BlockNode {
        // A rule first: `---` is no list item (a bullet needs its space), but
        // the order keeps the line from being read as anything else.
        if isRule(line) {
            let contentRange = line.endIndex..<end
            return BlockNode(
                kind: .rule(inlines: InlineParser.parse(text, in: contentRange)),
                range: start..<end,
                contentRange: contentRange
            )
        }

        if let quote = quoteInfo(line) {
            let contentRange = quote.contentStart..<end
            return BlockNode(
                kind: .blockQuote(depth: quote.depth, inlines: InlineParser.parse(text, in: contentRange)),
                range: start..<end,
                contentRange: contentRange
            )
        }

        if let list = listInfo(line) {
            let contentRange = list.contentStart..<end
            return BlockNode(
                kind: .listItem(
                    depth: list.depth,
                    marker: list.marker,
                    inlines: InlineParser.parse(text, in: contentRange)
                ),
                range: start..<end,
                contentRange: contentRange
            )
        }

        if let heading = headingInfo(line) {
            let contentRange = heading.contentStart..<end
            return BlockNode(
                kind: .heading(level: heading.level, inlines: InlineParser.parse(text, in: contentRange, alignable: true)),
                range: start..<end,
                contentRange: contentRange
            )
        }

        let contentRange = start..<end
        return BlockNode(
            kind: .paragraph(inlines: InlineParser.parse(text, in: contentRange, alignable: true)),
            range: contentRange,
            contentRange: contentRange
        )
    }

    /// A horizontal rule: three or more hyphens and nothing else, up to three
    /// spaces in front and any after.
    ///
    /// `---` only. `***` and `___` are rules in CommonMark too, but a line of
    /// just `***` is where `***bold italic***` begins, and with its marker
    /// hidden the stars would vanish as the third was typed.
    ///
    /// Not a setext heading: text above `---` is not made a heading, as it is
    /// on GitHub and in Obsidian. Put a blank line above a rule to read the
    /// same everywhere.
    static func isRule(_ line: Substring) -> Bool {
        var cursor = line.startIndex
        var indent = 0
        while cursor < line.endIndex, line[cursor] == " ", indent < 4 {
            indent += 1
            cursor = line.index(after: cursor)
        }
        guard indent <= 3 else { return false }

        var hyphens = 0
        while cursor < line.endIndex, line[cursor] == "-" {
            hyphens += 1
            cursor = line.index(after: cursor)
        }
        guard hyphens >= 3 else { return false }
        return line[cursor...].allSatisfy { $0 == " " || $0 == "\t" }
    }

    /// A quote line: up to three spaces, then one or more `>`, each with an
    /// optional space after it. `depth` is the number of `>`s; the content
    /// starts after the last space.
    private static func quoteInfo(_ line: Substring) -> (depth: Int, contentStart: String.Index)? {
        var cursor = line.startIndex
        var indent = 0
        while cursor < line.endIndex, line[cursor] == " ", indent < 4 {
            indent += 1
            cursor = line.index(after: cursor)
        }
        guard indent <= 3 else { return nil }

        var depth = 0
        while cursor < line.endIndex, line[cursor] == ">" {
            depth += 1
            cursor = line.index(after: cursor)
            if cursor < line.endIndex, line[cursor] == " " { cursor = line.index(after: cursor) }
        }
        guard depth > 0 else { return nil }
        return (depth, cursor)
    }

    /// Recognizes a list item: optional indentation, a marker, then a space.
    ///
    /// The space is what separates `- item` from `-1`, and `* item` from the
    /// `*emphasis*` that would otherwise start a line.
    ///
    /// Depth is indentation columns / 2, with a tab counting as two columns —
    /// so both the two-space and four-space nesting conventions work, the
    /// latter simply advancing two levels at a time.
    private static func listInfo(_ line: Substring) -> (depth: Int, marker: ListMarker, contentStart: String.Index)? {
        var cursor = line.startIndex
        var columns = 0

        while cursor < line.endIndex, line[cursor] == " " || line[cursor] == "\t" {
            columns += line[cursor] == "\t" ? 2 : 1
            cursor = line.index(after: cursor)
        }
        guard cursor < line.endIndex else { return nil }

        let depth = columns / 2

        if line[cursor] == "-" || line[cursor] == "*" || line[cursor] == "+" {
            let afterMarker = line.index(after: cursor)
            guard afterMarker < line.endIndex, line[afterMarker] == " " else { return nil }
            let afterSpace = line.index(after: afterMarker)
            if let box = checkbox(line, from: afterSpace) {
                return (depth, .checkbox(checked: box.checked), box.contentStart)
            }
            return (depth, .bullet, afterSpace)
        }

        if line[cursor].isNumber {
            var digits = cursor
            var value = 0
            while digits < line.endIndex, let digit = line[digits].wholeNumberValue, line[digits].isNumber {
                value = value * 10 + digit
                digits = line.index(after: digits)
            }
            guard digits < line.endIndex, line[digits] == "." || line[digits] == ")" else { return nil }
            let afterPunctuation = line.index(after: digits)
            guard afterPunctuation < line.endIndex, line[afterPunctuation] == " " else { return nil }
            return (depth, .ordered(value), line.index(after: afterPunctuation))
        }

        return nil
    }

    /// `[ ]`, `[x]` or `[X]` right after a bullet, then a space or the line's
    /// end. Returns where the item's text starts: after that space, or at the
    /// line's end for an empty item typed without one.
    private static func checkbox(_ line: Substring, from start: String.Index) -> (checked: Bool, contentStart: String.Index)? {
        var cursor = start
        guard cursor < line.endIndex, line[cursor] == "[" else { return nil }
        cursor = line.index(after: cursor)
        guard cursor < line.endIndex else { return nil }
        let mark = line[cursor]
        guard mark == " " || mark == "x" || mark == "X" else { return nil }
        cursor = line.index(after: cursor)
        guard cursor < line.endIndex, line[cursor] == "]" else { return nil }
        cursor = line.index(after: cursor)
        if cursor == line.endIndex { return (mark != " ", cursor) }
        guard line[cursor] == " " else { return nil }
        return (mark != " ", line.index(after: cursor))
    }

    /// Recognizes `#` through `######` followed by a space.
    ///
    /// The space is required, so a C preprocessor line like `#include` inside
    /// prose isn't mistaken for a heading.
    private static func headingInfo(_ line: Substring) -> (level: Int, contentStart: String.Index)? {
        var cursor = line.startIndex
        var hashes = 0

        while cursor < line.endIndex, line[cursor] == "#", hashes < 7 {
            hashes += 1
            cursor = line.index(after: cursor)
        }

        guard (1...6).contains(hashes), cursor < line.endIndex, line[cursor] == " " else { return nil }
        return (hashes, line.index(after: cursor))
    }

    private struct Fence {
        var backticks: Int
        var info: String
    }

    /// Recognizes a fence line: up to three spaces of indent, then three or
    /// more backticks, then an optional info string.
    ///
    /// Returns `nil` for ordinary prose — including lines containing inline
    /// code spans, since those don't *begin* with three backticks.
    private static func fenceInfo(_ line: Substring) -> Fence? {
        var cursor = line.startIndex

        var indent = 0
        while cursor < line.endIndex, line[cursor] == " ", indent < 4 {
            indent += 1
            cursor = line.index(after: cursor)
        }
        guard indent <= 3 else { return nil }

        var backticks = 0
        while cursor < line.endIndex, line[cursor] == "`" {
            backticks += 1
            cursor = line.index(after: cursor)
        }
        guard backticks >= 3 else { return nil }

        let info = line[cursor...].trimmingCharacters(in: .whitespaces)
        // A backtick in the info string means this is an inline code span on a
        // line of its own, not a fence.
        guard !info.contains("`") else { return nil }

        return Fence(backticks: backticks, info: info)
    }

    /// The line an edit leaves half-typed as a fence, which `parse` should
    /// hold open: the edit put in no line break and ends at the end of its
    /// line, and the line is now a bare fence. A UTF-16 range of the line,
    /// its terminator left out.
    ///
    /// Typing ```swift inside a block passes through ```, which closes the
    /// block (CommonMark, and Obsidian, read it so). For that one keystroke
    /// the code below turned to prose and the old closing fence opened a
    /// block that took the prose below (the device pass's code-3, 7 Nov).
    /// Held, the line reads as it did a key earlier, and it closes once the
    /// line is left: by Return, or by the caret moving off it. A closing
    /// fence typed at the end of an unclosed block waits for that too, which
    /// changes nothing on screen, since the block ran on below it already.
    static func heldFence(afterEditing edited: NSRange, in text: NSString) -> NSRange? {
        guard edited.location != NSNotFound, NSMaxRange(edited) <= text.length else { return nil }
        let inserted = text.substring(with: edited)
        guard !inserted.contains(where: \.isNewline) else { return nil }
        var start = 0, end = 0, contentsEnd = 0
        text.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: edited.location, length: 0))
        guard NSMaxRange(edited) == contentsEnd else { return nil }
        let line = NSRange(location: start, length: contentsEnd - start)
        guard let fence = fenceInfo(Substring(text.substring(with: line))), fence.info.isEmpty else { return nil }
        return line
    }

    /// First whitespace-separated word of the info string, mapped to a language.
    private static func language(from infoString: String) -> CodeLanguage? {
        guard let tag = CodeBlock.tag(of: infoString) else { return nil }
        return CodeLanguage(tag: String(tag))
    }
}
