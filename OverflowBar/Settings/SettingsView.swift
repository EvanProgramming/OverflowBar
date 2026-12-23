import SwiftUI

enum SettingsSection: String, CaseIterable {
    case general = "General"
    case review = "Year in Review"
    case permissions = "Permissions"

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
        window.setFrame(frame, display: true)
    }
}

@MainActor
final class SettingsWindowController: NSWindowController {
    private let tabs = PreferenceTabs()

    init(store: MenuBarItemStore, permissions: PermissionManager,
         showOnboarding: @escaping () -> Void, checkForUpdates: @escaping () -> Void) {
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 480, height: 210),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init(window: window)
        tabs.tabStyle = .toolbar
        for section in SettingsSection.allCases {
            let content: NSViewController
            switch section {
            case .general:
                content = NSHostingController(rootView: GeneralSettingsView(
                    showOnboarding: showOnboarding, checkForUpdates: checkForUpdates))
                content.preferredContentSize = NSSize(width: 480, height: 264)
            case .review:
                content = NSHostingController(rootView: ReviewSettingsView(usage: store.usage))
                content.preferredContentSize = NSSize(width: 480, height: 250)
            case .permissions:
                content = NSHostingController(rootView: PermissionsSettingsView(permissions: permissions, store: store))
                content.preferredContentSize = NSSize(width: 480, height: store.usesAppHiding ? 155 : 226)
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
    let showOnboarding: () -> Void
    let checkForUpdates: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Toggle(isOn: Binding(get: { login.isEnabled }, set: login.setEnabled)) {
                        Text("Open OverflowBar at login")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if let error = login.errorMessage { Text(error).font(.callout) }
                    Divider()
                    Toggle(isOn: $hoverRevealEnabled) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Show the second row on hover")
                            Text("Move the pointer into the menu bar to open the row.")
                                .font(.callout)
                                .foregroundStyle(.primary.opacity(0.8))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Divider()
                    Toggle(isOn: $showTools) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Show Edit Layout and Settings in the second row")
                            Text("You can also right-click OverflowBar in the menu bar.")
                                .font(.callout)
                                .foregroundStyle(.primary.opacity(0.8))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityLabel("Show Edit Layout and Settings in the second row")
                    .accessibilityHint("You can also right-click OverflowBar in the menu bar.")
                }
                .toggleStyle(.switch)
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
            }
            .scrollBounceBehavior(.basedOnSize)
            HStack {
                Button("Run Setup Again…", action: showOnboarding)
                Spacer()
                Button("Check for Updates…", action: checkForUpdates)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 18)
        }
        .onAppear { login.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in login.refresh() }
    }
}

private struct ReviewSettingsView: View {
    @ObservedObject var usage: UsageStore
    @State private var confirmingClear = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("From December 20 through January 31, right-click OverflowBar to see your year in review. Your statistics stay on this Mac.")
            Divider()
            Toggle("Include favorite apps", isOn: $usage.countFavorites)
                .toggleStyle(.switch)
            Text("Count second-row opens for each app. Turning this off erases app counts and keeps your overall highlights.")
                .font(.callout).foregroundStyle(.secondary)
            Divider()
            Button("Clear Statistics…") { confirmingClear = true }
                .disabled(usage.years.isEmpty)
                .alert("Clear all recap statistics?", isPresented: $confirmingClear) {
                    Button("Cancel", role: .cancel) {}
                    Button("Clear Statistics", role: .destructive) { usage.clearStatistics() }
                } message: {
                    Text("This deletes all saved highlights and favorite apps on this Mac. Counting starts again with your next icon open.")
                }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(24)
    }
}

private struct PermissionsSettingsView: View {
    @ObservedObject var permissions: PermissionManager
    let store: MenuBarItemStore

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            ScrollView {
                PermissionRows(permissions: permissions, usesAppHiding: store.usesAppHiding)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 18)
            }
            .scrollBounceBehavior(.basedOnSize)
            Button("Refresh Status", action: permissions.refresh)
                .padding(.horizontal, 22)
                .padding(.bottom, 18)
        }
        .onAppear { permissions.refresh() }
    }
}

struct PermissionRows: View {
    @ObservedObject var permissions: PermissionManager
    let usesAppHiding: Bool
    @State private var showingRecovery = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            permission("Accessibility", symbol: "accessibility",
                       description: accessDescription, granted: permissions.accessibilityGranted) {
                VStack(spacing: 4) {
                    Button(permissions.accessibilityStatus == .idle ? "Enable…" : "Open Settings…") {
                        permissions.request(.accessibility)
                    }
                    .accessibilityLabel("Open \(GuidedPermission.accessibility.paneName) in System Settings…")
                    if permissions.accessibilityStatus != .idle {
                        Button("Already enabled?") { showingRecovery = true }
                            .font(.callout)
                            .buttonStyle(.link)
                            .popover(isPresented: $showingRecovery) {
                                VStack(alignment: .leading, spacing: 12) {
                                    Text("If you replaced OverflowBar, remove its old entry in System Settings. Add this copy, then quit and reopen the app.")
                                        .fixedSize(horizontal: false, vertical: true)
                                    Button("Show This Copy in Finder", action: permissions.revealCurrentApplication)
                                }
                                .padding()
                                .frame(width: 286)
                            }
                    }
                }
            }
            if !usesAppHiding {
                Divider().padding(.leading, 40)
                permission("Live Icon Previews", symbol: "macwindow",
                           description: "Optional. Allow Screen Recording to see live updates such as sync progress.",
                           granted: permissions.screenRecordingGranted) {
                    Button(permissions.hasRequestedScreenRecording ? "Open Settings…" : "Enable…") {
                        permissions.request(.screenRecording)
                    }
                    .accessibilityLabel("Open Screen Recording in System Settings…")
                }
            }
        }
        .onDisappear { permissions.stopGuidance() }
    }

    private func permission<Control: View>(_ title: String, symbol: String, description: String, granted: Bool,
                                           @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 23))
                .foregroundStyle(.primary.opacity(0.8))
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(description)
                    .font(.callout)
                    .foregroundStyle(.primary.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if granted {
                Label {
                    Text("Enabled")
                } icon: {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                }
                .fixedSize()
            } else {
                control().fixedSize()
            }
        }
    }

    private var accessDescription: String {
        switch permissions.accessibilityStatus {
        case .idle, .enabled:
            usesAppHiding ? "Required to hide apps in the menu bar and open their menus." :
                            "Required to move menu bar icons and open their menus."
        case .waiting, .unavailable:
            "In System Settings, turn on OverflowBar under \(GuidedPermission.accessibility.paneName)."
        }
    }
}
