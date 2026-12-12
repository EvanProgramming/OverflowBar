import SwiftUI

enum SettingsSection: String, CaseIterable {
    case general = "General"
    case permissions = "Permissions"

    var symbol: String { self == .general ? "gearshape" : "hand.raised" }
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
                content.preferredContentSize = NSSize(width: 480, height: 190)
            case .permissions:
                content = NSHostingController(rootView: PermissionsSettingsView(permissions: permissions, store: store))
                content.preferredContentSize = NSSize(width: 480, height: store.usesAppHiding ? 170 : 265)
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
    @AppStorage("hoverRevealEnabled") private var hoverRevealEnabled = false
    let showOnboarding: () -> Void
    let checkForUpdates: () -> Void

    var body: some View {
        ScrollView {
            Form {
                LabeledContent("Startup") {
                    Toggle("Open OverflowBar at login", isOn: Binding(get: { login.isEnabled }, set: login.setEnabled))
                }
                if let error = login.errorMessage { Text(error).font(.callout) }
                LabeledContent("Second row") {
                    Toggle("Open when the pointer enters the menu bar", isOn: $hoverRevealEnabled)
                }
                LabeledContent("Setup") { Button("Run Setup Again…", action: showOnboarding) }
                LabeledContent("Updates") { Button("Check for Updates…", action: checkForUpdates) }
            }
            .formStyle(.columns)
            .toggleStyle(.checkbox)
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .onAppear { login.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in login.refresh() }
    }
}

private struct PermissionsSettingsView: View {
    @ObservedObject var permissions: PermissionManager
    @ObservedObject var store: MenuBarItemStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Accessibility").font(.headline)
                    Text("Arrange menu bar icons and open their menus.")
                    AccessibilityPermissionControls(permissions: permissions)
                }
                if !store.usesAppHiding {
                    Divider()
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Screen Recording").font(.headline)
                        Text("Optional. Show live icon previews in the second row.")
                        PreviewPermissionControls(permissions: permissions)
                    }
                }
                Divider()
                HStack {
                    Spacer()
                    Button("Refresh Status", action: permissions.refresh)
                }
            }
            .padding(22)
        }
        .onAppear { permissions.refresh() }
    }
}

struct AccessibilityPermissionControls: View {
    @ObservedObject var permissions: PermissionManager

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if permissions.accessibilityGranted {
                Label("Access granted", systemImage: "checkmark")
            } else if permissions.accessibilityStatus == .idle {
                Button("Enable Accessibility…", action: permissions.requestAccessibility)
            } else {
                HStack {
                    Text(status)
                    Button("Open System Settings…", action: permissions.openAccessibilitySettings)
                }
            }
            if permissions.accessibilityStatus == .waiting || permissions.accessibilityStatus == .unavailable {
                Text("Turn on OverflowBar in \(paneName). If it’s already on, remove the old entry, add this copy, then quit and reopen OverflowBar.")
                    .font(.callout)
                    .foregroundStyle(.primary.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
                Button("Show This Copy in Finder", action: permissions.revealCurrentApplication)
            }
        }
    }

    private var status: String {
        switch permissions.accessibilityStatus {
        case .idle: "Access needed"
        case .waiting: "Waiting for access…"
        case .unavailable: "Access unconfirmed"
        case .enabled: "Access granted"
        }
    }

    private var paneName: String {
        if #available(macOS 27.3, *) { return "Accessibility" }
        if #available(macOS 27.0, *) { return "Device Control and Data Access" }
        return "Accessibility"
    }
}

struct PreviewPermissionControls: View {
    @ObservedObject var permissions: PermissionManager

    var body: some View {
        if permissions.screenRecordingGranted {
            Label("Access granted", systemImage: "checkmark")
        } else if permissions.hasRequestedScreenRecording {
            Button("Open Screen Recording Settings…", action: permissions.openScreenRecordingSettings)
        } else {
            Button("Enable Screen Recording…", action: permissions.requestScreenRecording)
                .help("Optional. App icons are available without Screen Recording.")
        }
    }
}
