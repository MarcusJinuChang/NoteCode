//
//  Haptics.swift
//  NoteCode
//
//  The small taps the app gives.
//

#if canImport(UIKit)

import UIKit

/// The app's haptics that aren't SwiftUI's `sensoryFeedback` (the dock's snap
/// is, on the hotbar). A seam rather than a call at each site, so a test can
/// see that a copy tapped without a Taptic Engine to feel it.
@MainActor
enum Haptics {

    /// A light tap when a code block is copied, by its button, the edit menu
    /// or ⇧⌘C.
    static var copyBlock: () -> Void = {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    /// A firmer tap when a code block's Run is pressed: the block's main
    /// action, so it feels heavier than copying (docs/plans/ui-upgrade.md U2).
    static var run: () -> Void = {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    /// A crisp click when a checkbox is ticked or cleared by a tap.
    static var checkBox: () -> Void = {
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.8)
    }
}

#endif
