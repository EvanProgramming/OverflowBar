import SwiftUI

enum SettingsSection: String, CaseIterable {
    case behavior = "Behavior"
    case permissions = "Permissions"
    case about = "About"

    var symbol: String {
        switch self {
        case .behavior: "switch.2"
        case .permissions: "hand.raised"
        case .about: "info.circle"
        }
    }
}

@MainActor
final class SettingsWindowController: NSWindowController {
    private let tabs = NSTabViewController()

    init(store: MenuBarItemStore, permissions: PermissionManager,
         showOnboarding: @escaping () -> Void, checkForUpdates: @escaping () -> Void) {
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 530, height: 410),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        super.init(window: window)
        tabs.tabStyle = .toolbar
        for section in SettingsSection.allCases {
            let content: NSViewController
            switch section {
            case .behavior:
                content = NSHostingController(rootView: BehaviorSettingsView(showOnboarding: showOnboarding))
            case .permissions:
                content = NSHostingController(rootView: PermissionsSettingsView(
                    permissions: permissions, store: store))
            case .about:
                content = NSHostingController(rootView: AboutSettingsView(checkForUpdates: checkForUpdates))
            }
            let tab = NSTabViewItem(viewController: content)
            tab.label = section.rawValue
            tab.image = NSImage(systemSymbolName: section.symbol, accessibilityDescription: nil)
            tabs.addTabViewItem(tab)
        }
        window.contentViewController = tabs
        window.title = "OverflowBar Settings"
        window.toolbarStyle = .preference
        window.contentMinSize = .init(width: 440, height: 350)
        window.setContentSize(.init(width: 530, height: 410))
        window.center()
        window.setFrameAutosaveName("OverflowBarPreferences")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func select(_ section: SettingsSection) {
        if let index = SettingsSection.allCases.firstIndex(of: section) { tabs.selectedTabViewItemIndex = index }
    }
}

private struct BehaviorSettingsView: View {
    @StateObject private var login = LaunchAtLoginManager()
    @AppStorage("hoverRevealEnabled") private var hoverRevealEnabled = false
    let showOnboarding: () -> Void

    var body: some View {
        Form {
            Section("Startup") {
                Toggle("Open at login", isOn: Binding(get: { login.isEnabled }, set: login.setEnabled))
                if let error = login.errorMessage {
                    Label(error, systemImage: "exclamationmark.circle").font(.callout)
                }
            }
            Section("Second Row") {
                Toggle("Open when the pointer enters the menu bar", isOn: $hoverRevealEnabled)
            }
            Section("Setup") {
                Button("Run Setup Again…", action: showOnboarding)
            }
        }
        .formStyle(.grouped)
        .onAppear { login.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in login.refresh() }
    }
}

private struct PermissionsSettingsView: View {
    @ObservedObject var permissions: PermissionManager
    @ObservedObject var store: MenuBarItemStore

    var body: some View {
        Form {
            Section {
                Text("Let OverflowBar arrange your icons and open their original menus.")
                AccessibilityPermissionControls(permissions: permissions)
            } header: {
                Label("Accessibility", systemImage: "accessibility")
            }
            if !store.usesAppHiding {
                Section {
                    Text("Add live icon previews to the second row. You can also use it with app icons.")
                    PreviewPermissionControls(permissions: permissions)
                } header: {
                    Label("Screen Recording", systemImage: "record.circle")
                }
            }
            Button("Refresh Status", action: permissions.refresh)
        }
        .formStyle(.grouped)
        .onAppear { permissions.refresh() }
    }
}

struct AccessibilityPermissionControls: View {
    @ObservedObject var permissions: PermissionManager

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LabeledContent {
                if permissions.accessibilityGranted {
                    Image(systemName: "checkmark.circle.fill").accessibilityHidden(true)
                } else if permissions.accessibilityStatus == .idle {
                    Button("Enable Accessibility…", action: permissions.requestAccessibility)
                } else {
                    Button("Open System Settings…", action: permissions.openAccessibilitySettings)
                }
            } label: {
                Text(status)
            }
            if permissions.accessibilityStatus == .waiting || permissions.accessibilityStatus == .unavailable {
                Text("Turn on OverflowBar in \(paneName). If it’s already on, remove the old entry, add this copy, then quit and reopen OverflowBar.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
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
        HStack {
            Text(permissions.screenRecordingGranted ? "Access granted" : "Optional")
            Spacer()
            if permissions.screenRecordingGranted {
                Image(systemName: "checkmark.circle.fill").accessibilityHidden(true)
            } else {
                Button("Enable…", action: permissions.requestScreenRecording)
                    .accessibilityLabel("Enable Screen Recording")
                Button("Open Settings…", action: permissions.openScreenRecordingSettings)
                    .accessibilityLabel("Open Screen Recording Settings")
            }
        }
        .accessibilityElement(children: .contain)
    }
}

private struct AboutSettingsView: View {
    let checkForUpdates: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().interpolation(.high).frame(width: 88, height: 88)
                    .accessibilityHidden(true)
                VStack(spacing: 4) {
                    Text("OverflowBar").font(.largeTitle.bold())
                    Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unknown")")
                        .foregroundStyle(.secondary)
                }
                Text("A second row for your menu bar.")
                Button("Check for Updates…", action: checkForUpdates)
                Divider().frame(maxWidth: 280).padding(.vertical, 4)
                Text("Built with contributions from Ice and Thaw.")
                    .foregroundStyle(.secondary).font(.callout)
                Link("Third-Party Notices", destination: URL(string: "https://github.com/EvanProgramming/OverflowBar/blob/main/THIRD_PARTY_NOTICES.md")!)
            }
            .frame(maxWidth: .infinity)
            .padding(24)
        }
    }
}
