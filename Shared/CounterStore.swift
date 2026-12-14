import Foundation
import Combine

/// Локальное хранилище счётчика (UserDefaults, JSON). Работает на главном потоке.
final class CounterStore: ObservableObject {
    static let historyLimit = 30

    private enum Keys {
        static let state = "counter.state.v1"
        static let history = "counter.history.v1"
    }

    @Published private(set) var state: CounterState
    @Published private(set) var history: [HistoryEntry]

    let localOrigin: CounterState.Origin
    private let defaults: UserDefaults
    private let now: () -> Date

    /// Вызывается после каждого ЛОКАЛЬНОГО изменения — сюда подключается синхронизация.
    var onLocalChange: ((CounterState) -> Void)?

    init(origin: CounterState.Origin, defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init) {
        self.localOrigin = origin
        self.defaults = defaults
        self.now = now
        self.state = CounterStore.load(CounterState.self, key: Keys.state, from: defaults) ?? .initial
        self.history = CounterStore.load([HistoryEntry].self, key: Keys.history, from: defaults) ?? []
        AppLog.info("Хранилище загружено: value=\(state.value), записей истории=\(history.count)")
    }

    // MARK: - Действия пользователя

    func increment(by delta: Int = 1) {
        let (result, overflow) = state.value.addingReportingOverflow(delta)
        guard !overflow else {
            AppLog.warning("Переполнение счётчика, изменение \(delta) отклонено")
            return
        }
        applyLocal(value: result, action: delta >= 0 ? "+\(delta)" : "\(delta)")
    }

    func reset() {
        applyLocal(value: 0, action: "Сброс")
    }

    // MARK: - Входящие изменения с другого устройства

    /// Возвращает `true`, если удалённое состояние новее и было применено.
    @discardableResult
    func applyRemote(_ remote: CounterState) -> Bool {
        let merged = state.merged(with: remote)
        guard merged != state else {
            AppLog.debug("Удалённое состояние не новее локального (\(remote.value) от \(remote.origin.rawValue)), пропущено")
            return false
        }
        commit(merged, action: "Синхр. с \(remote.origin.title)")
        AppLog.info("Применено состояние с \(remote.origin.title): value=\(merged.value)")
        return true
    }

    // MARK: - Private

    private func applyLocal(value: Int, action: String) {
        // Время не должно идти назад, иначе более новое изменение «проиграет» слиянию.
        var timestamp = now()
        if timestamp <= state.updatedAt { timestamp = state.updatedAt.addingTimeInterval(0.001) }
        let newState = CounterState(value: value, updatedAt: timestamp, origin: localOrigin)
        commit(newState, action: action)
        AppLog.info("Локальное изменение \(action): value=\(value)")
        onLocalChange?(newState)
    }

    private func commit(_ newState: CounterState, action: String) {
        state = newState
        history.insert(HistoryEntry(date: newState.updatedAt, action: action, value: newState.value, origin: newState.origin), at: 0)
        if history.count > CounterStore.historyLimit {
            history.removeLast(history.count - CounterStore.historyLimit)
        }
        save(state, key: Keys.state)
        save(history, key: Keys.history)
    }

    private func save<T: Encodable>(_ value: T, key: String) {
        do {
            defaults.set(try JSONEncoder().encode(value), forKey: key)
        } catch {
            AppLog.error(error, context: "Не удалось сохранить \(key)")
        }
    }

    private static func load<T: Decodable>(_ type: T.Type, key: String, from defaults: UserDefaults) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            AppLog.error(error, context: "Повреждённые данные \(key), используются значения по умолчанию")
            return nil
        }
    }
}
