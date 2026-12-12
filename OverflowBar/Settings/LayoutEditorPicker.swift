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
    let item: MenuBarItem
    var size: CGFloat = 22

    var body: some View {
        Group {
            if let image = item.displayImage {
                Image(nsImage: image)
                    .renderingMode(item.usesTemplateIcon ? .template : .original)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: item.fallbackSymbolName)
                    .font(.system(size: size * 0.72, weight: .medium))
            }
        }
        .foregroundStyle(OverflowBrand.ink)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private enum LayoutDestination: String, CaseIterable {
    case menuBar = "Menu Bar"
    case secondRow = "Second Row"

    var symbol: String { self == .menuBar ? "menubar.rectangle" : "rectangle.bottomthird.inset.filled" }
}

struct LayoutPreview: View {
    let items: [MenuBarItem]
    let selectedIDs: Set<String>
    let usesAppHiding: Bool
    var selectedOrder: [String]? = nil
    var onSelectionChange: ((MenuBarItem, Bool) -> Void)? = nil
    @State private var highlightedLane: LayoutDestination?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(LayoutDestination.allCases, id: \.self) { destination in
                lane(destination, items(in: destination))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Layout Preview")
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

    private func lane(_ destination: LayoutDestination, _ laneItems: [MenuBarItem]) -> some View {
        let isSecondRow = destination == .secondRow
        let labelColor = isSecondRow ? OverflowBrand.cobalt : OverflowBrand.ink
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: destination.symbol)
                    .foregroundStyle(labelColor)
                    .accessibilityHidden(true)
                Text(destination.rawValue)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(laneItems.count, format: .number)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("\(laneItems.count) icons")
            }
            HStack(spacing: 5) {
                if laneItems.isEmpty {
                    Text(isSecondRow ? "No icons assigned" : "No visible icons")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(minHeight: 28)
                } else {
                    ScrollView(.horizontal) {
                        HStack(spacing: 5) {
                            ForEach(laneItems) { item in previewIcon(item, isSecondRow: isSecondRow) }
                        }
                        .padding(.vertical, 2)
                    }
                    .scrollIndicators(.automatic)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(isSecondRow ? OverflowBrand.cobalt.opacity(0.065) : Color(nsColor: .controlBackgroundColor),
                    in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(highlightedLane == destination ? OverflowBrand.cobalt : .secondary.opacity(0.3),
                              style: StrokeStyle(lineWidth: highlightedLane == destination ? 2 : 1,
                                                 dash: laneItems.isEmpty && isSecondRow ? [4, 4] : []))
                .allowsHitTesting(false)
        }
        .dropDestination(for: LayoutDragItem.self) { transfers, _ in
            guard let onSelectionChange else { return false }
            let ids = Set(transfers.map(\.selectionID))
            let choices = LayoutChoice.choices(from: items, usesAppHiding: usesAppHiding)
                .filter { ids.contains($0.id) && selectedIDs.contains($0.id) != isSecondRow }
            for choice in choices { onSelectionChange(choice.item, isSecondRow) }
            return !choices.isEmpty
        } isTargeted: { active in
            if active && onSelectionChange != nil { highlightedLane = destination }
            else if highlightedLane == destination { highlightedLane = nil }
        }
    }

    @ViewBuilder
    private func previewIcon(_ item: MenuBarItem, isSecondRow: Bool) -> some View {
        let artwork = LayoutItemArtwork(item: item, size: 21)
            .frame(width: 29, height: 28)
            .contentShape(Rectangle())
        if let onSelectionChange, let id = item.layoutSelectionID(usesAppHiding: usesAppHiding) {
            let command = isSecondRow ? "Move to Menu Bar" : "Move to Second Row"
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

struct LayoutSelectionPicker: View {
    let items: [MenuBarItem]
    let selectedIDs: Set<String>
    let usesAppHiding: Bool
    let allowsSelection: Bool
    let onRefresh: () -> Void
    let onSelectionChange: (MenuBarItem, Bool) -> Void
    @State private var showsUnavailable = false

    var body: some View {
        let choices = LayoutChoice.choices(from: items, usesAppHiding: usesAppHiding)
        let unavailable = items.filter { $0.layoutSelectionID(usesAppHiding: usesAppHiding) == nil }
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                Text(usesAppHiding ? "Applications" : "Menu Bar Icons")
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button(action: onRefresh) {
                    Image(systemName: "arrow.clockwise")
                        .frame(width: 23, height: 23)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Refresh Icons")
                .help("Refresh Icons")
            }
            if usesAppHiding && !choices.isEmpty {
                Text("All menu bar icons from an app share the same destination.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if choices.isEmpty {
                ContentUnavailableView {
                    Label(items.isEmpty ? "No Icons Found" : "No Movable Icons", systemImage: "menubar.rectangle")
                } description: {
                    Text("Open an app with a menu bar icon, then refresh.")
                }
                .frame(maxWidth: .infinity)
            } else {
                VStack(spacing: 0) {
                    ForEach(choices) { choice in
                        pickerRow(choice)
                        if choice.id != choices.last?.id { Divider().padding(.leading, 44) }
                    }
                }
                .padding(.horizontal, 12)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            }
            if !unavailable.isEmpty {
                DisclosureGroup(isExpanded: $showsUnavailable) {
                    ForEach(unavailable) { item in
                        HStack(spacing: 10) {
                            LayoutItemArtwork(item: item, size: 18)
                            Text(item.title.isEmpty ? item.ownerName : item.title)
                            Spacer()
                            Text(item.isProtectedSystemItem ? "Managed by macOS" : "Unavailable")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 3)
                        .accessibilityElement(children: .combine)
                    }
                } label: {
                    Text("Other Icons (\(unavailable.count))").font(.callout)
                }
                .padding(.horizontal, 4)
            }
        }
    }

    private func pickerRow(_ choice: LayoutChoice) -> some View {
        let inSecondRow = selectedIDs.contains(choice.id)
        let detail = choice.iconCount > 1 ? "\(choice.iconCount) menu bar icons" : choice.item.title
        let art = LayoutItemArtwork(item: choice.item, size: 23).frame(width: 30, height: 30)
        return HStack(spacing: 9) {
            if allowsSelection {
                art.draggable(LayoutDragItem(selectionID: choice.id))
                    .help("Drag to Menu Bar or Second Row")
            } else {
                art
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(choice.item.ownerName).font(.body.weight(.medium))
                if !detail.isEmpty && detail != choice.item.ownerName {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Picker("Destination for \(choice.item.tooltip)", selection: Binding(
                get: { inSecondRow ? LayoutDestination.secondRow : .menuBar },
                set: { onSelectionChange(choice.item, $0 == .secondRow) }
            )) {
                ForEach(LayoutDestination.allCases, id: \.self) { place in
                    Text(place.rawValue).tag(place)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
            .disabled(!allowsSelection)
            .accessibilityLabel("Destination for \(choice.item.tooltip)")
        }
        .padding(.vertical, 6)
    }
}
