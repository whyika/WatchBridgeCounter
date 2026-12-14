import SwiftUI
import WatchKit

@main
struct CounterWatchApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store: CounterStore
    @StateObject private var connectivity: ConnectivityManager

    init() {
        AppLog.installExceptionHandler()
        let info = Bundle.main.infoDictionary ?? [:]
        AppLog.info("Запуск приложения на часах \(Bundle.main.bundleIdentifier ?? "?") v\(info["CFBundleShortVersionString"] ?? "?"), watchOS \(WKInterfaceDevice.current().systemVersion)")
        let store = CounterStore(origin: .watch)
        _store = StateObject(wrappedValue: store)
        _connectivity = StateObject(wrappedValue: ConnectivityManager(store: store))
    }

    var body: some Scene {
        WindowGroup {
            WatchContentView()
                .environmentObject(store)
                .environmentObject(connectivity)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { connectivity.syncNow() }
        }
    }
}
