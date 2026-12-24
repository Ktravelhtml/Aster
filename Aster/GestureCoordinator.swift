import Foundation

enum RadialDirection {
    static let count = 6
    static let step = CGFloat.pi / 3
    static let initialAngle = -CGFloat.pi / 2
    static let entryRadius: CGFloat = 30
    static let cancelRadius: CGFloat = 21
    static let lockRadius: CGFloat = 90
    static let boundaryMargin: CGFloat = 8 * .pi / 180

    static func angle(for index: Int) -> CGFloat {
        initialAngle + CGFloat(index) * step
    }

    static func point(index: Int, radius: CGFloat) -> CGPoint {
        CGPoint(x: cos(angle(for: index)) * radius, y: sin(angle(for: index)) * radius)
    }

    static func selection(at vector: CGPoint, retaining previous: Int?) -> Int? {
        let distance = hypot(vector.x, vector.y)
        guard distance >= (previous == nil ? entryRadius : cancelRadius) else { return nil }
        let angle = atan2(vector.y, vector.x)
        if let previous {
            let difference = angle - Self.angle(for: previous)
            if abs(atan2(sin(difference), cos(difference))) <= step / 2 + boundaryMargin {
                return previous
            }
        }
        let sector = Int(((angle - initialAngle) / step).rounded())
        return (sector % count + count) % count
    }
}

struct GestureCoordinator {
    enum Phase: Equatable {
        case idle, dragging, categoryHighlighted(Int)
        case expanding(Int, tracking: Bool)
        case expanded(Int, tracking: Bool)
        case appHighlighted(Int, UUID)
        case launching, collapsing
    }

    enum Outcome: Equatable {
        case none, expand(Int), collapse, launch(UUID)
    }

    private(set) var phase: Phase = .idle

    var tracksApps: Bool {
        switch phase {
        case .expanding(_, true), .expanded(_, true), .appHighlighted: true
        default: false
        }
    }

    var direction: Int? {
        if case let .categoryHighlighted(index) = phase { return index }
        return nil
    }

    var highlightedApp: UUID? {
        if case let .appHighlighted(_, id) = phase { return id }
        return nil
    }

    var allowsCenterGesture: Bool {
        switch phase {
        case .idle, .dragging, .categoryHighlighted: true
        default: tracksApps
        }
    }

    mutating func dragDirection(_ vector: CGPoint, quick: Bool) -> Outcome {
        switch phase {
        case .idle, .dragging, .categoryHighlighted: break
        default: return .none
        }
        guard let index = RadialDirection.selection(at: vector, retaining: direction) else {
            phase = .dragging
            return .none
        }
        if quick, hypot(vector.x, vector.y) >= RadialDirection.lockRadius {
            phase = .expanding(index, tracking: true)
            return .expand(index)
        }
        phase = .categoryHighlighted(index)
        return .none
    }

    mutating func dragApp(_ id: UUID?) {
        switch phase {
        case let .expanding(index, true):
            if let id { phase = .appHighlighted(index, id) }
        case let .expanded(index, true), let .appHighlighted(index, _):
            phase = id.map { .appHighlighted(index, $0) } ?? .expanded(index, tracking: true)
        default: break
        }
    }

    mutating func endDrag(over app: UUID?) -> Outcome {
        switch phase {
        case let .categoryHighlighted(index):
            phase = .expanding(index, tracking: false)
            return .expand(index)
        case .dragging:
            phase = .idle
            return .collapse
        case let .expanding(index, true), let .expanded(index, true), let .appHighlighted(index, _):
            if let app {
                phase = .launching
                return .launch(app)
            }
            phase = .expanded(index, tracking: false)
            return .none
        default: return .none
        }
    }

    mutating func cancelDrag() {
        switch phase {
        case .dragging, .categoryHighlighted:
            phase = .idle
        case let .expanding(index, true), let .expanded(index, true), let .appHighlighted(index, _):
            phase = .expanded(index, tracking: false)
        default: break
        }
    }

    mutating func open(_ index: Int) -> Bool {
        guard phase == .idle else { return false }
        phase = .expanding(index, tracking: false)
        return true
    }

    mutating func didExpand(_ index: Int) {
        guard case let .expanding(current, tracking) = phase, current == index else { return }
        phase = .expanded(index, tracking: tracking)
    }

    mutating func tapApp() -> Bool {
        switch phase {
        case .expanded(_, false), .expanding(_, false):
            phase = .launching
            return true
        default: return false
        }
    }

    mutating func close() -> Bool {
        switch phase {
        case .expanded(_, false), .expanding(_, false):
            phase = .collapsing
            return true
        default: return false
        }
    }

    mutating func didCollapse() {
        if phase == .collapsing { reset() }
    }

    mutating func reset() { phase = .idle }
}
