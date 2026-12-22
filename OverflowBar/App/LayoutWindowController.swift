import AppKit
import SwiftUI

@MainActor
final class LayoutWindowController: NSWindowController, NSToolbarDelegate, NSMenuItemValidation {
    private static let defaultContentSize = NSSize(width: 620, height: 430)
    private static let openRowID = NSToolbarItem.Identifier("OpenSecondRow")
    private static let refreshID = NSToolbarItem.Identifier("RefreshMenuBarItems")
    private static let actionsID = NSToolbarItem.Identifier("LayoutActions")
    private let store: MenuBarItemStore
    private let permissions: PermissionManager

    init(store: MenuBarItemStore, permissions: PermissionManager,
         frameAutosaveName: NSWindow.FrameAutosaveName = "OverflowBarLayoutEditor", showPermissions: @escaping () -> Void) {
        self.store = store
        self.permissions = permissions
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: Self.defaultContentSize),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        super.init(window: window)
        window.title = "Menu Bar Layout"
        let host = NSHostingView(rootView: LayoutEditorView(
            store: store, permissions: permissions, showSettings: showPermissions))
        // The table scrolls inside the user's window. Its ideal height may include every row.
        host.sizingOptions = []
        window.contentView = host
        window.contentMinSize = NSSize(width: 500, height: 370)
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

    override func showWindow(_ sender: Any?) {
        if window?.isVisible == false { store.prepareLayoutVisit() }
        super.showWindow(sender)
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
        [.flexibleSpace, Self.openRowID, Self.refreshID, Self.actionsID]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        let item: NSToolbarItem
        switch id {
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

    static func menuBarCommands(usesAppHiding: Bool) -> NSMenu {
        let menu = actionsMenu(target: nil, usesAppHiding: usesAppHiding)
        menu.title = "Layout"
        menu.insertItem(withTitle: "Open Second Row", action: #selector(openSecondRow), keyEquivalent: "", at: 0)
        menu.insertItem(withTitle: "Refresh Icons", action: #selector(refreshIcons), keyEquivalent: "r", at: 1)
        menu.insertItem(.separator(), at: 2)
        return menu
    }

    private static func actionsMenu(target: LayoutWindowController?, usesAppHiding: Bool) -> NSMenu {
        let menu = NSMenu(title: "Layout Actions")
        func add(_ title: String, _ action: Selector) {
            menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = target
        }
        add("Retry Hiding", #selector(retryHiding))
        add(usesAppHiding ? "Restore Originals" : "Reveal Icons", #selector(revealOriginals))
        if usesAppHiding { add("Open System Menu Bar Settings…", #selector(openMenuBarSettings)) }
        menu.addItem(.separator())
        add("Reset Icon Selection…", #selector(confirmReset))
        return menu
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(retryHiding):
            permissions.accessibilityGranted && store.canRetryHiding && !store.hasPendingMenuBarChanges
        case #selector(confirmReset), #selector(revealOriginals):
            !store.nativeOperationInProgress
        default:
            true
        }
    }

    @objc private func openSecondRow() { store.onShowPanelRequested?() }
    @objc private func refreshIcons() { store.refresh() }
    @objc private func retryHiding() { store.retryHidingSelectedIcons() }
    @objc private func revealOriginals() { store.revealOriginals() }
    @objc private func openMenuBarSettings() { store.openSystemMenuBarSettings() }

    @objc private func confirmReset() {
        guard let window, !store.nativeOperationInProgress else { return }
        let alert = NSAlert()
        alert.messageText = "Reset icon selection?"
        alert.informativeText = "This clears your saved selection and restores the original menu bar."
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
