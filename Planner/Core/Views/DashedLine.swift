//
//  DashedLine.swift
//  Planner
//
//  Created by Alex Green on 11/28/26.
//

import SwiftUI

/// A horizontal dashed line, a single pixel thick by default, that fills the available width.
struct DashedLineView<S: ShapeStyle>: View {
    private let style: S
    private let lineWidth: CGFloat?
    private let dash: [CGFloat]

    init(
        _ style: S = .tertiary,
        lineWidth: CGFloat? = nil,
        dash: [CGFloat] = [2, 6]
    ) {
        self.style = style
        self.lineWidth = lineWidth
        self.dash = dash
    }

    @Environment(\.displayScale) private var displayScale

    /// Defaults to one pixel.
    private var resolvedLineWidth: CGFloat {
        lineWidth ?? 1 / displayScale
    }

    // MARK: - Body

    var body: some View {
        HorizontalLine()
            .stroke(
                style,
                style: StrokeStyle(
                    lineWidth: resolvedLineWidth,
                    dash: dash
                )
            )
            .frame(height: resolvedLineWidth)
    }
}

// MARK: - Shape

/// A straight line through the vertical center of its frame.
private struct HorizontalLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}
