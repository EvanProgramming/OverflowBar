import AppKit
import SwiftUI

@MainActor
final class OnboardingWindowController: NSWindowController {
    init(setup: OnboardingGate, usesAppHiding: Bool,
         onContinue: @escaping () -> Void, onClose: @escaping () -> Void) {
        let size = NSSize(width: 536, height: 414)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .resizable],
                              backing: .buffered, defer: false)
        super.init(window: window)
        window.title = "OverflowBar Setup"
        window.isReleasedWhenClosed = false
        let content = NSHostingView(rootView: OnboardingView(
            setup: setup, permissions: setup.permissions, usesAppHiding: usesAppHiding,
            onContinue: onContinue, onClose: onClose))
        content.sizingOptions = [.minSize]
        window.contentView = content
        window.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
}

struct OnboardingView: View {
    @ObservedObject var setup: OnboardingGate
    @ObservedObject var permissions: PermissionManager
    let usesAppHiding: Bool
    let onContinue: () -> Void
    let onClose: () -> Void

    private var restoring: Bool { setup.mode == .restoreAccess }
    private var reviewing: Bool { setup.mode == .review && permissions.accessibilityGranted }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { bounds in
                let showInstructions = restoring || permissions.accessibilityStatus == .waiting ||
                    permissions.accessibilityStatus == .unavailable
                let demoHeight = min(178, max(104, bounds.size.height - (showInstructions ? 202 : 178)))
                ScrollView {
                    VStack(spacing: 0) {
                        MenuBarDemo()
                            .frame(height: demoHeight)
                        introduction
                            .padding(.top, 20)
                            .padding(.bottom, 18)
                        access
                            .frame(maxWidth: 480, alignment: .leading)
                            .padding(.horizontal, 28)
                            .padding(.bottom, 16)
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            Divider()
            HStack {
                if !reviewing {
                    Button("Quit OverflowBar", action: onClose)
                }
                Spacer()
                primaryButton
            }
            .controlSize(.large)
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
        }
        .frame(minWidth: 470, minHeight: 370)
        .onAppear { permissions.refresh() }
        .onDisappear { permissions.stopGuidance() }
    }

    @ViewBuilder private var primaryButton: some View {
        switch setup.primaryAction {
        case .repair:
            PermissionRepairButton(permissions: permissions, permission: .accessibility, primary: true)
        case .request:
            actionButton("Allow Accessibility…") { permissions.request(.accessibility) }
        case .settings:
            actionButton("Open System Settings…") { permissions.openSettings(.accessibility) }
        case .choose: actionButton(usesAppHiding ? "Choose Apps" : "Choose Icons", onContinue)
        case .resume: actionButton("Resume OverflowBar", onContinue)
        case .done: actionButton("Done", onContinue)
        }
    }

    private func actionButton(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .keyboardShortcut(.defaultAction)
            .disabled(permissions.repairing != nil)
    }

    private var introduction: some View {
        VStack(spacing: 6) {
            Text(restoring ? "Restore menu bar access" : "A second row for your menu bar")
                .font(.title.bold())
                .accessibilityAddTraits(.isHeader)
            if restoring {
                Text("Your saved layout will be ready when you resume.")
            } else {
                let mark = Text(Image(nsImage: StatusBarController.controlMark(open: false))).baselineOffset(-3)
                Text("Click \(mark) to open the row. Right-click it to edit your layout.")
                    .accessibilityLabel("Click OverflowBar to open the second row. Right-click it to edit your layout.")
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var access: some View {
        HStack(spacing: 12) {
            Image(systemName: permissions.accessibilityGranted ? "checkmark.circle.fill" : "accessibility")
                .font(.system(size: 25))
                .foregroundStyle(permissions.accessibilityGranted ? Color.green : Color.secondary)
                .frame(width: 30)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(permissions.accessibilityGranted ? "Accessibility is on" : "Accessibility")
                    .font(.headline)
                Text(accessDescription)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if setup.primaryAction == .repair {
                    Button("Open System Settings…") { permissions.openSettings(.accessibility) }
                        .buttonStyle(.link)
                        .disabled(permissions.repairing != nil)
                } else if permissions.canOfferRepair(.accessibility),
                          restoring || permissions.accessibilityStatus != .idle {
                    HStack(spacing: 5) {
                        if permissions.repairing == nil { Text("Already on?").foregroundStyle(.secondary) }
                        PermissionRepairButton(permissions: permissions, permission: .accessibility)
                    }
                }
            }
        }
        .font(.callout)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.quaternary.opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
    }

    private var accessDescription: String {
        if permissions.accessibilityGranted {
            return restoring ? "You can use your saved layout again." : "OverflowBar can now arrange icons and open their menus."
        }
        if permissions.failedRepair == .accessibility {
            return "macOS couldn’t reset access. Open System Settings to check the switch."
        }
        if setup.primaryAction == .repair {
            return "macOS may still list an older version. Repair access to approve this copy."
        }
        if permissions.accessibilityStatus == .waiting && !GuidedPermission.accessibility.usesPicker {
            return "Choose Open System Settings in the macOS alert, then turn on OverflowBar."
        }
        if permissions.accessibilityStatus != .idle || GuidedPermission.accessibility.usesPicker {
            return "In System Settings, turn on OverflowBar under \(GuidedPermission.accessibility.paneName)."
        }
        return usesAppHiding ? "Allow OverflowBar to hide apps and open their menus." :
            "Allow OverflowBar to move icons and open their menus."
    }
}

/// A safe practice surface. No discovery, capture, or changes to the real menu bar.
private struct MenuBarDemo: View {
    private let menuHeight: CGFloat = 34
    private let gap: CGFloat = 8
    private let rowHeight: CGFloat = 44

    @AppStorage(OverflowPanelControl.showToolsKey) private var showTools = false
    @State private var open = false
    @State private var hasInteracted = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            hasInteracted = true
            withAnimation(reduceMotion ? nil : .spring(duration: 0.32, bounce: 0.13)) { open.toggle() }
        } label: {
            desktop.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(open ? "Hide the sample second row" : "Show the sample second row")
        .help(open ? "Hide the sample second row" : "Show the sample second row")
        .task {
            if !reduceMotion { try? await Task.sleep(for: .milliseconds(350)) }
            guard !Task.isCancelled, !hasInteracted else { return }
            withAnimation(reduceMotion ? nil : .spring(duration: 0.32, bounce: 0.13)) { open = true }
        }
    }

    private var desktop: some View {
        let rowCenter = menuHeight + gap + rowHeight / 2
        return ZStack(alignment: .top) {
            DesktopWallpaper(centerY: rowCenter)
                .overlay(alignment: .top) {
                    LinearGradient(stops: [
                        .init(color: .black.opacity(0.56), location: 0),
                        .init(color: .black.opacity(0.42), location: 0.60),
                        .init(color: .clear, location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                    .frame(height: 2 * rowCenter)
                }
                .clipped()
            VStack(spacing: gap) {
                HStack(spacing: 16) {
                    Image(systemName: "apple.logo")
                    Text("Finder").fontWeight(.semibold)
                    Text("File")
                    Text("Edit")
                    Spacer()
                    Image(systemName: "battery.75percent")
                    Image(systemName: "wifi")
                    Image(systemName: "magnifyingglass")
                    Text("9:41").monospacedDigit()
                }
                .font(.body)
                .padding(.horizontal, 18)
                .frame(height: menuHeight)
                .overlay {
                    Image(nsImage: StatusBarController.controlMark(open: open))
                        .frame(width: 36, height: 28)
                        .background(.primary.opacity(open ? 0.15 : 0), in: RoundedRectangle(cornerRadius: 6))
                }
                .modifier(PreviewMenuBar())
                SecondRowGlass(isPresented: open) {
                    HStack(spacing: 0) {
                        ForEach(["headphones", "cloud", "moon.fill", "music.note", "paperplane"], id: \.self) { icon in
                            Image(systemName: icon).frame(width: 36)
                        }
                        if showTools {
                            Divider().frame(width: OverflowPanelLayout.dividerWidth, height: 18)
                            Image(systemName: "slider.horizontal.3").frame(width: 36)
                            Image(systemName: "gearshape").frame(width: 36)
                        }
                    }
                    .padding(.horizontal, OverflowPanelLayout.endPadding)
                    .font(.system(size: 15, weight: .medium))
                    .frame(height: rowHeight)
                }
            }
        }
    }
}
