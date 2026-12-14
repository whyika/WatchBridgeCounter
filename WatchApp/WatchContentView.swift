import SwiftUI

struct WatchContentView: View {
    @EnvironmentObject private var store: CounterStore
    @EnvironmentObject private var connectivity: ConnectivityManager
    @State private var confirmReset = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 8) {
                    Text("\(store.state.value)")
                        .font(.system(size: 52, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: store.state.value)

                    HStack(spacing: 8) {
                        Button {
                            store.increment(by: -1)
                        } label: {
                            Image(systemName: "minus").font(.title2.bold()).frame(maxWidth: .infinity)
                        }
                        .tint(.orange)

                        Button {
                            store.increment(by: 1)
                        } label: {
                            Image(systemName: "plus").font(.title2.bold()).frame(maxWidth: .infinity)
                        }
                        .tint(.green)
                    }
                    .buttonStyle(.borderedProminent)

                    Button(role: .destructive) {
                        confirmReset = true
                    } label: {
                        Label("Сброс", systemImage: "arrow.counterclockwise")
                    }

                    statusLine

                    NavigationLink {
                        WatchLogsView()
                    } label: {
                        Label("Логи", systemImage: "doc.text")
                    }
                }
            }
            .navigationTitle("Счётчик")
            .confirmationDialog("Сбросить на 0?", isPresented: $confirmReset) {
                Button("Сбросить", role: .destructive) { store.reset() }
            }
            .sensoryFeedback(.increase, trigger: store.state.value)
        }
    }

    private var statusLine: some View {
        VStack(spacing: 2) {
            Label(connectivity.isReachable ? "iPhone рядом" : "iPhone недоступен",
                  systemImage: connectivity.isReachable ? "iphone.radiowaves.left.and.right" : "iphone.slash")
                .foregroundStyle(connectivity.isReachable ? Color.green : Color.secondary)
            if let lastSync = connectivity.lastSync {
                Text("Синхр.: \(lastSync.formatted(date: .omitted, time: .shortened))")
                    .foregroundStyle(.secondary)
            }
            if let error = connectivity.lastError {
                Text(error).foregroundStyle(.red).lineLimit(3)
            }
        }
        .font(.footnote)
    }
}

struct WatchLogsView: View {
    @EnvironmentObject private var connectivity: ConnectivityManager
    @State private var text = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    connectivity.sendLogToPhone()
                } label: {
                    Label("Отправить на iPhone", systemImage: "arrow.up.forward.app")
                }
                Button {
                    connectivity.syncNow()
                } label: {
                    Label("Синхронизировать", systemImage: "arrow.triangle.2.circlepath")
                }
                Text("Сессия: \(connectivity.activation)\nApp на iPhone: \(connectivity.isCounterpartInstalled ? "да" : "нет")")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text(text.isEmpty ? "Лог пуст" : String(text.suffix(4000)))
                    .font(.system(size: 10, design: .monospaced))
            }
        }
        .navigationTitle("Логи")
        .onAppear { text = AppLog.readAll() }
    }
}
