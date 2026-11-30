import SwiftUI

struct AssignedPrayerListEditor: View {
    @Binding var groups: [AssignedPrayerGroup]
    @Binding var availablePrayers: [Prayer]

    var body: some View {
        List {
            ForEach($groups) { $group in
                GroupEditorView(group: $group, availablePrayers: $availablePrayers, onMoveToParent: nil)
            }
            .onMove { source, destination in
                groups.move(fromOffsets: source, toOffset: destination)
            }
            .onDelete { groups.remove(atOffsets: $0) }

            Button {
                groups.append(AssignedPrayerGroup())
            } label: {
                Label("Dodaj grupę", systemImage: "plus")
            }
        }
        .navigationTitle("Kolejność i grupy")
        .toolbar { EditButton() }
    }
}

struct GroupEditorView: View {
    @Binding var group: AssignedPrayerGroup
    @Binding var availablePrayers: [Prayer]
    var onMoveToParent: ((AssignedPrayerItem) -> Void)?

    var body: some View {
        Section {
            HStack {
                Text("Powtórz \(group.repeatCount)x")
                Stepper("", value: $group.repeatCount, in: 1...99)
            }

            ForEach(Array(group.items.enumerated()), id: \.offset) { index, item in
                switch item {
                case .prayer(let prayerID):
                    HStack {
                        if let prayer = availablePrayers.first(where: { $0.id == prayerID }) {
                            Label(prayer.name, systemImage: prayer.symbol)
                        } else {
                            Label("Nieznany tekst", systemImage: "questionmark.circle")
                        }
                        Spacer()
                        Menu {
                            ForEach(group.items.indices.filter { candidate in
                                if case .subgroup = group.items[candidate] { return true }
                                return false
                            }, id: \.self) { candidate in
                                if case .subgroup(let subgroupIndex) = group.items[candidate],
                                   group.subgroups.indices.contains(subgroupIndex) {
                                    Button("Przenieś do grupy \(candidate + 1)") {
                                        group.subgroups[subgroupIndex].items.append(.prayer(prayerID))
                                        group.items.remove(at: index)
                                    }
                                }
                            }
                            if let onMoveToParent {
                                Button("Przenieś poziom wyżej") {
                                    group.items.remove(at: index)
                                    onMoveToParent(.prayer(prayerID))
                                }
                            }
                            Button("Usuń z listy", role: .destructive) {
                                group.items.remove(at: index)
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                    }
                case .subgroup(let subgroupIndex):
                    if group.subgroups.indices.contains(subgroupIndex) {
                        DisclosureGroup("Podgrupa \(index + 1)") {
                            GroupEditorView(
                                group: $group.subgroups[subgroupIndex],
                                availablePrayers: $availablePrayers,
                                onMoveToParent: { movedItem in
                                    // Insert immediately after the subgroup, preserving order.
                                    let position = group.items.firstIndex(of: .subgroup(subgroupIndex))
                                    group.items.insert(movedItem, at: min((position ?? index) + 1, group.items.count))
                                }
                            )
                        }
                    } else {
                        Text("Nieznana podgrupa")
                    }
                }
            }
            .onMove { source, destination in
                group.items.move(fromOffsets: source, toOffset: destination)
            }
            .onDelete { offsets in
                // Remove subgroup objects as well as their occurrences, then
                // rewrite remaining subgroup indices to avoid dangling references.
                let removed = Set(offsets)
                let deletedSubgroups = Set(offsets.compactMap { index -> Int? in
                    guard case .subgroup(let value) = group.items[index] else { return nil }
                    return value
                })
                let keptSubgroups = group.subgroups.indices.filter { !deletedSubgroups.contains($0) }
                let indexMap = Dictionary(uniqueKeysWithValues: keptSubgroups.enumerated().map { ($0.element, $0.offset) })
                group.items = group.items.enumerated().compactMap { index, item in
                    guard !removed.contains(index) else { return nil }
                    if case .subgroup(let oldIndex) = item {
                        guard let newIndex = indexMap[oldIndex] else { return nil }
                        return .subgroup(newIndex)
                    }
                    return item
                }
                group.subgroups = keptSubgroups.map { group.subgroups[$0] }
            }

            Menu {
                ForEach(availablePrayers) { prayer in
                    Button(prayer.name) {
                        group.items.append(.prayer(prayer.id))
                    }
                }
            } label: {
                Label("Dodaj tekst", systemImage: "plus")
            }

            Button {
                group.subgroups.append(AssignedPrayerGroup())
                group.items.append(.subgroup(group.subgroups.count - 1))
            } label: {
                Label("Dodaj podgrupę", systemImage: "folder.badge.plus")
            }
        }
    }
}
