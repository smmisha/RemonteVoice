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
        let resolvedName = pickDisplayName(incoming: name, existing: existing?.name)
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
    static func updateHostInfo(
        fingerprint: String,
        host: String? = nil,
        name: String? = nil
    ) -> [SavedLaptop] {
        let normalized = fingerprint.uppercased()
        var list = load()
        guard let index = list.firstIndex(where: { $0.fingerprint == normalized }) else {
            return list
        }
        if let host, !host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            list[index].lastIP = host.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let updatedName = pickDisplayName(incoming: name, existing: list[index].name)
        if updatedName != list[index].name {
            list[index].name = updatedName
        }
        save(list)
        return list
    }

    private static func pickDisplayName(incoming: String?, existing: String?) -> String {
        let generic = Set(["", "Ноутбук", "ПК", "Компьютер"])
        let cleanIncoming = incoming?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !cleanIncoming.isEmpty && !generic.contains(cleanIncoming) {
            return String(cleanIncoming.prefix(64))
        }
        let cleanExisting = existing?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !cleanExisting.isEmpty && !generic.contains(cleanExisting) {
            return String(cleanExisting.prefix(64))
        }
        if !cleanIncoming.isEmpty {
            return String(cleanIncoming.prefix(64))
        }
        if !cleanExisting.isEmpty {
            return String(cleanExisting.prefix(64))
        }
        return "ПК"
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
                name: pickDisplayName(incoming: legacy.hostName, existing: nil),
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
        let customName = String(String.UnicodeScalarView(scalars))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let modelName = readableAppleModel()
        let isGenericSystemName = customName.isEmpty
            || customName.caseInsensitiveCompare("iPhone") == .orderedSame
            || customName.caseInsensitiveCompare("iPad") == .orderedSame
            || customName.caseInsensitiveCompare("iPod touch") == .orderedSame

        let chosen: String
        if isGenericSystemName {
            chosen = modelName
        } else if customName.localizedCaseInsensitiveContains(modelName) {
            chosen = customName
        } else if modelName != "iPhone" && modelName != "iPad" {
            chosen = "\(modelName) · \(customName)"
        } else {
            chosen = customName
        }

        let trimmed = chosen.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "iPhone" : String(trimmed.prefix(64))
    }

    private static func readableAppleModel() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let bytes = Mirror(reflecting: systemInfo.machine).children.compactMap { child -> UInt8? in
            guard let value = child.value as? Int8, value != 0 else { return nil }
            return UInt8(bitPattern: value)
        }
        let identifier = String(bytes: bytes, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if let known = appleModelMap[identifier] {
            return known
        }
        if identifier == "arm64" || identifier == "x86_64" || identifier == "i386" {
            return "iPhone Simulator"
        }
        if !identifier.isEmpty {
            return identifier
        }
        return "iPhone"
    }

    private static let appleModelMap: [String: String] = [
        "iPhone10,1": "iPhone 8", "iPhone10,4": "iPhone 8",
        "iPhone10,2": "iPhone 8 Plus", "iPhone10,5": "iPhone 8 Plus",
        "iPhone10,3": "iPhone X", "iPhone10,6": "iPhone X",
        "iPhone11,2": "iPhone XS",
        "iPhone11,4": "iPhone XS Max", "iPhone11,6": "iPhone XS Max",
        "iPhone11,8": "iPhone XR",
        "iPhone12,1": "iPhone 11",
        "iPhone12,3": "iPhone 11 Pro",
        "iPhone12,5": "iPhone 11 Pro Max",
        "iPhone12,8": "iPhone SE (2nd gen)",
        "iPhone13,1": "iPhone 12 mini",
        "iPhone13,2": "iPhone 12",
        "iPhone13,3": "iPhone 12 Pro",
        "iPhone13,4": "iPhone 12 Pro Max",
        "iPhone14,4": "iPhone 13 mini",
        "iPhone14,5": "iPhone 13",
        "iPhone14,2": "iPhone 13 Pro",
        "iPhone14,3": "iPhone 13 Pro Max",
        "iPhone14,6": "iPhone SE (3rd gen)",
        "iPhone14,7": "iPhone 14",
        "iPhone14,8": "iPhone 14 Plus",
        "iPhone15,2": "iPhone 14 Pro",
        "iPhone15,3": "iPhone 14 Pro Max",
        "iPhone15,4": "iPhone 15",
        "iPhone15,5": "iPhone 15 Plus",
        "iPhone16,1": "iPhone 15 Pro",
        "iPhone16,2": "iPhone 15 Pro Max",
        "iPhone17,1": "iPhone 16 Pro",
        "iPhone17,2": "iPhone 16 Pro Max",
        "iPhone17,3": "iPhone 16",
        "iPhone17,4": "iPhone 16 Plus",
        "iPhone17,5": "iPhone 16e",
        "iPhone18,1": "iPhone 17 Pro",
        "iPhone18,2": "iPhone 17 Pro Max",
        "iPhone18,3": "iPhone 17",
        "iPhone18,4": "iPhone Air",
        "iPhone18,5": "iPhone 17e",
        "iPhone19,1": "iPhone 18",
        "iPhone19,2": "iPhone 18 Pro",
        "iPhone19,3": "iPhone 18 Pro Max",
        "iPhone19,4": "iPhone Duo",
        "iPhone19,7": "iPhone 18 Pro Max",
    ]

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
