import AppKit
import SwiftUI

struct PanelHoverState {
    private(set) var isPreview = false
    private var outsideSince: TimeInterval?

    mutating func show(takingFocus: Bool) {
        isPreview = !takingFocus
        outsideSince = nil
    }

    mutating func shouldDismiss(enabled: Bool, pointerInside: Bool, now: TimeInterval) -> Bool {
        guard isPreview else { return false }
        guard enabled else { return true }
        if pointerInside { outsideSince = nil; return false }
        // A short diagonal trip from the menu bar to the row can cross empty space.
        guard let outsideSince else { self.outsideSince = now; return false }
        return now - outsideSince >= 0.3
    }

    func shouldCloseOnClick(visible: Bool, closing: Bool) -> Bool {
        visible && !closing && !isPreview
    }
}

@MainActor
final class OverflowPanel: NSPanel {
    var onCancel: (() -> Void)?
    var onShelfKey: ((NSEvent) -> Bool)?

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, onShelfKey?(event) == true { return }
        super.sendEvent(event)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

@MainActor
final class OverflowPanelController: NSObject, NSWindowDelegate {
    private let panel: OverflowPanel
    private let store: MenuBarItemStore
    private let christmas = ChristmasDelivery()
    private let presentation = OverflowPanelPresentationState()
    private var globalEventMonitor: Any?
    private var localEventMonitor: Any?
    private var screenObserver: NSObjectProtocol?
    private var previewTimer: Timer?
    private var closeWorkItem: DispatchWorkItem?
    private var hover = PanelHoverState()
    private weak var anchorButton: NSStatusBarButton?
    private var measuredHeight: CGFloat?
    var onDismissRequested: (() -> Void)?
    var onVisibilityChanged: ((Bool) -> Void)?
    var onViewRecap: (() -> Void)?

    init(store: MenuBarItemStore, showLayout: @escaping () -> Void, showSettings: @escaping () -> Void) {
        self.store = store
        panel = OverflowPanel(contentRect: .init(x: 0, y: 0, width: 260, height: 48), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        store.onPreviewAccessChanged = { [weak self] in self?.updatePreviewTimer() }
        panel.title = "OverflowBar Panel"
        panel.setAccessibilityLabel("OverflowBar Panel")
        panel.level = .statusBar
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.canHide = false
        panel.onCancel = { [weak self] in self?.close() }
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.animationBehavior = .none
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        let editLayout: () -> Void = { [weak self] in self?.close(); showLayout() }
        let openSettings: () -> Void = { [weak self] in self?.close(); showSettings() }
        panel.onShelfKey = { [weak self] event in
            guard let self, self.closeWorkItem == nil else { return false }
            self.christmas.stop()
            let items = self.store.overflowItems
            let controls = OverflowPanelControl.ordered(itemIDs: items.map(\.id), showTools: self.showTools,
                                                        includesClose: self.store.usesAppHiding,
                                                        hasInvitation: self.presentation.invitation != nil)
            return self.presentation.handleKey(event, controls: controls,
                                               rightToLeft: self.presentation.rightToLeft) { control, button in
                switch control {
                case .item(let id):
                    if let item = items.first(where: { $0.id == id }) { self.activate(item, button: button) }
                case .layout: editLayout()
                case .settings: openSettings()
                case .close: self.close()
                case .invitationPrimary: self.respondToInvitation(accept: true)
                case .invitationDismiss: self.respondToInvitation(accept: false)
                }
            }
        }
        panel.contentView = NSHostingView(rootView: OverflowPanelView(
            store: store, presentation: presentation,
            showLayout: editLayout, showSettings: openSettings,
            onClose: { [weak self] in self?.close() },
            onInvitation: { [weak self] in self?.respondToInvitation(accept: $0) },
            onActivate: { [weak self] item, button in self?.activate(item, button: button) },
            onResize: { [weak self] height in
                guard let self, self.presentation.isPresented, let anchor = self.anchorButton else { return }
                if let height { self.measuredHeight = height.rounded(.up) }
                _ = self.positionPanel(relativeTo: anchor)
            }
        ))
        panel.orderOut(nil)
        for name in [Notification.Name.NSCalendarDayChanged, .NSSystemTimeZoneDidChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(refreshChristmas), name: name, object: nil)
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.panel.isVisible, let button = self.anchorButton else { return }
                self.christmas.stop()
                _ = self.positionPanel(relativeTo: button)
            }
        }
    }

    @objc nonisolated private func refreshChristmas() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.presentation.christmas = ChristmasEvent() != nil
            if !self.presentation.christmas { self.christmas.stop() }
        }
    }

    private var showTools: Bool { UserDefaults.standard.bool(forKey: OverflowPanelControl.showToolsKey) }

    private var firstControl: OverflowPanelControl {
        store.overflowItems.first.map { .item($0.id) } ?? .layout
    }

    var isHoverPreview: Bool { hover.isPreview }

    func updateHover(enabled: Bool, inMenuBar: Bool, at point: CGPoint) {
        guard hover.isPreview else { return }
        let inside = inMenuBar || panel.frame.insetBy(dx: -6, dy: -8).contains(point)
        if hover.shouldDismiss(enabled: enabled, pointerInside: inside, now: ProcessInfo.processInfo.systemUptime) {
            close()
        }
    }

    func toggle(relativeTo button: NSStatusBarButton) {
        if hover.shouldCloseOnClick(visible: panel.isVisible, closing: closeWorkItem != nil) { close() }
        else { show(relativeTo: button) }
    }

    private func pinPreview() {
        guard hover.isPreview else { return }
        hover.show(takingFocus: true)
        onVisibilityChanged?(true)
    }

    func show(relativeTo button: NSStatusBarButton, takeKeyboardFocus: Bool = true,
              userInitiated: Bool = true, replayChristmas: Bool = false) {
        guard store.hasMenuBarAccess() else { return }
        let holiday = ChristmasEvent()
        let gift = holiday.flatMap {
            $0.shouldDeliver(userInitiated: userInitiated, takesFocus: takeKeyboardFocus, replay: replayChristmas) ? $0 : nil
        }
        let wasClosing = closeWorkItem != nil
        closeWorkItem?.cancel()
        closeWorkItem = nil
        guard !panel.isVisible || wasClosing else {
            if takeKeyboardFocus {
                pinPreview()
                panel.makeKey()
                if let gift, replayChristmas || presentation.keyboardSelection == nil {
                    presentation.invitation = nil
                    christmas.start(gift, from: panel, reduceMotion: reduceMotion)
                }
                if presentation.keyboardSelection == nil { presentation.keyboardSelection = firstControl }
            }
            return
        }
        anchorButton = button
        measuredHeight = nil
        presentation.feedback = nil
        presentation.linkFailed = false
        presentation.christmas = holiday != nil
        let canInvite = gift == nil && userInitiated && takeKeyboardFocus && !store.overflowItems.isEmpty &&
            !store.nativeOperationInProgress && store.lastActivationError == nil && !store.hasPendingMenuBarChanges
        presentation.invitation = canInvite ? store.usage.invitation() : nil
        presentation.showsKeyboardFocus = takeKeyboardFocus && NSApp.currentEvent?.type == .keyDown
        presentation.keyboardSelection = takeKeyboardFocus ? firstControl : nil
        guard positionPanel(relativeTo: button) else { return }
        hover.show(takingFocus: takeKeyboardFocus)
        presentation.isPresented = false
        panel.orderFrontRegardless()
        if takeKeyboardFocus { panel.makeKey() }
        onVisibilityChanged?(true)
        if let gift { christmas.start(gift, from: panel, reduceMotion: reduceMotion) }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.panel.isVisible, self.closeWorkItem == nil else { return }
            if let invitation = self.presentation.invitation {
                self.store.usage.didShow(invitation)
            }
            withAnimation(self.reduceMotion ? nil : .spring(duration: 0.32, bounce: 0.13)) {
                self.presentation.isPresented = true
            } completion: {
                self.panel.invalidateShadow()
            }
            // Start work after presentation, even if another main-actor task
            // ran between orderFront and this first visible frame.
            Task { @MainActor [weak self] in
                guard let self, self.presentation.isPresented else { return }
                self.store.refreshIfWindowSetChanged(immediate: false)
                await self.store.refreshPreviewAccess?()
                self.updatePreviewTimer()
            }
        }
        if let globalEventMonitor { NSEvent.removeMonitor(globalEventMonitor) }
        globalEventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, !self.pointerOverControl, !NativeEventRelay.isRelayedClick(event.cgEvent) else { return }
            self.close()
        }
        if let localEventMonitor { NSEvent.removeMonitor(localEventMonitor) }
        localEventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            if self?.christmas.contains(event.window) == true { return event }
            if let self, event.window === self.panel,
               let content = self.panel.contentView,
               content.bounds.contains(content.convert(event.locationInWindow, from: nil)) {
                self.pinPreview()
                self.christmas.stop()
                return event
            }
            // The status button handles its own mouse-up, including a click
            // that turns a passive preview into a keyboard-accessible panel.
            if self?.pointerOverControl == true || NativeEventRelay.isRelayedClick(event.cgEvent) { return event }
            DispatchQueue.main.async { self?.close() }
            return event
        }
    }

    private var pointerOverControl: Bool {
        let frame = anchorButton?.overflowBarScreenFrame ?? store.nativeControlFrame("OverflowBarControlItem")
        return frame?.contains(NSEvent.mouseLocation) == true
    }

    private func updatePreviewTimer() {
        guard panel.isVisible, presentation.isPresented, store.livePreviewsEnabled else {
            previewTimer?.invalidate()
            previewTimer = nil
            return
        }
        guard previewTimer == nil else { return }
        store.refreshImages()
        previewTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.presentation.isPresented else { return }
                self.store.refreshImages()
            }
        }
    }

    private func respondToInvitation(accept: Bool) {
        guard let invitation = presentation.invitation else { return }
        if accept {
            switch invitation {
            case .recap:
                close()
                onViewRecap?()
                return
            case .star, .reminder:
                guard store.usage.openGitHub(using: { NSWorkspace.shared.open($0) }) else {
                    presentation.linkFailed = true
                    return
                }
                close()
                return
            }
        }
        presentation.invitation = nil
        presentation.keyboardSelection = firstControl
    }

    private func activate(_ item: MenuBarItem, button: CGMouseButton) {
        christmas.stop()
        presentation.invitation = nil
        guard !store.nativeOperationInProgress else {
            presentation.feedback = "A menu bar action is in progress. Try again when it finishes."
            return
        }
        presentation.feedback = nil
        store.activate(item, mouseButton: button) { [weak self] result in
            guard let self else { return }
            switch result {
            case .activated:
                self.close()
            case .itemChanged, .awaitingManualInterface, .unobserved, .manualFallback, .unavailable:
                self.presentation.feedback = self.store.lastActivationError
                    ?? result.layoutMessage(groupHidden: self.store.groupHidden)
                    ?? "This icon couldn’t be opened. Check its original in the menu bar or edit your layout."
            }
        }
    }

    func close(cancelSession: Bool = true) {
        guard panel.isVisible, closeWorkItem == nil else { return }
        hover = PanelHoverState()
        christmas.stop()
        previewTimer?.invalidate(); previewTimer = nil
        store.cancelPendingCapture()
        if let globalEventMonitor { NSEvent.removeMonitor(globalEventMonitor); self.globalEventMonitor = nil }
        if let localEventMonitor { NSEvent.removeMonitor(localEventMonitor); self.localEventMonitor = nil }
        onVisibilityChanged?(false)
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) {
            presentation.isPresented = false
        }
        let workItem = DispatchWorkItem { [weak self] in
            self?.panel.orderOut(nil)
            self?.closeWorkItem = nil
        }
        closeWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0 : 0.14), execute: workItem)
        if cancelSession { onDismissRequested?() }
    }

    deinit {
        previewTimer?.invalidate()
        if let globalEventMonitor { NSEvent.removeMonitor(globalEventMonitor) }
        if let localEventMonitor { NSEvent.removeMonitor(localEventMonitor) }
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        closeWorkItem?.cancel()
    }

    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private func positionPanel(relativeTo button: NSStatusBarButton) -> Bool {
        let fallbackFrame = (NSScreen.main ?? NSScreen.screens.first).map { screen in
            let size = NSStatusBar.system.thickness
            return CGRect(x: screen.visibleFrame.maxX - size - 8, y: screen.visibleFrame.maxY, width: size, height: size)
        }
        let nativeFrame = store.nativeControlFrame("OverflowBarControlItem")
        let buttonFrame = store.usesAppHiding ? button.overflowBarScreenFrame ?? nativeFrame : nativeFrame ?? button.overflowBarScreenFrame
        guard let buttonFrame = MenuBarGroupGeometry.panelAnchorFrame(
                buttonFrame: buttonFrame,
                fallbackFrame: fallbackFrame
              ),
              let screen = screen(containing: CGPoint(x: buttonFrame.midX, y: buttonFrame.midY)) else { return false }
        let usableFrame = usableFrame(for: screen)
        guard !usableFrame.isNull, usableFrame.width > 0, usableFrame.height > 0 else { return false }

        let layout = OverflowPanelLayout(items: store.overflowItems, touchSized: store.usesAppHiding,
                                         hasFeedback: presentation.expanded, showTools: showTools)
        let width = layout.width(available: usableFrame.width)
        let height = max(layout.rowHeight, measuredHeight ?? 0)
        let size = NSSize(width: width, height: height)
        if panel.frame.size != size { panel.setContentSize(size) }

        let minimumX = usableFrame.minX + 8
        let maximumX = usableFrame.maxX - width - 8
        let x = maximumX >= minimumX
            ? min(max(buttonFrame.midX - width / 2, minimumX), maximumX)
            : usableFrame.midX - width / 2
        let proposedY = buttonFrame.minY - height - 5
        let minimumY = usableFrame.minY + 6
        let maximumY = usableFrame.maxY - height - 5
        let y = maximumY >= minimumY ? min(max(proposedY, minimumY), maximumY) : usableFrame.midY - height / 2
        panel.setFrameOrigin(.init(x: x.rounded(.toNearestOrAwayFromZero), y: y.rounded(.toNearestOrAwayFromZero)))
        return true
    }

    private func screen(containing point: CGPoint) -> NSScreen? {
        NSScreen.screens.first(where: { $0.frame.insetBy(dx: -1, dy: -1).contains(point) }) ?? NSScreen.main
    }

    private func usableFrame(for screen: NSScreen) -> CGRect {
        let insets = screen.safeAreaInsets
        let safeFrame = CGRect(
            x: screen.frame.minX + insets.left,
            y: screen.frame.minY + insets.bottom,
            width: max(0, screen.frame.width - insets.left - insets.right),
            height: max(0, screen.frame.height - insets.top - insets.bottom)
        )
        let intersection = screen.visibleFrame.intersection(safeFrame)
        return intersection.isNull ? screen.visibleFrame : intersection
    }
}
