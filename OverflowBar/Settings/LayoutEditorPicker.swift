import SwiftUI

/// Each macOS 27 visibility switch controls every icon with the same app identifier.
struct LayoutChoice: Identifiable {
    let id: String
    let item: MenuBarItem
    var iconCount: Int

    static func choices(from items: [MenuBarItem], usesAppHiding: Bool, search: String = "") -> [Self] {
        var result: [Self] = []
        var positions: [String: Int] = [:]
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines)
        var matches = Set<String>()
        for item in items {
            guard let id = item.layoutSelectionID(usesAppHiding: usesAppHiding) else { continue }
            if !term.isEmpty, item.tooltip.localizedStandardContains(term) { matches.insert(id) }
            if let index = positions[id] {
                result[index].iconCount += 1
            } else {
                positions[id] = result.count
                result.append(Self(id: id, item: item, iconCount: 1))
            }
        }
        return term.isEmpty ? result : result.filter { matches.contains($0.id) }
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

enum LayoutDestination: String {
    case menuBar = "Menu Bar"
    case secondRow = "Second Row"

    static let menuBarHeight: CGFloat = 38

    init?(at point: CGPoint, in preview: CGRect) {
        guard preview.contains(point) else { return nil }
        self = point.y < preview.minY + Self.menuBarHeight ? .menuBar : .secondRow
    }
}

/// A move stays within this editor. Use the final pointer position even when
/// a quick drag ends before the destination has drawn its highlight.
@MainActor @Observable
final class LayoutDrag {
    var preview = CGRect.zero
    var item: MenuBarItem?
    var location = CGPoint.zero
    var target: LayoutDestination? {
        item == nil ? nil : LayoutDestination(at: location, in: preview)
    }
}

private struct LayoutDragSource: ViewModifier {
    let drag: LayoutDrag
    let item: MenuBarItem
    var enabled = true
    let onSelectionChange: (MenuBarItem, Bool) -> Void
    @GestureState private var active = false

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .highPriorityGesture(DragGesture(minimumDistance: 5, coordinateSpace: .global)
                .updating($active) { _, active, _ in active = true }
                .onChanged { event in
                    drag.item = item
                    drag.location = event.location
                }
                .onEnded { event in
                    defer { drag.item = nil }
                    guard let target = LayoutDestination(at: event.location, in: drag.preview) else { return }
                    onSelectionChange(item, target == .secondRow)
                }, isEnabled: enabled)
            .onChange(of: active) { if !active { drag.item = nil } }
            .onDisappear { if drag.item?.id == item.id { drag.item = nil } }
    }
}

struct LayoutDragArtwork: View {
    let drag: LayoutDrag

    var body: some View {
        if let item = drag.item {
            LayoutItemArtwork(item: item, size: 22)
                .padding(5)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                .shadow(color: .black.opacity(0.15), radius: 3, y: 2)
                .position(x: drag.location.x - drag.preview.minX, y: drag.location.y - drag.preview.minY)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

struct LayoutPreview: View {
    let drag: LayoutDrag
    let items: [MenuBarItem]
    let selectedIDs: Set<String>
    let usesAppHiding: Bool
    var selectedOrder: [String]? = nil
    var onSelectionChange: ((MenuBarItem, Bool) -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.menuBarMaterial) private var material

    var body: some View {
        VStack(spacing: 0) {
            lane(.menuBar)
                .frame(height: LayoutDestination.menuBarHeight)
                .modifier(PreviewMenuBar())
            lane(.secondRow)
                .frame(height: 76)
        }
        .background {
            if material.isOpaque {
                Color(nsColor: .controlBackgroundColor)
            } else {
                DesktopWallpaper()
                    .overlay(.black.opacity(0.36))
                    .overlay(alignment: .leading) {
                        LinearGradient(colors: [.black.opacity(0.45), .black.opacity(0.35), .clear],
                                       startPoint: .leading, endPoint: .trailing)
                            .flipsForRightToLeftLayoutDirection(true)
                            .frame(width: 230)
                    }
            }
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.24), value: selectedIDs)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { drag.preview = $0 }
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
                .foregroundStyle(isSecondRow && !material.isOpaque ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .fixedSize()
                .accessibilityValue(icons.count == 1 ? "1 icon" : "\(icons.count) icons")
            Spacer(minLength: 0)
            if isSecondRow {
                SecondRowGlass(isPresented: true) {
                    if icons.isEmpty {
                        Text(usesAppHiding ? "Drop apps here" : "Drop icons here")
                            .fontWeight(.medium)
                            .padding(.horizontal, 16)
                            .frame(height: 44)
                    } else {
                        iconStrip(icons, isSecondRow: true)
                            .padding(.horizontal, OverflowPanelLayout.endPadding)
                            .frame(height: 44)
                    }
                }
                .background {
                    // Unlike the app artwork, the drop instructions need
                    // consistent text contrast over the bright part of the photo.
                    if #available(macOS 26, *), icons.isEmpty, !material.isOpaque {
                        Capsule().fill(.black.opacity(0.34))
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
            if drag.target == destination {
                Rectangle()
                    .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 3)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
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
        if let onSelectionChange, item.layoutSelectionID(usesAppHiding: usesAppHiding) != nil {
            Button { onSelectionChange(item, !isSecondRow) } label: { artwork }
                .buttonStyle(SecondRowButtonStyle())
                .modifier(LayoutDragSource(drag: drag, item: item, onSelectionChange: onSelectionChange))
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
    let drag: LayoutDrag
    let items: [MenuBarItem]
    let selectedIDs: Set<String>
    let usesAppHiding: Bool
    let allowsSelection: Bool
    let search: String
    let onClearSearch: () -> Void
    let onRefresh: () -> Void
    let onSelectionChange: (MenuBarItem, Bool) -> Void
    @State private var selectedRow: LayoutTableRow.ID?
    @State private var showsUnavailable = false
    @FocusState private var tableFocused: Bool

    var body: some View {
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let choices = LayoutChoice.choices(from: items, usesAppHiding: usesAppHiding, search: term)
        let unavailable = items.filter {
            $0.layoutSelectionID(usesAppHiding: usesAppHiding) == nil &&
                (term.isEmpty || $0.tooltip.localizedStandardContains(term))
        }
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
            } else if !term.isEmpty && choices.isEmpty && unavailable.isEmpty {
                ContentUnavailableView {
                    Label(usesAppHiding ? "No matching apps" : "No matching icons", systemImage: "magnifyingglass")
                } actions: {
                    Button("Clear Search", action: onClearSearch)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                if choices.isEmpty || usesAppHiding {
                    Text(choices.isEmpty ? "These icons can’t be moved." :
                            "All icons from the same app move together.")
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
                        TableRow(LayoutTableRow.choice(choice))
                    }
                    if !unavailable.isEmpty && !term.isEmpty {
                        ForEach(unavailable) { item in TableRow(LayoutTableRow.unavailable(item)) }
                    } else if !unavailable.isEmpty {
                        DisclosureTableRow(LayoutTableRow.otherItems(unavailable.count), isExpanded: $showsUnavailable) {
                            ForEach(unavailable) { item in TableRow(LayoutTableRow.unavailable(item)) }
                        }
                    }
                }
                .tableStyle(.inset)
                .focused($tableFocused)
                .onChange(of: term) { selectedRow = nil }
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
            Text("Fixed Icons (\(count))").foregroundStyle(.secondary)
        case .unavailable(let item):
            HStack(spacing: 8) {
                LayoutItemArtwork(item: item, size: 18)
                Text(item.detailTitle ?? item.ownerName)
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
                    } else if let detail = choice.item.detailTitle {
                        Text(detail).font(.caption).foregroundStyle(.primary.opacity(0.8))
                    }
                }
                .lineLimit(1)
            }
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture {
                selectedRow = .choice(choice.id)
                tableFocused = true
                if allowsSelection, let event = NSApp.currentEvent,
                   event.type == .leftMouseUp || event.type == .leftMouseDown, event.clickCount == 2 {
                    onSelectionChange(choice.item, !selectedIDs.contains(choice.id))
                }
            }
            .modifier(LayoutDragSource(drag: drag, item: choice.item, enabled: allowsSelection,
                                       onSelectionChange: onSelectionChange))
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
