import SwiftUI

struct LayoutEditorView: View {
    @Environment(\.openURL) private var openURL
    @ObservedObject var store: MenuBarItemStore
    @ObservedObject var permissions: PermissionManager
    let showSettings: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            LayoutPreview(
                items: store.items, selectedIDs: store.pendingSelectionIDs, usesAppHiding: store.usesAppHiding,
                selectedOrder: store.usesAppHiding ? nil : store.pendingSelectionOrder,
                onSelectionChange: store.nativeOperationInProgress ? nil : changeSelection
            )
            Divider()
            LayoutSelectionPicker(
                items: store.items, selectedIDs: store.pendingSelectionIDs, usesAppHiding: store.usesAppHiding,
                allowsSelection: !store.nativeOperationInProgress, onRefresh: store.refresh, onSelectionChange: changeSelection
            )
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                layoutFeedback
                editingActions
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { store.refresh() }
    }

    private func changeSelection(_ item: MenuBarItem, selected: Bool) {
        store.setSelected(item, selected: selected)
    }

    @ViewBuilder
    private var layoutFeedback: some View {
        if !store.usesAppHiding && !store.unavailablePreviewIDs.isDisjoint(with: store.pendingSelectionIDs) {
            HStack {
                if permissions.screenRecordingGranted {
                    Text("Some live previews couldn’t be refreshed.")
                } else {
                    Text("Showing app icons.")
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
                if store.showsGitHubInvitation && !store.hasPendingMenuBarChanges && store.lastActivationError == nil {
                    Button {
                        openURL(URL(string: "https://github.com/EvanProgramming/OverflowBar")!) { opened in
                            if opened { store.showsGitHubInvitation = false }
                        }
                    } label: {
                        Label("Star on GitHub", systemImage: "star")
                    }
                    .buttonStyle(.link)
                    .help("Open OverflowBar on GitHub in your browser")
                    Button {
                        store.showsGitHubInvitation = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Dismiss GitHub invitation")
                    .help("Dismiss")
                }
                Spacer()
                Button("Discard", action: store.discardMenuBarChanges)
                    .disabled(!store.hasPendingMenuBarChanges || store.nativeOperationInProgress)
                Button("Apply", action: store.applyMenuBarChanges)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!store.canApplyMenuBarChanges)
            }
        }
        .controlSize(.regular)
    }
}
