import SwiftUI

@MainActor
final class LayoutSearch: ObservableObject {
    @Published var query = ""
}

extension MenuBarItemStore {
    var layoutSelectionSummary: String {
        if hasPendingMenuBarChanges {
            return pendingChangeCount == 1 ? "1 change to apply" : "\(pendingChangeCount) changes to apply"
        }
        let selected = pendingSelectionIDs
        guard !selected.isEmpty else {
            return usesAppHiding ? "Choose apps for the second row." : "Click or drag icons between rows."
        }
        // Keep choices for apps that quit, but only count items in the preview.
        let available = items.compactMap { $0.layoutSelectionID(usesAppHiding: usesAppHiding) }
        let count = selected.intersection(available).count
        if count == 0 { return usesAppHiding ? "Waiting for saved apps" : "Waiting for saved icons" }
        if usesAppHiding { return count == 1 ? "1 app in the row" : "\(count) apps in the row" }
        return count == 1 ? "1 icon in the row" : "\(count) icons in the row"
    }
}

struct LayoutEditorView: View {
    @ObservedObject var store: MenuBarItemStore
    @ObservedObject var permissions: PermissionManager
    @ObservedObject var search: LayoutSearch
    @State private var drag = LayoutDrag()
    @State private var dismissedPreviewReminder = false
    let showPermissions: () -> Void
    let clearSearch: () -> Void
    let onDone: () -> Void

    private var moveAction: ((MenuBarItem, Bool) -> Void)? {
        guard !store.nativeOperationInProgress else { return nil }
        return changeSelection
    }

    var body: some View {
        VStack(spacing: 0) {
            LayoutPreview(
                drag: drag, items: store.items, selectedIDs: store.pendingSelectionIDs, usesAppHiding: store.usesAppHiding,
                selectedOrder: store.usesAppHiding ? nil : store.pendingSelectionOrder,
                onSelectionChange: moveAction
            )
            Divider()
            if store.isLoadingInventory {
                ProgressView("Finding menu bar icons…")
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.items.isEmpty, let message = store.discoveryMessage {
                ContentUnavailableView {
                    Label(message, systemImage: "menubar.rectangle")
                } actions: {
                    Button("Try Again", action: store.refresh)
                }
            } else {
                LayoutSelectionPicker(
                    drag: drag, items: store.items, selectedIDs: store.pendingSelectionIDs, usesAppHiding: store.usesAppHiding,
                    allowsSelection: !store.nativeOperationInProgress, search: search.query, onClearSearch: clearSearch,
                    onRefresh: store.refresh, onSelectionChange: changeSelection
                )
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                layoutFeedback
                editingActions
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(minWidth: 500, minHeight: 370)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay { LayoutDragArtwork(drag: drag) }
        .onAppear { store.refresh() }
    }

    private func changeSelection(_ item: MenuBarItem, selected: Bool) {
        guard let current = store.items.first(where: { $0.id == item.id }) else { return }
        store.setSelected(current, selected: selected)
    }

    @ViewBuilder private var layoutFeedback: some View {
        if let error = store.lastActivationError {
            HStack(alignment: .firstTextBaseline) {
                Text(error)
                Button("Dismiss", action: store.dismissActivationFeedback).buttonStyle(.link)
            }
            .font(.callout)
        } else if !store.items.isEmpty, let message = store.discoveryMessage {
            HStack {
                Text(message)
                Button("Retry", action: store.refresh).buttonStyle(.link)
            }
            .font(.callout)
        } else if !store.hasPendingMenuBarChanges, !store.nativeOperationInProgress,
                  let message = store.layoutOperationMessage {
            Text(message).font(.callout).fixedSize(horizontal: false, vertical: true)
        } else if !store.usesAppHiding, store.prefersLivePreviews, !dismissedPreviewReminder,
                  !store.hasPendingMenuBarChanges, !store.nativeOperationInProgress,
                  permissions.suggestsRepair(.screenRecording) {
            HStack {
                Text("Live previews need approval again.")
                Button("Review…", action: showPermissions).buttonStyle(.link)
                Spacer()
                Button("Dismiss", systemImage: "xmark") { dismissedPreviewReminder = true }
                    .buttonStyle(.borderless)
                    .labelStyle(.iconOnly)
                    .help("Dismiss until next launch")
            }
            .font(.callout)
        } else if store.livePreviewsEnabled && !store.unavailablePreviewIDs.isDisjoint(with: store.pendingSelectionIDs) {
            Text("Showing app icons where live previews are unavailable.").font(.callout)
        }
    }

    private var editingActions: some View {
        HStack(spacing: 8) {
            if let progress = store.operationProgress {
                ProgressView().controlSize(.small)
                Text(progress).font(.callout)
                Spacer()
                Button("Cancel", action: store.cancelOperation)
                    .keyboardShortcut(.cancelAction)
            } else {
                Text(store.layoutSelectionSummary)
                    .font(.callout)
                    .foregroundStyle(store.hasPendingMenuBarChanges ? .primary : .secondary)
                    .monospacedDigit()
                Spacer()
                if store.hasPendingMenuBarChanges {
                    Button("Discard", action: store.discardMenuBarChanges)
                        .disabled(store.nativeOperationInProgress)
                    Button("Apply", action: store.applyMenuBarChanges)
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled(!store.canApplyMenuBarChanges)
                } else {
                    if store.offersHideAction {
                        Button(store.hideActionTitle, action: store.retryHidingSelectedIcons)
                    }
                    Button("Done", action: onDone)
                }
            }
        }
        .controlSize(.regular)
    }
}
