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

    var body: some View {
        GroupBox {
            VStack(spacing: 0) {
                lane(.menuBar)
                Divider()
                lane(.secondRow)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Layout Preview")
        .help("Drag items between Menu Bar and Second Row, or change their location in the list.")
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
                .fixedSize()
                .accessibilityValue("\(icons.count) icons")

            if icons.isEmpty {
                Spacer(minLength: 0)
                Text(isSecondRow ? "Drop icons here" : "No icons")
                    .foregroundStyle(.primary.opacity(0.8))
                    .font(.callout)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 1) {
                        ForEach(icons) { item in previewIcon(item, isSecondRow: isSecondRow) }
                    }
                }
                .defaultScrollAnchor(.trailing)
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .padding(.horizontal, 7)
        .frame(minHeight: 34)
        .contentShape(Rectangle())
        .overlay {
            if targetedDestination == destination {
                RoundedRectangle(cornerRadius: 4)
                    .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .dropDestination(for: LayoutDragItem.self) { transfers, _ in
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

    @ViewBuilder
    private func previewIcon(_ item: MenuBarItem, isSecondRow: Bool) -> some View {
        let artwork = LayoutItemArtwork(item: item, size: 17)
            .frame(width: 28, height: 28)
            .contentShape(Rectangle())
        let command = isSecondRow ? "Move to Menu Bar" : "Move to Second Row"
        if let onSelectionChange, let id = item.layoutSelectionID(usesAppHiding: usesAppHiding) {
            artwork
                .draggable(LayoutDragItem(selectionID: id))
                .contextMenu { Button(command) { onSelectionChange(item, !isSecondRow) } }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(item.tooltip)
                .accessibilityAction(named: Text(command)) { onSelectionChange(item, !isSecondRow) }
                .help(item.tooltip)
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
                    TableColumn("Location") { row in
                        location(row)
                    }
                    .width(min: 132, ideal: 156)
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
                LayoutItemArtwork(item: choice.item, size: 20)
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
            .padding(.vertical, 2)
            .help(choice.item.tooltip)
        }
    }

    @ViewBuilder
    private func location(_ row: LayoutTableRow) -> some View {
        switch row {
        case .otherItems:
            EmptyView()
        case .unavailable(let item):
            Text(item.isProtectedSystemItem ? "Managed by macOS" : "Unavailable")
                .font(.callout)
                .foregroundStyle(.primary.opacity(0.8))
        case .choice(let choice):
            Picker("Location for \(choice.item.tooltip)", selection: Binding(
                get: { selectedIDs.contains(choice.id) ? LayoutDestination.secondRow : .menuBar },
                set: { onSelectionChange(choice.item, $0 == .secondRow) }
            )) {
                ForEach(LayoutDestination.allCases, id: \.self) { destination in
                    Text(destination.rawValue).tag(destination)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
            .disabled(!allowsSelection)
            .accessibilityLabel("Location for \(choice.item.tooltip)")
        }
    }
}
