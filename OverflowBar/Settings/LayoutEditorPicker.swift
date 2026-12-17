import SwiftUI
import UniformTypeIdentifiers

/// Each macOS 27 visibility switch controls every icon with the same app identifier.
struct LayoutChoice: Identifiable {
    let id: String
    let item: MenuBarItem
    var iconCount: Int

    static func choices(from items: [MenuBarItem], usesAppHiding: Bool) -> [Self] {
        var result: [Self] = []
        var positions: [String: Int] = [:]
        for item in items {
            guard let id = item.layoutSelectionID(usesAppHiding: usesAppHiding) else { continue }
            if let index = positions[id] {
                result[index].iconCount += 1
            } else {
                positions[id] = result.count
                result.append(Self(id: id, item: item, iconCount: 1))
            }
        }
        return result
    }
}

private struct LayoutDragItem: Codable, Transferable {
    let selectionID: String

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .json)
            .visibility(.ownProcess)
    }
}

private struct LayoutItemArtwork: View {
    @ObservedObject var item: MenuBarItem
    var size: CGFloat = 22

    var body: some View {
        Group {
            if let image = item.iconImage ?? (item.isProtectedSystemItem ? nil : item.applicationIcon) {
                Image(nsImage: image)
                    .renderingMode(item.usesTemplateIcon ? .template : .original)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: item.fallbackSymbolName)
                    .font(.system(size: size * 0.72, weight: .medium))
            }
        }
        .foregroundStyle(.primary)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private enum LayoutDestination: String, CaseIterable {
    case menuBar = "Menu Bar"
    case secondRow = "Second Row"
}

struct LayoutPreview: View {
    let items: [MenuBarItem]
    let selectedIDs: Set<String>
    let usesAppHiding: Bool
    var selectedOrder: [String]? = nil
    var onSelectionChange: ((MenuBarItem, Bool) -> Void)? = nil
    @State private var targetedDestination: LayoutDestination?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.menuBarMaterial) private var material

    var body: some View {
        VStack(spacing: 0) {
            lane(.menuBar)
                .frame(height: 38)
                .background(material.menuBarFill)
            lane(.secondRow)
                .frame(height: 76)
        }
        .background {
            if material.isOpaque {
                Color(nsColor: .controlBackgroundColor)
            } else {
                MenuBarLandscape()
                    .flipsForRightToLeftLayoutDirection(true)
                    .overlay(alignment: .leading) {
                        LinearGradient(colors: [.black.opacity(0.5), .black.opacity(0.35), .clear],
                                       startPoint: .leading, endPoint: .trailing)
                            .flipsForRightToLeftLayoutDirection(true)
                            .frame(width: 230)
                    }
            }
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.24), value: selectedIDs)
        .onChange(of: selectedIDs) { targetedDestination = nil }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Layout Preview")
        .help("Click or drag icons between rows. Apply to save your changes.")
    }

    private func items(in destination: LayoutDestination) -> [MenuBarItem] {
        let inSecondRow = destination == .secondRow
        let laneItems = items.filter { item in
            let selected = item.layoutSelectionID(usesAppHiding: usesAppHiding).map(selectedIDs.contains) == true
            return selected == inSecondRow
        }
        guard inSecondRow, !usesAppHiding, let selectedOrder else { return laneItems }
        let byID = Dictionary(laneItems.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return selectedOrder.compactMap { byID[$0] }
    }

    private func lane(_ destination: LayoutDestination) -> some View {
        let icons = items(in: destination)
        let isSecondRow = destination == .secondRow
        return HStack(spacing: 12) {
            Text(destination.rawValue)
                .font(.body.weight(.medium))
                .foregroundStyle(isSecondRow && !material.isOpaque ? Color.white : .primary)
                .fixedSize()
                .accessibilityValue("\(icons.count) icons")
            Spacer(minLength: 0)
            if isSecondRow {
                SecondRowGlass(isPresented: true) {
                    if icons.isEmpty {
                        Text(usesAppHiding ? "Drop apps here" : "Drop icons here")
                            .padding(.horizontal, 16)
                            .frame(height: 44)
                    } else {
                        iconStrip(icons, isSecondRow: true)
                            .padding(.horizontal, OverflowPanelLayout.endPadding)
                            .frame(height: 44)
                    }
                }
            } else {
                iconStrip(icons, isSecondRow: false)
            }
        }
        .padding(.horizontal, 20)
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
        .overlay {
            if targetedDestination == destination {
                Rectangle()
                    .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 3)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .dropDestination(for: LayoutDragItem.self) { transfers, _ in
            targetedDestination = nil
            guard let onSelectionChange else { return false }
            let ids = Set(transfers.map(\.selectionID))
            let choices = LayoutChoice.choices(from: items, usesAppHiding: usesAppHiding)
                .filter { ids.contains($0.id) && selectedIDs.contains($0.id) != isSecondRow }
            for choice in choices { onSelectionChange(choice.item, isSecondRow) }
            return !choices.isEmpty
        } isTargeted: { active in
            if active && onSelectionChange != nil { targetedDestination = destination }
            else if targetedDestination == destination { targetedDestination = nil }
        }
    }

    private func iconStrip(_ icons: [MenuBarItem], isSecondRow: Bool) -> some View {
        let slot: CGFloat = isSecondRow ? 36 : 32
        return ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(icons) { item in
                    previewIcon(item, isSecondRow: isSecondRow, slot: slot)
                }
            }
        }
        .frame(maxWidth: CGFloat(icons.count) * slot)
        .defaultScrollAnchor(.trailing)
        .scrollBounceBehavior(.basedOnSize)
        .controlSize(.small)
    }

    @ViewBuilder
    private func previewIcon(_ item: MenuBarItem, isSecondRow: Bool, slot: CGFloat) -> some View {
        let artwork = LayoutItemArtwork(item: item, size: isSecondRow ? 20 : 17)
            .frame(width: slot, height: slot)
            .contentShape(Rectangle())
        let command = isSecondRow ? "Move to Menu Bar" : "Move to Second Row"
        if let onSelectionChange, let id = item.layoutSelectionID(usesAppHiding: usesAppHiding) {
            Button { onSelectionChange(item, !isSecondRow) } label: { artwork }
                .buttonStyle(SecondRowButtonStyle())
                .draggable(LayoutDragItem(selectionID: id))
                .contextMenu { Button(command) { onSelectionChange(item, !isSecondRow) } }
                .accessibilityLabel("\(command), \(item.tooltip)")
                .help("\(item.tooltip) · \(command)")
        } else {
            artwork
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(item.tooltip)
                .help(item.tooltip)
        }
    }
}

private enum LayoutTableRow: Identifiable {
    case choice(LayoutChoice)
    case unavailable(MenuBarItem)
    case otherItems(Int)

    enum ID: Hashable {
        case choice(String), unavailable(String), otherItems
    }

    var id: ID {
        switch self {
        case .choice(let choice): .choice(choice.id)
        case .unavailable(let item): .unavailable(item.id)
        case .otherItems: .otherItems
        }
    }
}

struct LayoutSelectionPicker: View {
    let items: [MenuBarItem]
    let selectedIDs: Set<String>
    let usesAppHiding: Bool
    let allowsSelection: Bool
    let onRefresh: () -> Void
    let onSelectionChange: (MenuBarItem, Bool) -> Void
    @State private var selectedRow: LayoutTableRow.ID?
    @State private var showsUnavailable = false

    var body: some View {
        let choices = LayoutChoice.choices(from: items, usesAppHiding: usesAppHiding)
        let unavailable = items.filter { $0.layoutSelectionID(usesAppHiding: usesAppHiding) == nil }
        VStack(alignment: .leading, spacing: 0) {
            if items.isEmpty {
                ContentUnavailableView {
                    Label("No Menu Bar Items", systemImage: "menubar.rectangle")
                } description: {
                    Text("Open an app with a menu bar item, then refresh.")
                } actions: {
                    Button("Refresh", action: onRefresh)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                if choices.isEmpty || usesAppHiding {
                    Text(choices.isEmpty ? "Open an app with a movable menu bar item to get started." :
                            "Each app’s menu bar items share one location.")
                        .font(.callout)
                        .foregroundStyle(.primary.opacity(0.8))
                        .padding(.horizontal, 20)
                        .padding(.vertical, 7)
                }
                Table(of: LayoutTableRow.self, selection: $selectedRow) {
                    TableColumn(usesAppHiding ? "Application" : "Menu Bar Item") { row in
                        itemName(row)
                    }
                    TableColumn("Second Row") { row in
                        secondRowChoice(row)
                    }
                    .width(132)
                } rows: {
                    ForEach(choices) { choice in
                        if allowsSelection {
                            TableRow(LayoutTableRow.choice(choice)).draggable(LayoutDragItem(selectionID: choice.id))
                        } else {
                            TableRow(LayoutTableRow.choice(choice))
                        }
                    }
                    if !unavailable.isEmpty {
                        DisclosureTableRow(LayoutTableRow.otherItems(unavailable.count), isExpanded: $showsUnavailable) {
                            ForEach(unavailable) { item in TableRow(LayoutTableRow.unavailable(item)) }
                        }
                    }
                }
                .tableStyle(.inset)
                .alternatingRowBackgrounds(.disabled)
                .contextMenu(forSelectionType: LayoutTableRow.ID.self) { ids in
                    if let choice = selectedChoice(ids.first, in: choices) {
                        Button(selectedIDs.contains(choice.id) ? "Move to Menu Bar" : "Move to Second Row") {
                            onSelectionChange(choice.item, !selectedIDs.contains(choice.id))
                        }
                    }
                } primaryAction: { ids in
                    if let choice = selectedChoice(ids.first, in: choices) {
                        onSelectionChange(choice.item, !selectedIDs.contains(choice.id))
                    }
                }
                .onKeyPress(.return, phases: .down) { press in
                    guard press.modifiers.isEmpty, let choice = selectedChoice(selectedRow, in: choices) else { return .ignored }
                    onSelectionChange(choice.item, !selectedIDs.contains(choice.id))
                    return .handled
                }
            }
        }
    }

    private func selectedChoice(_ rowID: LayoutTableRow.ID?, in choices: [LayoutChoice]) -> LayoutChoice? {
        guard allowsSelection, case .choice(let id) = rowID else { return nil }
        return choices.first { $0.id == id }
    }

    @ViewBuilder
    private func itemName(_ row: LayoutTableRow) -> some View {
        switch row {
        case .otherItems(let count):
            Text("Other Icons (\(count))").foregroundStyle(.primary.opacity(0.8))
        case .unavailable(let item):
            HStack(spacing: 8) {
                LayoutItemArtwork(item: item, size: 18)
                Text(item.title.isEmpty ? item.ownerName : item.title)
                    .lineLimit(1)
            }
            .help(item.tooltip)
        case .choice(let choice):
            HStack(spacing: 8) {
                LayoutItemArtwork(item: choice.item, size: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(choice.item.ownerName)
                    if choice.iconCount > 1 {
                        Text("\(choice.iconCount) menu bar items").font(.caption).foregroundStyle(.primary.opacity(0.8))
                    } else if !choice.item.title.isEmpty && choice.item.title != choice.item.ownerName {
                        Text(choice.item.title).font(.caption).foregroundStyle(.primary.opacity(0.8))
                    }
                }
                .lineLimit(1)
            }
            .padding(.vertical, 5)
            .help(choice.item.tooltip)
        }
    }

    @ViewBuilder
    private func secondRowChoice(_ row: LayoutTableRow) -> some View {
        switch row {
        case .otherItems:
            EmptyView()
        case .unavailable(let item):
            Text(item.isProtectedSystemItem ? "Managed by macOS" : "Unavailable")
                .font(.callout)
                .foregroundStyle(.primary.opacity(0.8))
        case .choice(let choice):
            Toggle("Show \(choice.item.tooltip) in Second Row", isOn: Binding(
                get: { selectedIDs.contains(choice.id) },
                set: { onSelectionChange(choice.item, $0) }
            ))
            .toggleStyle(.checkbox)
            .labelsHidden()
            .frame(width: 70)
            .disabled(!allowsSelection)
            .help(selectedIDs.contains(choice.id) ? "Move to Menu Bar" : "Move to Second Row")
        }
    }
}
