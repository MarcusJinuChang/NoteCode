import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The surface the floating bars are drawn on: the hotbar, its options rows,
/// the code keys row and the window control. Liquid Glass since 3 Dec 2026
/// (Marcus: "glass on floating bars only", docs/plans/ui-upgrade.md), which
/// undoes 1.0's W4 for the controls that float over the page; the page, cards
/// and code panels stay solid. `uiColor` and `edge` remain for the few solid
/// surfaces that still want the old bar tone.
enum BarMaterial {
    #if canImport(UIKit)
    /// A step off the page in both appearances: white on a light page's
    /// grey surround, the elevated grey on a dark one.
    static let uiColor = UIColor.secondarySystemBackground
    static let uiEdge = UIColor.separator
    #endif

    static let fill = Color(uiColor: BarMaterial.uiColor)
    static let edge = Color(uiColor: BarMaterial.uiEdge)
}

extension View {
    /// Draws the view on a floating bar's glass, in `shape`. Regular glass, not
    /// clear: the bars float over text and ink, not over media. Reduce
    /// Transparency, Increase Contrast and the reader's tint setting are the
    /// system's to apply.
    func barMaterial<S: Shape>(in shape: S) -> some View {
        glassEffect(.regular, in: shape)
    }

    /// Dims a bar the way a sheet dims the page beside it: black at 0.2, the
    /// page's own dimming measured off a screenshot (white to 203). The bars
    /// stayed bright behind Settings (31 Oct review; seen on the iPad Pro
    /// 13-inch simulator, iOS 27.0), so they dim themselves.
    func dimsWhenCovered<S: InsettableShape>(_ isCovered: Bool, in shape: S) -> some View {
        overlay {
            shape.fill(Color.black.opacity(isCovered ? 0.2 : 0))
                .allowsHitTesting(false)
                .animation(.easeOut(duration: 0.25), value: isCovered)
        }
    }
}

extension EnvironmentValues {
    /// Whether a sheet the window presents (Settings, Export All) is over the
    /// page (`dimsWhenCovered`).
    @Entry var coveredBySheet = false
}
