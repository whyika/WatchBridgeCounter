import Foundation
import Combine
import WatchConnectivity

/// Синхронизация счётчика между iPhone и Apple Watch через WatchConnectivity.
///
/// Используются два канала:
/// * `updateApplicationContext` — всегда; система доставит ПОСЛЕДНЕЕ состояние, даже если
///   второе устройство сейчас недоступно (при следующем запуске/пробуждении);
/// * `sendMessage` — дополнительно, когда собеседник «reachable», для мгновенного обновления.
///
/// Никаких App Groups, iCloud или push-уведомлений: всё работает с бесплатным Apple ID.
final class ConnectivityManager: NSObject, ObservableObject {
    private enum MessageKey {
        static let type = "type"
        static let state = "state"
        static let typeState = "state"
        static let typeRequest = "request"
        static let fileKind = "kind"
        static let watchLog = "watch-log"
    }

    @Published private(set) var isSupported = WCSession.isSupported()
    @Published private(set) var activation: String = "не активирована"
    @Published private(set) var isReachable = false
    /// iPhone: часы сопряжены. Watch: всегда true.
    @Published private(set) var isPaired = false
    /// iPhone: установлено ли приложение на часах. Watch: установлено ли приложение на iPhone.
    @Published private(set) var isCounterpartInstalled = false
    @Published private(set) var lastSync: Date?
    @Published private(set) var lastError: String?
    @Published private(set) var lastWatchLogReceived: Date?

    private let store: CounterStore
    private var pendingState: CounterState?

    private var session: WCSession? {
        WCSession.isSupported() ? WCSession.default : nil
    }

    init(store: CounterStore) {
        self.store = store
        super.init()
        store.onLocalChange = { [weak self] state in
            self?.send(state)
        }
        activate()
    }

    // MARK: - Public API

    func activate() {
        guard let session else {
            AppLog.warning("WatchConnectivity не поддерживается на этом устройстве")
            return
        }
        session.delegate = self
        session.activate()
        AppLog.info("WCSession.activate() вызван")
    }

    /// Ручная синхронизация: запрашиваем состояние собеседника и отправляем своё.
    func syncNow() {
        guard let session, session.activationState == .activated else {
            AppLog.warning("Синхронизация отложена: сессия не активирована")
            return
        }
        // То, что уже доставлено системой, но могло быть пропущено.
        mergeContext(session.receivedApplicationContext, source: "receivedApplicationContext")

        if session.isReachable {
            session.sendMessage([MessageKey.type: MessageKey.typeRequest], replyHandler: { [weak self] reply in
                self?.handleReply(reply)
            }, errorHandler: { [weak self] error in
                self?.report(error, context: "Запрос состояния")
            })
        }
        send(store.state)
    }

    #if os(watchOS)
    /// Пересылка лога часов на iPhone (через transferFile, работает в фоне).
    func sendLogToPhone() {
        guard let session, session.activationState == .activated else {
            setError("Сессия не активирована")
            return
        }
        guard let url = AppLog.exportSnapshot(named: "watch.log") else {
            setError("Не удалось подготовить файл лога")
            return
        }
        _ = session.transferFile(url, metadata: [MessageKey.fileKind: MessageKey.watchLog])
        AppLog.info("Лог часов поставлен в очередь на передачу (\(session.outstandingFileTransfers.count) в очереди)")
    }
    #endif

    // MARK: - Sending

    private func send(_ state: CounterState) {
        guard let session, session.activationState == .activated else {
            pendingState = state
            AppLog.info("Сессия не активна, состояние отложено до активации")
            return
        }
        #if os(iOS)
        guard session.isPaired else {
            AppLog.debug("Часы не сопряжены — отправка пропущена")
            return
        }
        guard session.isWatchAppInstalled else {
            AppLog.debug("Приложение на часах не установлено — отправка пропущена")
            return
        }
        #endif

        do {
            try session.updateApplicationContext(state.dictionary)
            AppLog.debug("applicationContext обновлён: value=\(state.value)")
        } catch {
            report(error, context: "updateApplicationContext")
        }

        if session.isReachable {
            let message: [String: Any] = [MessageKey.type: MessageKey.typeState, MessageKey.state: state.dictionary]
            session.sendMessage(message, replyHandler: { [weak self] reply in
                self?.handleReply(reply)
            }, errorHandler: { [weak self] error in
                // Не критично: applicationContext всё равно доставит состояние.
                self?.report(error, context: "sendMessage")
            })
        }
    }

    // MARK: - Receiving

    private func handleReply(_ reply: [String: Any]) {
        guard let dict = reply[MessageKey.state] as? [String: Any], let remote = CounterState(dictionary: dict) else {
            AppLog.warning("Некорректный ответ: \(reply.keys.sorted())")
            return
        }
        DispatchQueue.main.async {
            self.store.applyRemote(remote)
            self.markSynced()
        }
    }

    private func mergeContext(_ context: [String: Any], source: String) {
        guard !context.isEmpty else { return }
        guard let remote = CounterState(dictionary: context) else {
            AppLog.warning("Некорректный \(source): \(context.keys.sorted())")
            return
        }
        DispatchQueue.main.async {
            self.store.applyRemote(remote)
            self.markSynced()
        }
    }

    private func markSynced() {
        lastSync = Date()
        lastError = nil
    }

    // MARK: - Status / errors

    private func refreshStatus(_ session: WCSession) {
        let activation: String
        switch session.activationState {
        case .activated: activation = "активирована"
        case .inactive: activation = "неактивна"
        case .notActivated: activation = "не активирована"
        @unknown default: activation = "неизвестно"
        }
        let reachable = session.isReachable
        #if os(iOS)
        let paired = session.isPaired
        let installed = session.isWatchAppInstalled
        #else
        let paired = true
        let installed = session.isCompanionAppInstalled
        #endif
        DispatchQueue.main.async {
            self.activation = activation
            self.isReachable = reachable
            self.isPaired = paired
            self.isCounterpartInstalled = installed
        }
    }

    private func report(_ error: Error, context: String) {
        AppLog.error(error, context: context)
        setError("\(context): \(error.localizedDescription)")
    }

    private func setError(_ text: String) {
        DispatchQueue.main.async { self.lastError = text }
    }
}

// MARK: - WCSessionDelegate (вызывается на фоновой очереди)

extension ConnectivityManager: WCSessionDelegate {
    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        if let error {
            report(error, context: "Активация WCSession")
        }
        AppLog.info("WCSession activationState=\(activationState.rawValue) reachable=\(session.isReachable)")
        refreshStatus(session)
        guard activationState == .activated else { return }

        mergeContext(session.receivedApplicationContext, source: "receivedApplicationContext")
        DispatchQueue.main.async {
            let toSend = self.pendingState ?? self.store.state
            self.pendingState = nil
            self.send(toSend)
        }
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        AppLog.info("Доступность собеседника: \(session.isReachable)")
        refreshStatus(session)
        if session.isReachable {
            DispatchQueue.main.async { self.syncNow() }
        }
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        AppLog.debug("Получен applicationContext")
        mergeContext(applicationContext, source: "applicationContext")
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        handleIncoming(message, replyHandler: nil)
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        handleIncoming(message, replyHandler: replyHandler)
    }

    private func handleIncoming(_ message: [String: Any], replyHandler: (([String: Any]) -> Void)?) {
        let type = message[MessageKey.type] as? String
        DispatchQueue.main.async {
            switch type {
            case MessageKey.typeState:
                if let dict = message[MessageKey.state] as? [String: Any], let remote = CounterState(dictionary: dict) {
                    self.store.applyRemote(remote)
                    self.markSynced()
                } else {
                    AppLog.warning("Сообщение state без корректных данных")
                }
            case MessageKey.typeRequest:
                AppLog.debug("Получен запрос состояния")
            default:
                AppLog.warning("Неизвестное сообщение: \(message.keys.sorted())")
            }
            // Всегда отвечаем актуальным состоянием — собеседник сольёт его у себя.
            replyHandler?([MessageKey.state: self.store.state.dictionary])
        }
    }

    func session(_ session: WCSession, didFinish fileTransfer: WCSessionFileTransfer, error: Error?) {
        if let error {
            report(error, context: "Передача файла")
        } else {
            AppLog.info("Файл передан: \(fileTransfer.file.fileURL.lastPathComponent)")
        }
    }

    func session(_ session: WCSession, didReceive file: WCSessionFile) {
        // Файл нужно скопировать до выхода из метода — потом система его удалит.
        guard (file.metadata?[MessageKey.fileKind] as? String) == MessageKey.watchLog else {
            AppLog.warning("Получен неизвестный файл \(file.fileURL.lastPathComponent)")
            return
        }
        let destination = AppLog.documentsURL.appendingPathComponent("watch.log")
        do {
            let fm = FileManager.default
            if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
            try fm.copyItem(at: file.fileURL, to: destination)
            AppLog.info("Получен лог часов → Documents/watch.log")
            DispatchQueue.main.async { self.lastWatchLogReceived = Date() }
        } catch {
            report(error, context: "Сохранение лога часов")
        }
    }

    #if os(iOS)
    func sessionDidBecomeInactive(_ session: WCSession) {
        AppLog.info("WCSession стала неактивной (смена часов?)")
        refreshStatus(session)
    }

    func sessionDidDeactivate(_ session: WCSession) {
        AppLog.info("WCSession деактивирована — повторная активация")
        session.activate()
    }

    func sessionWatchStateDidChange(_ session: WCSession) {
        AppLog.info("Состояние часов изменилось: paired=\(session.isPaired) installed=\(session.isWatchAppInstalled)")
        refreshStatus(session)
        if session.isPaired, session.isWatchAppInstalled {
            DispatchQueue.main.async { self.send(self.store.state) }
        }
    }
    #endif

    #if os(watchOS)
    func sessionCompanionAppInstalledDidChange(_ session: WCSession) {
        AppLog.info("Companion-приложение на iPhone: installed=\(session.isCompanionAppInstalled)")
        refreshStatus(session)
    }
    #endif
}
