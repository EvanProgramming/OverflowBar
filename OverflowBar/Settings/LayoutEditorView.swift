import SwiftUI

struct LayoutEditorView: View {
    @ObservedObject var store: MenuBarItemStore
    @ObservedObject var permissions: PermissionManager
    let showSettings: () -> Void

    private var needsDiscoveryAccess: Bool {
        !permissions.accessibilityGranted && !store.items.contains {
            $0.layoutSelectionID(usesAppHiding: store.usesAppHiding) != nil
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if needsDiscoveryAccess {
                ContentUnavailableView {
                    Label("Menu Bar Access", systemImage: "menubar.rectangle")
                } description: {
                    Text(accessDescription)
                        .foregroundStyle(.primary.opacity(0.8))
                } actions: {
                    accessibilityAction
                        .buttonStyle(.bordered)
                    if permissions.accessibilityStatus == .unavailable {
                        Button("Show This Copy in Finder", action: permissions.revealCurrentApplication)
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                editorContent
            }

            if !needsDiscoveryAccess || store.hasPendingMenuBarChanges || store.operationProgress != nil {
                Divider()
                editingActions
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { permissions.refresh(); store.refresh() }
        .onChange(of: permissions.accessibilityGranted) { _, granted in
            if granted { store.refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            permissions.refresh()
        }
    }

    private var accessDescription: String {
        switch permissions.accessibilityStatus {
        case .idle, .enabled:
            "Allow Accessibility to choose which menu bar items appear in the second row."
        case .waiting:
            "Turn on OverflowBar in System Settings to see your menu bar items here."
        case .unavailable:
            "If OverflowBar already has access, remove its entry from System Settings, add this copy, then quit and reopen the app."
        }
    }

    @ViewBuilder private var accessibilityAction: some View {
        if permissions.accessibilityStatus == .idle {
            Button("Enable Accessibility…", action: permissions.requestAccessibility)
        } else {
            Button("Open System Settings…", action: permissions.openAccessibilitySettings)
        }
    }

    private var moveAction: ((MenuBarItem, Bool) -> Void)? {
        guard !store.nativeOperationInProgress else { return nil }
        return { item, selected in store.setSelected(item, selected: selected) }
    }

    @ViewBuilder private var editorContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            LayoutPreview(
                items: store.items, selectedIDs: store.pendingSelectionIDs, usesAppHiding: store.usesAppHiding,
                selectedOrder: store.usesAppHiding ? nil : store.pendingSelectionOrder,
                onSelectionChange: moveAction
            )
            hidingControl
            layoutFeedback
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        Divider()
        LayoutSelectionPicker(
            items: store.items, selectedIDs: store.pendingSelectionIDs, usesAppHiding: store.usesAppHiding,
            allowsSelection: !store.nativeOperationInProgress, onRefresh: store.refresh, onSelectionChange: store.setSelected
        )
    }

    private var hidingControl: some View {
        Toggle(isOn: Binding(get: { store.pendingHidingEnabled }, set: store.setPendingHidingEnabled)) {
            Text(store.usesAppHiding ? "Hide second-row apps in the menu bar" : "Hide second-row icons in the menu bar")
        }
        .toggleStyle(.checkbox)
        .disabled(!store.canManageHiding || store.nativeOperationInProgress ||
                  (!store.pendingHidingEnabled && store.pendingSelectionIDs.isEmpty))
        .help(store.canManageHiding ? "OverflowBar restores the originals when you quit." :
              "This version of macOS keeps the original icons visible.")
    }

    @ViewBuilder
    private var layoutFeedback: some View {
        if !permissions.accessibilityGranted {
            LabeledContent {
                Button("Review Access…", action: showSettings)
            } label: {
                Text("Allow Accessibility to arrange these items.")
            }
        } else if !store.usesAppHiding && !store.unavailablePreviewIDs.isDisjoint(with: store.pendingSelectionIDs) {
            HStack {
                Text("Some live previews couldn’t be refreshed.").foregroundStyle(.primary.opacity(0.8))
                if !permissions.screenRecordingGranted {
                    Button("Enable Live Previews…", action: showSettings).buttonStyle(.link)
                }
            }
            .font(.callout)
        }

        if let error = store.lastActivationError {
            HStack(alignment: .firstTextBaseline) {
                Text(error)
                Button("Dismiss", action: store.dismissActivationFeedback)
                    .buttonStyle(.link)
            }
            .font(.callout)
        }
        if !store.hasPendingMenuBarChanges, store.operationProgress == nil,
           let message = store.layoutOperationMessage, ![
            "Choose the icons to place in the second row.",
            "Selected icons are in the second row.",
            "Menu bar icons are visible."
           ].contains(message) {
            Text(message).font(.callout).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var editingActions: some View {
        HStack(spacing: 8) {
            if let progress = store.operationProgress {
                ProgressView().controlSize(.small)
                Text(progress).font(.callout)
                Spacer()
                Button("Cancel", action: store.cancelOperation)
            } else {
                if store.hasPendingMenuBarChanges {
                    Text("Unapplied changes").font(.callout).foregroundStyle(.primary.opacity(0.8))
                }
                Spacer()
                Button("Discard", action: store.discardMenuBarChanges)
                    .disabled(!store.hasPendingMenuBarChanges || store.nativeOperationInProgress)
                Button("Apply") {
                    if store.pendingHidingEnabled && !permissions.accessibilityGranted { showSettings() }
                    else { store.applyMenuBarChanges() }
                }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!store.canApplyMenuBarChanges)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }
}
