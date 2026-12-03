//
//  NoteInfoView.swift
//  NoteCode
//

import SwiftData
import SwiftUI

/// A note's info: when it was made and last changed, its folder and pages,
/// and what it holds. Opened from the note's menu in the list, or from the
/// open note's header.
struct NoteInfoView: View {
    let page: Page

    /// How many pages the note runs to, when it's open. `nil` from the list:
    /// a note's pages are known only once it's laid out, and laying out a
    /// closed note to count them would be the cost of opening it.
    var pageCount: Int? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    private static let dateStyle = Date.FormatStyle(date: .abbreviated, time: .shortened)

    var body: some View {
        let info = NoteInfo(content: page.content)
        let linksTo = MarkdownFormatting.noteLinkTitles(in: page.content)
        let linkedFrom = NoteLinks.backlinks(to: page, in: modelContext)

        NavigationStack {
            Form {
                Section {
                    LabeledContent("Created", value: page.createdAt, format: Self.dateStyle)
                    LabeledContent("Modified", value: page.modifiedAt, format: Self.dateStyle)
                    if let folder = page.folder {
                        LabeledContent("Folder", value: folder.name)
                    }
                    LabeledContent("Orientation", value: page.orientation.title)
                    if let pageCount {
                        LabeledContent("Pages", value: pageCount, format: .number)
                    }
                }

                Section("Contents") {
                    LabeledContent("Words", value: info.words, format: .number)
                    LabeledContent("Code Blocks", value: info.codeBlocks, format: .number)
                    ForEach(info.code) { code in
                        LabeledContent(code.name) {
                            Text("^[\(code.blocks) block](inflect: true), ^[\(code.lines) line](inflect: true)")
                        }
                    }
                }

                // `[[Note title]]` links, each way. A row opens that note
                // (or makes it, for a link to one not written yet).
                if !linkedFrom.isEmpty {
                    Section("Linked From") {
                        ForEach(linkedFrom, id: \.persistentModelID) { other in
                            Button(other.displayTitle) { follow(other.displayTitle) }
                        }
                    }
                }
                if !linksTo.isEmpty {
                    Section("Links To") {
                        ForEach(linksTo, id: \.self) { title in
                            Button(title) { follow(title) }
                        }
                    }
                }
            }
            .formStyle(.grouped)
#if os(iOS)
            // Two sections, closely spaced, so a form sheet holds every row
            // of a note with code in up to three languages. A page-sized
            // sheet held them all but left most of itself empty, and a sheet
            // fitted to its rows collapsed to its title bar: a Form reports
            // no height of its own (measured 3 Oct).
            .listSectionSpacing(.compact)
#endif
            .navigationTitle(page.displayTitle)
#if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
#endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
#if os(macOS)
        .frame(minWidth: 320, minHeight: 380)
#endif
    }

    /// Closes the sheet and opens the note a link names.
    private func follow(_ title: String) {
        dismiss()
        AppRequests.shared.pending = .openNote(title: title)
    }
}
