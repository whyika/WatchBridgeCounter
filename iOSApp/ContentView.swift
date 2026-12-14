import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: CounterStore
    @EnvironmentObject private var connectivity: ConnectivityManager
    @State private var confirmReset = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    counterCard
                    buttons
                    SyncStatusView()
                    historyCard
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Счётчик")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        LogsView()
                    } label: {
                        Label("Логи", systemImage: "doc.text.magnifyingglass")
                    }
                    .accessibilityIdentifier("logsButton")
                }
            }
            .confirmationDialog("Сбросить счётчик на 0?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Сбросить", role: .destructive) { store.reset() }
            }
        }
    }

    private var counterCard: some View {
        VStack(spacing: 6) {
            Text("\(store.state.value)")
                .font(.system(size: 96, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.snappy, value: store.state.value)
                .accessibilityIdentifier("counterValue")
            if store.state.updatedAt.timeIntervalSince1970 > 0 {
                Text("Изменено: \(store.state.updatedAt.formatted(date: .omitted, time: .standard)) · \(store.state.origin.title)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Text("Ещё не изменялся")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .background(.background, in: RoundedRectangle(cornerRadius: 20))
    }

    private var buttons: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                counterButton("−1", systemImage: "minus", tint: .orange) { store.increment(by: -1) }
                counterButton("+1", systemImage: "plus", tint: .accentColor) { store.increment(by: 1) }
            }
            HStack(spacing: 12) {
                counterButton("+10", systemImage: "goforward.10", tint: .indigo) { store.increment(by: 10) }
                counterButton("Сброс", systemImage: "arrow.counterclockwise", tint: .red) { confirmReset = true }
            }
        }
        .sensoryFeedback(.increase, trigger: store.state.value)
    }

    private func counterButton(_ title: String, systemImage: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .tint(tint)
        .accessibilityIdentifier("button\(title)")
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("История (хранится локально)")
                .font(.headline)
            if store.history.isEmpty {
                Text("Пока пусто").foregroundStyle(.secondary)
            }
            ForEach(store.history) { entry in
                HStack {
                    Image(systemName: entry.origin == .phone ? "iphone" : "applewatch")
                        .foregroundStyle(.secondary)
                    Text(entry.action)
                    Spacer()
                    Text("= \(entry.value)").monospacedDigit()
                    Text(entry.date.formatted(date: .omitted, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.background, in: RoundedRectangle(cornerRadius: 20))
    }
}

struct SyncStatusView: View {
    @EnvironmentObject private var connectivity: ConnectivityManager

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Синхронизация с часами").font(.headline)
                Spacer()
                Button {
                    connectivity.syncNow()
                } label: {
                    Label("Сейчас", systemImage: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("syncNowButton")
            }
            statusRow("WatchConnectivity", connectivity.isSupported ? connectivity.activation : "не поддерживается", ok: connectivity.activation == "активирована")
            statusRow("Часы сопряжены", connectivity.isPaired ? "да" : "нет", ok: connectivity.isPaired)
            statusRow("Приложение на часах", connectivity.isCounterpartInstalled ? "установлено" : "не найдено", ok: connectivity.isCounterpartInstalled)
            statusRow("Часы доступны сейчас", connectivity.isReachable ? "да" : "нет (доставим позже)", ok: connectivity.isReachable)
            if let lastSync = connectivity.lastSync {
                statusRow("Последняя синхронизация", lastSync.formatted(date: .omitted, time: .standard), ok: true)
            }
            if let error = connectivity.lastError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
        .padding()
        .background(.background, in: RoundedRectangle(cornerRadius: 20))
    }

    private func statusRow(_ title: String, _ value: String, ok: Bool) -> some View {
        HStack {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(ok ? Color.green : Color.secondary)
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary)
        }
        .font(.subheadline)
    }
}
