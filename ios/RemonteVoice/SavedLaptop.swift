import Foundation
import UIKit

struct SavedLaptop: Codable, Equatable, Identifiable {
    let fingerprint: String
    var name: String
    var port: Int
    var lastIP: String
    var lastConnectedAt: TimeInterval
    var standbyEnabled: Bool = false

    enum CodingKeys: String, CodingKey {
        case fingerprint
        case name
        case port
        case lastIP
        case lastConnectedAt
        case standbyEnabled
    }

    init(
        fingerprint: String,
        name: String,
        port: Int,
        lastIP: String,
        lastConnectedAt: TimeInterval,
        standbyEnabled: Bool = false
    ) {
        self.fingerprint = fingerprint
        self.name = name
        self.port = port
        self.lastIP = lastIP
        self.lastConnectedAt = lastConnectedAt
        self.standbyEnabled = standbyEnabled
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        fingerprint = try container.decode(String.self, forKey: .fingerprint)
        name = try container.decode(String.self, forKey: .name)
        port = try container.decode(Int.self, forKey: .port)
        lastIP = try container.decode(String.self, forKey: .lastIP)
        lastConnectedAt = try container.decode(TimeInterval.self, forKey: .lastConnectedAt)
        standbyEnabled = try container.decodeIfPresent(Bool.self, forKey: .standbyEnabled) ?? false
    }

    var id: String { fingerprint }

    func pairingInfo(pin: String? = nil) -> PairingInfo {
        PairingInfo(host: lastIP, port: port, fingerprint: fingerprint, pairingPIN: pin)
    }
}

enum SavedLaptopStore {
    private static let laptopsKey = "remontevoice.laptops.v1"
    private static let legacyPairingKey = "remontevoice.pairing.v1"
    private static let maxLaptops = 8

    static func load() -> [SavedLaptop] {
        if let data = UserDefaults.standard.data(forKey: laptopsKey),
           let decoded = try? JSONDecoder().decode([SavedLaptop].self, from: data) {
            return decoded.filter { $0.pairingInfo().webSocketURL != nil }
        }
        return migrateLegacy()
    }

    static func save(_ laptops: [SavedLaptop]) {
        let valid = Array(laptops.filter { $0.pairingInfo().webSocketURL != nil }.prefix(maxLaptops))
        guard let data = try? JSONEncoder().encode(valid) else { return }
        UserDefaults.standard.set(data, forKey: laptopsKey)
    }

    @discardableResult
    static func remember(
        fingerprint: String,
        host: String,
        port: Int,
        name: String?,
        now: TimeInterval = Date().timeIntervalSince1970
    ) -> [SavedLaptop] {
        let normalizedFingerprint = fingerprint.uppercased()
        var list = load()
        let existing = list.first(where: { $0.fingerprint == normalizedFingerprint })
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let resolvedName = trimmed.isEmpty ? (existing?.name ?? "Ноутбук") : String(trimmed.prefix(64))
        list.removeAll { $0.fingerprint == normalizedFingerprint }
        let entry = SavedLaptop(
            fingerprint: normalizedFingerprint,
            name: resolvedName,
            port: port,
            lastIP: host,
            lastConnectedAt: now,
            standbyEnabled: existing?.standbyEnabled ?? false
        )
        list.insert(entry, at: 0)
        if list.count > maxLaptops {
            list = Array(list.prefix(maxLaptops))
        }
        save(list)
        return list
    }

    @discardableResult
    static func setStandby(fingerprint: String, enabled: Bool) -> [SavedLaptop] {
        let normalized = fingerprint.uppercased()
        var list = load()
        for index in list.indices {
            if list[index].fingerprint == normalized {
                list[index].standbyEnabled = enabled
            } else if enabled {
                list[index].standbyEnabled = false
            }
        }
        save(list)
        return list
    }

    @discardableResult
    static func remove(fingerprint: String) -> [SavedLaptop] {
        let normalized = fingerprint.uppercased()
        var list = load()
        list.removeAll { $0.fingerprint == normalized }
        save(list)
        return list
    }

    private static func migrateLegacy() -> [SavedLaptop] {
        guard let data = UserDefaults.standard.data(forKey: legacyPairingKey),
              let legacy = try? JSONDecoder().decode(PairingInfo.self, from: data),
              legacy.webSocketURL != nil else {
            return []
        }
        let normalized = legacy.fingerprint.uppercased()
        // Migrate only when a real token was already saved in Keychain.
        guard CredentialStore.load(for: normalized) != nil else {
            UserDefaults.standard.removeObject(forKey: legacyPairingKey)
            return []
        }
        let migrated = [
            SavedLaptop(
                fingerprint: normalized,
                name: "Ноутбук",
                port: legacy.port,
                lastIP: legacy.host,
                lastConnectedAt: 0
            )
        ]
        save(migrated)
        UserDefaults.standard.removeObject(forKey: legacyPairingKey)
        return migrated
    }
}

enum InstallationIdentity {
    private static let deviceIDKey = "remontevoice.device_id.v1"

    static func deviceID() -> String {
        if let saved = UserDefaults.standard.string(forKey: deviceIDKey),
           isValidUUID(saved) {
            return saved
        }
        let created = UUID().uuidString.lowercased()
        UserDefaults.standard.set(created, forKey: deviceIDKey)
        return created
    }

    @MainActor
    static func deviceName() -> String {
        let raw = UIDevice.current.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let scalars = raw.unicodeScalars.filter { scalar in
            !CharacterSet.controlCharacters.contains(scalar)
        }
        let cleaned = String(String.UnicodeScalarView(scalars))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty {
            return "iPhone"
        }
        return String(cleaned.prefix(64))
    }

    private static func isValidUUID(_ value: String) -> Bool {
        guard value.count == 36, UUID(uuidString: value) != nil else { return false }
        return value == value.lowercased()
    }
}

enum BridgeCloseCodes {
    static let deviceRemoved = 4006
    static let audioPreparing = 4007
    static let hostStopping = 1012

    static func isDeviceRemoved(_ code: Int) -> Bool {
        code == deviceRemoved
    }

    static func isAudioPreparing(_ code: Int) -> Bool {
        code == audioPreparing
    }

    static func message(for code: Int) -> String? {
        switch code {
        case 1000:
            return nil
        case 4001:
            return "Сопряжение отклонено. Отсканируйте новый QR-код на ноутбуке."
        case 4002:
            return "К ноутбуку уже подключён другой телефон."
        case 4003:
            return "iPhone и ноутбук должны находиться в одной локальной Wi-Fi сети."
        case 4004:
            return "Приложения на iPhone и ноутбуке не поняли друг друга. Обновите их и попробуйте снова."
        case 4005:
            return "Слишком много попыток подключения. Подождите минуту и повторите."
        case deviceRemoved:
            return "Ноутбук удалил этот iPhone из доверенных. Отсканируйте новый QR-код."
        case audioPreparing:
            return "Ноутбук готовит звук — повторяем через несколько секунд…"
        case hostStopping:
            return "Ноутбук завершил прослушивание. Запустите подключение на ноутбуке."
        default:
            return "Соединение с ноутбуком закрыто."
        }
    }
}

/// Discovers a remembered Host on the local network via `_remontevoice._tcp.`
/// by matching the pinned TLS certificate fingerprint in the TXT record,
/// falling back to the last known private IPv4 address.
@MainActor
final class LaptopAddressResolver: NSObject, NetServiceBrowserDelegate, NetServiceDelegate {
    private var browser: NetServiceBrowser?
    private var resolving: [NetService] = []
    private var targetFingerprint = ""
    private var fallbackIP = ""
    private var completion: ((String) -> Void)?
    private var timeoutTask: Task<Void, Never>?

    func resolve(laptop: SavedLaptop, timeoutSeconds: TimeInterval = 1.8) async -> String {
        cancel()
        targetFingerprint = laptop.fingerprint.lowercased()
        fallbackIP = laptop.lastIP

        return await withCheckedContinuation { continuation in
            var resumed = false
            let finish: (String) -> Void = { [weak self] host in
                guard !resumed else { return }
                resumed = true
                self?.cleanup()
                continuation.resume(returning: host)
            }
            self.completion = finish

            let browser = NetServiceBrowser()
            browser.delegate = self
            self.browser = browser
            browser.searchForServices(ofType: "_remontevoice._tcp.", inDomain: "local.")

            self.timeoutTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(timeoutSeconds * 1_000_000_000))
                guard let self, !Task.isCancelled else { return }
                finish(self.fallbackIP)
            }
        }
    }

    func cancel() {
        let pending = completion
        completion = nil
        cleanup()
        if let pending {
            pending(fallbackIP)
        }
    }

    private func cleanup() {
        timeoutTask?.cancel()
        timeoutTask = nil
        browser?.stop()
        browser?.delegate = nil
        browser = nil
        for service in resolving {
            service.stop()
            service.delegate = nil
        }
        resolving.removeAll()
        completion = nil
    }

    nonisolated func netServiceBrowser(
        _ browser: NetServiceBrowser,
        didFind service: NetService,
        moreComing: Bool
    ) {
        Task { @MainActor [weak self] in
            guard let self, self.completion != nil else { return }
            service.delegate = self
            self.resolving.append(service)
            service.resolve(withTimeout: 1.5)
        }
    }

    nonisolated func netServiceBrowser(
        _ browser: NetServiceBrowser,
        didNotSearch errorDict: [String: NSNumber]
    ) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.completion?(self.fallbackIP)
        }
    }

    nonisolated func netServiceDidResolveAddress(_ sender: NetService) {
        let addresses = sender.addresses ?? []
        let txtData = sender.txtRecordData()
        Task { @MainActor [weak self] in
            guard let self, let finish = self.completion else { return }
            if let txtData {
                let dict = NetService.dictionary(fromTXTRecord: txtData)
                if let fpData = dict["fp"],
                   let fp = String(data: fpData, encoding: .utf8)?.lowercased(),
                   fp != self.targetFingerprint {
                    return
                }
            }
            if let ip = Self.firstPrivateIPv4(from: addresses) {
                finish(ip)
            }
        }
    }

    private nonisolated static func firstPrivateIPv4(from addresses: [Data]) -> String? {
        for addressData in addresses {
            guard addressData.count >= MemoryLayout<sockaddr_in>.size else { continue }
            var sin = sockaddr_in()
            withUnsafeMutableBytes(of: &sin) { dst in
                addressData.withUnsafeBytes { rawBuffer in
                    dst.copyBytes(from: UnsafeRawBufferPointer(rebasing: rawBuffer.prefix(MemoryLayout<sockaddr_in>.size)))
                }
            }
            guard sin.sin_family == sa_family_t(AF_INET) else { continue }
            var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            var inAddr = sin.sin_addr
            guard inet_ntop(AF_INET, &inAddr, &buffer, socklen_t(INET_ADDRSTRLEN)) != nil else {
                continue
            }
            let ip = String(cString: buffer)
            if isAcceptedPrivateIPv4(ip) {
                return ip
            }
        }
        return nil
    }

    private nonisolated static func isAcceptedPrivateIPv4(_ value: String) -> Bool {
        let parts = value.split(separator: ".").compactMap { UInt8($0) }
        guard parts.count == 4 else { return false }
        return parts[0] == 10
            || (parts[0] == 172 && (16...31).contains(parts[1]))
            || (parts[0] == 192 && parts[1] == 168)
    }
}
