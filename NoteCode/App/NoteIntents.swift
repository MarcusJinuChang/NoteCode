//
//  NoteIntents.swift
//  NoteCode
//
//  Shortcuts and Siri: New Note and Open Last Note. Each opens the app and
//  leaves a request that the window acts on (`AppRequests`), so an intent
//  goes through the same paths as ⌘N and Home's Continue.
//

import AppIntents
import Foundation

/// What something outside a window (an intent) asks of the app. A window's
/// `ContentView` watches it, does what it says, and clears it.
@MainActor
@Observable
final class AppRequests {
    static let shared = AppRequests()

    enum Request: Equatable {
        /// A new note, as ⌘N makes one.
        case newNote
        /// The note opened last on this device (`NoteMemory`).
        case openLastNote
        /// The note a `[[title]]` link names, made if there is none.
        case openNote(title: String)
    }

    /// The request still to be done; `nil` once a window has taken it.
    var pending: Request?

    /// Hands the request to the first window that asks, once.
    func take() -> Request? {
        defer { pending = nil }
        return pending
    }
}

nonisolated struct NewNoteIntent: AppIntent {
    static let title: LocalizedStringResource = "New Note"
    static var description: IntentDescription { IntentDescription("Opens NoteCode on a new note.") }
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRequests.shared.pending = .newNote
        return .result()
    }
}

nonisolated struct OpenLastNoteIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Last Note"
    static var description: IntentDescription { IntentDescription("Opens NoteCode on the note you had open last.") }
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRequests.shared.pending = .openLastNote
        return .result()
    }
}

/// The phrases Siri and Spotlight offer without any setting up.
nonisolated struct NoteCodeShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: NewNoteIntent(),
            phrases: [
                "New note in \(.applicationName)",
                "Make a \(.applicationName) note",
            ],
            shortTitle: "New Note",
            systemImageName: "square.and.pencil"
        )
        AppShortcut(
            intent: OpenLastNoteIntent(),
            phrases: [
                "Open my last note in \(.applicationName)",
                "Continue in \(.applicationName)",
            ],
            shortTitle: "Open Last Note",
            systemImageName: "arrow.uturn.backward"
        )
    }
}
