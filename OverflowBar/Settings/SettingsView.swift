import SwiftUI

enum SettingsSection: String, CaseIterable {
    case general = "General"
    case permissions = "Permissions"
    case review = "Year in Review"

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .review: "calendar"
        case .permissions: "hand.raised"
        }
    }
}

@MainActor
private final class PreferenceTabs: NSTabViewController {
    private static let paneKey = "OverflowBarSettingsPane"
    private var restoring = true

    func restoreSelection() {
        if let name = UserDefaults.standard.string(forKey: Self.paneKey),
           let index = tabViewItems.firstIndex(where: { $0.label == name }) {
            selectedTabViewItemIndex = index
        }
        restoring = false
        updatePane()
    }

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        if !restoring { updatePane() }
    }

    private func updatePane() {
        guard tabViewItems.indices.contains(selectedTabViewItemIndex), let window = view.window else { return }
        let pane = tabViewItems[selectedTabViewItemIndex]
        window.title = pane.label
        UserDefaults.standard.set(pane.label, forKey: Self.paneKey)
        guard let contentSize = pane.viewController?.preferredContentSize, contentSize.height > 0 else { return }
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: contentSize))
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        if let visible = window.screen?.visibleFrame {
            frame = LayoutWindowController.fitting(frame, in: visible, defaultHeight: frame.height)
        }
        window.setFrame(frame, display: true)
    }
}

@MainActor
final class SettingsWindowController: NSWindowController {
    private let tabs = PreferenceTabs()

    init(store: MenuBarItemStore, permissions: PermissionManager,
         showOnboarding: @escaping () -> Void, showReview: @escaping () -> Void,
         checkForUpdates: @escaping () -> Void) {
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 480, height: 210),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init(window: window)
        tabs.tabStyle = .toolbar
        for section in SettingsSection.allCases {
            let content: NSViewController
            switch section {
            case .general:
                content = NSHostingController(rootView: GeneralSettingsView(
                    usesAppHiding: store.usesAppHiding, showOnboarding: showOnboarding, checkForUpdates: checkForUpdates))
                content.preferredContentSize = NSSize(width: 508, height: store.usesAppHiding ? 268 : 326)
            case .review:
                content = NSHostingController(rootView: ReviewSettingsView(usage: store.usage, showReview: showReview))
                content.preferredContentSize = NSSize(width: 508, height: 190)
            case .permissions:
                content = NSHostingController(rootView: PermissionsSettingsView(permissions: permissions, store: store))
                content.preferredContentSize = NSSize(width: 508, height: store.usesAppHiding ? 96 : 228)
            }
            let tab = NSTabViewItem(viewController: content)
            tab.label = section.rawValue
            tab.image = NSImage(systemSymbolName: section.symbol, accessibilityDescription: nil)
            tabs.addTabViewItem(tab)
        }
        window.contentViewController = tabs
        window.toolbarStyle = .preference
        window.toolbar?.allowsUserCustomization = false
        tabs.restoreSelection()
        window.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func select(_ section: SettingsSection) {
        if let index = SettingsSection.allCases.firstIndex(of: section) { tabs.selectedTabViewItemIndex = index }
    }
}

private struct GeneralSettingsView: View {
    @StateObject private var login = LaunchAtLoginManager()
    @AppStorage(OverflowPanelControl.showToolsKey) private var showTools = false
    @AppStorage("hoverRevealEnabled") private var hoverRevealEnabled = false
    @AppStorage(PreferencesStore.moveNewIconsKey) private var movesNewIcons = true
    let usesAppHiding: Bool
    let showOnboarding: () -> Void
    let checkForUpdates: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    if login.needsApproval {
                        LabeledContent {
                            Button("Open Login Items…", action: login.openSettings)
                        } label: {
                            Text("Open at login")
                            Text("Allow OverflowBar in System Settings.")
                        }
                    } else {
                        Toggle("Open at login", isOn: Binding(get: { login.isEnabled }, set: { login.setEnabled($0) }))
                        if let message = login.errorMessage {
                            LabeledContent {
                                Button("Open Login Items…", action: login.openSettings)
                            } label: { Text(message).font(.callout) }
                        }
                    }
                }
                Section("Second Row") {
                    Toggle(isOn: $hoverRevealEnabled) {
                        Text("Open on hover")
                        Text("Move the pointer to the menu bar to show the row.")
                    }
                    .accessibilityLabel("Open on hover")
                    .accessibilityHint("Move the pointer to the menu bar to show the row.")
                    Toggle(isOn: $showTools) {
                        Text("Show Edit Layout and Settings")
                        Text("You can also right-click OverflowBar in the menu bar.")
                    }
                    .accessibilityLabel("Show Edit Layout and Settings in the second row")
                    if !usesAppHiding {
                        Toggle(isOn: $movesNewIcons) {
                            Text("Move new icons to the second row")
                            Text("When off, new icons stay in the menu bar.")
                        }
                        .accessibilityLabel("Move new icons to the second row")
                    }
                }
            }
            .formStyle(.grouped)
            .toggleStyle(.switch)
            .scrollBounceBehavior(.basedOnSize)
            HStack {
                Button("Show Setup…", action: showOnboarding)
                Spacer()
                Button("Check for Updates…", action: checkForUpdates)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 18)
        }
        .onAppear { login.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in login.refresh() }
    }
}

private struct ReviewSettingsView: View {
    @ObservedObject var usage: UsageStore
    let showReview: () -> Void
    @State private var today = Date()
    @State private var confirmingClear = false
    @State private var confirmingFavorites = false

    var body: some View {
        let availableYear = usage.availableRecapYear(on: today)
        Form {
            Section {
                if let availableYear {
                    LabeledContent("Your \(String(availableYear)) highlights") {
                        Button("View Recap", action: showReview)
                    }
                }
                Toggle(isOn: Binding(get: { usage.countFavorites }, set: { enabled in
                    if !enabled && usage.years.values.contains(where: { !$0.rankedApps.isEmpty }) {
                        confirmingFavorites = true
                    } else { usage.countFavorites = enabled }
                })) {
                    Text("Include favorite apps")
                    Text("Count how often you open each app from the second row.")
                }
                .toggleStyle(.switch)
                .accessibilityLabel("Include favorite apps")
                .accessibilityHint("Count how often you open each app from the second row.")
                .alert("Remove favorite apps?", isPresented: $confirmingFavorites) {
                    Button("Cancel", role: .cancel) {}
                    Button("Turn Off and Remove Counts", role: .destructive) { usage.countFavorites = false }
                } message: {
                    Text("This removes saved counts for each app. Your overall totals will stay on this Mac.")
                }
                LabeledContent {
                    Button("Clear Statistics…") { confirmingClear = true }
                        .disabled(usage.years.isEmpty)
                        .alert("Clear all statistics?", isPresented: $confirmingClear) {
                            Button("Cancel", role: .cancel) {}
                            Button("Clear Statistics", role: .destructive) { usage.clearStatistics() }
                        } message: {
                            Text("This deletes all saved highlights and favorites on this Mac. Counting starts again the next time you open an icon.")
                        }
                } label: {
                    Text("Statistics")
                    Text("Your activity stays on this Mac.")
                }
            } footer: {
                if availableYear == nil {
                    Text("Your recap is available from December 20 to January 31 if you opened an icon from the second row that year.")
                }
            }
        }
        .formStyle(.grouped)
        .scrollBounceBehavior(.basedOnSize)
        .onAppear { today = Date() }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in today = Date() }
    }
}

private struct PermissionsSettingsView: View {
    @ObservedObject var permissions: PermissionManager
    @ObservedObject var store: MenuBarItemStore

    private var previewNote: String {
        if permissions.screenRecordingGranted {
            return "With previews on, OverflowBar captures only the selected icons while the second row is open."
        }
        if permissions.hasRequestedScreenRecording {
            return "Choose Open System Settings in the macOS alert, then turn on OverflowBar. If asked to quit, choose Later."
        }
        return "Live previews need Screen Recording. You can arrange and open icons without it."
    }

    var body: some View {
        Form {
            Section {
                LabeledContent {
                    if permissions.accessibilityGranted {
                        Label("Allowed", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.primary, .green)
                            .accessibilityLabel("Accessibility allowed")
                    } else {
                        Button("Open Settings…") { permissions.openSettings(.accessibility) }
                    }
                } label: {
                    Text("Accessibility")
                    Text(store.usesAppHiding ? "Hide apps and open their menus." : "Move icons and open their menus.")
                }
            }
            if !store.usesAppHiding {
                Section {
                    if permissions.screenRecordingGranted {
                        Toggle(isOn: $store.prefersLivePreviews) {
                            Text("Live icon previews")
                            Text("Show status changes, like a download in progress.")
                        }
                        .toggleStyle(.switch)
                        .accessibilityLabel("Live icon previews")
                        .accessibilityHint("Show status changes, like a download in progress.")
                    } else {
                        LabeledContent {
                            if permissions.suggestsRepair(.screenRecording) {
                                PermissionRepairButton(permissions: permissions, permission: .screenRecording)
                            } else {
                                Button(permissions.hasRequestedScreenRecording ? "Open Settings…" : "Allow…") {
                                    permissions.request(.screenRecording)
                                }
                                .accessibilityLabel(permissions.hasRequestedScreenRecording ? "Open Screen Recording Settings" : "Allow Screen Recording")
                                .disabled(permissions.repairing != nil)
                            }
                        } label: {
                            Text("Live icon previews")
                            Text(permissions.suggestsRepair(.screenRecording) ?
                                 "Screen Recording worked in an earlier version. Approve this copy to see live previews again." :
                                 "See status changes, like a download in progress.")
                        }
                        if permissions.suggestsRepair(.screenRecording) {
                            Button("Open System Settings…") { permissions.openSettings(.screenRecording) }
                                .disabled(permissions.repairing != nil)
                        } else if permissions.canOfferRepair(.screenRecording),
                                  permissions.hasRequestedScreenRecording || permissions.failedRepair == .screenRecording {
                            HStack {
                                Text(permissions.failedRepair == .screenRecording ?
                                     "macOS couldn’t reset access." : "Already on after an update?")
                                Spacer()
                                PermissionRepairButton(permissions: permissions, permission: .screenRecording)
                            }
                        }
                    }
                } footer: {
                    Text(previewNote)
                }
            }
        }
        .formStyle(.grouped)
        .scrollBounceBehavior(.basedOnSize)
        .task { await permissions.refreshAfterActivation() }
        .onDisappear { permissions.stopGuidance() }
    }
}
