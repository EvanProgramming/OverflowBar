import SwiftUI

struct LayoutEditorView: View {
    @ObservedObject var store: MenuBarItemStore
    @ObservedObject var permissions: PermissionManager
    let showSettings: () -> Void
    @State private var confirmReset = false

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 790
            let margin: CGFloat = wide ? 28 : 20
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Text("Menu Bar Layout")
                        .font(.largeTitle.weight(.semibold))
                        .foregroundStyle(OverflowBrand.ink)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 4)
                    Button { store.onShowPanelRequested?() } label: {
                        Label("Open Second Row", systemImage: "rectangle.bottomthird.inset.filled")
                    }
                    .help("Open the saved second row")
                    recoveryMenu
                }
                .padding(.horizontal, margin)
                .padding(.top, 16)
                .padding(.bottom, 18)

                if !permissions.accessibilityGranted {
                    permissionNotice.padding(.horizontal, margin).padding(.bottom, 12)
                }

                if wide {
                    HStack(alignment: .top, spacing: 24) {
                        ScrollView {
                            layoutControls
                                .padding(.bottom, 16)
                        }
                        .frame(width: (geometry.size.width - 2 * margin) * 0.43)
                        Divider()
                        ScrollView {
                            picker.padding(.bottom, 16)
                        }
                    }
                    .padding(.horizontal, margin)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 22) {
                            layoutControls
                            picker
                        }
                        .padding(.horizontal, margin)
                        .padding(.bottom, 18)
                    }
                }

                Divider()
                actionFooter
                    .padding(.horizontal, margin)
                    .padding(.vertical, 12)
                    .background(.background)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(OverflowBrand.paper)
        }
        .onAppear { permissions.refresh(); store.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in permissions.refresh() }
        .confirmationDialog("Reset Icon Selection?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset Icon Selection", role: .destructive) { store.restoreAllAndDisable() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This clears your saved selection and restores the original menu bar.")
        }
    }

    private var allowsSelection: Bool { !store.nativeOperationInProgress }

    private var moveAction: ((MenuBarItem, Bool) -> Void)? {
        guard allowsSelection else { return nil }
        return { item, selected in store.setSelected(item, selected: selected) }
    }

    private var layoutControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Layout Preview")
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            LayoutPreview(
                items: store.items,
                selectedIDs: store.pendingSelectionIDs,
                usesAppHiding: store.usesAppHiding,
                selectedOrder: store.usesAppHiding ? nil : store.pendingSelectionOrder,
                onSelectionChange: moveAction
            )
            Text("Drag an icon between rows or choose its destination in the list.")
                .font(.callout)
                .foregroundStyle(.secondary)
            if !store.usesAppHiding && !store.unavailablePreviewIDs.isDisjoint(with: store.pendingSelectionIDs) {
                VStack(alignment: .leading, spacing: 5) {
                    Label("Some live previews are unavailable.", systemImage: "photo")
                    if !permissions.screenRecordingGranted {
                        Button("Review Screen Recording Access", action: showSettings)
                            .buttonStyle(.link)
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }
            Divider().padding(.vertical, 4)
            Toggle(isOn: Binding(get: { store.pendingHidingEnabled }, set: store.setPendingHidingEnabled)) {
                Text(store.usesAppHiding ? "Hide Apps in Second Row" : "Hide Icons in Second Row")
                    .font(.body.weight(.semibold))
            }
            .toggleStyle(.switch)
            .disabled(!store.canManageHiding || store.nativeOperationInProgress ||
                      (!store.pendingHidingEnabled && store.pendingSelectionIDs.isEmpty))
            Text(hidingDetail)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var hidingDetail: String {
        if !store.canManageHiding { return "This version of macOS supports a second row with the originals visible." }
        if store.pendingSelectionIDs.isEmpty { return "Assign an icon to the second row to enable hiding." }
        if store.pendingHidingEnabled {
            return store.usesAppHiding ? "While OverflowBar runs, it hides the original icons for these apps." : "While OverflowBar runs, it hides the original icons assigned to the second row."
        }
        return "The originals remain visible in the menu bar."
    }

    @ViewBuilder
    private var picker: some View {
        if !permissions.accessibilityGranted && !store.items.contains(where: { $0.layoutSelectionID(usesAppHiding: store.usesAppHiding) != nil }) {
            ContentUnavailableView {
                Label("Menu Bar Access Needed", systemImage: "menubar.rectangle")
            } description: {
                Text("Your apps appear here once OverflowBar has Accessibility access.")
            }
            .frame(maxWidth: .infinity)
        } else {
            LayoutSelectionPicker(
                items: store.items, selectedIDs: store.pendingSelectionIDs, usesAppHiding: store.usesAppHiding,
                allowsSelection: allowsSelection, onRefresh: store.refresh, onSelectionChange: store.setSelected
            )
        }
    }

    private var permissionNotice: some View {
        HStack(spacing: 10) {
            Image(systemName: "hand.raised").accessibilityHidden(true)
            Text("Allow Accessibility to arrange icons and open their menus.")
                .font(.callout)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Review Access", action: showSettings)
        }
        .padding(10)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 9))
    }

    private var recoveryMenu: some View {
        Menu {
            Button("Retry Hiding", systemImage: "arrow.clockwise", action: store.retryHidingSelectedIcons)
                .disabled(!permissions.accessibilityGranted || !store.canRetryHiding || store.hasPendingMenuBarChanges)
            Button(store.usesAppHiding ? "Restore Originals" : "Reveal Icons", systemImage: "eye", action: store.revealOriginals)
                .disabled(store.nativeOperationInProgress)
            if store.usesAppHiding {
                Button("Open System Menu Bar Settings…", action: store.openSystemMenuBarSettings)
            }
            Divider()
            Button("Reset Icon Selection…", systemImage: "arrow.counterclockwise", role: .destructive) {
                confirmReset = true
            }
            .disabled(store.nativeOperationInProgress)
        } label: {
            Image(systemName: "ellipsis.circle").frame(minWidth: 20, minHeight: 20)
        }
        .accessibilityLabel("Layout Actions")
        .help("Layout Actions")
        .fixedSize()
    }

    private var actionFooter: some View {
        HStack(spacing: 10) {
            if let progress = store.operationProgress {
                ProgressView().controlSize(.small)
                Text(progress).font(.callout)
                Spacer()
                Button("Cancel", action: store.cancelOperation)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    if store.hasPendingMenuBarChanges {
                        Label("Unapplied changes", systemImage: "pencil.circle")
                            .font(.callout.weight(.medium))
                    } else {
                        Label(store.groupHidden ? "Hiding is active" : "Original icons visible",
                              systemImage: store.groupHidden ? "eye.slash" : "eye")
                            .font(.callout.weight(.medium))
                    }
                    if let error = store.lastActivationError {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(error).font(.callout)
                            Button(action: store.dismissActivationFeedback) {
                                Image(systemName: "xmark.circle.fill")
                                    .frame(minWidth: 24, minHeight: 24)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Dismiss Activation Message")
                            .help("Dismiss Activation Message")
                        }
                    }
                    if let message = operationDetail {
                        Text(message).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Button("Discard", action: store.discardMenuBarChanges)
                    .disabled(!store.hasPendingMenuBarChanges || store.nativeOperationInProgress)
                Button("Apply") {
                    if store.pendingHidingEnabled && !permissions.accessibilityGranted {
                        showSettings()
                    } else {
                        store.applyMenuBarChanges()
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!store.canApplyMenuBarChanges)
            }
        }
        .frame(minHeight: 28)
    }

    private var operationDetail: String? {
        if store.hasPendingMenuBarChanges {
            return store.pendingHidingEnabled && !permissions.accessibilityGranted
                ? "Allow Accessibility to apply hiding."
                : "Apply to save this layout."
        }
        if let message = store.layoutOperationMessage, ![
            "Choose the icons to place in the second row.",
            "Selected icons are in the second row.",
            "Menu bar icons are visible."
        ].contains(message) { return message }
        return nil
    }
}
