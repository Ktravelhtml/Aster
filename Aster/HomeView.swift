import SwiftUI
import UIKit

struct HomeView: View {
    let store: LocalStorage
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @ScaledMetric(relativeTo: .caption2) private var rowHeight = 78.0
    @ScaledMetric(relativeTo: .headline) private var headerHeight = 55.0
    @GestureState private var touching = false
    @Namespace private var glass

    @State private var gesture = GestureCoordinator()
    @State private var controllerOffset = CGSize.zero
    @State private var panelIndex: Int?
    @State private var panelVisible = false
    @State private var transitionID = UUID()
    @State private var launchID = UUID()
    @State private var finger: CGPoint?
    @State private var iconFrames: [UUID: CGRect] = [:]
    @State private var photos: [String: UIImage] = [:]
    @State private var photoMisses: Set<String> = []
    @State private var haptics = UISelectionFeedbackGenerator()
    @State private var sheet: EditorSheet?
    @State private var launchFailure: String?

    private var categories: [Category] { store.data.categories }
    private var selected: Int? { panelIndex ?? gesture.direction }
    private var expandedCategory: Category? { panelIndex.map { categories[$0] } }

    private struct EditorSheet: Identifiable {
        let categoryID: UUID?
        var id: String { categoryID?.uuidString ?? "settings" }
    }

    private var photoNames: Set<String> {
        Set(categories.flatMap(\.apps).filter { $0.iconType == .photo }.map(\.iconReference))
    }

    private var loadablePhotos: Set<String> {
        touching ? [] : photoNames
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            GeometryReader { proxy in
                stage(size: proxy.size)
            }
            footer
        }
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
        .sheet(item: $sheet) { route in
            if let categoryID = route.categoryID {
                NavigationStack {
                    AppEditorView(store: store, categoryID: categoryID, app: nil)
                }
            } else {
                SettingsView(store: store)
            }
        }
        .alert("Couldn’t open app", isPresented: Binding(
            get: { launchFailure != nil }, set: { if !$0 { launchFailure = nil } }
        )) {
            Button("OK", role: .cancel) { launchFailure = nil }
        } message: {
            Text("Check the URL or confirm that \(launchFailure ?? "the app") is installed.")
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                reset()
                launchFailure = nil
                sheet = nil
            }
        }
        .onOpenURL { url in
            guard url.scheme == "aster-launcher", url.host == "home" else { return }
            launchID = UUID()
            launchFailure = nil
            sheet = nil
            reset()
        }
        .onChange(of: touching) { _, down in
            guard !down else { return }
            Task { @MainActor in
                await Task.yield()
                if !touching, finger != nil { cancelDrag() }
            }
        }
        .task(id: loadablePhotos) {
            let names = loadablePhotos
            guard !touching else { return }
            photos = photos.filter { names.contains($0.key) }
            photoMisses.formIntersection(names)
            for name in names where photos[name] == nil && !photoMisses.contains(name) {
                guard !Task.isCancelled, !touching else { return }
                let bytes = await IconFiles.shared.read(name)
                guard !Task.isCancelled, !touching else { return }
                if let bytes, let image = UIImage(data: bytes) {
                    photos[name] = image
                } else {
                    photoMisses.insert(name)
                }
            }
        }
    }

    private var header: some View {
        HStack {
            Text("Aster")
                .font(.system(.largeTitle, design: .default, weight: .semibold))
                .tracking(-1.6)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button {
                sheet = EditorSheet(categoryID: nil)
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 19, weight: .medium))
                    .frame(width: 46, height: 46)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .disabled(gesture.phase != .idle || panelIndex != nil)
            .accessibilityLabel("Settings")
            .accessibilityIdentifier("settings")
        }
        .padding(.horizontal, 24)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private var footer: some View {
        VStack(spacing: 5) {
            Text("Slide. Select. Launch.")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
            Text(selected.map { categories[$0].name } ?? "Slide from the center")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .opacity(panelVisible ? 0 : 1)
                .accessibilityHidden(voiceOver || panelVisible)
                .contentTransition(.opacity)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 14)
        .animation(DesignTokens.fade, value: selected)
    }

    private func stage(size: CGSize) -> some View {
        let center = CGPoint(x: size.width / 2, y: size.height * 0.54)
        let diameter = max(0, min(size.width - 30, size.height * 0.88, 356))
        let layout = PanelLayout(size: size, center: center, appCount: expandedCategory?.apps.count ?? 0,
                                 rowHeight: rowHeight, headerHeight: headerHeight)

        return ZStack {
            AsteriskView(categories: categories, diameter: diameter, selected: selected,
                         isPanelOpen: panelIndex != nil) { index in
                guard gesture.open(index) else { return }
                feedback()
                expand(index)
            }
            .position(center)

            if panelIndex != nil {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { close() }
                    .accessibilityHidden(true)
            }

            glassSurface(center: center, layout: layout, diameter: diameter)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            controllerMark
                .position(x: center.x + controllerOffset.width, y: center.y + controllerOffset.height)
                .opacity(panelVisible ? 0 : 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            if panelVisible, let category = expandedCategory {
                CategoryPanelView(category: category, layout: layout, highlightedApp: gesture.highlightedApp,
                                  photos: photos, onFrame: { id, frame in
                    if !panelVisible || panelIndex == nil { return }
                    currentViewport = layout.viewport
                    if frame.isNull { iconFrames.removeValue(forKey: id) }
                    else { iconFrames[id] = frame }
                    if let finger, gesture.tracksApps { updateApp(at: finger, viewport: layout.viewport) }
                }, onClose: close, onAdd: {
                    guard !gesture.tracksApps else { return }
                    close()
                    sheet = EditorSheet(categoryID: category.id)
                }, onLaunch: { app in
                    if gesture.tapApp() { launch(app) }
                })
                .position(layout.center)
                .transition(.opacity)
                .allowsHitTesting(!gesture.tracksApps)
                .accessibilityHidden(gesture.tracksApps)
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isModal)
            }

            // The hit target keeps its identity and position throughout both drag phases.
            Color.clear
                .frame(width: DesignTokens.controller + 12, height: DesignTokens.controller + 12)
                .contentShape(Circle())
                .gesture(drag(center: center, layout: layout))
                .position(center)
                .allowsHitTesting(gesture.allowsCenterGesture && !voiceOver)
                .accessibilityHidden(true)
        }
        .frame(width: size.width, height: size.height)
        .coordinateSpace(name: DesignTokens.stage)
    }

    private func glassSurface(center: CGPoint, layout: PanelLayout, diameter: CGFloat) -> some View {
        let tint = selected.map { Color(asterHex: categories[$0].colorHex) }
        let style = Glass.regular.tint(tint?.opacity(panelVisible ? 0.19 : 0.26))
        let morph = panelVisible && !reduceMotion
        let size = panelVisible ? CGSize(width: layout.width, height: layout.height) :
            CGSize(width: DesignTokens.controller, height: DesignTokens.controller)
        let corner = panelVisible ? DesignTokens.panelRadius : DesignTokens.controller / 2
        let location = panelVisible ? layout.center : CGPoint(x: center.x + controllerOffset.width,
                                                              y: center.y + controllerOffset.height)
        let shape = RoundedRectangle(cornerRadius: corner)

        return GlassEffectContainer(spacing: 38) {
            ZStack {
                if let selected, !reduceMotion, !reduceTransparency {
                    let projection = RadialDirection.point(index: selected, radius: diameter * 0.24)
                    Color.clear
                        .frame(width: morph ? 40 : max(40, diameter * 0.34), height: 39)
                        .glassEffect(style, in: Capsule())
                        .glassEffectID("arm", in: glass)
                        .rotationEffect(.radians(Double(RadialDirection.angle(for: selected))))
                        .position(x: morph ? layout.center.x : center.x + projection.x,
                                  y: morph ? layout.center.y : center.y + projection.y)
                        .opacity(morph ? 0 : 1)
                }

                if reduceMotion {
                    glassMaterial(shape: RoundedRectangle(cornerRadius: DesignTokens.controller / 2),
                                  size: CGSize(width: DesignTokens.controller, height: DesignTokens.controller),
                                  tint: nil, interactive: true)
                        .position(center)
                        .opacity(panelVisible ? 0 : 1)
                    if panelVisible {
                        glassMaterial(shape: shape, size: size, tint: tint, interactive: false)
                            .position(layout.center)
                            .transition(.opacity)
                    }
                } else {
                    glassMaterial(shape: shape, size: size, tint: tint, interactive: !panelVisible)
                        .glassEffectID("controller", in: glass)
                        .position(location)
                }
            }
        }
    }

    @ViewBuilder
    private func glassMaterial(shape: RoundedRectangle, size: CGSize, tint: Color?, interactive: Bool) -> some View {
        if reduceTransparency {
            shape.fill(Color(uiColor: .secondarySystemBackground))
                .overlay { shape.strokeBorder(tint ?? .primary.opacity(0.15), lineWidth: 1) }
                .frame(width: size.width, height: size.height)
        } else {
            Color.clear
                .frame(width: size.width, height: size.height)
                .glassEffect(.regular.tint(tint?.opacity(interactive ? 0.50 : 0.19)).interactive(interactive), in: shape)
        }
    }

    private var controllerMark: some View {
        Circle().strokeBorder(.primary.opacity(0.8), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [1, 4]))
            .frame(width: 20, height: 20)
    }

    private func drag(center: CGPoint, layout: PanelLayout) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(DesignTokens.stage))
            .updating($touching) { _, active, _ in active = true }
            .onChanged { value in
                if finger == nil, store.data.preferences.hapticsEnabled { haptics.prepare() }
                finger = value.location
                if gesture.tracksApps {
                    updateApp(at: value.location, viewport: layout.viewport)
                } else {
                    updateDirection(at: value.location, center: center)
                }
            }
            .onEnded { value in
                let app = gesture.tracksApps ? appAt(value.location, viewport: layout.viewport) : nil
                if !gesture.tracksApps {
                    updateDirection(at: value.location, center: center, allowLock: false)
                }
                finger = nil
                switch gesture.endDrag(over: app?.id) {
                case let .expand(index): expand(index)
                case .collapse: returnController()
                case .launch:
                    if let app { launch(app) }
                case .none: break
                }
            }
    }

    private func updateDirection(at position: CGPoint, center: CGPoint, allowLock: Bool = true) {
        guard gesture.allowsCenterGesture, !gesture.tracksApps else { return }
        let vector = CGPoint(x: position.x - center.x, y: position.y - center.y)
        let distance = hypot(vector.x, vector.y)
        let multiplier = distance > 0 ? min(0.68, 78 / distance) : 0
        if !reduceMotion {
            controllerOffset = CGSize(width: vector.x * multiplier, height: vector.y * multiplier)
        }
        let previous = gesture.direction
        switch gesture.dragDirection(vector, quick: allowLock && store.data.preferences.quickLaunchEnabled) {
        case let .expand(index):
            if previous != index { feedback() }
            expand(index)
        default:
            if let current = gesture.direction, current != previous { feedback() }
        }
    }

    // Compute against the current category. The recognizer can retain the original layout
    // closure, so its captured viewport is only used while the grid has no frames.
    private func appAt(_ point: CGPoint, viewport: CGRect) -> LauncherApp? {
        guard let category = expandedCategory, (currentViewport ?? viewport).contains(point) else { return nil }
        return category.apps.first { iconFrames[$0.id]?.contains(point) == true }
    }

    @State private var currentViewport: CGRect?

    private func updateApp(at position: CGPoint, viewport: CGRect) {
        let previous = gesture.highlightedApp
        gesture.dragApp(appAt(position, viewport: viewport)?.id)
        if let current = gesture.highlightedApp, current != previous { feedback() }
    }

    private func expand(_ index: Int) {
        let id = UUID()
        transitionID = id
        iconFrames.removeAll()
        currentViewport = nil
        withAnimation(reduceMotion ? DesignTokens.fade : DesignTokens.expand) {
            panelIndex = index
            panelVisible = true
        } completion: {
            guard transitionID == id else { return }
            gesture.didExpand(index)
        }
    }

    private func close() {
        guard gesture.close() else { return }
        let id = UUID()
        transitionID = id
        withAnimation(reduceMotion ? DesignTokens.fade : DesignTokens.collapse) {
            panelVisible = false
            controllerOffset = .zero
        } completion: {
            guard transitionID == id else { return }
            panelIndex = nil
            currentViewport = nil
            iconFrames.removeAll()
            gesture.didCollapse()
        }
    }

    private func returnController() {
        withAnimation(reduceMotion ? DesignTokens.fade : DesignTokens.collapse) {
            controllerOffset = .zero
        }
    }

    private func cancelDrag() {
        finger = nil
        gesture.cancelDrag()
        if panelIndex == nil { returnController() }
    }

    private func launch(_ app: LauncherApp) {
        let id = UUID()
        launchID = id
        withAnimation(reduceMotion ? DesignTokens.fade : DesignTokens.collapse) {
            panelVisible = false
            controllerOffset = .zero
        }
        Task { @MainActor in
            let opened = await AppLauncher.launch(app.launchURL, fallback: app.browserFallbackURL)
            guard launchID == id else { return }
            reset()
            if !opened, scenePhase == .active { launchFailure = app.name }
        }
    }

    private func reset() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            transitionID = UUID()
            gesture.reset()
            controllerOffset = .zero
            panelIndex = nil
            panelVisible = false
            finger = nil
            currentViewport = nil
            iconFrames.removeAll()
        }
    }

    private func feedback() {
        guard store.data.preferences.hapticsEnabled else { return }
        haptics.selectionChanged()
        haptics.prepare()
    }
}
