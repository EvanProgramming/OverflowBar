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
            Group {
                switch flow.step {
                case .welcome: welcome
                case .chooseIcons: choices
                case .accessibility: access
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack(spacing: 8) {
                Button("Set Up Later") { onComplete(.setUpLater) }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                if flow.step != .welcome {
                    Button("Back") { flow.goBack() }
                }
                primaryAction.keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .frame(minWidth: 500, minHeight: 340)
        .onAppear { permissions.refresh(); store.refresh() }
        .onChange(of: permissions.accessibilityGranted) { _, granted in
            if granted { store.refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            permissions.refresh()
            store.refresh()
        }
    }

    private var welcome: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .center, spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 58, height: 58)
                        .accessibilityHidden(true)
                    heading("Set Up OverflowBar",
                            detail: "Keep the icons you use less often in a second row. Click OverflowBar in your menu bar to open it.")
                }
                OnboardingMenuBarExample()
            }
            .frame(maxWidth: 418)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 14) {
            heading(chooseTitle, detail: store.usesAppHiding
                    ? "Choose the apps for your second row. Each choice includes all of that app’s menu bar icons."
                    : "Choose the menu bar icons to keep in your second row.")
            if !permissions.accessibilityGranted && !hasSelectableItems {
                ScrollView {
                    permissionSection("Allow Accessibility so OverflowBar can identify menu bar items you can move.")
                        .padding(.vertical, 4)
                }
            } else {
                LayoutSelectionPicker(
                    items: store.items,
                    selectedIDs: Set(flow.selectedIDs),
                    usesAppHiding: store.usesAppHiding,
                    allowsSelection: !store.nativeOperationInProgress,
                    onRefresh: store.refresh,
                    onSelectionChange: setSelection
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if !store.usesAppHiding {
                DisclosureGroup("Live Icon Previews", isExpanded: $showsPreviewPermissions) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Optional Screen Recording access shows the current menu bar icons in place of app icons.")
                            .font(.callout)
                            .foregroundStyle(.primary.opacity(0.8))
                        PreviewPermissionControls(permissions: permissions)
                    }
                    .padding(.top, 5)
                }
            }
        }
        .padding(20)
    }

    private var access: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Allow Menu Bar Changes")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                permissionSection(store.usesAppHiding
                               ? "Accessibility lets OverflowBar change which apps appear in the menu bar and open their menus from the second row."
                               : "Accessibility lets OverflowBar move the icons you chose and open their menus from the second row.")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
    }

    private func permissionSection(_ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Accessibility", systemImage: "accessibility")
                .font(.headline)
            Text(detail)
                .fixedSize(horizontal: false, vertical: true)
            AccessibilityPermissionControls(permissions: permissions)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct OnboardingMenuBarExample: View {
    @State private var secondRow = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .trailing, spacing: 2) {
                HStack(spacing: 10) {
                    Text("Finder").fontWeight(.semibold)
                    Text("File")
                    Text("Edit")
                    Spacer(minLength: 8)
                    if !secondRow { Image(systemName: "music.note") }
                    Image(systemName: "wifi")
                    Image(systemName: "battery.75percent")
                    Image(nsImage: StatusBarController.controlMark(open: secondRow))
                }
                .font(.body)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(Color(nsColor: .controlBackgroundColor))
                .overlay(alignment: .bottom) { Divider() }
                HStack(spacing: 7) {
                    Image(systemName: "music.note")
                    Divider().frame(height: 12)
                    Image(systemName: "gearshape")
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(.background, in: RoundedRectangle(cornerRadius: 5))
                .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(.separator) }
                .opacity(secondRow ? 1 : 0)
                .padding(.trailing, 6)
            }
            .accessibilityHidden(true)
            Toggle("Show the sample Music icon in the second row", isOn: $secondRow)
                .toggleStyle(.checkbox)
        }
    }
}
