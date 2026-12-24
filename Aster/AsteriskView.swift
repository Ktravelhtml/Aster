import SwiftUI
import UIKit

struct AsteriskShape: Shape {
    func path(in rect: CGRect) -> Path {
        let geometry = AsteriskGeometry(rect: rect)
        let vertices = (0..<RadialDirection.count).flatMap { index in
            let points = geometry.points(for: index)
            return [points.near, points.leading, points.trailing]
        }
        return roundedPolygon(vertices, radius: geometry.halfWidth * 0.67)
    }

    private func roundedPolygon(_ vertices: [CGPoint], radius: CGFloat) -> Path {
        var path = Path()
        for index in vertices.indices {
            let vertex = vertices[index]
            let previous = vertices[(index + vertices.count - 1) % vertices.count]
            let next = vertices[(index + 1) % vertices.count]
            let entry = point(from: vertex, toward: previous, distance: radius)
            let exit = point(from: vertex, toward: next, distance: radius)
            if index == 0 { path.move(to: entry) } else { path.addLine(to: entry) }
            path.addQuadCurve(to: exit, control: vertex)
        }
        path.closeSubpath()
        return path
    }

    private func point(from origin: CGPoint, toward target: CGPoint, distance: CGFloat) -> CGPoint {
        let dx = target.x - origin.x
        let dy = target.y - origin.y
        let length = hypot(dx, dy)
        guard length > 0 else { return origin }
        let t = min(distance / length, 0.45)
        return CGPoint(x: origin.x + dx * t, y: origin.y + dy * t)
    }
}

private struct AsteriskGeometry {
    let center: CGPoint
    let length: CGFloat
    let halfWidth: CGFloat

    init(rect: CGRect) {
        let size = min(rect.width, rect.height)
        center = CGPoint(x: rect.midX, y: rect.midY)
        length = size * 0.465
        halfWidth = size * 0.081
    }

    func points(for index: Int) -> (near: CGPoint, leading: CGPoint, trailing: CGPoint) {
        let angle = RadialDirection.angle(for: index)
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: center.x + x * cos(angle) - y * sin(angle),
                    y: center.y + x * sin(angle) + y * cos(angle))
        }
        let valley = halfWidth / tan(RadialDirection.step / 2)
        return (point(valley, -halfWidth), point(length, -halfWidth),
                point(length, halfWidth))
    }
}

struct AsteriskView: View {
    let categories: [Category]
    let diameter: CGFloat
    let selected: Int?
    let isPanelOpen: Bool
    let onSelect: (Int) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            bodyGlass
                .accessibilityHidden(true)

            ForEach(categories.indices, id: \.self) { index in
                let category = categories[index]
                let point = RadialDirection.point(index: index, radius: diameter * 0.365)
                let focused = selected == index
                Button { onSelect(index) } label: {
                    categoryMark(category, focused: focused)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(category.name)
                .accessibilityAddTraits(focused ? .isSelected : [])
                .accessibilityIdentifier("category-\(index)")
                .position(x: diameter / 2 + point.x, y: diameter / 2 + point.y)
            }
        }
        .frame(width: diameter, height: diameter)
        .allowsHitTesting(!isPanelOpen)
        .accessibilityHidden(isPanelOpen)
        .animation(reduceMotion ? DesignTokens.fade : DesignTokens.select, value: selected)
    }

    @ViewBuilder
    private var bodyGlass: some View {
        let shape = AsteriskShape()
        if reduceTransparency {
            shape.fill(Color(uiColor: .tertiarySystemFill))
                .overlay { shape.stroke(.primary.opacity(0.16), lineWidth: 1) }
        } else {
            shape.fill(Color(uiColor: .secondarySystemBackground).opacity(colorScheme == .dark ? 0.55 : 0.72))
                .glassEffect(.regular, in: shape)
        }
    }

    private func categoryMark(_ category: Category, focused: Bool) -> some View {
        let diameter = min(54, max(32, self.diameter * 0.15))
        let tint = Color(asterHex: category.colorHex)
        let foreground = focused ? Color.contrastingForeground(for: category.colorHex) : .primary
        return Image(systemName: category.symbolName)
            .font(.system(size: min(22, max(14, self.diameter * 0.062)), weight: .semibold))
            .foregroundStyle(foreground)
            .frame(width: diameter, height: diameter)
            .background {
                Circle()
                    .fill(tint)
                    .overlay { Circle().strokeBorder(.white.opacity(0.34), lineWidth: 1) }
                    .opacity(focused ? 1 : 0)
                    .scaleEffect(focused || reduceMotion ? 1 : 0.65)
            }
            .frame(minWidth: 48, minHeight: 48)
            .contentShape(Circle())
    }
}
