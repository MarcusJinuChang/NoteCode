//
//  InkNib.swift
//  NoteCode
//
//  The hotbar's ink tools drawn as the things they are: a pen, a
//  highlighter, an eraser and a lasso standing in the bar, each pen tipped
//  with the ink it draws in, the picked one raised toward the page (the
//  December 2026 redesign, docs/plans/ui-upgrade.md, phase 2's hotbar
//  island). Goodnotes' and PencilKit's tool pickers draw their tools the same
//  way, so the picked tool and its colour read at a glance without looking.
//

#if canImport(UIKit)

import SwiftUI

/// One ink tool's face on the hotbar.
struct InkNib: View {
    var kind: InkToolKind
    /// The ink the tip is painted in, for the pen and the highlighter.
    var ink: Color?
    var isSelected: Bool
    /// The page's side of the bar, which the nib points to and rises toward.
    var pointing: Edge = .top

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.isEnabled) private var isEnabled

    /// How far the picked tool stands out of the row, in points.
    static let raise: CGFloat = 6
    /// The barrel's length; the tip adds to it.
    static let barrel: CGFloat = 20

    /// How far a tool is lifted toward the page.
    static func lift(isSelected: Bool) -> CGFloat {
        isSelected ? raise : 0
    }

    /// How far a nib pointing to `edge` is turned from pointing up.
    static func turn(toward edge: Edge) -> Angle {
        switch edge {
        case .top:      .zero
        case .trailing: .degrees(90)
        case .bottom:   .degrees(180)
        case .leading:  .degrees(-90)
        }
    }

    private var edgeWidth: CGFloat { contrast == .increased ? 1.25 : 0.75 }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            tip
            barrelBody
        }
        // Standing on the bar's far edge, the picked one lifted.
        .frame(width: Hotbar.buttonSide, height: Hotbar.buttonSide - 4)
        .offset(y: 4 - Self.lift(isSelected: isSelected))
        .frame(width: Hotbar.buttonSide, height: Hotbar.buttonSide)
        .clipped()
        .rotationEffect(Self.turn(toward: pointing))
        .opacity(isEnabled ? 1 : 0.3)
        .contentShape(.rect)
    }

    // MARK: Pieces

    private var bodyWidth: CGFloat {
        switch kind {
        case .pen, .lasso: 11
        case .highlighter: 15
        case .eraser:      16
        }
    }

    private var barrelFill: some ShapeStyle {
        Color(uiColor: .tertiarySystemFill)
    }

    private var barrelBody: some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: kind == .eraser ? 3 : 1.5,
            bottomLeadingRadius: 0, bottomTrailingRadius: 0,
            topTrailingRadius: kind == .eraser ? 3 : 1.5,
            style: .continuous
        )
        return shape
            .fill(barrelFill)
            .overlay {
                // The band at the barrel's neck, in the ink, so even a pen
                // seen from the side says what colour it's loaded with.
                if let ink, kind != .eraser {
                    VStack(spacing: 0) {
                        Rectangle().fill(ink).frame(height: 3)
                        Spacer(minLength: 0)
                    }
                }
            }
            .overlay { shape.stroke(.primary.opacity(0.35), lineWidth: edgeWidth) }
            .frame(width: bodyWidth, height: Self.barrel)
    }

    @ViewBuilder
    private var tip: some View {
        switch kind {
        case .pen:
            NibTip(kind: .pen)
                .fill(ink ?? .primary)
                .overlay { NibTip(kind: .pen).stroke(.primary.opacity(0.35), lineWidth: edgeWidth) }
                .frame(width: bodyWidth, height: 12)
        case .highlighter:
            NibTip(kind: .highlighter)
                .fill(ink ?? .yellow)
                .overlay { NibTip(kind: .highlighter).stroke(.primary.opacity(0.35), lineWidth: edgeWidth) }
                .frame(width: bodyWidth, height: 9)
        case .eraser:
            // The rubber end, pink as erasers are, rounded from use.
            UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 0,
                                   bottomTrailingRadius: 0, topTrailingRadius: 4,
                                   style: .continuous)
                .fill(Color(red: 0.93, green: 0.55, blue: 0.58))
                .overlay {
                    UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 0,
                                           bottomTrailingRadius: 0, topTrailingRadius: 4,
                                           style: .continuous)
                        .stroke(.primary.opacity(0.35), lineWidth: edgeWidth)
                }
                .frame(width: bodyWidth, height: 8)
        case .lasso:
            // A plain grey tip, and the dashed loop it draws beside it.
            NibTip(kind: .pen)
                .fill(.secondary)
                .frame(width: bodyWidth, height: 10)
                .overlay(alignment: .topTrailing) {
                    Circle()
                        .stroke(.tint, style: StrokeStyle(lineWidth: 1.25, dash: [2.2, 1.8]))
                        .frame(width: 11, height: 11)
                        .offset(x: 11, y: -4)
                }
        }
    }
}

/// A tip, in a rect as wide as the barrel: a cone to a point for the pen, a
/// chisel cut on the slant for the highlighter.
struct NibTip: Shape {
    var kind: InkToolKind

    func path(in rect: CGRect) -> Path {
        var path = Path()
        switch kind {
        case .highlighter:
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.18, y: rect.minY + rect.height * 0.35))
            path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.18, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        default:
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.midX - 1, y: rect.minY + 1),
                              control: CGPoint(x: rect.minX + rect.width * 0.2, y: rect.minY + rect.height * 0.35))
            path.addQuadCurve(to: CGPoint(x: rect.midX + 1, y: rect.minY + 1),
                              control: CGPoint(x: rect.midX, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY),
                              control: CGPoint(x: rect.maxX - rect.width * 0.2, y: rect.minY + rect.height * 0.35))
        }
        path.closeSubpath()
        return path
    }
}

extension Edge {
    /// The page's side of a bar docked at `dock`: the way its tools point.
    static func pageSide(of dock: HotbarDock) -> Edge {
        switch dock {
        case .bottom: .top
        case .left:   .trailing
        case .right:  .leading
        }
    }
}

#endif
