import SwiftUI

enum OnboardingStep: Hashable {
    case welcome
    case chooseIcons
    case accessibility
}

enum OnboardingCompletion: Equatable {
    case finish(selectedIDs: [String], hideSelectedIcons: Bool)
    case setUpLater

    @MainActor func apply(to store: MenuBarItemStore) {
        guard case .finish(let selectedIDs, let hideSelectedIcons) = self else { return }
        store.configureSelection(selectedIDs, hideSelectedIcons: hideSelectedIcons)
    }
}

struct OnboardingFlowState: Equatable {
    private(set) var step: OnboardingStep = .welcome
    private(set) var selectedIDs: [String]

    init(selectedIDs: [String]) {
        self.selectedIDs = selectedIDs
    }

    mutating func chooseItems() { step = .chooseIcons }

    mutating func goBack() {
        step = step == .accessibility ? .chooseIcons : .welcome
    }

    mutating func setSelected(_ id: String, selected: Bool) {
        if selected, !selectedIDs.contains(id) {
            selectedIDs.append(id)
        } else if !selected {
            selectedIDs.removeAll { $0 == id }
        }
    }

    mutating func apply(accessibilityGranted: Bool) -> OnboardingCompletion? {
        if !selectedIDs.isEmpty, !accessibilityGranted {
            step = .accessibility
            return nil
        }
        return .finish(selectedIDs: selectedIDs, hideSelectedIcons: !selectedIDs.isEmpty)
    }
}

struct OnboardingView: View {
    @ObservedObject var store: MenuBarItemStore
    @ObservedObject var permissions: PermissionManager
    let onComplete: (OnboardingCompletion) -> Void
    @State private var flow: OnboardingFlowState
    @State private var showsPreviewPermissions = false

    init(store: MenuBarItemStore, permissions: PermissionManager, onComplete: @escaping (OnboardingCompletion) -> Void) {
        self.store = store
        self.permissions = permissions
        self.onComplete = onComplete
        _flow = State(initialValue: OnboardingFlowState(selectedIDs: store.pendingSelectionOrder))
    }

    private var chooseTitle: String { store.usesAppHiding ? "Choose Apps" : "Choose Icons" }

    private var hasSelectableItems: Bool {
        store.items.contains { $0.layoutSelectionID(usesAppHiding: store.usesAppHiding) != nil }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    switch flow.step {
                    case .welcome:
                        heading("Your menu bar has a second row.", detail: "Move Music between the sample rows, then choose the menu bar items you want in your second row.")
                        OnboardingMoveDemo()
                    case .chooseIcons:
                        heading(chooseTitle, detail: store.usesAppHiding
                            ? "Choose the apps to keep in the second row. Each choice includes all of that app’s menu bar icons."
                            : "Choose the menu bar icons to keep in the second row. You can change their placement any time.")
                        if !permissions.accessibilityGranted && !hasSelectableItems {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Allow Accessibility to find menu bar items you can move.")
                                    .font(.headline)
                                AccessibilityPermissionControls(permissions: permissions)
                            }
                        } else {
                            LayoutPreview(
                                items: store.items,
                                selectedIDs: Set(flow.selectedIDs),
                                usesAppHiding: store.usesAppHiding,
                                selectedOrder: flow.selectedIDs,
                                onSelectionChange: store.nativeOperationInProgress ? nil : setSelection
                            )
                            LayoutSelectionPicker(
                                items: store.items,
                                selectedIDs: Set(flow.selectedIDs),
                                usesAppHiding: store.usesAppHiding,
                                allowsSelection: !store.nativeOperationInProgress,
                                onRefresh: store.refresh,
                                onSelectionChange: setSelection
                            )
                        }
                        if !store.usesAppHiding {
                            DisclosureGroup("Live Icon Previews", isExpanded: $showsPreviewPermissions) {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("Screen Recording lets OverflowBar show live menu bar icons. App icons are available without access.")
                                        .foregroundStyle(.secondary)
                                    PreviewPermissionControls(permissions: permissions)
                                }
                                .padding(.top, 8)
                            }
                        }
                    case .accessibility:
                        heading("Allow menu bar changes", detail: store.usesAppHiding
                            ? "OverflowBar uses Accessibility to change which apps appear in your menu bar and open their menus from the second row."
                            : "OverflowBar uses Accessibility to move the icons you chose and open their menus from the second row.")
                        AccessibilityPermissionControls(permissions: permissions)
                    }
                }
                .frame(maxWidth: 600, alignment: .leading)
                .padding(.horizontal, 32)
                .padding(.vertical, 28)
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(flow.step == .welcome ? .center : .top, for: .alignment)
            .id(flow.step)
            Divider()
            HStack(spacing: 10) {
                if flow.step != .welcome { Button("Back") { flow.goBack() } }
                Spacer()
                Button("Set Up Later") { onComplete(.setUpLater) }
                    .keyboardShortcut(.cancelAction)
                primaryAction
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
        }
        .background(OverflowBrand.paper)
        .frame(minWidth: 530, minHeight: 450)
        .onAppear { permissions.refresh(); store.refresh() }
        .onChange(of: permissions.accessibilityGranted) { _, granted in
            if granted { store.refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            permissions.refresh()
            store.refresh()
        }
    }

    private func setSelection(_ item: MenuBarItem, _ selected: Bool) {
        if let id = item.layoutSelectionID(usesAppHiding: store.usesAppHiding) {
            flow.setSelected(id, selected: selected)
        }
    }

    @ViewBuilder
    private var primaryAction: some View {
        if flow.step == .welcome {
            Button(chooseTitle) { flow.chooseItems() }
        } else {
            Button(flow.selectedIDs.isEmpty ? "Finish Setup" : "Apply Layout") {
                if let completion = flow.apply(accessibilityGranted: permissions.accessibilityGranted) {
                    onComplete(completion)
                }
            }
            .disabled(store.nativeOperationInProgress || (flow.step == .accessibility && !permissions.accessibilityGranted))
        }
    }

    private func heading(_ title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.largeTitle.weight(.semibold))
                .foregroundStyle(OverflowBrand.ink)
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct OnboardingMoveDemo: View {
    @State private var inOverflow = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Namespace private var motion
    private let sampleDragID = "com.overflowbar.onboarding.sample-music"

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(spacing: 8) {
                lane("Menu Bar", inOverflow: false)
                lane("Second Row", inOverflow: true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Example layout")
            .accessibilityValue(inOverflow ? "Music is in the second row" : "Music is in the menu bar")

            Button {
                moveMusic(toOverflow: !inOverflow)
            } label: {
                Label(
                    inOverflow ? "Return Music to Menu Bar" : "Move Music to Second Row",
                    systemImage: inOverflow ? "arrow.up" : "arrow.down"
                )
            }
            .controlSize(.large)
        }
    }

    private func moveMusic(toOverflow destination: Bool) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
            inOverflow = destination
        }
    }

    private func lane(_ title: String, inOverflow isOverflowLane: Bool) -> some View {
        HStack(spacing: 12) {
            Text(title).font(.headline)
            Spacer(minLength: 10)
            if inOverflow == isOverflowLane {
                Image(systemName: "music.note")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(OverflowBrand.paper)
                    .frame(width: 36, height: 32)
                    .background(OverflowBrand.cobalt, in: RoundedRectangle(cornerRadius: 9))
                    .matchedGeometryEffect(id: "sampleMusic", in: motion)
                    .draggable(sampleDragID)
                    .help("Drag Music to the other row")
            }
            if !isOverflowLane {
                Image(systemName: "wifi")
                Image(systemName: "battery.75percent")
            }
        }
        .font(.title3)
        .foregroundStyle(OverflowBrand.ink)
        .padding(.horizontal, 16)
        .frame(height: 52)
        .background(
            isOverflowLane ? OverflowBrand.cobalt.opacity(0.065) : Color(nsColor: .controlBackgroundColor),
            in: RoundedRectangle(cornerRadius: 13)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 13)
                .strokeBorder(OverflowBrand.ink.opacity(contrast == .increased ? 0.55 : 0.16), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .dropDestination(for: String.self) { items, _ in
            guard items.contains(sampleDragID), isOverflowLane != inOverflow else { return false }
            moveMusic(toOverflow: isOverflowLane)
            return true
        }
    }
}
