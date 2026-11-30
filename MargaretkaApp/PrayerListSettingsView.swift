//
//  PrayerListSettingsView.swift
//  MargaretkaApp
//
//  Created by Jacek Kałużny on 11/07/2025.
//

import AVFoundation
import FoundationXML
import SwiftUI
internal import UniformTypeIdentifiers

struct PrayerListSettingsView: View {
    @ObservedObject var priestStore: PriestStore
    @EnvironmentObject private var scheduleData: ScheduleData<Priest>
    @StateObject private var store = PrayerStore()
    @State private var showUniversalImport = false
    @State private var showRestoreConfirmation = false
    @State private var restoredPrayerCount = 0
    @State private var restoredTargetCount = 0
    @State private var showRestoreResult = false

    var body: some View {
        List {
            Section {
                Button {
                    showUniversalImport = true
                } label: {
                    Label("Importuj teksty z pliku", systemImage: "square.and.arrow.down")
                }
            }
            Section {
                Button {
                    showRestoreConfirmation = true
                } label: {
                    Label("Przywróć domyślne modlitwy", systemImage: "arrow.counterclockwise")
                }

                Text("Odtwarza teksty modlitw wbudowanych oraz układ wszystkich wbudowanych modlitw złożonych. Nie usuwa modlitw ani nie zmienia planów, harmonogramów, historii, nazw, ikon ani audio.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            ForEach(store.prayers) { prayer in
                NavigationLink(destination: PrayerEditorView(store: store, prayer: prayer)) {
                    Label(prayer.name, systemImage: prayer.symbol)
                }
            }
            .onDelete { store.delete(at: $0) }

            NavigationLink("Dodaj nową modlitwę") {
                PrayerEditorView(store: store, prayer: nil)
            }
        }
        .navigationTitle("Modlitwy")
        .sheet(isPresented: $showUniversalImport) {
            UniversalTextImportView(store: store, targetStore: priestStore)
        }
        .confirmationDialog("Przywrócić domyślne modlitwy?", isPresented: $showRestoreConfirmation, titleVisibility: .visible) {
            Button("Przywróć", role: .destructive) {
                restoredPrayerCount = store.restoreDefaultPrayerContents()
                priestStore.priests = Priest.loadWithTemplates(using: store.prayers)
                restoredTargetCount = priestStore.restoreDefaultPrayerTargets(using: store.prayers)
                scheduleData.load()
                showRestoreResult = true
            }
        } message: {
            Text("Zmienione zostaną teksty modlitw wbudowanych oraz układ wbudowanych modlitw złożonych.")
        }
        .alert("Przywrócono ustawienia domyślne", isPresented: $showRestoreResult) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(restorationResultMessage)
        }
    }

    private var restorationResultMessage: String {
        switch (restoredPrayerCount, restoredTargetCount) {
        case (0, 0):
            "Modlitwy wbudowane mają już aktualną wersję."
        case (let prayers, 0):
            "Zaktualizowano treść \(prayers) modlitw. Modlitwy złożone miały już aktualny układ."
        case (0, let targets):
            "Odtworzono aktualny układ dla \(targets) wbudowanych modlitw złożonych."
        case (let prayers, let targets):
            "Zaktualizowano treść \(prayers) modlitw i układ dla \(targets) wbudowanych modlitw złożonych."
        }
    }
}

struct PrayerEditorView: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var store: PrayerStore
    @State var prayer: Prayer?

    @State private var name: String = ""
    @State private var text: String = ""
    @State private var symbol: String = "book"
    @State private var audioSource: AudioSource = .file
    @State private var audioFilename: String = ""
    @State private var showingFileImporter = false
    @State private var content: PrayerContent = .text
    @State private var trainingSuggestions: [PrayerTrainingAudioSuggestion] = []
    @State private var trainingPreviewPlayer: AVAudioPlayer?

    private var isWebPrayer: Bool {
        if case .brewiarz = content {
            return true
        }
        return false
    }

    var body: some View {
        Form {
            Section(header: Text("Podstawowe informacje")) {
                TextField("Nazwa", text: $name)
                if isWebPrayer {
                    Text("Modlitwa online z brewiarz.pl")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    TextField("Tekst modlitwy", text: $text, axis: .vertical)
                        .lineLimit(5...10)
                }
                Picker("Ikona", selection: $symbol) {
                    ForEach(["book", "bird", "bird.fill", "heart", "heart.fill", "bolt.heart", "bolt.heart.fill", "hands.sparkles", "star", "cross", "sun.min", "moon", "music.note", "leaf", "flame", "flame.fill"], id: \.self) {
                        Label($0, systemImage: $0).tag($0)
                    }
                }
            }

            Section(header: Text("Audio")) {
                if isWebPrayer {
                    Text("Audio niedostępne dla modlitw online.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Picker("Źródło audio", selection: $audioSource) {
                        ForEach(AudioSource.allCases, id: \.self) {
                            Text($0.rawValue.capitalized)
                        }
                    }

                    Group {
                        switch audioSource {
                        case .file:
                            Button("Wybierz plik audio") {
                                showingFileImporter = true
                            }
                            if !audioFilename.isEmpty {
                                Text("Wybrano: \(audioFilename)")
                            }

                        case .recorded:
                            AudioRecorderView(audioFilename: $audioFilename)

                        case .generated:
                            TextToSpeechGeneratorView(text: $text, audioFilename: $audioFilename)
                        }
                    }

                    if !trainingSuggestions.isEmpty {
                        Divider()
                        Text("Propozycje z nagrań uczenia")
                            .font(.subheadline.weight(.semibold))
                        Text("Ostatnie zachowane nagrania tej modlitwy. Możesz je odsłuchać przed wybraniem.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)

                        ForEach(Array(trainingSuggestions.prefix(6).enumerated()), id: \.element.id) { index, suggestion in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Nagranie \(index + 1)")
                                    Text(trainingSuggestionDescription(suggestion))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button {
                                    previewTrainingSuggestion(suggestion)
                                } label: {
                                    Image(systemName: "play.circle")
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Odtwórz propozycję")

                                Button("Użyj") {
                                    adoptTrainingSuggestion(suggestion)
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }

                    AudioPlayerView(text: $text, audioSource: $audioSource, audioFilename: $audioFilename)
                }
            }

            Button("Zapisz") {
                let newPrayer = Prayer(
                    id: prayer?.id ?? UUID(),
                    name: name,
                    text: text,
                    symbol: symbol,
                    audioFilename: audioFilename,
                    audioSource: audioSource,
                    timestampedLines: prayer?.timestampedLines,
                    content: content
                )
                store.addOrUpdate(newPrayer)
                dismiss()
            }
        }
        .navigationTitle(prayer == nil ? "Nowa modlitwa" : "Edytuj modlitwę")
        .onAppear {
            if let prayer = prayer {
                name = prayer.name
                text = prayer.text
                symbol = prayer.symbol
                audioFilename = prayer.audioFilename ?? ""
                audioSource = prayer.audioSource ?? .file
                content = prayer.content
                trainingSuggestions = PrayerTrainingAudioArchive.suggestions(for: prayer.id)
            }
        }
        .onDisappear {
            trainingPreviewPlayer?.stop()
            trainingPreviewPlayer = nil
        }
        .fileImporter(
            isPresented: $showingFileImporter,
            allowedContentTypes: [.audio],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let selectedURL = urls.first {
                    guard selectedURL.startAccessingSecurityScopedResource() else {
                        print("❌ Nie można uzyskać dostępu do wybranego pliku.")
                        return
                    }

                    defer { selectedURL.stopAccessingSecurityScopedResource() }

                    do {
                        let fileManager = FileManager.default
                        let appSupport = try AudioStorage.applicationSupportDirectory(create: true)
                        let destinationName = UUID().uuidString + "." + selectedURL.pathExtension
                        let destinationURL = appSupport.appendingPathComponent(destinationName)
                        try fileManager.copyItem(at: selectedURL, to: destinationURL)

                        audioFilename = destinationURL.lastPathComponent
                    } catch {
                        print("❌ Nie udało się skopiować pliku audio:", error)
                    }
                }
            case .failure(let error):
                print("❌ Błąd importu:", error.localizedDescription)
            }
        }
    }

    private func previewTrainingSuggestion(_ suggestion: PrayerTrainingAudioSuggestion) {
        do {
            trainingPreviewPlayer?.stop()
            trainingPreviewPlayer = try AVAudioPlayer(contentsOf: suggestion.url)
            trainingPreviewPlayer?.play()
        } catch {
            print("❌ Błąd podglądu nagrania z uczenia:", error.localizedDescription)
        }
    }

    private func adoptTrainingSuggestion(_ suggestion: PrayerTrainingAudioSuggestion) {
        do {
            let previousFilename = audioFilename
            audioFilename = try PrayerTrainingAudioArchive.adopt(suggestion)
            audioSource = .file
            if !previousFilename.isEmpty, previousFilename != prayer?.audioFilename {
                AudioStorage.removeFile(named: previousFilename)
            }
        } catch {
            print("❌ Nie udało się użyć nagrania z uczenia:", error.localizedDescription)
        }
    }

    private func trainingSuggestionDescription(_ suggestion: PrayerTrainingAudioSuggestion) -> String {
        let date = suggestion.createdAt.formatted(date: .abbreviated, time: .shortened)
        let duration = Duration.seconds(suggestion.duration).formatted(.time(pattern: .minuteSecond))
        return "\(date) · \(duration)"
    }
}

struct TextToSpeechGeneratorView: View {
    @Binding var text: String
    @Binding var audioFilename: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("🔊 Nagranie zostanie wygenerowane na żywo z tekstu modlitwy podczas odtwarzania.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct AudioPlayerView: View {
    @Binding var text: String
    @Binding var audioSource: AudioSource
    @Binding var audioFilename: String

    @State private var audioPlayer: AVAudioPlayer?
    @State private var speechSynthesizer = AVSpeechSynthesizer()

    var body: some View {
        Button("▶️ Odtwórz audio") {
            play()
        }
    }

    private func play() {
        switch audioSource {
        case .file, .recorded:
            do {
                let url = try AudioStorage.applicationSupportDirectory(create: false)
                    .appendingPathComponent(audioFilename)
                audioPlayer = try AVAudioPlayer(contentsOf: url)
                audioPlayer?.play()
            } catch {
                print("❌ Błąd odtwarzania pliku audio:", error.localizedDescription)
            }

        case .generated:
            let utterance = AVSpeechUtterance(string: text)
            utterance.voice = AVSpeechSynthesisVoice(language: "pl-PL")
            utterance.rate = 0.45
            speechSynthesizer.speak(utterance)
        }
    }
}


struct ImportedTextEntry: Identifiable {
    let id = UUID()
    var name: String
    var text: String
}

enum UniversalTextParser {
    static func parse(data: Data, filename: String) throws -> [ImportedTextEntry] {
        let ext = (filename as NSString).pathExtension.lowercased()
        let title = (filename as NSString).deletingPathExtension
        if ext == "pptx" {
            let archive = try SimpleZIPArchive(data: data)
            let presentation = try PowerPointXMLReader(data: archive.data(for: "ppt/presentation.xml"))
            let relations = try PowerPointXMLReader(data: archive.data(for: "ppt/_rels/presentation.xml.rels"))
            let targets = relations.relationships
            let slideIDs = presentation.slideRelationshipIDs
            guard !slideIDs.isEmpty else { throw ImportTextError.invalidStructure }
            return try slideIDs.enumerated().map { index, relationshipID in
                guard let target = targets[relationshipID] else { throw ImportTextError.invalidStructure }
                let slidePath = PowerPointXMLReader.resolve(target, relativeTo: "ppt/presentation.xml")
                let slide = try PowerPointXMLReader(data: archive.data(for: slidePath))
                var content = slide.text
                let slash = slidePath.lastIndex(of: "/")!
                let directory = String(slidePath[..<slash])
                let filename = String(slidePath[slidePath.index(after: slash)...])
                let relsPath = directory + "/_rels/" + filename + ".rels"
                if archive.entryNames.contains(relsPath) {
                    let slideRelations = try PowerPointXMLReader(data: archive.data(for: relsPath))
                    if let notesTarget = slideRelations.notesTarget {
                        let notesPath = PowerPointXMLReader.resolve(notesTarget, relativeTo: slidePath)
                        let notes = try PowerPointXMLReader(data: archive.data(for: notesPath))
                        let noteText = notes.notesText
                        if !noteText.isEmpty {
                            content += (content.isEmpty ? "" : "\n\n") + "Notatki prezentera:\n" + noteText
                        }
                    }
                }
                return ImportedTextEntry(name: "\(title) – slajd \(index + 1)", text: content)
            }
        }
        if ext == "json" {
            let object = try JSONSerialization.jsonObject(with: data)
            let entries: [Any]
            if let array = object as? [Any] {
                entries = array
            } else if let dictionary = object as? [String: Any] {
                entries = (dictionary["prayers"] as? [Any])
                    ?? (dictionary["texts"] as? [Any])
                    ?? (dictionary["pages"] as? [Any])
                    ?? [dictionary]
            } else {
                throw ImportTextError.invalidStructure
            }
            let parsed = entries.compactMap { item -> ImportedTextEntry? in
                if let string = item as? String {
                    return ImportedTextEntry(name: title, text: string)
                }
                guard let dictionary = item as? [String: Any],
                      let content = (dictionary["text"] ?? dictionary["content"] ?? dictionary["body"]) as? String else {
                    return nil
                }
                let name = (dictionary["name"] ?? dictionary["title"]) as? String ?? title
                return ImportedTextEntry(name: name, text: content)
            }
            guard !parsed.isEmpty else { throw ImportTextError.invalidStructure }
            return parsed
        }
        guard ext == "txt" || ext == "md" || ext == "markdown" else {
            throw ImportTextError.unsupported
        }
        guard let content = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .utf16) else {
            throw ImportTextError.invalidEncoding
        }
        let normalized = content.replacingOccurrences(of: "\r\n", with: "\n")
        if ext == "txt" {
            let explicitPages = normalized.components(separatedBy: "\n\n")
            let pages = explicitPages.flatMap { splitLongPage($0, maximumLength: 1200) }
            let valid = pages.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            guard !valid.isEmpty else { throw ImportTextError.invalidStructure }
            return valid.enumerated().map { index, text in
                ImportedTextEntry(name: valid.count == 1 ? title : "\(title) \(index + 1)", text: text)
            }
        }
        let blocks = normalized.components(separatedBy: "\n---\n")
        let parsed = blocks.enumerated().compactMap { index, block -> ImportedTextEntry? in
            let trimmed = block.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            let lines = trimmed.components(separatedBy: "\n")
            if ext != "txt", let first = lines.first, first.hasPrefix("# ") {
                return ImportedTextEntry(name: String(first.dropFirst(2)), text: lines.dropFirst().joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))
            }
            return ImportedTextEntry(name: blocks.count == 1 ? title : "\(title) \(index + 1)", text: trimmed)
        }
        guard !parsed.isEmpty else { throw ImportTextError.invalidStructure }
        return parsed
    }
    // Preserve explicit page breaks; split oversized pages at word boundaries.
    private static func splitLongPage(_ content: String, maximumLength: Int) -> [String] {
        let words = content.split(whereSeparator: { $0.isWhitespace })
        var pages: [String] = []
        var current = ""
        for word in words {
            let value = String(word)
            if !current.isEmpty && current.count + value.count + 1 > maximumLength {
                pages.append(current)
                current = ""
            }
            if value.count > maximumLength {
                if !current.isEmpty { pages.append(current); current = "" }
                var remainder = value[...]
                while remainder.count > maximumLength {
                    let end = remainder.index(remainder.startIndex, offsetBy: maximumLength)
                    pages.append(String(remainder[..<end]))
                    remainder = remainder[end...]
                }
                current = String(remainder)
            } else {
                current += (current.isEmpty ? "" : " ") + value
            }
        }
        if !current.isEmpty { pages.append(current) }
        return pages
    }

}


private final class PowerPointXMLReader: NSObject, XMLParserDelegate {
    private(set) var slideRelationshipIDs: [String] = []
    private(set) var relationships: [String: String] = [:]
    private(set) var notesTarget: String?
    private var readingText = false
    private var currentText = ""
    private var paragraphs: [String] = []
    private var paragraph = ""
    private var inNotesBody = false
    private var notesPlaceholder: String?
    private var notesParagraph = ""
    private var noteParagraphs: [String] = []

    var text: String { paragraphs.joined(separator: "\n") }
    var notesText: String { noteParagraphs.joined(separator: "\n") }

    init(data: Data) throws {
        super.init()
        let parser = XMLParser(data: data)
        parser.delegate = self
        guard parser.parse() else { throw ImportTextError.invalidStructure }
    }

    func parser(_ parser: XMLParser, didStartElement name: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attrs: [String: String] = [:]) {
        let local = name.split(separator: ":").last.map(String.init) ?? name
        if local == "sldId", let id = attrs["r:id"] ?? attrs["id"] {
            slideRelationshipIDs.append(id)
        }
        if local == "Relationship", let id = attrs["Id"], let target = attrs["Target"] {
            relationships[id] = target
            if attrs["Type"]?.hasSuffix("/notesSlide") == true { notesTarget = target }
        }
        if local == "ph" { notesPlaceholder = attrs["type"] }
        if local == "sp" { inNotesBody = false; notesPlaceholder = nil }
        if local == "t" { readingText = true; currentText = "" }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if readingText { currentText += string }
    }

    func parser(_ parser: XMLParser, didEndElement name: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        let local = name.split(separator: ":").last.map(String.init) ?? name
        if local == "t" {
            paragraph += currentText
            if notesPlaceholder == "body" { notesParagraph += currentText }
            readingText = false
        } else if local == "p" {
            if !paragraph.isEmpty { paragraphs.append(paragraph) }
            paragraph = ""
            if !notesParagraph.isEmpty { noteParagraphs.append(notesParagraph) }
            notesParagraph = ""
        }
    }

    static func resolve(_ target: String, relativeTo source: String) -> String {
        if target.hasPrefix("/") { return String(target.dropFirst()) }
        var components = source.split(separator: "/").dropLast().map(String.init)
        for part in target.split(separator: "/") {
            if part == ".." { if !components.isEmpty { components.removeLast() } }
            else if part != "." { components.append(String(part)) }
        }
        return components.joined(separator: "/")
    }
}

private enum ImportTextError: LocalizedError {
    case unsupported, invalidEncoding, invalidStructure
    var errorDescription: String? {
        switch self {
        case .unsupported: "Nieobsługiwany format pliku."
        case .invalidEncoding: "Nie można odczytać kodowania tekstu."
        case .invalidStructure: "Nie znaleziono tekstów w pliku."
        }
    }
}

private struct UniversalTextImportView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: PrayerStore
    @ObservedObject var targetStore: PriestStore
    @State private var showingPicker = false
    @State private var entries: [ImportedTextEntry] = []
    @State private var sourceName = ""
    @State private var errorMessage: String?
    @State private var savedCount: Int?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button("Wybierz TXT, Markdown lub JSON") { showingPicker = true }
                    if !sourceName.isEmpty { Text(sourceName).foregroundStyle(.secondary) }
                }
                if !entries.isEmpty {
                    Section("Podgląd (\(entries.count))") {
                        ForEach(entries) { entry in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.name).font(.headline)
                                Text(entry.text).lineLimit(4).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Section {
                        Button("Importuj dokument (\(entries.count) stron)") {
                            let documentName = (sourceName as NSString).deletingPathExtension
                            let pages = entries.map { entry in
                                Prayer(
                                    name: entry.name, text: entry.text, symbol: "book",
                                    audioFilename: nil, audioSource: nil, timestampedLines: nil
                                )
                            }
                            for page in pages { store.addOrUpdate(page) }
                            let category: PrayerTargetCategory = AppVariant.isVerseFlow ? .priest : .prayer
                            let document = Priest(
                                id: UUID(),
                                firstName: documentName,
                                lastName: "",
                                title: "",
                                category: category,
                                assignedPrayerGroups: [
                                    AssignedPrayerGroup(prayerIds: pages.map(\.id))
                                ],
                                schedule: SchedulePlan(),
                                lastModified: Date(),
                                notificationTitle: category.notificationTitle(for: documentName),
                                notificationMessage: category.notificationMessage(for: documentName)
                            )
                            targetStore.addOrUpdate(document)
                            savedCount = pages.count
                            entries = []
                        }
                    }
                }
            }
            .navigationTitle("Import tekstów")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Zamknij") { dismiss() } } }
            .fileImporter(isPresented: $showingPicker, allowedContentTypes: [.plainText, .json, UTType(filenameExtension: "md") ?? .plainText, UTType(filenameExtension: "pptx") ?? .data]) { result in
                do {
                    let url = try result.get()
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    entries = try UniversalTextParser.parse(data: Data(contentsOf: url), filename: url.lastPathComponent)
                    sourceName = url.lastPathComponent
                    savedCount = nil
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
            .alert("Błąd importu", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK") { errorMessage = nil }
            } message: { Text(errorMessage ?? "") }
            .alert("Import zakończony", isPresented: Binding(get: { savedCount != nil }, set: { if !$0 { savedCount = nil } })) {
                Button("OK") { savedCount = nil; dismiss() }
            } message: { Text("Utworzono jeden dokument zawierający \(savedCount ?? 0) stron.") }
        }
    }
}
