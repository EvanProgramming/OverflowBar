import AppKit
import ApplicationServices
import OSLog

final class MenuBarSettingsAccessibility {
    private typealias SwitchOwner = (target: MenuBarSwitchTarget, names: Set<String>)
    private static let log = Logger(subsystem: "com.overflowbar.native", category: "mac27-switch")
    private static let settingsExtension = Bundle(url: URL(fileURLWithPath: "/System/Library/ExtensionKit/Extensions/ControlCenterSettings.appex"))
    private static let sheetTitles = localizedLabels([MenuBarControlsSheet.title])
    private static let launcherTitles = localizedLabels([MenuBarControlsSheet.title, "Menu Bar Controls…"])
    private static let legacyHeadings = localizedLabels(["Allow in the Menu Bar"])
    private static let menuBarTitles = localizedLabels(["Menu Bar"])
        .union([settingsExtension?.localizedInfoDictionary?["CFBundleDisplayName"] as? String].compactMap { $0 })
    private static let doneTitles = localizedLabels(["Done"]).union([Bundle.main.localizedString(forKey: "Done", value: "Done", table: nil)])

    private struct Node {
        let role: String?
        let identifier: String?
        let labels: Set<String>
        let children: [AXUIElement]

        var isSwitch: Bool { role == "AXSwitch" || role == kAXCheckBoxRole }
    }

    private struct Sheet {
        var hasHeading = false
        var switches: [AXUIElement] = []
        var done: AXUIElement?
    }

    private struct Pane {
        var sheet: Sheet?
        var launchers: [AXUIElement] = []
        var legacySwitches: [AXUIElement] = []
        var sidebar: AXUIElement?
    }

    private var settingsPID: pid_t?
    private var usedWindow: AXUIElement?
    private var openedSheet = false
    private var dismiss: AXUIElement?

    func close(windowOwner: pid_t = 0) {
        defer {
            settingsPID = nil
            usedWindow = nil
            openedSheet = false
            dismiss = nil
        }
        guard let pid = windowOwner > 0 ? windowOwner : settingsPID,
              NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == MenuBarSwitchTarget.settingsBundle else { return }
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root, 0.1)
        if pid == settingsPID, let dismiss {
            _ = AXUIElementPerformAction(dismiss, kAXPressAction as CFString)
        }
        if !Self.closeWindow(in: root, used: pid == settingsPID ? usedWindow : nil) {
            Self.log.error("Could not confirm that the System Settings window closed")
        }
    }

    private static func closeWindow(in root: AXUIElement, used: AXUIElement?) -> Bool {
        let deadline = ContinuousClock.now.advanced(by: .milliseconds(800))
        var target = used
        var lastCloseRequest: ContinuousClock.Instant?
        while ContinuousClock.now < deadline {
            let listing = ExtrasDiscovery.value(root, kAXWindowsAttribute) as? [AXUIElement]
            let windows = (listing ?? []).filter(isWindow)
            let main = elementAttribute(root, kAXMainWindowAttribute).flatMap { isWindow($0) ? $0 : nil }
            target = MenuBarControlsSheet.windowToClose(used: target, main: main, windows: windows)
            if let target {
                var role: CFTypeRef?
                if AXUIElementCopyAttributeValue(target, kAXRoleAttribute as CFString, &role) == .invalidUIElement {
                    return true
                }
                if let lastCloseRequest,
                   ContinuousClock.now >= lastCloseRequest.advanced(by: .milliseconds(45)),
                   let listing, (listing.isEmpty || !windows.isEmpty),
                   !windows.contains(where: { CFEqual($0, target) }),
                   main.map({ CFEqual($0, target) }) != true {
                    return true
                }
                if lastCloseRequest.map({ ContinuousClock.now >= $0.advanced(by: .milliseconds(150)) }) ?? true,
                   let closeButton = elementAttribute(target, kAXCloseButtonAttribute) {
                    let result = AXUIElementPerformAction(closeButton, kAXPressAction as CFString)
                    if result == .success || result == .cannotComplete { lastCloseRequest = .now }
                }
            } else if listing?.isEmpty == true {
                return true
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return false
    }

    private static func isWindow(_ element: AXUIElement) -> Bool {
        ExtrasDiscovery.value(element, kAXRoleAttribute) as? String == kAXWindowRole
    }

    private static func containingWindow(of element: AXUIElement) -> AXUIElement? {
        if let window = elementAttribute(element, kAXWindowAttribute), isWindow(window) { return window }
        var node = element
        for _ in 0..<8 {
            guard let parent = elementAttribute(node, kAXParentAttribute) else { break }
            if isWindow(parent) { return parent }
            node = parent
        }
        return nil
    }

    func perform(_ request: MenuBarSwitchRequest) -> MenuBarSwitchState? {
        guard AXIsProcessTrusted(), request.target.isThirdParty,
              let settings = NSRunningApplication.runningApplications(withBundleIdentifier: MenuBarSwitchTarget.settingsBundle).first else { return nil }
        if settingsPID != settings.processIdentifier {
            close()
            settingsPID = settings.processIdentifier
        }
        let clock = ContinuousClock()
        let started = clock.now
        let deadline = started.advanced(by: .milliseconds(4_200))
        let findDeadline = started.advanced(by: .milliseconds(2_700))
        let navigationFallbackAt = started.advanced(by: .milliseconds(300))
        let root = AXUIElementCreateApplication(settings.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.1)
        let owners = Self.switchOwners(for: request)
        var triedSidebar = false
        var sawControls = false
        var matchedSwitch = false
        while clock.now < findDeadline {
            let pane = Self.inspect(root, deadline: findDeadline)
            sawControls = sawControls || pane.sheet != nil || !pane.legacySwitches.isEmpty
            if pane.sheet == nil, pane.launchers.count == 1, dismiss != nil {
                openedSheet = false
                dismiss = nil
            }
            if let done = pane.sheet?.done { dismiss = done }
            let usesSheet = pane.sheet != nil
            let controls = pane.sheet?.switches ?? (!openedSheet && pane.launchers.isEmpty ? pane.legacySwitches : [])
            if let match = Self.resolve(owners, among: controls) {
                matchedSwitch = true
                if usedWindow == nil { usedWindow = Self.containingWindow(of: match.control) }
                if let before = Self.read(match.control) {
                    let enabled = Self.apply(request, to: match.control, before: before, deadline: deadline) {
                        let updated = Self.inspect(root, deadline: deadline)
                        if let done = updated.sheet?.done { dismiss = done }
                        let switches = usesSheet ? updated.sheet?.switches ?? [] : updated.legacySwitches
                        return Self.resolve([match.owner], among: switches)?.control
                    }
                    return enabled.map {
                        MenuBarSwitchState(wasEnabled: before, isEnabled: $0, resolvedTarget: match.owner.target)
                    }
                }
            } else if !usesSheet, pane.launchers.count == 1, !openedSheet {
                let launcher = pane.launchers[0]
                if usedWindow == nil { usedWindow = Self.containingWindow(of: launcher) }
                let result = AXUIElementPerformAction(launcher, kAXPressAction as CFString)
                openedSheet = result == .success || result == .cannotComplete
            } else if !openedSheet, !sawControls, !triedSidebar, clock.now >= navigationFallbackAt,
                      let sidebar = pane.sidebar {
                triedSidebar = true
                if usedWindow == nil { usedWindow = Self.containingWindow(of: sidebar) }
                Self.selectMenuBar(in: sidebar, deadline: findDeadline)
            }
            Thread.sleep(forTimeInterval: 0.06)
        }
        Self.log.error("Switch unavailable for \(request.target.bundleIdentifier, privacy: .private): controls loaded=\(sawControls, privacy: .public), row matched=\(matchedSwitch, privacy: .public)")
        return nil
    }

    private static func apply(_ request: MenuBarSwitchRequest, to control: AXUIElement, before: Bool,
                              deadline: ContinuousClock.Instant, resolveAgain: () -> AXUIElement?) -> Bool? {
        guard let expected = request.expected, let desired = request.desired,
              expected == before, desired != before else { return before }
        var settable = DarwinBoolean(false)
        let canSet = AXUIElementIsAttributeSettable(control, kAXValueAttribute as CFString, &settable) == .success && settable.boolValue
        let result = canSet
            ? AXUIElementSetAttributeValue(control, kAXValueAttribute as CFString, NSNumber(value: desired))
            : AXError.attributeUnsupported
        if result == .attributeUnsupported || result == .illegalArgument || result == .notImplemented {
            // A delayed reply may still mean the original write succeeded.
            guard let current = read(control) else { return nil }
            if current == desired { return desired }
            _ = AXUIElementPerformAction(control, kAXPressAction as CFString)
        }
        var currentControl = control
        while ContinuousClock.now < deadline {
            if let current = read(currentControl) {
                if current == desired { return desired }
            } else if let replacement = resolveAgain() {
                currentControl = replacement
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        log.error("Could not confirm the Menu Bar Controls switch value after the write")
        return nil
    }

    private static func inspect(_ root: AXUIElement, deadline: ContinuousClock.Instant) -> Pane {
        var output = Pane()
        var remaining = 1_300
        var section = MenuBarSwitchSection()

        var windows = ExtrasDiscovery.value(root, kAXWindowsAttribute) as? [AXUIElement] ?? []
        if let focused = elementAttribute(root, kAXFocusedWindowAttribute) { appendUnique(focused, to: &windows) }
        for window in windows {
            let sheets = ExtrasDiscovery.value(window, "AXSheets") as? [AXUIElement] ?? []
            for sheet in sheets {
                if let inspected = readSheet(sheet, deadline: deadline) { return Pane(sheet: inspected) }
            }
        }
        walk(windows, deadline: deadline, remaining: &remaining) { element, attributes in
            if output.sheet != nil { return false }
            if attributes.role == kAXSheetRole {
                // Handle AX trees that expose the sheet only through AXChildren.
                if let sheet = readSheet(element, deadline: deadline) { output.sheet = sheet }
                return false
            }
            if MenuBarControlsSheet.isLauncher(role: attributes.role, labels: attributes.labels, titles: launcherTitles) {
                appendUnique(element, to: &output.launchers)
            }
            if attributes.role == kAXListRole, attributes.identifier == "com.apple.settings.sidebar.collectionView" {
                output.sidebar = element
            }
            let allowed = !section.finished && section.visit(role: attributes.role, labels: attributes.labels, headings: legacyHeadings)
            if allowed { appendUnique(element, to: &output.legacySwitches) }
            return !attributes.isSwitch
        }
        if ContinuousClock.now >= deadline || remaining == 0 { return Pane() }
        return output
    }

    private static func selectMenuBar(in sidebar: AXUIElement, deadline: ContinuousClock.Instant) {
        let rows = ExtrasDiscovery.value(sidebar, kAXChildrenAttribute) as? [AXUIElement] ?? []
        let matching = rows.filter { row in
            guard ExtrasDiscovery.value(row, kAXRoleAttribute) as? String == kAXRowRole else { return false }
            var remaining = 8
            var matches = false
            walk([row], deadline: deadline, remaining: &remaining) { _, node in
                matches = matches || node.identifier == MenuBarSwitchTarget.settingsExtension ||
                    !node.labels.isDisjoint(with: menuBarTitles)
                return !matches
            }
            return matches
        }
        guard matching.count == 1, let row = matching.first,
              (ExtrasDiscovery.value(row, kAXSelectedAttribute) as? Bool) != true else { return }
        let selected = AXUIElementSetAttributeValue(row, kAXSelectedAttribute as CFString, kCFBooleanTrue)
        if selected == .success || selected == .cannotComplete { return }
        let selectedChildren = AXUIElementSetAttributeValue(sidebar, kAXSelectedChildrenAttribute as CFString, [row] as CFArray)
        if selectedChildren == .success || selectedChildren == .cannotComplete { return }
        _ = AXUIElementPerformAction(row, kAXPressAction as CFString)
    }

    private static func readSheet(_ element: AXUIElement, deadline: ContinuousClock.Instant) -> Sheet? {
        var remaining = 440
        var sheet = Sheet()
        walk([element], deadline: deadline, remaining: &remaining) { child, attributes in
            if MenuBarControlsSheet.isHeading(role: attributes.role, labels: attributes.labels, titles: sheetTitles) {
                sheet.hasHeading = true
            }
            if attributes.isSwitch { appendUnique(child, to: &sheet.switches) }
            if attributes.role == kAXButtonRole, !attributes.labels.isDisjoint(with: doneTitles) { sheet.done = child }
            return !attributes.isSwitch
        }
        return sheet.hasHeading && remaining > 0 && ContinuousClock.now < deadline ? sheet : nil
    }

    private static func walk(_ elements: [AXUIElement], depth: Int = 0, deadline: ContinuousClock.Instant,
                             remaining: inout Int, visit: (AXUIElement, Node) -> Bool) {
        guard depth < 24 else { return }
        for element in elements {
            guard remaining > 0, ContinuousClock.now < deadline else { return }
            remaining -= 1
            let keys = [kAXRoleAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, kAXChildrenAttribute, kAXIdentifierAttribute]
            var result: CFArray?
            let attributes: Node
            if AXUIElementCopyMultipleAttributeValues(element, keys as CFArray, [], &result) == .success,
               let values = result as? [Any], values.count == keys.count {
                attributes = Node(role: values[0] as? String,
                                  identifier: values[5] as? String,
                                  labels: Set(values[1...3].compactMap { $0 as? String }),
                                  children: values[4] as? [AXUIElement] ?? [])
            } else {
                attributes = Node(role: ExtrasDiscovery.value(element, kAXRoleAttribute) as? String,
                                  identifier: ExtrasDiscovery.value(element, kAXIdentifierAttribute) as? String,
                                  labels: labels(of: element),
                                  children: ExtrasDiscovery.value(element, kAXChildrenAttribute) as? [AXUIElement] ?? [])
            }
            if visit(element, attributes) {
                walk(attributes.children, depth: depth + 1, deadline: deadline, remaining: &remaining, visit: visit)
            }
        }
    }

    private static func resolve(_ owners: [SwitchOwner], among switches: [AXUIElement]) -> (owner: SwitchOwner, control: AXUIElement)? {
        guard !switches.isEmpty else { return nil }
        let identifiers = switches.map { ExtrasDiscovery.value($0, kAXIdentifierAttribute) as? String }
        let match = MenuBarControlsSheet.matchSwitch(identifiers: identifiers, owners: owners) { switches.map(appNames) }
        guard let match, let owner = owners.first(where: { $0.target == match.target }) else { return nil }
        return (owner, switches[match.index])
    }

    private static func switchOwners(for request: MenuBarSwitchRequest) -> [SwitchOwner] {
        let running = NSWorkspace.shared.runningApplications.filter { !$0.isTerminated }
        let source = request.target
        let sourceURLs = Set(running.filter { $0.bundleIdentifier == source.bundleIdentifier }
            .compactMap { $0.bundleURL?.resolvingSymlinksInPath() })
        let sourceURL = sourceURLs.count == 1 ? sourceURLs.first : nil
        let registeredURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: source.bundleIdentifier)
        let nameURL = sourceURL ?? (sourceURLs.isEmpty ? registeredURL : nil)
        var owners = [(source, matchingNames(for: source, appURL: nameURL, running: running))]
        // Only identity lookups can follow bundle containment. Writes and the
        // recovery journal always use the specific application that owns the switch.
        guard request.allowsContainingApplication, request.expected == nil, request.desired == nil,
              let sourceURL, Bundle(url: sourceURL)?.bundleIdentifier == source.bundleIdentifier else { return owners }
        for url in MenuBarSwitchTarget.containingApplicationURLs(for: sourceURL) {
            guard let bundle = Bundle(url: url), let identifier = bundle.bundleIdentifier else { continue }
            let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ??
                bundle.object(forInfoDictionaryKey: "CFBundleName") as? String ?? url.deletingPathExtension().lastPathComponent
            let target = MenuBarSwitchTarget(bundleIdentifier: identifier, name: name)
            if target.isThirdParty, !owners.contains(where: { $0.0 == target }) {
                owners.append((target, matchingNames(for: target, appURL: url, running: running)))
            }
        }
        return owners
    }

    private static func matchingNames(for target: MenuBarSwitchTarget, appURL: URL?,
                                      running: [NSRunningApplication]) -> Set<String> {
        let targetApps = running.filter { $0.bundleIdentifier == target.bundleIdentifier }
        var names = Set(targetApps.compactMap(\.localizedName))
        if let url = appURL, let bundle = Bundle(url: url), bundle.bundleIdentifier == target.bundleIdentifier {
            names.formUnion([bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String,
                             bundle.object(forInfoDictionaryKey: "CFBundleName") as? String,
                             bundle.infoDictionary?["CFBundleDisplayName"] as? String,
                             bundle.infoDictionary?["CFBundleName"] as? String,
                             url.deletingPathExtension().lastPathComponent].compactMap { $0 })
        }
        let otherApps = running.filter { $0.bundleIdentifier != target.bundleIdentifier }.compactMap { app in
            app.localizedName.map { (name: $0, bundleURL: app.bundleURL) }
        }
        return MenuBarControlsSheet.unambiguousNames(names, appURL: appURL, otherApps: otherApps)
    }

    private static func appNames(for control: AXUIElement) -> Set<String> {
        var names = labels(of: control)
        if let title = elementAttribute(control, kAXTitleUIElementAttribute) {
            names.formUnion(labels(of: title))
        }
        guard let row = elementAttribute(control, kAXParentAttribute),
              let children = ExtrasDiscovery.value(row, kAXChildrenAttribute) as? [AXUIElement],
              children.count <= 5 else { return names }
        let switches = children.filter {
            let role = ExtrasDiscovery.value($0, kAXRoleAttribute) as? String
            return role == "AXSwitch" || role == kAXCheckBoxRole
        }
        guard switches.count == 1 else { return names }
        return names.union(children.filter {
            ExtrasDiscovery.value($0, kAXRoleAttribute) as? String == kAXStaticTextRole
        }.flatMap { labels(of: $0) })
    }

    private static func elementAttribute(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let value = ExtrasDiscovery.value(element, attribute),
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return unsafeBitCast(value, to: AXUIElement.self)
    }

    private static func labels(of element: AXUIElement) -> Set<String> {
        let attributes = [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute]
        return Set(attributes.compactMap { ExtrasDiscovery.value(element, $0) as? String })
    }

    private static func localizedLabels(_ keys: [String]) -> Set<String> {
        Set(keys + keys.compactMap { settingsExtension?.localizedString(forKey: $0, value: $0, table: nil) })
    }

    private static func appendUnique(_ element: AXUIElement, to elements: inout [AXUIElement]) {
        if !elements.contains(where: { CFEqual(element, $0) }) { elements.append(element) }
    }

    private static func read(_ element: AXUIElement) -> Bool? {
        MenuBarControlsSheet.switchValue(ExtrasDiscovery.value(element, kAXValueAttribute))
    }
}
