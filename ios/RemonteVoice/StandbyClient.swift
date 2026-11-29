import Foundation

enum StandbyEvent: Sendable {
    case authenticated(hostName: String)
    case startSession
    case forgotten(message: String)
    case fatalStop(code: Int, message: String)
    case disconnected
}

@MainActor
final class StandbyClient {
    private static let authTimeoutNs: UInt64 = 8_000_000_000
    private static let pingIntervalNs: UInt64 = 20_000_000_000
    private static let pongTimeoutNs: UInt64 = 65_000_000_000

    private let laptop: SavedLaptop
    private let resolvedHost: String
    private let credential: String
    private let deviceID: String
    private let deviceName: String
    private let onEvent: @MainActor (StandbyEvent) -> Void

    private var session: URLSession?
    private var socket: URLSessionWebSocketTask?
    private var delegate: PinnedWebSocketDelegate?
    private var runTask: Task<Void, Never>?
    private var authDeadlineTask: Task<Void, Never>?
    private var pingTask: Task<Void, Never>?
    private var pongDeadlineTask: Task<Void, Never>?
    private var isStopped = false
    private var isAuthenticated = false
    private var recordedCloseCode: Int?

    init(
        laptop: SavedLaptop,
        resolvedHost: String,
        credential: String,
        deviceID: String,
        deviceName: String,
        onEvent: @escaping @MainActor (StandbyEvent) -> Void
    ) {
        self.laptop = laptop
        self.resolvedHost = resolvedHost
        self.credential = credential
        self.deviceID = deviceID
        self.deviceName = deviceName
        self.onEvent = onEvent
    }

    func start() {
        guard !isStopped else { return }
        guard let url = PinnedWebSocketDelegate.webSocketURL(host: resolvedHost, port: laptop.port, path: "/standby") else {
            finish(event: .disconnected)
            return
        }

        let config = URLSessionConfiguration.ephemeral
        config.waitsForConnectivity = false
        config.timeoutIntervalForRequest = 8

        let wsDelegate = PinnedWebSocketDelegate(
            expectedHost: resolvedHost,
            expectedFingerprint: laptop.fingerprint,
            onClose: { [weak self] code, _ in
                Task { @MainActor [weak self] in
                    self?.handleTransportClosed(code: code)
                }
            },
            onError: { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.handleTransportClosed(code: nil)
                }
            }
        )

        let urlSession = URLSession(configuration: config, delegate: wsDelegate, delegateQueue: nil)
        let wsTask = urlSession.webSocketTask(with: url)
        wsTask.maximumMessageSize = 64 * 1024

        delegate = wsDelegate
        session = urlSession
        socket = wsTask
        wsTask.resume()

        authDeadlineTask = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: Self.authTimeoutNs) } catch { return }
            guard let self, !Task.isCancelled, !self.isStopped, !self.isAuthenticated else { return }
            self.finish(event: .disconnected)
        }

        runTask = Task { [weak self] in
            await self?.runSession()
        }
    }

    func stop() {
        finish(event: nil)
    }

    private func runSession() async {
        do {
            try await sendJSON([
                "type": "standby_auth",
                "credential": credential,
                "device_id": deviceID,
                "device_name": deviceName
            ])

            while !isStopped {
                guard let socket else { return }
                let message = try await socket.receive()
                guard !isStopped else { return }
                guard case .string(let text) = message,
                      let json = Self.parseJSONObject(text),
                      let type = json["type"] as? String else {
                    finish(event: .disconnected)
                    return
                }

                if !isAuthenticated {
                    if type == "auth_error" {
                        finish(event: .fatalStop(
                            code: 4001,
                            message: "Сопряжение с «\(laptop.name)» больше не действует. Подключитесь заново."
                        ))
                        return
                    }
                    guard type == "standby_ok",
                          let hostID = json["host_id"] as? String,
                          hostID.caseInsensitiveCompare(laptop.fingerprint) == .orderedSame else {
                        finish(event: .disconnected)
                        return
                    }
                    let hostName = (json["host_name"] as? String)?
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    let displayName = (hostName?.isEmpty == false) ? hostName! : laptop.name
                    isAuthenticated = true
                    authDeadlineTask?.cancel()
                    authDeadlineTask = nil
                    startHeartbeat()
                    onEvent(.authenticated(hostName: displayName))
                    continue
                }

                switch type {
                case "standby_pong":
                    armPongDeadline()
                case "start_session":
                    finish(event: .startSession)
                    return
                default:
                    finish(event: .disconnected)
                    return
                }
            }
        } catch {
            guard !isStopped else { return }
            let code = recordedCloseCode ?? (socket?.closeCode.rawValue ?? 0)
            finish(event: Self.eventForClose(code: code > 0 ? code : nil, laptopName: laptop.name))
        }
    }

    private func startHeartbeat() {
        armPongDeadline()
        pingTask?.cancel()
        pingTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: Self.pingIntervalNs) } catch { return }
                guard let self, !Task.isCancelled, !self.isStopped, self.isAuthenticated else { return }
                do {
                    try await self.sendJSON(["type": "standby_ping"])
                } catch {
                    guard !self.isStopped else { return }
                    let code = self.recordedCloseCode ?? (self.socket?.closeCode.rawValue ?? 0)
                    self.finish(event: Self.eventForClose(code: code > 0 ? code : nil, laptopName: self.laptop.name))
                    return
                }
            }
        }
    }

    private func armPongDeadline() {
        pongDeadlineTask?.cancel()
        pongDeadlineTask = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: Self.pongTimeoutNs) } catch { return }
            guard let self, !Task.isCancelled, !self.isStopped, self.isAuthenticated else { return }
            self.finish(event: .disconnected)
        }
    }

    private func sendJSON(_ object: [String: Any]) async throws {
        guard let socket, !isStopped else {
            throw CancellationError()
        }
        let data = try JSONSerialization.data(withJSONObject: object)
        guard let text = String(data: data, encoding: .utf8) else {
            throw CancellationError()
        }
        try await socket.send(.string(text))
    }

    private func handleTransportClosed(code: Int?) {
        guard !isStopped else { return }
        if let code, code > 0 {
            recordedCloseCode = code
        }
        let effectiveCode = recordedCloseCode ?? (socket?.closeCode.rawValue ?? 0)
        finish(event: Self.eventForClose(code: effectiveCode > 0 ? effectiveCode : nil, laptopName: laptop.name))
    }

    private func finish(event: StandbyEvent?) {
        guard !isStopped else { return }
        isStopped = true
        authDeadlineTask?.cancel()
        authDeadlineTask = nil
        pingTask?.cancel()
        pingTask = nil
        pongDeadlineTask?.cancel()
        pongDeadlineTask = nil
        runTask?.cancel()
        runTask = nil
        delegate?.invalidateHandlers()
        delegate = nil
        socket?.cancel(with: .normalClosure, reason: nil)
        socket = nil
        session?.invalidateAndCancel()
        session = nil
        if let event {
            onEvent(event)
        }
    }

    private static func eventForClose(code: Int?, laptopName: String) -> StandbyEvent {
        switch code {
        case 4006:
            return .forgotten(message: "Ноутбук «\(laptopName)» удалил этот телефон из списка подключений.")
        case 4001:
            return .fatalStop(
                code: 4001,
                message: "Сопряжение с «\(laptopName)» больше не действует. Подключитесь заново."
            )
        case 4002:
            return .fatalStop(code: 4002, message: "Некорректный обмен в режиме ожидания.")
        case 4004:
            return .fatalStop(
                code: 4004,
                message: "Ноутбук открыл более новое подключение в другом окне."
            )
        default:
            return .disconnected
        }
    }

    private static func parseJSONObject(_ text: String) -> [String: Any]? {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return object
    }
}

@MainActor
final class StandbyController {
    private static let backoffSeconds: [UInt64] = [1, 2, 4, 8, 16, 30]

    private var activeLaptop: SavedLaptop?
    private var resolver: LaptopAddressResolver?
    private var resolveAndConnectTask: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?
    private var client: StandbyClient?
    private var backoffIndex = 0
    private var generation: UInt64 = 0

    private(set) var isStandbyConnected = false

    func update(
        targetLaptop: SavedLaptop?,
        shouldRun: Bool,
        credentialProvider: @escaping @MainActor (String) -> String?,
        deviceID: String,
        deviceName: String,
        onAuthenticated: @escaping @MainActor (SavedLaptop, String) -> Void,
        onDisconnectedRetry: @escaping @MainActor (SavedLaptop) -> Void,
        onStartSession: @escaping @MainActor (SavedLaptop) -> Void,
        onForgotten: @escaping @MainActor (SavedLaptop, String) -> Void,
        onFatalStop: @escaping @MainActor (SavedLaptop, Int, String) -> Void
    ) {
        guard shouldRun, let targetLaptop,
              let credential = credentialProvider(targetLaptop.fingerprint), !credential.isEmpty else {
            stop()
            return
        }

        if let current = activeLaptop,
           current.fingerprint == targetLaptop.fingerprint,
           current.port == targetLaptop.port,
           (client != nil || resolveAndConnectTask != nil || retryTask != nil) {
            activeLaptop = targetLaptop
            return
        }

        stop()
        activeLaptop = targetLaptop
        backoffIndex = 0
        generation &+= 1
        let currentGeneration = generation

        attemptConnect(
            laptop: targetLaptop,
            generation: currentGeneration,
            credential: credential,
            deviceID: deviceID,
            deviceName: deviceName,
            onAuthenticated: onAuthenticated,
            onDisconnectedRetry: onDisconnectedRetry,
            onStartSession: onStartSession,
            onForgotten: onForgotten,
            onFatalStop: onFatalStop
        )
    }

    func stop() {
        generation &+= 1
        activeLaptop = nil
        isStandbyConnected = false
        backoffIndex = 0
        retryTask?.cancel()
        retryTask = nil
        resolveAndConnectTask?.cancel()
        resolveAndConnectTask = nil
        resolver?.cancel()
        resolver = nil
        client?.stop()
        client = nil
    }

    private func attemptConnect(
        laptop: SavedLaptop,
        generation expectedGeneration: UInt64,
        credential: String,
        deviceID: String,
        deviceName: String,
        onAuthenticated: @escaping @MainActor (SavedLaptop, String) -> Void,
        onDisconnectedRetry: @escaping @MainActor (SavedLaptop) -> Void,
        onStartSession: @escaping @MainActor (SavedLaptop) -> Void,
        onForgotten: @escaping @MainActor (SavedLaptop, String) -> Void,
        onFatalStop: @escaping @MainActor (SavedLaptop, Int, String) -> Void
    ) {
        resolveAndConnectTask?.cancel()
        resolveAndConnectTask = Task { [weak self] in
            let nextResolver = LaptopAddressResolver()
            await MainActor.run {
                self?.resolver?.cancel()
                self?.resolver = nextResolver
            }
            let resolvedIP = await nextResolver.resolve(laptop: laptop)
            guard let self, !Task.isCancelled, self.generation == expectedGeneration else { return }
            self.resolver = nil
            self.resolveAndConnectTask = nil

            var updatedLaptop = laptop
            updatedLaptop.lastIP = resolvedIP
            self.activeLaptop = updatedLaptop

            let nextClient = StandbyClient(
                laptop: updatedLaptop,
                resolvedHost: resolvedIP,
                credential: credential,
                deviceID: deviceID,
                deviceName: deviceName
            ) { [weak self] event in
                guard let self, self.generation == expectedGeneration else { return }
                switch event {
                case .authenticated(let hostName):
                    self.isStandbyConnected = true
                    self.backoffIndex = 0
                    onAuthenticated(updatedLaptop, hostName)

                case .startSession:
                    self.stop()
                    onStartSession(updatedLaptop)

                case .forgotten(let message):
                    self.stop()
                    onForgotten(updatedLaptop, message)

                case .fatalStop(let code, let message):
                    self.stop()
                    onFatalStop(updatedLaptop, code, message)

                case .disconnected:
                    self.client = nil
                    self.isStandbyConnected = false
                    onDisconnectedRetry(updatedLaptop)
                    self.scheduleRetry(
                        laptop: updatedLaptop,
                        generation: expectedGeneration,
                        credential: credential,
                        deviceID: deviceID,
                        deviceName: deviceName,
                        onAuthenticated: onAuthenticated,
                        onDisconnectedRetry: onDisconnectedRetry,
                        onStartSession: onStartSession,
                        onForgotten: onForgotten,
                        onFatalStop: onFatalStop
                    )
                }
            }
            self.client = nextClient
            nextClient.start()
        }
    }

    private func scheduleRetry(
        laptop: SavedLaptop,
        generation expectedGeneration: UInt64,
        credential: String,
        deviceID: String,
        deviceName: String,
        onAuthenticated: @escaping @MainActor (SavedLaptop, String) -> Void,
        onDisconnectedRetry: @escaping @MainActor (SavedLaptop) -> Void,
        onStartSession: @escaping @MainActor (SavedLaptop) -> Void,
        onForgotten: @escaping @MainActor (SavedLaptop, String) -> Void,
        onFatalStop: @escaping @MainActor (SavedLaptop, Int, String) -> Void
    ) {
        retryTask?.cancel()
        let seconds = Self.backoffSeconds[min(backoffIndex, Self.backoffSeconds.count - 1)]
        backoffIndex = min(backoffIndex + 1, Self.backoffSeconds.count - 1)
        retryTask = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: seconds * 1_000_000_000) } catch { return }
            guard let self, !Task.isCancelled, self.generation == expectedGeneration else { return }
            self.retryTask = nil
            self.attemptConnect(
                laptop: laptop,
                generation: expectedGeneration,
                credential: credential,
                deviceID: deviceID,
                deviceName: deviceName,
                onAuthenticated: onAuthenticated,
                onDisconnectedRetry: onDisconnectedRetry,
                onStartSession: onStartSession,
                onForgotten: onForgotten,
                onFatalStop: onFatalStop
            )
        }
    }
}
