import AppKit
import Carbon
import Combine
import ApplicationServices
import OSLog
import Sparkle

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private lazy var preferences = PreferencesStore()
    private(set) lazy var store = MenuBarItemStore(preferences: preferences)
    private(set) lazy var permissions = PermissionManager(preferences: preferences)
    private lazy var setup = OnboardingGate(preferences: preferences, permissions: permissions)
    private var statusBarController: StatusBarController?
    private var layoutWindowController: LayoutWindowController?
    private var settingsWindowController: SettingsWindowController?
    private var onboardingWindowController: OnboardingWindowController?
    private var returnToLayout = false
    private var returnToSettings = false
    private var layoutWasKey = false
    private var updaterController: SPUStandardUpdaterController?
    private var closing = false
    private var activationObserver: NSObjectProtocol?
    private var previewAccess: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Logger(subsystem: "com.overflowbar.app", category: "startup").info("Accessibility trusted: \(AXIsProcessTrusted(), privacy: .public)")
        let testing = NSClassFromString("XCTestCase") != nil || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        NSApp.setActivationPolicy(.accessory)
        // Hosted tests must not register controls under the installed app's autosave identities.
        if testing { return }
        installApplicationMenu()
        activationObserver = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.statusBarController != nil { _ = self.requireAccess() }
                await self.permissions.refreshAfterActivation()
            }
        }
        let loginLaunch = NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword: AEKeyword(keyAELaunchedAsLogInItem)) != nil
        let arguments = ProcessInfo.processInfo.arguments
        let returnToPreviews = preferences.consumePreviewReturn() && !loginLaunch && !store.usesAppHiding
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            guard self.requireAccess() else { return }
            self.startMenuBar()
            if arguments.contains("--show-settings") { self.showSettings() }
            else if arguments.contains("--show-onboarding") { self.showOnboarding() }
            else if arguments.contains("--show-panel") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.statusBarController?.showPanel(userInitiated: false) }
            } else if returnToPreviews && !arguments.contains("--show-layout") {
                self.showSettings(section: .permissions)
            } else if arguments.contains("--show-layout") || !loginLaunch {
                self.showLayout()
            }
        }
    }

    private func startMenuBar() {
        guard statusBarController == nil else { return }
        startUpdaterIfNeeded()
        store.hasMenuBarAccess = { [weak self] in self?.requireAccess() ?? false }
        if !store.usesAppHiding {
            store.refreshPreviewAccess = { [weak self] in await self?.permissions.refreshAfterActivation() }
            previewAccess = permissions.$screenRecordingGranted.removeDuplicates().sink { [weak store] in
                store?.setScreenRecordingAllowed($0)
            }
        }
        statusBarController = StatusBarController(store: store,
                                                 showLayout: { [weak self] in self?.showLayout() },
                                                 showSettings: { [weak self] in self?.showSettings() },
                                                 showAbout: { [weak self] in self?.openAbout() })
        store.startMonitoring()
    }

    private func requireAccess() -> Bool {
        guard !closing else { return false }
        let wasReviewing = setup.mode == .review
        guard setup.canUseMenuBar() else {
            // Background discovery also passes through this gate. Don't steal
            // focus back from System Settings while the user grants access.
            if wasReviewing { pauseForRequiredSetup() }
            if onboardingWindowController == nil { showOnboarding() }
            return false
        }
        return true
    }

    private func pauseForRequiredSetup() {
        statusBarController?.pauseForSetup()
        // Keep setup reachable with the Dock or Command-Tab while the user
        // grants access in System Settings, including during a setup replay.
        NSApp.setActivationPolicy(.regular)
    }

    private func canShowWindow() -> Bool {
        if let onboardingWindowController {
            onboardingWindowController.showWindow(nil)
            NSApp.activate(ignoringOtherApps: true)
            return false
        }
        return requireAccess()
    }

    private func installApplicationMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let menu = NSMenu(title: "OverflowBar")
        main.addItem(appItem)
        appItem.submenu = menu
        menu.addItem(withTitle: "About OverflowBar", action: #selector(openAbout), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Edit Layout…", action: #selector(showLayout), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Settings…", action: #selector(openPreferences), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit OverflowBar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let editItem = NSMenuItem()
        main.addItem(editItem)
        editItem.submenu = LayoutWindowController.editCommands()

        let layoutItem = NSMenuItem()
        main.addItem(layoutItem)
        layoutItem.submenu = LayoutWindowController.menuBarCommands(usesAppHiding: store.usesAppHiding)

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
    @objc private func openAbout() {
        let credits = NSMutableAttributedString(string: "Built with contributions from Ice and Thaw.\n",
                                               attributes: [.foregroundColor: NSColor.labelColor])
        let notices = URL(string: "https://github.com/EvanProgramming/OverflowBar/blob/main/THIRD_PARTY_NOTICES.md")!
        credits.append(NSAttributedString(string: "Third-Party Notices", attributes: [.link: notices]))
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
        NSApp.activate(ignoringOtherApps: true)
    }

    func showSettings(section: SettingsSection? = nil) {
        guard canShowWindow() else { return }
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(
                store: store, permissions: permissions,
                showOnboarding: { [weak self] in self?.showOnboarding() },
                showReview: { [weak self] in self?.statusBarController?.showYearInReview() },
                checkForUpdates: { [weak self] in self?.checkForUpdates() })
            settingsWindowController?.window?.delegate = self
        }
        if let section { settingsWindowController?.select(section) }
        settingsWindowController?.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func showLayout() {
        guard canShowWindow() else { return }
        if layoutWindowController == nil {
            layoutWindowController = LayoutWindowController(store: store, permissions: permissions) { [weak self] in
                self?.showSettings(section: .permissions)
            }
        }
        layoutWindowController?.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // Don't stack an automatic update prompt over first launch or recovery.
    // An explicit Check for Updates is still available from the app menu.
    private func startUpdaterIfNeeded() {
        if updaterController == nil {
            updaterController = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        }
    }

    @objc func checkForUpdates() {
        startUpdaterIfNeeded()
        updaterController?.checkForUpdates(nil)
    }

    func showOnboarding() {
        if let onboardingWindowController {
            onboardingWindowController.showWindow(nil)
        } else {
            setup.review()
            returnToLayout = layoutWindowController?.window?.isVisible == true
            returnToSettings = settingsWindowController?.window?.isVisible == true
            layoutWasKey = layoutWindowController?.window?.isKeyWindow == true
            permissions.stopGuidance()
            settingsWindowController?.window?.orderOut(nil)
            layoutWindowController?.window?.orderOut(nil)
            let controller = OnboardingWindowController(
                setup: setup, usesAppHiding: store.usesAppHiding,
                onContinue: { [weak self] in self?.completeOnboarding() },
                onClose: { [weak self] in self?.onboardingWindowController?.close() }
            )
            controller.window?.delegate = self
            onboardingWindowController = controller
            if setup.mode != .review { pauseForRequiredSetup() }
            controller.showWindow(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    private func completeOnboarding() {
        guard setup.finish() else {
            _ = requireAccess()
            return
        }
        onboardingWindowController?.close()
        NSApp.setActivationPolicy(.accessory)
        startMenuBar()
        restoreWindows()
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        if window === settingsWindowController?.window {
            if !closing { preferences.cancelPreviewReturn() }
            permissions.stopGuidance()
            return
        }
        guard window === onboardingWindowController?.window else { return }
        permissions.stopGuidance()
        onboardingWindowController = nil
        guard !closing, setup.mode != nil else { return }
        guard setup.cancelReview() else {
            NSApp.terminate(nil)
            return
        }
        restoreWindows()
    }

    private func restoreWindows() {
        if returnToSettings && layoutWasKey { showSettings() }
        if returnToLayout || !returnToSettings { showLayout() }
        if returnToSettings && !layoutWasKey { showSettings() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if settingsWindowController?.window?.isVisible == true && layoutWindowController?.window?.isVisible != true {
            showSettings()
        } else { showLayout() }
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let statusBarController else { closing = true; return .terminateNow }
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
