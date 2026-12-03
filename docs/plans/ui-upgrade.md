# UI upgrade: the lab notebook (plan)

**What this is.** The plan for the December 2026 redesign: goal, cut line,
phases. **Read it when** starting any step of it. **Last checked:** 3 Dec 2026.

| | |
|---|---|
| Status | building (phase 1) |
| Appetite | Phase 1: 2 weeks, 3 to 17 Dec 2026, during Marcus's finals. Later phases get their own appetite |
| Design note | `design/home-the-title-screen-thumbnails-reopening.md` (Home), `design/colour.md` (desk tokens) |
| Plan page | <https://claude.ai/artifact/GSA3NaR53LXiyaSqgPCJsK> (mock-ups and sources) |

## Goal

NoteCode looks like one designed thing, paper on a desk where code and
handwriting share the page, instead of a page inside system chrome; a tester
opening Home should notice the difference in the first second.

## Why it read as bland

From the code, 3 Dec: every bar is one opaque grey (`BarMaterial`); the
surround is the system's blue-grey; Home's cards are plain rectangles; the
app has four haptic calls; nothing moves except the note's zoom to and from
Home.

## Not in this plan

- New fonts bundled with the app. SF Pro and SF Mono only.
- A user-chosen colour for every surface. Themes are curated wholes (phase 3).
- Anything that changes the stored model. Paper styles use the existing
  `Page.paperStyle`, which iCloud sync on model version 1 keeps for good.

## Inspiration, and what each gave

Linear (glass only on the floating layer; a dimmer sidebar; warmer greys),
(Not Boring) apps (layered feedback on one small action), Things 3 (many small
touches; colour in splashes), Bear 2 (curated whole themes), Noteshelf
(notebook covers, stationery without clutter), Muse (a canvas that grows right
and down, off-screen markers), Goodnotes 6 and 7 (compact playful icons beat
realistic ones; never move tools under people's hands), iOS 27 (glass with a
tint slider; no opt-out), the 2026 Design Awards (Moonlitt, Tide Guide). The
plan page links each.

## Tokens

`NoteCode/Shared/Design/`: the desk (`#ECE8E1` / `#1C1B19`), cards, the
desk's dots, `paperShadow()`, the metadata voice (SF Mono), two springs
(`snappy`, `gentle`) that honour Reduce Motion, `PressableCardStyle`, and
each language's colour (`CodeLanguage.colorHex`).

## Phases

| Phase | Steps | Repo |
|---|---|---|
| 1 | Tokens; the desk behind Home, the list and the page; Home as a desk (date title, facts line, Continue as a paper stack with language chips, Recent as a shelf of pages, folders as notebook covers); the code block header; haptics and springs on check, mode, tool and copy; paper styles return | public |
| 2 | Home as a dashboard and the sidebar as navigation, with a notebook as a page of its own (Marcus, 3 Dec: rework Home and the sidebar heavily, keep the hotbar's design; glass on floating bars only); text alignment with the ink-anchoring probe | public |
| 3 | Curated themes (Paper, Graphite, Midnight, Ember) with syntax palettes; the live title screen; the iCloud sync surface (pill, first sync, conflict toast); a layered iOS 27 icon | public, sync in App Store |
| 4 | Canvas notes (infinite canvas as a second kind of note); the object system's selection UI | public |
| 5 | A Continue widget, Spotlight and App Intents; the Mac editor on the same tokens | public |

## Steps (phase 1)

| ID | Step | Done when | PR |
|---|---|---|---|
| U1 | Tokens, the desk, Home as a desk | Home seen in light and dark on an iPad and a phone simulator | |
| U2 | Code block header, haptics and springs | A block's header and Run seen; check, mode, tool and copy feel distinct on a device | |
| U3 | Paper styles return (vector, per the old design note) | Dots, grid and lined seen in all three view modes at three zooms, with no drift | |
| U5 | Home as a dashboard: actions in the header, Continue beside This Week, Recent as a two-row grid | Home in light and dark on a 13-inch and an 11-inch iPad and a phone; the week's bars against the notes' dates | |
| U7 | The code index (`CodeIndex`): every block in every note, searchable and filtered by language; on Home as Code This Week. The first piece of the Study board direction (https://claude.ai/artifact/Uhp5Bbs2DV5RSmoK4LteWY) | Home with a week of code in four languages; the filter; copy; a tap opens the note | |

## Docs this changes

`features.md` › Home; `design/home-…md` › folder tiles; `design/colour.md`
gains the desk; the iPad checklist gets the redesign's lines.
