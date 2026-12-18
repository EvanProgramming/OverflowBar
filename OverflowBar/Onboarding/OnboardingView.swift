import AppKit
import SwiftUI

@MainActor
final class OnboardingWindowController: NSWindowController {
    init(setup: OnboardingGate, usesAppHiding: Bool,
         onContinue: @escaping () -> Void, onClose: @escaping () -> Void) {
        let size = NSSize(width: 536, height: usesAppHiding ? 392 : 470)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .resizable],
                              backing: .buffered, defer: false)
        super.init(window: window)
        window.title = "OverflowBar Setup"
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 460, height: 370)
        let content = NSHostingView(rootView: OnboardingView(
            setup: setup, permissions: setup.permissions, usesAppHiding: usesAppHiding,
            onContinue: onContinue, onClose: onClose))
        content.sizingOptions = []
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

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { bounds in
                let reservedHeight: CGFloat = usesAppHiding ? 152 : 236
                let demoHeight = min(176, max(96, bounds.size.height - reservedHeight))
                let compact = demoHeight < 130
                ScrollView {
                    VStack(spacing: 0) {
                        MenuBarDemo()
                            .frame(height: demoHeight)
                        introduction
                            .padding(.top, compact ? 10 : 22)
                            .padding(.bottom, compact ? 10 : 20)
                        PermissionRows(permissions: permissions, usesAppHiding: usesAppHiding)
                            .padding(.horizontal, 30)
                            .padding(.bottom, compact ? 8 : 18)
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            Divider()
            HStack {
                Button(setup.mode == .review && permissions.accessibilityGranted ? "Cancel" : "Quit OverflowBar",
                       action: onClose)
                Spacer()
                Button("Continue", action: onContinue)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!permissions.accessibilityGranted)
            }
            .controlSize(.large)
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
        }
        .onAppear { permissions.refresh() }
    }

    private var introduction: some View {
        VStack(spacing: 6) {
            Text(setup.mode == .restoreAccess ? "Restore Menu Bar Access" : "Welcome to OverflowBar")
                .font(.title.bold())
                .accessibilityAddTraits(.isHeader)
            if setup.mode == .restoreAccess {
                Text(permissions.accessibilityGranted ? "You can use your saved layout again." :
                    "Allow Accessibility again to use your saved layout.")
            } else {
                let mark = Text(Image(nsImage: StatusBarController.controlMark(open: false))).baselineOffset(-3)
                Text("Click \(mark) in the menu bar to open your second row of icons.")
                    .accessibilityLabel("Click OverflowBar in the menu bar to open your second row of icons.")
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 20)
    }
}

/// A safe practice surface. No discovery, capture, or changes to the real menu bar.
private struct MenuBarDemo: View {
    @AppStorage(OverflowPanelControl.showToolsKey) private var showTools = false
    @State private var open = false
    @State private var hasInteracted = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.menuBarMaterial) private var material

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
        ZStack(alignment: .top) {
            MenuBarLandscape()
            VStack(spacing: 8) {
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
                .frame(height: 34)
                .background(material.menuBarFill)
                .overlay {
                    Image(nsImage: StatusBarController.controlMark(open: open))
                        .frame(width: 36, height: 28)
                        .background(.primary.opacity(open ? 0.15 : 0), in: RoundedRectangle(cornerRadius: 6))
                }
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
                    .frame(height: 44)
                }
            }
        }
    }
}
