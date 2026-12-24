import SwiftUI

struct AsteriskShape: Shape {
    func path(in rect: CGRect) -> Path {
        let geometry = AsteriskGeometry(rect: rect)
        let vertices = (0..<RadialDirection.count).flatMap { index in
            let points = geometry.points(for: index)
            return [points.near, points.leading, points.trailing]
        }
        return roundedPolygon(vertices, radius: geometry.halfWidth * 0.33)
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
        halfWidth = size * 0.098
    }

    func points(for index: Int) -> (near: CGPoint, leading: CGPoint, trailing: CGPoint, far: CGPoint) {
        let angle = RadialDirection.angle(for: index)
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: center.x + x * cos(angle) - y * sin(angle),
                    y: center.y + x * sin(angle) + y * cos(angle))
        }
        let valley = halfWidth / tan(RadialDirection.step / 2)
        return (point(valley, -halfWidth), point(length, -halfWidth),
                point(length, halfWidth), point(valley, halfWidth))
    }
}

private struct ArmFill: Shape {
    let index: Int

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let angle = RadialDirection.angle(for: index)
        let radius = hypot(rect.width, rect.height)
        func boundary(at offset: CGFloat) -> CGPoint {
            CGPoint(x: center.x + cos(angle + offset) * radius,
                    y: center.y + sin(angle + offset) * radius)
        }
        return Path { path in
            path.move(to: center)
            path.addLine(to: boundary(at: -RadialDirection.step / 2))
            path.addLine(to: boundary(at: RadialDirection.step / 2))
            path.closeSubpath()
        }
    }
}

struct AsteriskView: View {
    let categories: [Category]
    let diameter: CGFloat
    let selected: Int?
    let isPanelOpen: Bool
    let onSelect: (Int) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let selected, !reduceMotion {
                let point = RadialDirection.point(index: selected, radius: diameter * 0.246)
                RoundedRectangle(cornerRadius: diameter * 0.035)
                    .fill(Color(asterHex: categories[selected].colorHex))
                    .frame(width: diameter * 0.46, height: diameter * 0.207)
                    .rotationEffect(.radians(Double(RadialDirection.angle(for: selected))))
                    .position(x: diameter / 2 + point.x, y: diameter / 2 + point.y)
                    .transition(.scale(scale: 0.96).combined(with: .opacity))
                    .accessibilityHidden(true)
            }
            ZStack {
                AsteriskShape().fill(Color(asterHex: categories[0].colorHex))
                ForEach(categories.indices, id: \.self) { index in
                    ArmFill(index: index)
                        .fill(Color(asterHex: categories[index].colorHex))
                        .overlay {
                            if let selected, selected != index {
                                ArmFill(index: index).fill(.background.opacity(0.25))
                            }
                        }
                }
            }
            .clipShape(AsteriskShape())
            .accessibilityHidden(true)

            ForEach(categories.indices, id: \.self) { index in
                let category = categories[index]
                let point = RadialDirection.point(index: index, radius: diameter * 0.365)
                Button { onSelect(index) } label: {
                    Image(systemName: category.symbolName)
                        .font(.system(size: min(25, max(15, diameter * 0.069)), weight: .semibold))
                        .foregroundStyle(Color.contrastingForeground(for: category.colorHex))
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                        .scaleEffect(!reduceMotion && selected == index ? 1.12 : 1)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(category.name)
                .accessibilityAddTraits(selected == index ? .isSelected : [])
                .accessibilityIdentifier("category-\(index)")
                .position(x: diameter / 2 + point.x, y: diameter / 2 + point.y)
            }
        }
        .frame(width: diameter, height: diameter)
        .allowsHitTesting(!isPanelOpen)
        .accessibilityHidden(isPanelOpen)
        .animation(reduceMotion ? DesignTokens.fade : DesignTokens.select, value: selected)
    }
}
