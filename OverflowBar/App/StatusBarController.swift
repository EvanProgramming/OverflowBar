import AppKit

@MainActor
final class StatusBarController: NSObject {
    private var statusItem: NSStatusItem
    private var dividerItem: NSStatusItem?
    private let store: MenuBarItemStore
    private let panelController: OverflowPanelController
    private var reviewWindow: YearReviewWindow?
    private let showLayout: () -> Void
    private let showSettings: () -> Void
    private let showAbout: () -> Void
    private var compactDividerFrame: CGRect?
    private var hoverTimer: Timer?
    private var hoverRevealState = MenuBarHoverRevealState()
    private var screenObserver: NSObjectProtocol?

    init(store: MenuBarItemStore, showLayout: @escaping () -> Void,
         showSettings: @escaping () -> Void, showAbout: @escaping () -> Void) {
        self.store = store
        self.showLayout = showLayout
        self.showSettings = showSettings
        self.showAbout = showAbout
        // Build SwiftUI first so status-host configuration remains contiguous.
        panelController = OverflowPanelController(store: store, showLayout: showLayout, showSettings: showSettings)
        if !store.usesAppHiding {
            let defaults = UserDefaults.standard
            let controlKey = "NSStatusItem Preferred Position OverflowBarControlItem"
            let dividerKey = "NSStatusItem Preferred Position OverflowBarHiddenSection"
            let control = defaults.object(forKey: controlKey) as? Double
            let divider = defaults.object(forKey: dividerKey) as? Double
            if control == nil || divider == nil || !control!.isFinite || !divider!.isFinite || control! < 0 || divider! <= control! || divider! > 4000 {
                defaults.set(0.0, forKey: controlKey)
                defaults.set(1.0, forKey: dividerKey)
            }
            for name in ["OverflowBarControlItem", "OverflowBarHiddenSection"] {
                defaults.set(true, forKey: "NSStatusItem Visible \(name)")
                defaults.set(true, forKey: "NSStatusItem VisibleCC \(name)")
            }
        }
        statusItem = NSStatusBar.system.statusItem(withLength: max(NSStatusBar.system.thickness, 18))
        statusItem.autosaveName = "OverflowBarControlItem"
        statusItem.button?.image = Self.controlMark(open: false)
        statusItem.button?.setAccessibilityIdentifier("OverflowBarControlItem")
        if !store.usesAppHiding {
            let divider = NSStatusBar.system.statusItem(withLength: MenuBarGroupGeometry.compactDividerLength)
            divider.autosaveName = "OverflowBarHiddenSection"
            divider.button?.image = Self.symbol("line.3.vertical", label: "Hide or reveal the grouped icons")
            dividerItem = divider
        }
        super.init()

        configureControlActions()
        panelController.onViewRecap = { [weak self] in self?.showYearInReview() }
        store.onControlsRecoveryRequested = { [weak self] in self?.recoverControls() }
        store.onShowPanelRequested = { [weak self] in self?.showPanel() }
        store.onLayoutStateChanged = { [weak self] in self?.updateDivider() }
        panelController.onVisibilityChanged = { [weak self] visible in
            guard let self, let button = self.statusItem.button else { return }
            button.image = Self.controlMark(open: visible)
            let label = self.panelController.isHoverPreview ? "Keep OverflowBar Open" :
                (visible ? "Close OverflowBar" : "Open OverflowBar")
            button.setAccessibilityLabel(label)
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in Task { @MainActor [weak self] in
            self?.compactDividerFrame = nil
            self?.updateDivider()
            self?.publishStatusItemWindowIDs()
        } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            self.updateDivider()
            self.publishStatusItemWindowIDs()
        }
        hoverTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.updateHoverReveal() }
        }
    }

    private func configureControlActions() {
        statusItem.isVisible = true
        statusItem.button?.setAccessibilityLabel("Open OverflowBar")
        statusItem.button?.toolTip = "OverflowBar"
        statusItem.button?.setAccessibilityIdentifier("OverflowBarControlItem")
        #if compiler(>=6.4)
        if #available(macOS 27.0, *), store.usesAppHiding {
            statusItem.expandedInterfaceDelegate = self
            let contextClick = NSClickGestureRecognizer(target: self, action: #selector(showControlMenu))
            contextClick.buttonMask = 2
            contextClick.allowedTouchTypes = []
            statusItem.button?.addGestureRecognizer(contextClick)
            panelController.onDismissRequested = { [weak self] in self?.statusItem.expandedInterfaceSession?.cancel() }
            return
        }
        #endif
        dividerItem?.isVisible = true
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePanel)
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        dividerItem?.button?.target = self
        dividerItem?.button?.action = #selector(toggleGroup)
        dividerItem?.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        dividerItem?.button?.setAccessibilityLabel("Hide or reveal grouped menu bar icons")
        dividerItem?.button?.setAccessibilityIdentifier("OverflowBarHiddenSection")

    }

    private func recoverControls() {
        // A missing host has no sane realized placement to preserve. Dispose it before clearing its autosave slot.
        NSStatusBar.system.removeStatusItem(statusItem)
        if let dividerItem { NSStatusBar.system.removeStatusItem(dividerItem) }
        for name in ["OverflowBarControlItem", "OverflowBarHiddenSection"] {
            UserDefaults.standard.removeObject(forKey: "NSStatusItem Preferred Position \(name)")
            UserDefaults.standard.set(true, forKey: "NSStatusItem Visible \(name)")
            UserDefaults.standard.set(true, forKey: "NSStatusItem VisibleCC \(name)")
        }
        statusItem = NSStatusBar.system.statusItem(withLength: 1)
        statusItem.autosaveName = "OverflowBarControlItem"
        statusItem.button?.image = Self.controlMark(open: false)
        statusItem.button?.setAccessibilityIdentifier("OverflowBarControlItem")
        statusItem.length = max(NSStatusBar.system.thickness, 18)
        dividerItem = NSStatusBar.system.statusItem(withLength: 1)
        dividerItem?.autosaveName = "OverflowBarHiddenSection"
        dividerItem?.button?.image = Self.symbol("line.3.vertical", label: "Hide or reveal the grouped icons")
        dividerItem?.button?.setAccessibilityIdentifier("OverflowBarHiddenSection")
        dividerItem?.length = MenuBarGroupGeometry.compactDividerLength
        configureControlActions()
        compactDividerFrame = nil
        publishStatusItemWindowIDs()
    }

    func prepareForTermination(completion: @escaping () -> Void) {
        hoverTimer?.invalidate()
        hoverTimer = nil
        dividerItem?.length = MenuBarGroupGeometry.compactDividerLength
        store.prepareForTermination(completion: completion)
    }

    func pauseForSetup() {
        panelController.close()
        store.pauseForSetup()
        dividerItem?.length = MenuBarGroupGeometry.compactDividerLength
    }

    @objc private func showControlMenu() {
        guard store.hasMenuBarAccess(), let button = statusItem.button else { return }
        panelController.close()
        let menu = NSMenu()
        menu.autoenablesItems = false
        func add(_ title: String, _ action: Selector, key: String = "", enabled: Bool = true) {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.target = self
            item.isEnabled = enabled
        }
        add("Edit Layout…", #selector(editLayoutFromMenu))
        if ChristmasEvent() != nil {
            add("Replay Christmas Card…", #selector(showChristmasCard))
        }
        if store.usage.recap() != nil {
            add("Year in Review…", #selector(showYearInReview))
        }
        add("Settings…", #selector(openSettingsFromMenu), key: ",")
        menu.addItem(.separator())
        if !store.layoutManagementEnabled, !store.canRestoreOriginals, store.canRetryHiding {
            add(store.hideActionTitle, #selector(hideFromMenu), enabled: store.offersHideAction)
        } else {
            add("Restore Originals", #selector(restoreFromMenu), enabled: store.canRestoreOriginals)
        }
        menu.addItem(.separator())
        add("About OverflowBar", #selector(showAboutFromMenu))
        add("Quit OverflowBar", #selector(quitFromMenu), key: "q")
        let anchor = button.overflowBarScreenFrame ?? store.nativeControlFrame("OverflowBarControlItem")
        let location = anchor.map { NSPoint(x: $0.minX, y: $0.minY) } ?? NSEvent.mouseLocation
        menu.popUp(positioning: nil, at: location, in: nil)
    }

    @objc private func showChristmasCard() {
        if let button = statusItem.button { panelController.show(relativeTo: button, replayChristmas: true) }
    }

    @objc func showYearInReview() {
        let date = Date()
        guard let activity = store.usage.recap(on: date) else { return }
        reviewWindow?.close()
        let controller = YearReviewWindow(usage: store.usage, activity: activity, date: date)
        reviewWindow = controller
        controller.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
        store.usage.didShow(.recap(activity.year), on: date)
    }

    @objc private func editLayoutFromMenu() { showLayout() }
    @objc private func showAboutFromMenu() { showAbout() }
    @objc private func openSettingsFromMenu() { showSettings() }
    @objc private func restoreFromMenu() { store.revealOriginals() }
    @objc private func hideFromMenu() { store.retryHidingSelectedIcons() }
    @objc private func quitFromMenu() { NSApp.terminate(nil) }

    func showPanel(userInitiated: Bool = true) {
        if let button = statusItem.button { panelController.show(relativeTo: button, userInitiated: userInitiated) }
    }

    @objc private func togglePanel() {
        guard store.hasMenuBarAccess() else { return }
        let event = NSApp.currentEvent
        switch StatusItemClick(modifiers: event?.modifierFlags ?? [], secondaryButton: event?.type == .rightMouseUp) {
        case .revealOriginals:
            store.revealOriginals()
        case .controlMenu:
            showControlMenu()
        case .panel:
            guard let button = statusItem.button else { return }
            panelController.toggle(relativeTo: button)
            if store.preferencesExplanationPending { store.showManualGroupingExplanation() }
        }
    }

    @objc private func toggleGroup() {
        guard !store.nativeOperationInProgress else { return }
        if store.selectedIDs.isEmpty { showLayout() }
        else { store.setLayoutManagementEnabled(!store.groupHidden) }
    }

    private func updateDivider() {
        guard !store.usesAppHiding else { return }
        let osMajorVersion = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        if !MenuBarGroupGeometry.supportsHiding(osMajorVersion: osMajorVersion) {
            store.setLayoutManagementEnabled(false)
        }
        dividerItem?.length = store.groupHidden ? 10_000 : MenuBarGroupGeometry.compactDividerLength
        if !store.groupHidden {
            compactDividerFrame = store.nativeControlFrame("OverflowBarHiddenSection")
            store.updateDividerFrame(compactDividerFrame)
        }
    }

    private func publishStatusItemWindowIDs() { store.refresh() }

    private func updateHoverReveal() {
        let enabled = UserDefaults.standard.bool(forKey: "hoverRevealEnabled")
        guard enabled || panelController.isHoverPreview else {
            hoverRevealState = MenuBarHoverRevealState()
            return
        }
        let mouseLocation = NSEvent.mouseLocation
        let pointerInMenuBar = NSScreen.screens.contains { screen in
            screen.frame.contains(mouseLocation) && mouseLocation.y >= screen.frame.maxY - NSStatusBar.system.thickness - 2
        }
        panelController.updateHover(enabled: enabled, inMenuBar: pointerInMenuBar, at: mouseLocation)
        guard hoverRevealState.shouldReveal(
                enabled: enabled,
                pointerInMenuBar: pointerInMenuBar,
                operationInProgress: store.nativeOperationInProgress || NSEvent.pressedMouseButtons != 0
              ),
              let button = statusItem.button else { return }
        panelController.show(relativeTo: button, takeKeyboardFocus: false)
    }

    static func controlMark(open: Bool) -> NSImage {
        let image = NSImage(size: .init(width: 18, height: 16), flipped: false) { _ in
            NSColor.black.set()
            NSBezierPath(roundedRect: .init(x: 1, y: 9, width: 9, height: 4), xRadius: 2, yRadius: 2).fill()
            NSBezierPath(roundedRect: .init(x: 12, y: 8, width: 5, height: 5), xRadius: 1.5, yRadius: 1.5).fill()
            let lowerRail = NSBezierPath(roundedRect: .init(x: 1.75, y: 2.75, width: 14.5, height: 3.5),
                                         xRadius: 1.75, yRadius: 1.75)
            if open {
                lowerRail.fill()
            } else {
                lowerRail.lineWidth = 1.5
                lowerRail.stroke()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = open ? "Close OverflowBar" : "Open OverflowBar"
        return image
    }

    private static func symbol(_ name: String, label: String) -> NSImage? {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: label)
        image?.isTemplate = true
        return image
    }

    deinit {
        hoverTimer?.invalidate()
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
    }
}

#if compiler(>=6.4)
@available(macOS 27.0, *)
extension StatusBarController: NSStatusItemExpandedInterfaceDelegate {
    func statusItem(_ statusItem: NSStatusItem, didBegin session: NSStatusItemExpandedInterfaceSession) {
        guard store.hasMenuBarAccess() else { session.cancel(); return }
        switch StatusItemClick(modifiers: NSEvent.modifierFlags) {
        case .revealOriginals:
            store.revealOriginals()
            session.cancel()
        case .controlMenu:
            session.cancel()
            showControlMenu()
        case .panel:
            guard let button = statusItem.button else { session.cancel(); return }
            panelController.show(relativeTo: button)
        }
    }

    func statusItemDidEndExpandedInterfaceSession(_ statusItem: NSStatusItem, animated: Bool) {
        panelController.close(cancelSession: false)
    }
}
#endif

enum StatusItemClick {
    case panel, controlMenu, revealOriginals

    init(modifiers: NSEvent.ModifierFlags, secondaryButton: Bool = false) {
        if modifiers.contains(.option) { self = .revealOriginals }
        else if secondaryButton || modifiers.contains(.control) { self = .controlMenu }
        else { self = .panel }
    }
}

struct MenuBarHoverRevealState {
    private var pointerWasInMenuBar = false

    mutating func shouldReveal(enabled: Bool, pointerInMenuBar: Bool, operationInProgress: Bool) -> Bool {
        guard enabled else { pointerWasInMenuBar = false; return false }
        let enteredMenuBar = pointerInMenuBar && !pointerWasInMenuBar
        pointerWasInMenuBar = pointerInMenuBar
        return enteredMenuBar && !operationInProgress
    }
}

extension NSStatusBarButton {
    var overflowBarScreenFrame: CGRect? { overflowBarScreenFrame(title: "OverflowBarControlItem") }

    func overflowBarScreenFrame(title: String) -> CGRect? {
        if let window {
            let frame = window.convertToScreen(convert(bounds, to: nil))
            if frame.width > 0, frame.height > 0,
               NSScreen.screens.contains(where: { $0.frame.insetBy(dx: -2, dy: -2).contains(CGPoint(x: frame.maxX - 1, y: frame.midY)) }) { return frame }
        }
        let axFrame = accessibilityFrame()
        if axFrame.width > 0, axFrame.height > 0,
           NSScreen.screens.contains(where: { $0.frame.insetBy(dx: -2, dy: -2).contains(CGPoint(x: axFrame.maxX - 1, y: axFrame.midY)) }) { return axFrame }
        return nil
    }
}
