import SwiftUI
import UIKit

struct PanelLayout {
    let center: CGPoint
    let width: CGFloat
    let height: CGFloat
    let columns: Int
    let rowHeight: CGFloat
    let headerHeight: CGFloat
    let gridHeight: CGFloat
    let scrolls: Bool

    init(size: CGSize, center: CGPoint, appCount: Int, rowHeight: CGFloat, headerHeight: CGFloat) {
        width = min(max(0, size.width - 24), 480)
        columns = width >= 353 ? 4 : 3
        self.rowHeight = rowHeight
        self.headerHeight = headerHeight
        let rows = max(1, (appCount + columns - 1) / columns)
        let available = max(1, size.height - headerHeight - 42)
        let natural = appCount == 0 ? max(56, rowHeight * 0.65) : CGFloat(rows) * rowHeight
        gridHeight = min(natural, available)
        height = headerHeight + gridHeight + 16
        scrolls = natural > available
        let minY = height / 2 + 8
        self.center = CGPoint(x: center.x, y: max(minY, min(center.y, size.height - minY)))
    }

    var viewport: CGRect {
        CGRect(x: center.x - width / 2, y: center.y - height / 2 + headerHeight,
               width: width, height: gridHeight)
    }
}

struct CategoryPanelView: View {
    let category: Category
    let layout: PanelLayout
    let highlightedApp: UUID?
    let photos: [String: UIImage]
    let onFrame: (UUID, CGRect) -> Void
    let onClose: () -> Void
    let onAdd: () -> Void
    let onLaunch: (LauncherApp) -> Void
    @AccessibilityFocusState private var titleFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Label(category.name, systemImage: category.symbolName)
                    .font(.headline)
                    .lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($titleFocused)
                Spacer(minLength: 0)
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .background(.primary.opacity(0.09), in: Circle().inset(by: 6))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close category")
                .accessibilityIdentifier("close-category")
            }
            .padding(.horizontal, 14)
            .frame(height: layout.headerHeight)
            if category.apps.isEmpty {
                Button(action: onAdd) {
                    Label("Add App", systemImage: "plus")
                        .font(.callout.weight(.semibold))
                        .padding(.horizontal, 18)
                        .frame(minHeight: 44)
                        .background(.primary.opacity(0.09), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("add-app")
                .frame(height: layout.gridHeight)
            } else if layout.scrolls {
                ScrollView {
                    grid
                }
                .frame(height: layout.gridHeight)
                .accessibilityIdentifier("app-scroll")
            } else {
                grid.frame(height: layout.gridHeight)
            }
            Spacer(minLength: 16)
        }
        .frame(width: layout.width, height: layout.height)
        .background(.clear, in: RoundedRectangle(cornerRadius: DesignTokens.panelRadius))
        .accessibilityAction(.escape, onClose)
        .onAppear { titleFocused = true }
    }

    private var grid: some View {
        AppGridView(apps: category.apps, columns: layout.columns, rowHeight: layout.rowHeight,
                    highlightedApp: highlightedApp, tint: Color(asterHex: category.colorHex),
                    photos: photos, onFrame: onFrame, onLaunch: onLaunch)
        .padding(.horizontal, 10)
    }
}

struct AppGridView: View {
    let apps: [LauncherApp]
    let columns: Int
    let rowHeight: CGFloat
    let highlightedApp: UUID?
    let tint: Color
    let photos: [String: UIImage]
    let onFrame: (UUID, CGRect) -> Void
    let onLaunch: (LauncherApp) -> Void
    var body: some View {
        let column = GridItem(.flexible(), spacing: 2)
        LazyVGrid(columns: Array(repeating: column, count: columns), spacing: 0) {
            ForEach(apps) { app in
                AppTile(app: app, rowHeight: rowHeight, highlighted: highlightedApp == app.id,
                        tint: tint, photo: photos[app.iconReference],
                        onFrame: { onFrame(app.id, $0) }, onLaunch: { onLaunch(app) })
            }
        }
    }
}

private struct AppTile: View {
    let app: LauncherApp
    let rowHeight: CGFloat
    let highlighted: Bool
    let tint: Color
    let photo: UIImage?
    let onFrame: (CGRect) -> Void
    let onLaunch: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: onLaunch) {
            VStack(spacing: 5) {
                icon
                    .padding(3)
                    .onGeometryChange(for: CGRect.self) { proxy in
                        proxy.frame(in: .named(DesignTokens.stage))
                    } action: { rect in
                        onFrame(rect)
                    }
                Text(app.name)
                    .font(.caption2.weight(.medium))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 2)
            }
            .frame(maxWidth: .infinity)
            .frame(height: rowHeight, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(app.name)
        .accessibilityAddTraits(highlighted ? .isSelected : [])
        .accessibilityIdentifier("app-\(app.name)")
        .onDisappear { onFrame(.null) }
        .animation(reduceMotion ? DesignTokens.fade : DesignTokens.select, value: highlighted)
    }

    private var icon: some View {
        let shape = RoundedRectangle(cornerRadius: 13)
        let border = Color.primary.opacity(highlighted ? 1 : 0.09)
        return ZStack {
            shape.fill(Color(uiColor: .secondarySystemBackground))
            shape.fill(tint.opacity(highlighted ? 0.49 : 0.18))
            if app.iconType == .photo, let photo {
                Image(uiImage: photo).resizable().scaledToFill()
            } else {
                Image(systemName: app.iconType == .symbol ? app.iconReference : "photo")
                    .font(.system(size: 22, weight: .medium))
            }
        }
        .frame(width: 47, height: 47)
        .clipShape(shape)
        .overlay { shape.strokeBorder(border, lineWidth: highlighted ? 2 : 1) }
        .scaleEffect(highlighted && !reduceMotion ? 1.1 : 1)
    }
}
