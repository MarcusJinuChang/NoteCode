# Home, the title screen, thumbnails, reopening
v3 phase 2 (12 Oct, `docs/archive/ui-design-v3-implementation.md`).

- **The title screen is an overlay on `ContentView`**, not a `fullScreenCover`
  (`WelcomeScreen`, the `Main` board): a cover's slide can't be told to fade,
  and Reduce Motion has to. Normal motion slides it up; Reduce Motion fades.
  Flag `welcomeScreenShown`, set when `claimFirstLaunch` is asked, shown or
  not. Not tied to an empty store, as the Welcome note is: a build that updates
  over notes shows it once, as the new home's introduction. Skipped, without
  spending the turn, when storage is in memory or a debug launch opened a note.
  Settings › Help and About › Welcome Screen shows it again, dismissing
  Settings first.
- **The app opens on Home** (`HomeView`) **with the list beside it** (24 Oct,
  feedback #3; `SidebarPlan`): in a regular width `ContentView`'s detail is Home
  whenever `selection` is nil, and the split view is `.balanced` there, so the
  list is a column, not a slide-over. Opening a note switches the style to
  `.prominentDetail` and the list goes away (`.detailOnly`); ☰ brings it over
  the page as before, so opening it never rescales a note. The house button
  beside ☰ in a note's header, ⇧⌘H (`goHome`), Delete and closing a note all
  bring Home back with the list showing. The compact stack (iPhone, a folded
  Duo) is unchanged: Home at its root. Folding a Duo from Home gives Home, and
  unfolding onto Home gives the list beside it (`SidebarPlan.showsList`,
  `.stackShowsList`).
  - **The list comes in 400ms after launch** (`SidebarPlan.launchDelay`). A
    split view that *started* with its sidebar visible pinned the main thread
    at 100% CPU, with a blank screen, in the iPad Pro 11-inch simulator (iOS
    27.0 debug build; sampled: AttributeGraph walking a type's layout
    descriptor, and `NoteList.body` re-run from toolbar updates). The unmodified
    build was fine, and so was the list brought in after launch, or over Home
    by ☰. With the list shown after the first layout, `-debug-home` and
    `-debug-first-launch` load at 0% CPU. **The cause isn't understood**; the
    delay is a workaround, and slow hardware may need longer. Storage failed
    takes the same route.
  - **Provisional (Marcus to review):** the sidebar is *shown* on Home, not
    locked: the system's sidebar button (or ⌃⌘S) can still hide it, and it comes
    back on the next Home. In portrait it takes about 320pt of 834 and Home's
    Continue card gets cramped; narrowing the sidebar is the lever. Switching
    style when a note opens rebuilds the split view (and going Home waits for
    the note to shrink into its card before it switches: `ContentView.goHome`,
    `settleHome`, 21 Nov; switched at once, the whole window cross-faded and
    the shrink never showed), so the list's open and
    closed folders reset then (they are `NoteList` state). Checked in the
    simulator, portrait and landscape: Home with the list, a note opened from
    the list, the house button. Not checked: a Duo folding, Stage Manager or a
    narrow Split View, Reduce Motion. No hosted test: a split view in a test
    window showed one navigation bar either way, so the wiring is checked on
    screen and `SidebarOnHomeTests` holds the rules.
  - **Sections are `HomeSections`**, pure, handed every note. Continue is the
    note opened last; with none recorded, or it gone (deleted), the note edited
    last, so Home always has a way back in. Recent is the next 8 by
    `modifiedAt`. Folders are tiles in name order with live counts. `hasNoNotes`
    shows the empty state: no *live* notes, so a store of folders alone, or of
    deleted notes, is empty. The test that a deleted note is in none of it
    fails with `.live` removed (checked 12 Oct).
  - **"Page 3 of 5" is remembered, not computed.** Only a laid-out note knows
    its page count, and laying out a closed note costs what opening it does
    (see Note info). So `NoteMemory.Place` keeps `[page, of]` as of the last
    time the note was read.
  - **The Ink chip is on Continue only.** `Page.drawingData` is external
    storage; reading `isEmpty` loads the file, and Recent has up to 8 cards.
  - **Colours are the grouped pair** (`HomePalette`): light grey with white
    cards, black with dark grey ones, so cards stand out in both. Not the
    page's surround, which is darker than its page in dark.
  - **A card's shadow goes on its shape, in `.background { … .shadow }`.**
    On the stack it shaded the text too (seen in the simulator, light).
  - A tap on a folder tile is `ListRequest.showFolder`: the list opens over
    Home with that folder open and scrolled to.
  - From Template (phase 5) and Import (phase 7) sit beside New Note, in
    both its states.
  - **⇧⌘H is bound but not tried with a real keyboard**: the simulator tools
    can't send chords. Nothing else in `NoteShortcut` uses it, and neither the
    iPad's global shortcuts (⌘H is the Home Screen, ⌘Space, ⌘Tab, ⇧⌘3/4/5) nor
    the Mac menu bar's (⌘H Hide, ⌥⌘H Hide Others) include it. If a device
    shows the system taking it, change `NoteShortcut.home`.
- **`NoteMemory` is per device and keyed by persistent ID**, in `UserDefaults`:
  the note opened last (`lastOpenedNote`) and every note's place
  (`notePlaces`, one dictionary). Not in the model: where someone was reading
  is not an edit, and must not move `modifiedAt`.
  - **Keys must be made with `.sortedKeys`.** `JSONEncoder` writes an object's
    keys in no fixed order, so the same `PersistentIdentifier` gave different
    strings on different calls: places were never found again, and a
    thumbnail's cache name changed between asking and storing, so every
    thumbnail came back blank. Found by `NoteMemoryTests`, after the simulator
    showed it.
  - **Find a note by its key, never by decoding a key into an ID.** A decoded
    ID passed `==` but a `Set` of IDs didn't find it, so pruning forgot every
    place at each launch. `HomeSections` compares `key(for:)`; `prune` builds a
    set of keys.
  - **A new note's ID is temporary until the context saves it**, and a key
    made from one never matches again. `Page.settledID()` saves first, then
    answers; `key(for:)` refuses a temporary ID.
  - Pruned once a launch, with every note's ID (deleted ones too).
- **Reopening at the last page.** `PageDetailView` reads the note's place once
  as it opens and hands `DocumentTextView.resumingAtPage`; `PageView.restore`
  waits for the first layout, as `reveal` does (a search's match wins), lays
  out down to that page as scrolling there would (`DebugLaunch.scroll`'s
  technique, not the whole note) and scrolls to `scrollTop(forPage:)`.
  - **The page reports its own place** through `onReadingPlaceChanged`,
    whenever the page at the top or the page count changes, held back until
    the restore has run: otherwise opening at page 4 first wrote page 1 over
    it. The place is the page at the top edge plus 1pt, since exactly on a
    page's scroll-top the edge is mid-band and rounding could name the page
    before. Written as the reader scrolls, not on closing, so an app killed
    mid-read keeps where it was.
  - A place past a shortened note's end opens at the end, scrolled as far as it
    goes: the last page's top can lie beyond the furthest the view scrolls.
  - Tests check the line at the top against a note laid out from scratch, in
    every mode and orientation, and that the first report is the restored
    page. Layout in those tests is forced a few passes at a time: a window made
    outside the test host's scene has no display link, and the report hooks
    run from layout passes.
- **Thumbnails** (`NoteThumbnail`, `ThumbnailStore`, `NoteThumbnailView`): the
  first page, drawn as the PDF draws a sheet (`PrintedNote`, `NotePDF.drawInk`),
  light, at 0.55 pixels to the page point (449 by 581 for Letter).
  - **Never the whole note.** The printed text view is fed `prefix(of:)`: 80
    paragraphs or 8,000 characters, whichever comes first, clear of what one
    page holds. Measured on the simulator, a 2,000-line note: 9ms with the
    prefix, 333ms without; 40 lines is 4ms. The cost test fails without it.
  - **Ink is drawn at the thumbnail's resolution**, not the PDF's:
    `NotePDF.drawInk` takes `pixelsPerPagePoint`. A sheet's crop at 288 dots
    per inch is 31MB. Only elements touching page 1 are drawn.
  - **Cached in Caches** as `NoteThumbnails-v1/<hash of the ID>-<modifiedAt in
    ms>.png`. A new date is a new name, so no timestamp is read (the privacy
    manifest needs a reason for file timestamps), and the note's older files are
    removed as a new one is written. Bump `NoteThumbnail.version` when a note
    starts looking different for another reason: phase 3's hidden markers
    did (2), step 10's code blocks did (3), code in the light theme on a
    dark device (4, 16 Oct), spans that nest (5, 18 Oct), and underline,
    highlight, quotes and rules (6, 19 Oct).
  - **One per turn of the main actor** (`ThumbnailStore.Gate`, a class: a
    struct held across the gate's suspension was an exclusive-access trap),
    each yielding before it starts; a request cancelled while it waits draws
    nothing. A row that is being edited shows its last picture and waits 600ms
    of quiet before asking for the next.
  - A note whose deletion has been saved is never read (AGENTS.md, drawing
    data): the store checks `modelContext` and `isDeleted` before touching it.
  - macOS draws a placeholder; `PrintedNote` is UIKit.
- **Home polish (31 Oct, Marcus's list from the iPad):**
  - **The toolbar's Search and + are gone beside the list.** Both did what
    the list's own field and "+" do, with the list already beside Home
    (`ask(.searchNotes)` only brought it in and focused the field), and
    Home has a New Note button. Search stays in a compact stack, where the
    list is a screen away (`HomeView.listIsAScreenAway`: the size class,
    not `isCompact`, which a narrow regular width also sets). Settings stays.
  - **"Edited … ago" ticks.** `HomeDate.edited(_:now:)` against a
    `TimelineView(.everyMinute)`'s date; `Text(date, format: .relative)` is
    formatted once and not again. Recent's "Today" is on the same timeline,
    so it turns to "Yesterday" at midnight.
  - **Thumbnails in dark.** The picture is still made once, on white, in the
    light theme (one cached PNG for both appearances, no version bump), and
    shown inverted with the hue turned back half a turn
    (`NoteThumbnailView.DarkPaper`): lightness flips as the dark page flips
    ink (colour.md), so paper goes black like the page (`systemBackground`),
    text white, a code panel dark, a red pen a light red. An approximation:
    saturated colours shift a little against what a real dark render gives.
    A real one would pin `PrintedNote` and the ink to the dark values and
    key the cache by appearance; not done for a 30 by 39 picture.
  - **Folders are notebook covers** (3 Dec 2026, docs/plans/ui-upgrade.md
    U1): an adaptive grid at least `HomeLayout.coverMinimumWidth` wide (150pt,
    140 on a phone, so two across there), the name on up to three lines. The
    cover is the swatch, or a deeper shade where white lettering would be under
    4.5:1 (orange, green); yellow takes dark lettering (`HomeDeskTests`).
    Until then they were tiles going 2 to 4 across by width.
  - **The desk** (U1): Home, the list and the page's surround are the warm
    `Design.desk` with a 24pt dot grid; the date is Home's title, with a line
    of facts under it (notes, folders, edited this week); Continue's thumbnail
    is a paper stack with a sheet behind for each further page, up to two, and
    its languages are coloured chips; Recent is one shelf of pages at Letter
    proportions that scrolls sideways and snaps to a page.
  - **Home as a dashboard** (3 Dec 2026, U5; Marcus asked for Home and the
    sidebar to be reworked heavily, and the hotbar left alone). New Note,
    From Template and Import moved from three large capsules at the foot into
    the header, beside the date (one ＋ menu on a phone, whose tap is New
    Note). Continue shares the first row with a **This Week** panel, a third
    of the width (at least 260pt): a bar for each of the last seven days
    counting the notes last edited that day, today's in the accent, and the
    three languages with the most blocks in notes edited this week
    (`HomeWeek`, pure; the notes are parsed off the main actor, 40 at most).
    The "Open" pill went: the card is the button. Recent replaced the shelf
    with a grid two rows deep and as many pages across as fit at 132pt (104
    on a phone; `HomeLayout.recentColumns`), so it holds up to
    `HomeSections.recentLimit` (now 12). "Show All" reads "All Notes".
    Narrower than 860pt inside the margins (a portrait 13-inch beside the
    list) Continue and This Week stack as on a phone, and Import and From
    Template drop to icons: side by side there, the title broke on every
    word and the buttons wrapped a letter to a line (iPad Pro 13-inch
    simulator, 3 Dec).
  - **Code This Week** (U7): under Recent, the code blocks in the notes
    edited in the past seven days (40 notes at most, parsed off the main
    actor with This Week's languages) as cards, two rows of them at 260pt or
    wider, one column on a phone. A card shows the language, the note, the
    line count and the first four non-blank lines; a tap opens the note, the
    corner button copies the code. Output panels and empty blocks are left
    out. The menu at the heading filters by language. `CodeIndex` is the
    same index a Code library would use (the Study board direction).
  - **The ad is a strip below the page** (shipping.md › Ads).
- **Debug launch:** `-debug-first-launch` and `-debug-home` (see the table).
- **Not checked:** the Pencil; Reduce Motion's fade; the title screen in dark;
  the Home row, a folder tile, Show All and the compact stack's toolbar search by a
  tap; ⇧⌘H; Home on an 11-inch iPad or in portrait; a thumbnail updating after
  an edit on screen; thumbnails of a note with ink on the iPad; the macOS
  Home (it builds).
