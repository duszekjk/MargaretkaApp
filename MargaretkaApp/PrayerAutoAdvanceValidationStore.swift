import Foundation

struct PrayerAutoAdvanceValidationSample: Codable, Sendable {
    let features: [Float]
    let longAudioFeatures: [Float]
    let label: Int64
    let relativeTimeToAdvance: TimeInterval?
}

struct PrayerAutoAdvanceValidationRecord: Codable, Sendable, Identifiable {
    let id: UUID
    let pageID: String
    let createdAt: Date
    let samples: [PrayerAutoAdvanceValidationSample]
}

struct PrayerAutoAdvanceValidationMetrics: Sendable {
    let sampleCount: Int
    let positiveCount: Int
    let negativeCount: Int
    let positiveAverage: Double?
    let negativeAverage: Double?
    let margin: Double?
    let loss: Double?
}

struct PrayerAutoAdvanceValidationStore: Codable, Sendable {
    static let selectionInterval = 4
    static let maximumRecordsPerPrayer = 50

    var qualifyingEventCount = 0
    var records: [PrayerAutoAdvanceValidationRecord] = []

    var sampleCount: Int {
        records.reduce(0) { $0 + $1.samples.count }
    }

    func recordCount(for pageID: String) -> Int {
        records.filter { $0.pageID == pageID }.count
    }

    mutating func shouldHoldOut(pageID: String) -> Bool {
        qualifyingEventCount += 1
        // Keep a page in the same partition on subsequent observations.
        if recordCount(for: pageID) > 0 { return true }
        // Deterministic page-based partition avoids moving the same page
        // between training and validation on different visits.
        let hash = pageID.utf8.reduce(UInt64(14695981039346656037)) { value, byte in
            (value ^ UInt64(byte)) &* UInt64(1099511628211)
        }
        return hash % UInt64(Self.selectionInterval) == 0
    }

    mutating func append(pageID: String, batch: PrayerAutoAdvanceLabeledBatch, at date: Date) {
        // A capped validation page stays held out; never route it into training.
        guard recordCount(for: pageID) < Self.maximumRecordsPerPrayer else { return }
        records.append(
            PrayerAutoAdvanceValidationRecord(
                id: UUID(),
                pageID: pageID,
                createdAt: date,
                samples: batch.samples.map {
                    PrayerAutoAdvanceValidationSample(
                        features: $0.features,
                        longAudioFeatures: $0.longAudioFeatures,
                        label: $0.label,
                        relativeTimeToAdvance: $0.relativeTimeToAdvance
                    )
                }
            )
        )
    }

    mutating func removeAll() {
        qualifyingEventCount = 0
        records.removeAll()
    }
}
