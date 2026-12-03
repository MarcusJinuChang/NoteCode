//
//  HomeView.swift
//  NoteCode
//
//  Home: what the page area shows when no note is open (the `Home` and
//  `HomeEmpty` boards).
//

import SwiftData
import SwiftUI

/// Where the app opens: the note to carry on with, the notes edited lately, and
/// the folders. The note list stays behind the ☰, as it does over a note.
///
/// What goes where is `HomeSections`; this lays it out. It asks `ContentView`
/// to do the things only the window can (open a note, bring the list in), and
/// does the rest itself, so it works as a view of any store.
struct HomeView: View {
    /// Opens a note.
    var onOpen: (Page) -> Void
    /// A card was tapped: the note, and where the card is, so closing the
    /// note can shrink it back there (W3). Cards call this, not `onOpen`.
    var onOpenFrom: (Page, HomeLaunch) -> Void = { _, _ in }

    /// Makes a note and opens it, the way ⌘N does.
    var onNewNote: () -> Void

    /// Makes a note from a template and opens it.
    var onNewNoteFromTemplate: (NoteTemplate) -> Void = { _ in }

    /// Asks for files to import as notes.
    var onImport: () -> Void = {}

    /// Brings the note list in over Home ("Show All").
    var onShowList: () -> Void

    /// Brings the list in with this folder open.
    var onShowFolder: (Folder) -> Void

    /// Brings the list in with its search field focused.
    var onSearch: () -> Void

    /// Settings, from the gear: the list's ••• has it too, a list away.
    var onShowSettings: () -> Void = {}

    /// Makes a Welcome note and opens it, for an empty Home.
    var onOpenWelcomeNote: () -> Void

    /// Whether Home is really in front of the reader (`HomeGate`): the
    /// edition's `homeAppeared` waits for it, not for Home's first
    /// appearance, which a first launch's title screen covers.
    var isInFront = true

    // The notes that are not in Recently Deleted (F8).
    @Query(filter: Page.livePredicate, sort: \Page.modifiedAt, order: .reverse) private var pages: [Page]
    @Query private var folders: [Folder]

    @State private var editingFolder: FolderEditing?

    /// Where each card is on screen and how big Home is, kept for the note's
    /// way back (W3). Updated as cards move; read once, on a tap.
    @State private var cardFrames: [PersistentIdentifier: CGRect] = [:]
    @State private var homeSize: CGSize = .zero

    /// What the Continue card says about its note: the languages in it, and
    /// whether it has ink. Worked out off the card's first drawing, not in
    /// `body`: ink is read from external storage, and the text is parsed.
    @State private var continueFacts: [ContinueFact] = []

    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appExtensions) private var extensions

    /// An iPhone, a folded Duo, or a column too narrow for the iPad layout
    /// (`HomeLayout`): cards are smaller and the grids have two columns.
#if os(iOS)
    @Environment(\.layoutClass) private var layoutClass
    private var isCompact: Bool {
        HomeLayout.isCompact(compactSizeClass: layoutClass.isCompact, width: homeSize.width)
    }
    /// A stack (`ContentView.compactStack`): the list is pushed over Home,
    /// not beside it. A narrow regular width still has it beside.
    private var listIsAScreenAway: Bool { layoutClass.isCompact }
#else
    private var isCompact: Bool { false }
    private var listIsAScreenAway: Bool { false }
#endif

    private let memory = NoteMemory()

    var body: some View {
        let sections = HomeSections(pages: pages, folders: folders, lastOpened: memory.lastOpenedKey())

        // The edition's footer is below the page, not over it: Home's scroll
        // view ends where it starts, so nothing scrolls under it.
        VStack(spacing: 0) {
            Group {
                if sections.hasNoNotes {
                    empty
                } else {
                    populated(sections)
                }
            }
            extensions.homeFooter()
        }
        .task(id: isInFront) {
            guard isInFront else { return }
            await extensions.homeAppeared()
        }
        .coordinateSpace(.named("home"))
        .onGeometryChange(for: CGSize.self) { $0.size } action: { homeSize = $0 }
        .navigationTitle("Home")
#if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Settings", systemImage: "gearshape", action: onShowSettings)
                    .accessibilityIdentifier("homeSettingsButton")
                // The list is beside Home with its own search field and "+",
                // and the page has a New Note button; only a stack, where the
                // list is a screen away, needs a way to its search from here.
                if listIsAScreenAway {
                    Button("Search Notes", systemImage: "magnifyingglass", action: onSearch)
                        .accessibilityIdentifier("homeSearchButton")
                }
            }
            .sharedBackgroundVisibility(.hidden)
        }
#if os(iOS)
        .toolbarBackground(BarMaterial.fill, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
#endif
        .sheet(item: $editingFolder) { editing in
            FolderEditor(editing: editing)
        }
    }

    // MARK: Home

    private func populated(_ sections: HomeSections) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header

                if let page = sections.continuing {
                    Text("Continue")
                        .font(.title2.bold())
                        .padding(.top, 18)
                        .accessibilityAddTraits(.isHeader)
                    continueCard(page)
                }

                if !sections.recent.isEmpty {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Recent")
                            .font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        Button("Show All", action: onShowList)
                            .font(.body)
                            .accessibilityIdentifier("homeShowAll")
                    }
                    .padding(.top, 18)

                    // A shelf of pages, one row that scrolls sideways: the
                    // notes are paper, at a page's own proportions.
                    ScrollView(.horizontal) {
                        LazyHStack(alignment: .top, spacing: gridSpacing) {
                            ForEach(sections.recent) { page in
                                recentCard(page)
                            }
                        }
                        .scrollTargetLayout()
                        // Room for the paper's shadow, which a scroll view clips.
                        .padding(.vertical, 14)
                        .padding(.horizontal, isCompact ? 16 : 40)
                    }
                    .scrollIndicators(.hidden)
                    .scrollTargetBehavior(.viewAligned)
                    .scrollClipDisabled()
                    .padding(.horizontal, isCompact ? -16 : -40)
                    .padding(.vertical, -14)
                }

                Text("Notebooks")
                    .font(.title2.bold())
                    .padding(.top, 18)
                    .accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: HomeLayout.coverMinimumWidth(isCompact: isCompact)), spacing: gridSpacing)], spacing: gridSpacing) {
                    ForEach(sections.folders) { tile in
                        folderTile(tile)
                    }
                    newFolderTile
                }

                // Side by side on an iPad; on a phone they don't fit across.
                (isCompact ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))) {
                    Button(action: onNewNote) {
                        Label("New Note", systemImage: "plus")
                            .font(.headline)
                            .padding(.horizontal, 22)
                            .frame(minHeight: 48)
                            .accentFill(in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("homeNewNote")

                    fromTemplate
                    importButton
                }
                .padding(.top, 26)
            }
            .frame(maxWidth: 1232, alignment: .leading)
            .padding(.horizontal, isCompact ? 16 : 40)
            .padding(.top, 12)
            .padding(.bottom, 40)
            .frame(maxWidth: .infinity)
        }
        .background { DeskBackground() }
    }

    /// The app's mark beside the title, about the height of the large title.
    private static let markSide: CGFloat = 44

    /// The date as the page's title, the way a notebook's entry starts, with
    /// the app's mark beside it and a line of the desk's facts under it.
    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            NoteCodeMark()
                .frame(width: Self.markSide, height: Self.markSide)
                .clipShape(RoundedRectangle(cornerRadius: NoteCodeMark.cornerRadius(side: Self.markSide), style: .continuous))
                .paperShadow(lift: 0.5)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                // Re-read each minute: Home can stay open past midnight.
                TimelineView(.everyMinute) { timeline in
                    Text(timeline.date, format: .dateTime.weekday(.wide).day().month(.wide))
                        .font(isCompact ? .title2.bold() : .largeTitle.bold())
                        .tracking(isCompact ? -0.3 : -0.7)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                    Text(HomeDeskFacts.line(noteDates: pages.map(\.modifiedAt), folderCount: folders.count, now: timeline.date))
                        .font(Design.meta(.footnote))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var gridSpacing: CGFloat { isCompact ? 12 : 24 }

    // MARK: Cards

    private func open(_ page: Page) {
        if let card = cardFrames[page.persistentModelID] {
            onOpenFrom(page, HomeLaunch(card: card, container: homeSize))
        } else {
            onOpen(page)
        }
    }

    private func continueCard(_ page: Page) -> some View {
        let place = memory.place(of: page.persistentModelID)
        return Button {
            open(page)
        } label: {
            HStack(spacing: isCompact ? 14 : 28) {
                PaperStack(page: page, sheetsBehind: min(max((place?.of ?? 1) - 1, 0), 2))
                    .frame(width: isCompact ? 68 : 136, height: isCompact ? 88 : 176)
                    .padding(.vertical, isCompact ? 0 : 4)

                VStack(alignment: .leading, spacing: isCompact ? 4 : 10) {
                    Text(page.displayTitle)
                        .font(isCompact ? .headline : .system(size: 26, weight: .bold))
                        .lineLimit(2)
                    HStack(spacing: 8) {
                        if let folder = page.folder {
                            Circle()
                                .fill(Color(hex: folder.color.base))
                                .frame(width: 10, height: 10)
                                .accessibilityHidden(true)
                            Text(folder.name)
                            if !isCompact || place != nil { Text("·") }
                        }
                        if let place {
                            Text("Page \(min(place.number, place.of)) of \(place.of)")
                            if !isCompact { Text("·") }
                        }
                        // A phone's card has room for where, not when.
                        if !isCompact {
                            // Re-read each minute: Home can stay open for hours.
                            TimelineView(.everyMinute) { timeline in
                                Text(HomeDate.edited(page.modifiedAt, now: timeline.date))
                            }
                        }
                    }
                    .font(Design.meta(.footnote))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                    // A phone's card is the note and where it was left: the
                    // card is the button, so no Open, and no room for more.
                    if !isCompact, let excerpt = HomeExcerpt.of(page.content) {
                        Text(excerpt)
                            .font(.body)
                            .foregroundStyle(.primary.opacity(0.8))
                            .lineLimit(2)
                    }

                    if !isCompact, !continueFacts.isEmpty {
                        HStack(spacing: 8) {
                            ForEach(continueFacts, id: \.self) { fact in
                                LanguageChip(title: fact.title, color: fact.color)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if !isCompact {
                    Text("Open")
                        .font(.headline)
                        .padding(.horizontal, 22)
                        .frame(minHeight: TapTarget.minimum)
                        .accentFill(in: Capsule())
                }
            }
            .padding(.leading, isCompact ? 14 : 22)
            .padding(.trailing, isCompact ? 14 : 28)
            .padding(.vertical, isCompact ? 14 : 22)
            .frame(maxWidth: .infinity, minHeight: isCompact ? 0 : 220)
            .background {
                // The shadow is the card shape's own, not the text's.
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(HomePalette.card)
                    .paperShadow()
            }
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.pressableCard)
#if os(iOS)
        .hoverEffect(.highlight)
#endif
        .accessibilityLabel(continueLabel(page, place: place))
        .accessibilityHint("Opens the note")
        .trackingFrame(of: page, in: $cardFrames)
        .accessibilityIdentifier("homeContinueCard")
        .task(id: page.modifiedAt) {
            // The text's facts at once; "Ink" once the bytes have been read
            // off the main actor (F7).
            continueFacts = Self.facts(of: page, hasInk: false)
            guard let container = page.modelContext?.container, let id = page.settledID(),
                  !page.isDeleted, page.isLive
            else { return }
            let ink = await NoteInk.load(container, id)
            guard !Task.isCancelled, !ink.isEmpty, page.modelContext != nil, !page.isDeleted else { return }
            continueFacts = Self.facts(of: page, hasInk: true)
        }
    }

    private func continueLabel(_ page: Page, place: NoteMemory.Place?) -> String {
        var parts = ["Continue", page.displayTitle]
        if let folder = page.folder { parts.append(folder.name) }
        if let place { parts.append("page \(min(place.number, place.of)) of \(place.of)") }
        return parts.joined(separator: ", ")
    }

    /// The languages a note has code in, each once, and "Ink" if it has any.
    private static func facts(of page: Page, hasInk: Bool) -> [ContinueFact] {
        var facts = ContinueFact.languages(NoteInfo(content: page.content).code.compactMap(\.language))
        if hasInk {
            facts.append(.ink)
        }
        return facts
    }

    /// A page on the shelf: the note's first page at a page's proportions,
    /// lying on the desk, with its title and when it was edited under it.
    private func recentCard(_ page: Page) -> some View {
        Button {
            open(page)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                NoteThumbnailView(page: page)
                    .aspectRatio(PageLayout.paperInches.width / PageLayout.paperInches.height, contentMode: .fit)
                    .paperShadow()
                VStack(alignment: .leading, spacing: 2) {
                    Text(page.displayTitle)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    // "Today" turns into "Yesterday" at midnight, and a minute
                    // is as fine as the card needs.
                    TimelineView(.everyMinute) { timeline in
                        Text(subtitle(of: page, now: timeline.date))
                            .font(Design.meta(.caption))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .frame(width: isCompact ? 118 : 158, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressableCard)
#if os(iOS)
        .hoverEffect(.lift)
#endif
        .trackingFrame(of: page, in: $cardFrames)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the note")
    }

    private func subtitle(of page: Page, now: Date) -> String {
        [page.folder?.name, HomeDate.label(for: page.modifiedAt, now: now)]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    /// A folder as a notebook cover.
    private func folderTile(_ tile: HomeSections.FolderTile) -> some View {
        Button {
            onShowFolder(tile.folder)
        } label: {
            NotebookCover(
                color: tile.folder.color,
                symbol: tile.folder.symbol,
                name: tile.folder.name,
                noteCount: tile.noteCount
            )
            .contentShape(NotebookCover.shape)
        }
        .buttonStyle(.pressableCard)
#if os(iOS)
        .hoverEffect(.lift)
#endif
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows the folder in the note list")
    }

    private var newFolderTile: some View {
        Button {
            editingFolder = .new(moving: nil)
        } label: {
            BlankNotebookCover()
        }
        .buttonStyle(.pressableCard)
#if os(iOS)
        .hoverEffect(.highlight)
#endif
        .accessibilityIdentifier("homeNewFolder")
    }

    /// From Template ▾: Lecture, Problem and Lab.
    private var fromTemplate: some View {
        Menu {
            ForEach(NoteTemplate.allCases) { template in
                Button {
                    onNewNoteFromTemplate(template)
                } label: {
                    Label(template.title, systemImage: template.systemImage)
                }
            }
        } label: {
            Label("From Template", systemImage: "doc.badge.plus")
                .font(.headline)
                .foregroundStyle(.tint)
                .padding(.horizontal, 22)
                .frame(minHeight: 48)
                .overlay { Capsule().strokeBorder(.tint, lineWidth: 1.5) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("homeFromTemplate")
    }

    /// Import…: notes from Files, as written, or a source file as a code block.
    private var importButton: some View {
        Button(action: onImport) {
            Label("Import", systemImage: "square.and.arrow.down")
                .font(.headline)
                .foregroundStyle(.tint)
                .padding(.horizontal, 22)
                .frame(minHeight: 48)
                .overlay { Capsule().strokeBorder(.tint, lineWidth: 1.5) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("homeImport")
    }

    // MARK: Empty

    /// No notes at all: the mark, an invitation, and the ways to start.
    private var empty: some View {
        ScrollView {
            VStack(spacing: 0) {
                NoteCodeMark()
                    .frame(width: 72, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: NoteCodeMark.cornerRadius(side: 72), style: .continuous))
                    .accessibilityHidden(true)
                Text("Start your first note")
                    .font(.system(size: 28, weight: .bold))
                    .padding(.top, 22)
                    .accessibilityAddTraits(.isHeader)
                Text("Type Markdown, add code that runs, and draw on Letter pages. Folders keep each class together.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 10)

                Button(action: onNewNote) {
                    Label("New Note", systemImage: "plus")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .accentFill(in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 32)
                .accessibilityIdentifier("homeEmptyNewNote")

                fromTemplate
                    .padding(.top, 14)

                importButton
                    .padding(.top, 14)

                Button("Open the Welcome Note", action: onOpenWelcomeNote)
                    .font(.body)
                    .padding(.top, 22)
                    .accessibilityIdentifier("homeEmptyWelcomeNote")
            }
            .padding(.horizontal, 56)
            .padding(.top, 56)
            .padding(.bottom, 44)
            .frame(maxWidth: 560)
            .background {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(HomePalette.card)
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.3 : 0.08), radius: 30, y: 24)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
            .padding(.top, 80)
        }
        .background { DottedSurround() }
    }
}

private extension View {
    /// Keeps `page`'s card frame, in Home's coordinate space, up to date.
    func trackingFrame(of page: Page, in frames: Binding<[PersistentIdentifier: CGRect]>) -> some View {
        let id = page.persistentModelID
        return onGeometryChange(for: CGRect.self) { $0.frame(in: .named("home")) } action: { frames.wrappedValue[id] = $0 }
    }
}
