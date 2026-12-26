import SwiftUI

struct PermissionRepairButton: View {
    @ObservedObject var permissions: PermissionManager
    let permission: GuidedPermission
    var primary = false
    @State private var confirming = false

    var body: some View {
        if permissions.repairing == permission {
            HStack {
                ProgressView().controlSize(.small)
                Text("Repairing access…")
            }
        } else if !permission.usesPicker {
            Group {
                if primary {
                    Button("Repair Access…") { confirming = true }
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Repair Access…") { confirming = true }
                        .buttonStyle(.link)
                }
            }
                .disabled(permissions.repairing != nil)
                .accessibilityLabel("Repair \(permission.name) access")
                .alert("Repair \(permission.name) access?", isPresented: $confirming) {
                    Button("Cancel", role: .cancel) {}
                    Button("Repair Access", role: .destructive) {
                        Task { await permissions.repair(permission) }
                    }
                } message: {
                    Text("OverflowBar will remove its old \(permission.name) entry. Approve this copy when macOS asks. Your layout and other permissions won’t change.")
                }
        }
    }
}
