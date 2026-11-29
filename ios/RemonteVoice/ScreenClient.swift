import CryptoKit
import Foundation
import Security
import UIKit

final class PinnedWebSocketDelegate: NSObject, URLSessionWebSocketDelegate, URLSessionDelegate, @unchecked Sendable {
    private let expectedHost: String
    private let expectedFingerprintData: Data?
    private let lock = NSLock()
    private var onOpenHandler: (@Sendable () -> Void)?
    private var onCloseHandler: (@Sendable (Int, String?) -> Void)?
    private var onErrorHandler: (@Sendable (Error?) -> Void)?
    private var closedNotified = false

    init(
        expectedHost: String,
        expectedFingerprint: String,
        onOpen: (@Sendable () -> Void)? = nil,
        onClose: (@Sendable (Int, String?) -> Void)? = nil,
        onError: (@Sendable (Error?) -> Void)? = nil
    ) {
        self.expectedHost = expectedHost
        self.expectedFingerprintData = Self.parseHexFingerprint(expectedFingerprint)
        self.onOpenHandler = onOpen
        self.onCloseHandler = onClose
        self.onErrorHandler = onError
        super.init()
    }

    func invalidateHandlers() {
        lock.lock()
        onOpenHandler = nil
        onCloseHandler = nil
        onErrorHandler = nil
        closedNotified = true
        lock.unlock()
    }

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        let space = challenge.protectionSpace
        guard space.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              space.host == expectedHost,
              let trust = space.serverTrust,
              let expectedData = expectedFingerprintData,
              Self.matchesLeafFingerprint(trust: trust, expected: expectedData)
        else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        completionHandler(.useCredential, URLCredential(trust: trust))
    }

    func urlSession(
        _ session: URLSession,
        webSocketTask: URLSessionWebSocketTask,
        didOpenWithProtocol protocol: String?
    ) {
        lock.lock()
        let handler = onOpenHandler
        lock.unlock()
        handler?()
    }

    func urlSession(
        _ session: URLSession,
        webSocketTask: URLSessionWebSocketTask,
        didCloseWith closeCode: URLSessionWebSocketTask.CloseCode,
        reason: Data?
    ) {
        let reasonText = reason.flatMap { String(data: $0, encoding: .utf8) }
        lock.lock()
        let already = closedNotified
        closedNotified = true
        let handler = onCloseHandler
        lock.unlock()
        if !already {
            handler?(closeCode.rawValue, reasonText)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        let already = closedNotified
        closedNotified = true
        let handler = onErrorHandler
        lock.unlock()
        if !already {
            handler?(error)
        }
    }

    static func webSocketURL(host: String, port: Int, path: String) -> URL? {
        var components = URLComponents()
        components.scheme = "wss"
        components.host = host
        components.port = port
        components.path = path
        return components.url
    }

    private static func matchesLeafFingerprint(trust: SecTrust, expected: Data) -> Bool {
        guard let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate],
              let leaf = chain.first else {
            return false
        }
        let der = SecCertificateCopyData(leaf) as Data
        let digest = Data(SHA256.hash(data: der))
        return digest == expected
    }

    private static func parseHexFingerprint(_ hex: String) -> Data? {
        let chars = Array(hex.trimmingCharacters(in: .whitespacesAndNewlines))
        guard chars.count == 64 else { return nil }
        var bytes = Data(capacity: 32)
        var index = 0
        while index < chars.count {
            let pair = String([chars[index], chars[index + 1]])
            guard let byte = UInt8(pair, radix: 16) else { return nil }
            bytes.append(byte)
            index += 2
        }
        return bytes
    }
}

struct SendableScreenImage: @unchecked Sendable {
    let image: UIImage
}

@MainActor
final class ScreenClient {
    static let maxFrameBytes = 256 * 1024
    static let maxSocketMessageBytes = 512 * 1024
    private static let authTimeoutNs: UInt64 = 8_000_000_000
    private static let frameTimeoutNs: UInt64 = 15_000_000_000

    private let pairing: PairingInfo
    private let ticket: String
    private let onFrame: @MainActor (UIImage) -> Void
    private let onClosed: @MainActor (String?) -> Void

    private var session: URLSession?
    private var socket: URLSessionWebSocketTask?
    private var delegate: PinnedWebSocketDelegate?
    private var runTask: Task<Void, Never>?
    private var deadlineTask: Task<Void, Never>?
    private var isClosed = false
    private var isStreaming = false
    private var recordedCloseCode: Int?

    init(
        pairing: PairingInfo,
        ticket: String,
        onFrame: @escaping @MainActor (UIImage) -> Void,
        onClosed: @escaping @MainActor (String?) -> Void
    ) {
        self.pairing = pairing
        self.ticket = ticket
        self.onFrame = onFrame
        self.onClosed = onClosed
    }

    func start() {
        guard !isClosed else { return }
        guard Self.isValidTicket(ticket),
              let url = PinnedWebSocketDelegate.webSocketURL(host: pairing.host, port: pairing.port, path: "/screen") else {
            finish(message: "Не удалось открыть канал экрана ноутбука.")
            return
        }

        let config = URLSessionConfiguration.ephemeral
        config.waitsForConnectivity = false
        config.timeoutIntervalForRequest = 8

        let wsDelegate = PinnedWebSocketDelegate(
            expectedHost: pairing.host,
            expectedFingerprint: pairing.fingerprint,
            onClose: { [weak self] code, _ in
                Task { @MainActor [weak self] in
                    self?.handleTransportClosed(code: code, error: nil)
                }
            },
            onError: { [weak self] error in
                Task { @MainActor [weak self] in
                    self?.handleTransportClosed(code: nil, error: error)
                }
            }
        )

        let urlSession = URLSession(configuration: config, delegate: wsDelegate, delegateQueue: nil)
        let wsTask = urlSession.webSocketTask(with: url)
        wsTask.maximumMessageSize = Self.maxSocketMessageBytes

        delegate = wsDelegate
        session = urlSession
        socket = wsTask
        wsTask.resume()

        armDeadline(
            timeoutNs: Self.authTimeoutNs,
            message: "Ноутбук не открыл показ экрана. Попробуйте снова."
        )

        runTask = Task { [weak self] in
            await self?.runSession()
        }
    }

    func close() {
        finish(message: nil)
    }

    private func runSession() async {
        do {
            try await sendJSON(["type": "screen_auth", "ticket": ticket])
            let authReply = try await receiveTextJSON()
            guard !isClosed else { return }
            guard let authReply, let type = authReply["type"] as? String else {
                finish(message: "Ноутбук отправил некорректный ответ экрана.")
                return
            }

            if type == "screen_error" {
                let code = authReply["message"] as? String ?? ""
                finish(message: Self.errorMessage(for: code))
                return
            }
            guard type == "screen_ok" else {
                finish(message: "Ноутбук отправил некорректный ответ экрана.")
                return
            }

            deadlineTask?.cancel()
            deadlineTask = nil
            isStreaming = true

            while !isClosed {
                armDeadline(
                    timeoutNs: Self.frameTimeoutNs,
                    message: "Поток экрана прервался. Попробуйте снова."
                )
                try await sendJSON(["type": "screen_next"])
                guard let socket, !isClosed else { return }
                let message = try await socket.receive()
                guard !isClosed else { return }

                deadlineTask?.cancel()
                deadlineTask = nil

                switch message {
                case .data(let data):
                    guard Self.isValidJPEG(data) else {
                        finish(message: "Ноутбук отправил повреждённый кадр экрана.")
                        return
                    }
                    let decoded = await Task.detached(priority: .userInitiated) { () -> SendableScreenImage? in
                        guard let raw = UIImage(data: data) else { return nil }
                        let prepared = raw.preparingForDisplay() ?? raw
                        return SendableScreenImage(image: prepared)
                    }.value
                    guard !isClosed else { return }
                    guard let decoded else {
                        finish(message: "Не удалось отобразить кадр экрана.")
                        return
                    }
                    onFrame(decoded.image)

                case .string(let text):
                    if let json = Self.parseJSONObject(text),
                       (json["type"] as? String) == "screen_error" {
                        let code = json["message"] as? String ?? ""
                        finish(message: Self.errorMessage(for: code))
                    } else {
                        finish(message: "Ноутбук прервал показ экрана.")
                    }
                    return

                @unknown default:
                    finish(message: "Ноутбук отправил неподдерживаемый кадр экрана.")
                    return
                }
            }
        } catch {
            guard !isClosed else { return }
            let code = recordedCloseCode ?? (socket?.closeCode.rawValue ?? 0)
            finish(message: Self.closeMessage(code: code > 0 ? code : nil, streaming: isStreaming))
        }
    }

    private func sendJSON(_ object: [String: Any]) async throws {
        guard let socket, !isClosed else {
            throw CancellationError()
        }
        let data = try JSONSerialization.data(withJSONObject: object)
        guard let text = String(data: data, encoding: .utf8) else {
            throw CancellationError()
        }
        try await socket.send(.string(text))
    }

    private func receiveTextJSON() async throws -> [String: Any]? {
        guard let socket, !isClosed else { return nil }
        let message = try await socket.receive()
        guard case .string(let text) = message else { return nil }
        return Self.parseJSONObject(text)
    }

    private func armDeadline(timeoutNs: UInt64, message: String) {
        deadlineTask?.cancel()
        deadlineTask = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: timeoutNs) } catch { return }
            guard let self, !Task.isCancelled, !self.isClosed else { return }
            self.finish(message: message)
        }
    }

    private func handleTransportClosed(code: Int?, error _: Error?) {
        guard !isClosed else { return }
        if let code, code > 0 {
            recordedCloseCode = code
        }
        let effectiveCode = recordedCloseCode ?? (socket?.closeCode.rawValue ?? 0)
        finish(message: Self.closeMessage(code: effectiveCode > 0 ? effectiveCode : nil, streaming: isStreaming))
    }

    private func finish(message: String?) {
        guard !isClosed else { return }
        isClosed = true
        deadlineTask?.cancel()
        deadlineTask = nil
        runTask?.cancel()
        runTask = nil
        delegate?.invalidateHandlers()
        delegate = nil
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        session?.invalidateAndCancel()
        session = nil
        onClosed(message)
    }

    static func isValidTicket(_ value: String) -> Bool {
        let count = value.count
        guard count >= 32, count <= 256 else { return false }
        return value.unicodeScalars.allSatisfy { scalar in
            (scalar.value >= 0x30 && scalar.value <= 0x39)
                || (scalar.value >= 0x41 && scalar.value <= 0x5A)
                || (scalar.value >= 0x61 && scalar.value <= 0x7A)
                || scalar.value == 0x5F
                || scalar.value == 0x2D
        }
    }

    static func isValidJPEG(_ data: Data) -> Bool {
        guard data.count >= 4, data.count <= maxFrameBytes else { return false }
        return data[data.startIndex] == 0xFF
            && data[data.startIndex + 1] == 0xD8
            && data[data.endIndex - 2] == 0xFF
            && data[data.endIndex - 1] == 0xD9
    }

    static func errorMessage(for code: String) -> String {
        switch code {
        case "disabled":
            return "Показ экрана отключён на ноутбуке."
        case "unavailable":
            return "Не удалось захватить экран на ноутбуке."
        case "busy":
            return "Экран уже просматривается на другом устройстве."
        case "auth_error":
            return "Не удалось подтвердить показ экрана."
        default:
            return "Не удалось загрузить экран ноутбука."
        }
    }

    private static func closeMessage(code: Int?, streaming: Bool) -> String? {
        if code == 1000 || code == 1001 {
            return nil
        }
        return streaming ? "Показ экрана остановлен." : "Не удалось открыть показ экрана."
    }

    private static func parseJSONObject(_ text: String) -> [String: Any]? {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return object
    }
}
