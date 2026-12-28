import Foundation
import CoreGraphics

struct CapturedAreaRecord: Codable, Equatable, Sendable {
    let x: Double
    let y: Double
    let width: Double
    let height: Double
    let displayID: UInt32
    let recordedAt: Date

    var rect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    init(rect: CGRect, displayID: UInt32, recordedAt: Date = Date()) {
        self.x = rect.origin.x
        self.y = rect.origin.y
        self.width = rect.size.width
        self.height = rect.size.height
        self.displayID = displayID
        self.recordedAt = recordedAt
    }
}

final class LastAreaStore {
    private let defaults: UserDefaults
    private let storageKey: String

    init(defaults: UserDefaults = .standard, storageKey: String = "snapdesk.lastCapturedArea") {
        self.defaults = defaults
        self.storageKey = storageKey
    }

    func save(_ record: CapturedAreaRecord) {
        guard record.rect.width >= 2, record.rect.height >= 2 else {
            return
        }
        if let encoded = try? JSONEncoder().encode(record) {
            defaults.set(encoded, forKey: storageKey)
        }
    }

    func load() -> CapturedAreaRecord? {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(CapturedAreaRecord.self, from: data),
              decoded.rect.width >= 2,
              decoded.rect.height >= 2 else {
            return nil
        }
        return decoded
    }

    func clear() {
        defaults.removeObject(forKey: storageKey)
    }
}
