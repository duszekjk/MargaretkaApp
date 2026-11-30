import SwiftUI
internal import UniformTypeIdentifiers

struct AssignedPrayerListEditor: View {
    @Binding var groups: [AssignedPrayerGroup]
    @Binding var availablePrayers: [Prayer]
    @StateObject private var prayerStore = PrayerStore()
    @State private var showingFileImporter = false
    @State private var importError: String?

    var body: some View {
        List {
            ForEach($groups) { $group in
                GroupEditorView(group: $group, availablePrayers: $availablePrayers, onMoveToParent: nil, onMoveGroupToParent: nil)
            }
            .onMove { source, destination in
                groups.move(fromOffsets: source, toOffset: destination)
            }
            .onDelete { groups.remove(atOffsets: $0) }

            Button {
                showingFileImporter = true
            } label: {
                Label("Importuj plik jako grupę", systemImage: "square.and.arrow.down")
            }

            Button {
                groups.append(AssignedPrayerGroup())
            } label: {
                Label("Dodaj grupę", systemImage: "plus")
            }
        }
        .navigationTitle("Kolejność i grupy")
        .toolbar { EditButton() }
        .fileImporter(
            isPresented: $showingFileImporter,
            allowedContentTypes: [.plainText, .json, UTType(filenameExtension: "md") ?? .plainText, UTType(filenameExtension: "pptx") ?? .data]
        ) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let pages = try UniversalTextParser.parse(
                    data: Data(contentsOf: url), filename: url.lastPathComponent
                )
                let imported = pages.map { page in
                    Prayer(
                        name: page.name, text: page.text, symbol: "book",
                        audioFilename: nil, audioSource: nil, timestampedLines: nil
                    )
                }
                for page in imported { prayerStore.addOrUpdate(page) }
                availablePrayers.append(contentsOf: imported)
                // Each file is a self-contained, reorderable, repeatable group.
                groups.append(AssignedPrayerGroup(prayerIds: imported.map(\.id), name: url.deletingPathExtension().lastPathComponent))
            } catch {
                importError = error.localizedDescription
            }
        }
        .alert("Błąd importu", isPresented: Binding(
            get: { importError != nil },
            set: { if !$0 { importError = nil } }
        )) {
            Button("OK") { importError = nil }
        } message: {
            Text(importError ?? "")
        }
    }
}

struct GroupEditorView: View {
    @Binding var group: AssignedPrayerGroup
    @Binding var availablePrayers: [Prayer]
    var onMoveToParent: ((AssignedPrayerItem) -> Void)?
    var onMoveGroupToParent: ((AssignedPrayerGroup) -> Void)?

    var body: some View {
        Section {
            TextField("Nazwa grupy", text: $group.name)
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
                        DisclosureGroup(group.subgroups[subgroupIndex].name.isEmpty ? "Podgrupa \(index + 1)" : group.subgroups[subgroupIndex].name) {
                            GroupEditorView(
                                group: $group.subgroups[subgroupIndex],
                                availablePrayers: $availablePrayers,
                                onMoveToParent: { movedItem in
                                    let position = group.items.firstIndex(of: .subgroup(subgroupIndex))
                                    group.items.insert(movedItem, at: min((position ?? index) + 1, group.items.count))
                                },
                                onMoveGroupToParent: { movedGroup in
                                    let position = group.items.firstIndex(of: .subgroup(subgroupIndex))
                                    group.subgroups.append(movedGroup)
                                    group.items.insert(.subgroup(group.subgroups.count - 1), at: min((position ?? index) + 1, group.items.count))
                                }
                            )
                        }
                        if let onMoveGroupToParent {
                            Button("Przenieś podgrupę poziom wyżej") {
                                let moved = group.subgroups[subgroupIndex]
                                removeItems(at: IndexSet(integer: index))
                                onMoveGroupToParent(moved)
                            }
                        }
                    } else {
                        Text("Nieznana podgrupa")
                    }
                }
            }
            .onMove { source, destination in
                group.items.move(fromOffsets: source, toOffset: destination)
            }
            .onDelete(perform: removeItems)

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
    private func removeItems(at offsets: IndexSet) {
        let removed = Set(offsets)
        let deletedSubgroups = Set(offsets.compactMap { index -> Int? in
            guard group.items.indices.contains(index),
                  case .subgroup(let value) = group.items[index] else { return nil }
            return value
        })
        let keptSubgroups = group.subgroups.indices.filter { !deletedSubgroups.contains($0) }
        let indexMap = Dictionary(uniqueKeysWithValues:
            keptSubgroups.enumerated().map { ($0.element, $0.offset) })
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

}
