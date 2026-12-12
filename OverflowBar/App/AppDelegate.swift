import AppKit
import Carbon
import ApplicationServices
import OSLog
import Sparkle
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let store = MenuBarItemStore()
    let permissions = PermissionManager()
    private let preferences = PreferencesStore()
    private var statusBarController: StatusBarController?
    private var layoutWindowController: NSWindowController?
    private var settingsWindowController: SettingsWindowController?
    private var onboardingWindowController: NSWindowController?
    private var returnToLayoutOnClose = false
    private var updaterController: SPUStandardUpdaterController?
    private var closing = false
    private var activationObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Logger(subsystem: "com.overflowbar.app", category: "startup").info("Accessibility trusted: \(AXIsProcessTrusted(), privacy: .public)")
        let testing = NSClassFromString("XCTestCase") != nil || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        if !testing { updaterController = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil) }
        activationObserver = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.permissions.refresh() }
        }
        NSApp.setActivationPolicy(.accessory)
        // Hosted tests must not register controls under the installed app's autosave identities.
        if testing { return }
        installApplicationMenu()
        statusBarController = StatusBarController(store: store,
                                                 showLayout: { [weak self] in self?.showLayout() },
                                                 showSettings: { [weak self] in self?.showSettings() })
        store.startMonitoring()
        let loginLaunch = NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword: AEKeyword(keyAELaunchedAsLogInItem)) != nil
        let arguments = ProcessInfo.processInfo.arguments
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if arguments.contains("--show-settings") { self.showSettings() }
            else if arguments.contains("--show-onboarding") { self.showOnboarding() }
            else if arguments.contains("--show-layout") { self.showLayout() }
            else if !arguments.contains("--show-panel") {
                if !self.preferences.hasCompletedOnboarding { self.showOnboarding() }
                else if !loginLaunch { self.showLayout() }
            }
        }
    }

    private func installApplicationMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let menu = NSMenu(title: "OverflowBar")
        main.addItem(appItem)
        appItem.submenu = menu
        menu.addItem(withTitle: "About OverflowBar", action: #selector(openAbout), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Edit Layout…", action: #selector(showLayout), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Settings…", action: #selector(openPreferences), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit OverflowBar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let windowItem = NSMenuItem()
        let window = NSMenu(title: "Window")
        main.addItem(windowItem)
        windowItem.submenu = window
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        NSApp.windowsMenu = window
        NSApp.mainMenu = main
    }

    @objc private func openPreferences() { showSettings() }
    @objc private func openAbout() { showSettings(section: .about) }

    func showSettings(section: SettingsSection? = nil) {
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(
                store: store, permissions: permissions,
                showOnboarding: { [weak self] in self?.showOnboarding() },
                checkForUpdates: { [weak self] in self?.checkForUpdates() })
        }
        if let section { settingsWindowController?.select(section) }
        settingsWindowController?.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func showLayout() {
        if let setup = onboardingWindowController, setup.window?.isVisible == true {
            setup.showWindow(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        if layoutWindowController == nil {
            let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 920, height: 610),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
            window.title = "Menu Bar Layout"
            window.titleVisibility = .hidden
            window.contentView = NSHostingView(rootView: LayoutEditorView(
                store: store, permissions: permissions,
                showSettings: { [weak self] in self?.showSettings(section: .permissions) }))
            window.contentMinSize = .init(width: 530, height: 450)
            window.center()
            window.setFrameAutosaveName("OverflowBarLayoutEditor")
            layoutWindowController = NSWindowController(window: window)
        }
        layoutWindowController?.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func checkForUpdates() {
        updaterController?.checkForUpdates(nil)
    }

    func showOnboarding() {
        if let onboardingWindowController {
            onboardingWindowController.showWindow(nil)
        } else {
            returnToLayoutOnClose = layoutWindowController?.window?.isVisible == true
            layoutWindowController?.window?.orderOut(nil)
            let window = NSWindow(
                contentRect: .init(x: 0, y: 0, width: 730, height: 560),
                styleMask: [.titled, .closable, .resizable],
                backing: .buffered,
                defer: false
            )
            window.delegate = self
            window.title = "Welcome to OverflowBar"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.contentMinSize = .init(width: 530, height: 450)
            window.contentView = NSHostingView(rootView: OnboardingView(
                store: store,
                permissions: permissions,
                onComplete: { [weak self] completion in self?.completeOnboarding(completion) }
            ))
            window.center()
            let controller = NSWindowController(window: window)
            onboardingWindowController = controller
            controller.showWindow(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    private func completeOnboarding(_ completion: OnboardingCompletion) {
        completion.apply(to: store)
        preferences.hasCompletedOnboarding = true
        store.refresh()
        returnToLayoutOnClose = false
        onboardingWindowController?.close()
        showLayout()
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === onboardingWindowController?.window else { return }
        onboardingWindowController = nil
        if returnToLayoutOnClose && !closing { showLayout() }
        returnToLayoutOnClose = false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !preferences.hasCompletedOnboarding { showOnboarding() } else { showLayout() }
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let statusBarController else { return .terminateNow }
        guard store.usesAppHiding else {
            closing = true
            statusBarController.prepareForTermination {}
            return .terminateNow
        }
        guard !closing else { return .terminateLater }
        closing = true
        let finish = WorkerReplyGate<Bool> { _ in sender.reply(toApplicationShouldTerminate: true) }
        statusBarController.prepareForTermination { finish.complete(true) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { finish.complete(true) }
        return .terminateLater
    }

    deinit {
        if let activationObserver { NotificationCenter.default.removeObserver(activationObserver) }
    }
}
