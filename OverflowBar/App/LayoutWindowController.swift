import AppKit
import SwiftUI

@MainActor
final class LayoutWindowController: NSWindowController, NSWindowDelegate, NSToolbarDelegate,
                                    NSToolbarItemValidation, NSMenuItemValidation, NSSearchFieldDelegate {
    private static let defaultContentSize = NSSize(width: 620, height: 430)
    private static let openRowID = NSToolbarItem.Identifier("OpenSecondRow")
    private static let refreshID = NSToolbarItem.Identifier("RefreshMenuBarItems")
    private static let actionsID = NSToolbarItem.Identifier("LayoutActions")
    private static let searchID = NSToolbarItem.Identifier("FindMenuBarIcons")
    private let search = LayoutSearch()
    private let searchItem = NSSearchToolbarItem(itemIdentifier: LayoutWindowController.searchID)
    private let store: MenuBarItemStore
    private let permissions: PermissionManager
    private let showPermissions: () -> Void

    init(store: MenuBarItemStore, permissions: PermissionManager,
         frameAutosaveName: NSWindow.FrameAutosaveName = "OverflowBarLayoutEditor", showPermissions: @escaping () -> Void) {
        self.store = store
        self.permissions = permissions
        self.showPermissions = showPermissions
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: Self.defaultContentSize),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        super.init(window: window)
        window.delegate = self
        window.title = "Menu Bar Layout"
        let host = NSHostingView(rootView: LayoutEditorView(
            store: store, permissions: permissions, search: search,
            showPermissions: showPermissions, clearSearch: { [weak self] in self?.clearSearch() },
            onDone: { [weak self] in self?.close() }))
        // The table scrolls inside the user's window. Its ideal height may include every row.
        host.sizingOptions = [.minSize]
        window.contentView = host
        let toolbar = NSToolbar(identifier: "OverflowBarLayout")
        toolbar.displayMode = .iconOnly
        toolbar.delegate = self
        window.toolbar = toolbar
        window.toolbarStyle = .unified
        window.setContentSize(Self.defaultContentSize)
        let defaultFrameHeight = window.frame.height
        window.center()
        window.setFrameAutosaveName(frameAutosaveName)
        if let screen = window.screen ?? NSScreen.main {
            let restoredFrame = window.frame
            let correctedFrame = Self.fitting(restoredFrame, in: screen.visibleFrame, defaultHeight: defaultFrameHeight)
            if correctedFrame != restoredFrame {
                window.setFrame(correctedFrame, display: false)
                window.saveFrame(usingName: frameAutosaveName)
            }
        }
    }

    static func fitting(_ frame: NSRect, in visibleFrame: NSRect, defaultHeight: CGFloat) -> NSRect {
        guard !visibleFrame.contains(frame) else { return frame }
        let width = min(frame.width, visibleFrame.width)
        let height = frame.height > visibleFrame.height ? min(defaultHeight, visibleFrame.height) : frame.height
        if !visibleFrame.intersects(frame) {
            return NSRect(x: visibleFrame.midX - width / 2, y: visibleFrame.midY - height / 2,
                          width: width, height: height)
        }
        return NSRect(x: min(max(frame.minX, visibleFrame.minX), visibleFrame.maxX - width),
                      y: min(max(frame.maxY - height, visibleFrame.minY), visibleFrame.maxY - height),
                      width: width, height: height)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, Self.openRowID, Self.refreshID, Self.actionsID, Self.searchID]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        let item: NSToolbarItem
        switch id {
        case Self.searchID:
            searchItem.label = store.usesAppHiding ? "Find Apps" : "Find Icons"
            searchItem.searchField.placeholderString = store.usesAppHiding ? "Find apps" : "Find icons"
            searchItem.searchField.delegate = self
            searchItem.preferredWidthForSearchField = 160
            return searchItem
        case Self.openRowID:
            item = NSToolbarItem(itemIdentifier: id)
            item.label = "Open Second Row"
            item.image = StatusBarController.controlMark(open: true)
            item.image?.accessibilityDescription = item.label
            item.action = #selector(openSecondRow)
        case Self.refreshID:
            item = NSToolbarItem(itemIdentifier: id)
            item.label = "Refresh Icons"
            item.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: item.label)
            item.action = #selector(refreshIcons)
        case Self.actionsID:
            let more = NSMenuToolbarItem(itemIdentifier: id)
            more.label = "Layout Actions"
            more.menu = Self.actionsMenu(target: self, usesAppHiding: store.usesAppHiding)
            more.image = NSImage(systemSymbolName: "ellipsis", accessibilityDescription: more.label)
            item = more
        default:
            return nil
        }
        item.toolTip = item.label
        item.target = self
        return item
    }

    static func editCommands() -> NSMenu {
        let menu = NSMenu(title: "Edit")
        menu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        menu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        menu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        menu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        menu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        return menu
    }

    static func menuBarCommands(usesAppHiding: Bool) -> NSMenu {
        let menu = actionsMenu(target: nil, usesAppHiding: usesAppHiding)
        menu.title = "Layout"
        menu.insertItem(withTitle: "Open Second Row", action: #selector(openSecondRow), keyEquivalent: "", at: 0)
        menu.insertItem(withTitle: "Refresh Icons", action: #selector(refreshIcons), keyEquivalent: "r", at: 1)
        menu.insertItem(withTitle: "Find…", action: #selector(focusSearch), keyEquivalent: "f", at: 2)
        menu.insertItem(.separator(), at: 3)
        return menu
    }

    private static func actionsMenu(target: LayoutWindowController?, usesAppHiding: Bool) -> NSMenu {
        let menu = NSMenu(title: "Layout Actions")
        func add(_ title: String, _ action: Selector) {
            menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = target
        }
        add("Retry Hiding", #selector(retryHiding))
        add("Restore Originals", #selector(revealOriginals))
        if usesAppHiding { add("Open System Menu Bar Settings…", #selector(openMenuBarSettings)) }
        else { add("Live Icon Previews…", #selector(openPermissions)) }
        menu.addItem(.separator())
        add("Reset Icon Selection…", #selector(confirmReset))
        return menu
    }

    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? { store.layoutUndoManager }

    private var canShowSecondRow: Bool {
        !store.hasPendingMenuBarChanges && !store.nativeOperationInProgress
    }

    func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
        guard item.itemIdentifier == Self.openRowID else { return true }
        item.toolTip = store.hasPendingMenuBarChanges ? "Apply or discard your changes to open the row." : item.label
        return canShowSecondRow
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(retryHiding) { menuItem.title = store.hideActionTitle }
        return switch menuItem.action {
        case #selector(openSecondRow): canShowSecondRow
        case #selector(retryHiding):
            permissions.accessibilityGranted && store.canRetryHiding && !store.hasPendingMenuBarChanges
        case #selector(revealOriginals):
            store.canRestoreOriginals
        case #selector(confirmReset):
            !store.nativeOperationInProgress
        default:
            true
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        guard let field = notification.object as? NSSearchField else { return }
        search.query = field.stringValue
    }

    func searchFieldDidEndSearching(_ sender: NSSearchField) { search.query = "" }

    func windowWillClose(_ notification: Notification) { clearSearch() }

    private func clearSearch() {
        searchItem.searchField.stringValue = ""
        search.query = ""
        searchItem.endSearchInteraction()
    }

    @objc private func focusSearch() { searchItem.beginSearchInteraction() }
    @objc private func openPermissions() { showPermissions() }
    @objc private func openSecondRow() { if canShowSecondRow { store.onShowPanelRequested?() } }
    @objc private func refreshIcons() { store.refresh() }
    @objc private func retryHiding() { store.retryHidingSelectedIcons() }
    @objc private func revealOriginals() { store.revealOriginals() }
    @objc private func openMenuBarSettings() { store.openSystemMenuBarSettings() }

    @objc private func confirmReset() {
        guard let window, !store.nativeOperationInProgress else { return }
        let alert = NSAlert()
        alert.messageText = "Reset icon selection?"
        alert.informativeText = "This clears your selection and any unapplied changes, then restores the original menu bar."
        let reset = alert.addButton(withTitle: "Reset Icon Selection")
        reset.hasDestructiveAction = true
        let cancel = alert.addButton(withTitle: "Cancel")
        cancel.keyEquivalent = "\u{1b}"
        alert.window.defaultButtonCell = cancel.cell as? NSButtonCell
        alert.beginSheetModal(for: window) { [weak self] result in
            if result == .alertFirstButtonReturn { self?.store.restoreAllAndDisable() }
        }
    }
}
