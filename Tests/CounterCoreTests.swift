import XCTest

final class CounterStateMergeTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_000)

    func testNewerRemoteWins() {
        let local = CounterState(value: 1, updatedAt: t0, origin: .phone)
        let remote = CounterState(value: 5, updatedAt: t0.addingTimeInterval(1), origin: .watch)
        XCTAssertEqual(local.merged(with: remote), remote)
    }

    func testOlderRemoteLoses() {
        let local = CounterState(value: 1, updatedAt: t0.addingTimeInterval(1), origin: .phone)
        let remote = CounterState(value: 5, updatedAt: t0, origin: .watch)
        XCTAssertEqual(local.merged(with: remote), local)
    }

    func testTieIsDeterministicOnBothSides() {
        let phone = CounterState(value: 3, updatedAt: t0, origin: .phone)
        let watch = CounterState(value: 7, updatedAt: t0, origin: .watch)
        // Оба устройства должны прийти к одному результату.
        XCTAssertEqual(phone.merged(with: watch), phone)
        XCTAssertEqual(watch.merged(with: phone), phone)
    }

    func testDictionaryRoundTrip() {
        let state = CounterState(value: -42, updatedAt: t0.addingTimeInterval(0.5), origin: .watch)
        XCTAssertEqual(CounterState(dictionary: state.dictionary), state)
    }

    func testRejectsUnknownSchemaAndGarbage() {
        var dict = CounterState.initial.dictionary
        dict["schema"] = 999
        XCTAssertNil(CounterState(dictionary: dict))
        XCTAssertNil(CounterState(dictionary: ["value": "x"]))
        XCTAssertNil(CounterState(dictionary: [:]))
    }
}

final class CounterStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "CounterStoreTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testIncrementResetAndPersistence() {
        let store = CounterStore(origin: .phone, defaults: defaults)
        store.increment(by: 1)
        store.increment(by: 10)
        store.increment(by: -3)
        XCTAssertEqual(store.state.value, 8)
        XCTAssertEqual(store.history.count, 3)

        // Новый экземпляр читает те же данные (имитация перезапуска приложения).
        let reloaded = CounterStore(origin: .phone, defaults: defaults)
        XCTAssertEqual(reloaded.state.value, 8)
        XCTAssertEqual(reloaded.history.first?.action, "-3")

        reloaded.reset()
        XCTAssertEqual(CounterStore(origin: .phone, defaults: defaults).state.value, 0)
    }

    func testLocalChangeCallbackFires() {
        let store = CounterStore(origin: .watch, defaults: defaults)
        var sent: [CounterState] = []
        store.onLocalChange = { sent.append($0) }
        store.increment()
        XCTAssertEqual(sent.map(\.value), [1])
        XCTAssertEqual(sent.first?.origin, .watch)
    }

    func testRemoteChangeDoesNotEcho() {
        let store = CounterStore(origin: .phone, defaults: defaults)
        var sent = 0
        store.onLocalChange = { _ in sent += 1 }
        let remote = CounterState(value: 99, updatedAt: Date().addingTimeInterval(10), origin: .watch)
        XCTAssertTrue(store.applyRemote(remote))
        XCTAssertFalse(store.applyRemote(remote), "Повторное применение того же состояния игнорируется")
        XCTAssertEqual(store.state.value, 99)
        XCTAssertEqual(sent, 0, "Входящее изменение не должно отправляться обратно")
    }

    func testTimestampsNeverGoBackwards() {
        // Часы устройства «отстают» от последнего полученного состояния.
        let frozen = Date(timeIntervalSince1970: 500)
        let store = CounterStore(origin: .phone, defaults: defaults, now: { frozen })
        store.applyRemote(CounterState(value: 10, updatedAt: Date(timeIntervalSince1970: 1_000), origin: .watch))
        store.increment()
        XCTAssertEqual(store.state.value, 11)
        XCTAssertGreaterThan(store.state.updatedAt, Date(timeIntervalSince1970: 1_000))
    }

    func testHistoryIsCapped() {
        let store = CounterStore(origin: .phone, defaults: defaults)
        for _ in 0..<(CounterStore.historyLimit + 5) { store.increment() }
        XCTAssertEqual(store.history.count, CounterStore.historyLimit)
    }

    func testOverflowIsRejected() {
        let store = CounterStore(origin: .phone, defaults: defaults)
        store.applyRemote(CounterState(value: Int.max, updatedAt: Date().addingTimeInterval(5), origin: .watch))
        store.increment()
        XCTAssertEqual(store.state.value, Int.max)
    }
}
