//
//  Prayer.swift
//  MargaretkaApp
//
//  Created by Jacek Kałużny on 11/07/2025.
//

import SwiftUI

enum BrewiarzPrayerKey: String, Codable, CaseIterable, Identifiable {
    case msza
    case wezwanie
    case godzinaCzytan
    case jutrznia
    case modlitwaPrzedpoludniowa
    case modlitwaPoludniowa
    case modlitwaPopoludniowa
    case nieszpory
    case kompleta

    nonisolated var id: String { rawValue }

    nonisolated var displayName: String {
        switch self {
        case .msza:
            return "Msza"
        case .wezwanie:
            return "Wezwanie"
        case .godzinaCzytan:
            return "Godzina Czytań"
        case .jutrznia:
            return "Jutrznia"
        case .modlitwaPrzedpoludniowa:
            return "Modlitwa przedpołudniowa"
        case .modlitwaPoludniowa:
            return "Modlitwa południowa"
        case .modlitwaPopoludniowa:
            return "Modlitwa popołudniowa"
        case .nieszpory:
            return "Nieszpory"
        case .kompleta:
            return "Kompleta"
        }
    }
}

enum PrayerContent: Hashable, Codable {
    case text
    case brewiarz(BrewiarzPrayerKey)
    case saintBiography

    enum CodingKeys: String, CodingKey {
        case type
        case key
    }

    enum ContentType: String, Codable {
        case text
        case brewiarz
        case saintBiography
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decodeIfPresent(ContentType.self, forKey: .type) ?? .text
        switch type {
        case .text:
            self = .text
        case .brewiarz:
            let key = try container.decode(BrewiarzPrayerKey.self, forKey: .key)
            self = .brewiarz(key)
        case .saintBiography:
            self = .saintBiography
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .text:
            try container.encode(ContentType.text, forKey: .type)
        case .brewiarz(let key):
            try container.encode(ContentType.brewiarz, forKey: .type)
            try container.encode(key, forKey: .key)
        case .saintBiography:
            try container.encode(ContentType.saintBiography, forKey: .type)
        }
    }
}

struct Prayer: Identifiable, Hashable, Codable {
    let id: UUID
    var name: String
    var text: String
    var symbol: String 
    var audioFilename: String? 
    var audioSource: AudioSource?
    var timestampedLines: [TimestampedLine]? 
    var content: PrayerContent = .text

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case text
        case symbol
        case audioFilename
        case audioSource
        case timestampedLines
        case content
    }

    init(id: UUID = UUID(), name: String, text: String, symbol: String, audioFilename: String?, audioSource: AudioSource?, timestampedLines: [TimestampedLine]?, content: PrayerContent = .text) {
        self.id = id
        self.name = name
        self.text = text
        self.symbol = symbol
        self.audioFilename = audioFilename
        self.audioSource = audioSource
        self.timestampedLines = timestampedLines
        self.content = content
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        text = try container.decode(String.self, forKey: .text)
        symbol = try container.decode(String.self, forKey: .symbol)
        audioFilename = try container.decodeIfPresent(String.self, forKey: .audioFilename)
        audioSource = try container.decodeIfPresent(AudioSource.self, forKey: .audioSource)
        timestampedLines = try container.decodeIfPresent([TimestampedLine].self, forKey: .timestampedLines)
        content = try container.decodeIfPresent(PrayerContent.self, forKey: .content) ?? .text
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(text, forKey: .text)
        try container.encode(symbol, forKey: .symbol)
        try container.encodeIfPresent(audioFilename, forKey: .audioFilename)
        try container.encodeIfPresent(audioSource, forKey: .audioSource)
        try container.encodeIfPresent(timestampedLines, forKey: .timestampedLines)
        try container.encode(content, forKey: .content)
    }
}

enum AssignedPrayerItem: Identifiable, Hashable, Codable {
    case prayer(UUID)
    case subgroup(Int)

    var id: UUID {
        switch self {
        case .prayer(let uuid):
            return uuid
        case .subgroup(let index):
            // Generate a fake UUID for UI identification (you may adjust format)
            return UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", index))!
        }
    }

    enum CodingKeys: String, CodingKey {
        case type, value
    }

    enum ItemType: String, Codable {
        case prayer
        case subgroup
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(ItemType.self, forKey: .type)
        switch type {
        case .prayer:
            let id = try container.decode(UUID.self, forKey: .value)
            self = .prayer(id)
        case .subgroup:
            let index = try container.decode(Int.self, forKey: .value)
            self = .subgroup(index)
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .prayer(let id):
            try container.encode(ItemType.prayer, forKey: .type)
            try container.encode(id, forKey: .value)
        case .subgroup(let index):
            try container.encode(ItemType.subgroup, forKey: .type)
            try container.encode(index, forKey: .value)
        }
    }
}

struct AssignedPrayerGroup: Identifiable, Hashable, Codable {
    let id: UUID
    var items: [AssignedPrayerItem]
    var repeatCount: Int
    var name: String = ""
    var subgroups: [AssignedPrayerGroup] = []

    init(id: UUID = UUID(), prayerIds: [UUID], repeatCount: Int = 1, name: String = "") {
        self.id = id
        self.items = prayerIds.map { .prayer($0) }
        self.repeatCount = repeatCount
        self.name = name
    }

    // Optional custom init if initializing directly with items
    init(id: UUID = UUID(), items: [AssignedPrayerItem] = [], repeatCount: Int = 1, subgroups: [AssignedPrayerGroup] = [], name: String = "") {
        self.id = id
        self.items = items
        self.repeatCount = repeatCount
        self.name = name
        self.subgroups = subgroups
    }
    enum CodingKeys: String, CodingKey { case id, items, repeatCount, subgroups, name }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        items = try c.decode([AssignedPrayerItem].self, forKey: .items)
        repeatCount = try c.decode(Int.self, forKey: .repeatCount)
        subgroups = try c.decodeIfPresent([AssignedPrayerGroup].self, forKey: .subgroups) ?? []
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
    }

}


enum AudioSource: String, Codable, CaseIterable {
    case file, recorded, generated
}

struct TimestampedLine: Identifiable, Hashable, Codable {
    let id: UUID
    var timestamp: TimeInterval
    var text: String

    init(id: UUID = UUID(), timestamp: TimeInterval, text: String) {
        self.id = id
        self.timestamp = timestamp
        self.text = text
    }
}
