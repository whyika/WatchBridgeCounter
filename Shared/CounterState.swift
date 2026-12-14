import Foundation

/// Состояние счётчика, которое хранится локально и передаётся между iPhone и Apple Watch.
///
/// Конфликты решаются по правилу «последняя запись побеждает» (last-writer-wins):
/// побеждает состояние с более поздним `updatedAt`. При полном совпадении времени
/// побеждает iPhone, чтобы оба устройства пришли к одному и тому же значению.
struct CounterState: Codable, Equatable {
    enum Origin: String, Codable {
        case phone
        case watch

        var title: String {
            switch self {
            case .phone: return "iPhone"
            case .watch: return "Apple Watch"
            }
        }
    }

    /// Версия формата полезной нагрузки WatchConnectivity.
    static let schemaVersion = 1

    var value: Int
    var updatedAt: Date
    var origin: Origin

    static let initial = CounterState(value: 0, updatedAt: Date(timeIntervalSince1970: 0), origin: .phone)

    /// Возвращает состояние, которое должно остаться после слияния с `other`.
    func merged(with other: CounterState) -> CounterState {
        if other.updatedAt > updatedAt { return other }
        if other.updatedAt < updatedAt { return self }
        // Одинаковое время: детерминированный выбор, чтобы устройства не «спорили».
        if other.origin == origin { return other.value > value ? other : self }
        return other.origin == .phone ? other : self
    }

    // MARK: - Property list для WatchConnectivity

    /// WatchConnectivity принимает только property-list типы, поэтому без Codable/Data.
    var dictionary: [String: Any] {
        [
            "schema": CounterState.schemaVersion,
            "value": value,
            "updatedAt": updatedAt.timeIntervalSince1970,
            "origin": origin.rawValue,
        ]
    }

    init(value: Int, updatedAt: Date, origin: Origin) {
        self.value = value
        self.updatedAt = updatedAt
        self.origin = origin
    }

    init?(dictionary: [String: Any]) {
        guard
            let schema = dictionary["schema"] as? Int, schema == CounterState.schemaVersion,
            let value = dictionary["value"] as? Int,
            let timestamp = dictionary["updatedAt"] as? Double,
            let originRaw = dictionary["origin"] as? String,
            let origin = Origin(rawValue: originRaw)
        else { return nil }
        self.init(value: value, updatedAt: Date(timeIntervalSince1970: timestamp), origin: origin)
    }
}

/// Запись в истории изменений (хранится локально, последние `CounterStore.historyLimit`).
struct HistoryEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var action: String
    var value: Int
    var origin: CounterState.Origin
}
