import SwiftUI
import UIKit

@main
struct CounterPhoneApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store: CounterStore
    @StateObject private var connectivity: ConnectivityManager
    private let diagnostics = DiagnosticsCollector()

    init() {
        AppLog.installExceptionHandler()
        let info = Bundle.main.infoDictionary ?? [:]
        AppLog.info("Запуск iPhone-приложения \(Bundle.main.bundleIdentifier ?? "?") v\(info["CFBundleShortVersionString"] ?? "?") (\(info["CFBundleVersion"] ?? "?")), iOS \(UIDevice.current.systemVersion)")
        let store = CounterStore(origin: .phone)
        _store = StateObject(wrappedValue: store)
        _connectivity = StateObject(wrappedValue: ConnectivityManager(store: store))
        diagnostics.start()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(connectivity)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                AppLog.debug("Приложение активно — синхронизация")
                connectivity.syncNow()
            }
        }
    }
}
