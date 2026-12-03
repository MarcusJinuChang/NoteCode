//
//  CodeLineCommand.swift
//  NoteCode
//
//  The keyboard commands on a code block's lines (`CodeEditing`): what each
//  is called, its key, and the text view's selector for it.
//

#if canImport(UIKit)

import UIKit

enum CodeLineCommand: CaseIterable {
    case comment
    case moveUp
    case moveDown
    case duplicate

    var title: String {
        switch self {
        case .comment:   "Toggle Comment"
        case .moveUp:    "Move Line Up"
        case .moveDown:  "Move Line Down"
        case .duplicate: "Duplicate Line"
        }
    }

    var input: String {
        switch self {
        case .comment:              "/"
        case .moveUp:               UIKeyCommand.inputUpArrow
        case .moveDown, .duplicate: UIKeyCommand.inputDownArrow
        }
    }

    var modifiers: UIKeyModifierFlags {
        switch self {
        case .comment:           .command
        case .moveUp, .moveDown: .alternate
        case .duplicate:         [.alternate, .shift]
        }
    }

    var action: Selector {
        switch self {
        case .comment:   #selector(DocumentUITextView.toggleCodeComment)
        case .moveUp:    #selector(DocumentUITextView.moveCodeLinesUp)
        case .moveDown:  #selector(DocumentUITextView.moveCodeLinesDown)
        case .duplicate: #selector(DocumentUITextView.duplicateCodeLines)
        }
    }

    init?(action: Selector) {
        guard let command = Self.allCases.first(where: { $0.action == action }) else { return nil }
        self = command
    }

    /// The edit the command makes, or `nil` where it has nothing to do.
    func edit(in text: NSString, selection: NSRange, codeRanges: [CodeRange]) -> TextEdit? {
        switch self {
        case .comment:   CodeEditing.commentEdit(in: text, selection: selection, codeRanges: codeRanges)
        case .moveUp:    CodeEditing.moveEdit(in: text, selection: selection, up: true, codeRanges: codeRanges)
        case .moveDown:  CodeEditing.moveEdit(in: text, selection: selection, up: false, codeRanges: codeRanges)
        case .duplicate: CodeEditing.duplicateEdit(in: text, selection: selection, codeRanges: codeRanges)
        }
    }
}

#endif
