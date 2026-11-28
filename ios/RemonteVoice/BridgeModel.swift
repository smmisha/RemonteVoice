import Foundation
import SwiftUI

@MainActor
final class BridgeModel: ObservableObject {
    @Published private(set) var laptops: [SavedLaptop] = []
    @Published private(set) var activeHostLabel: String?
    @Published private(set) var status = "Готов к подключению"
    @Published private(set) var isConnected = false
    @Published private(set) var isConnecting = false
    @Published private(set) var microphoneEnabled = false
    @Published private(set) var isChangingMicrophone = false
    @Published var errorMessage: String?
    @Published var linkInput = ""

    private var client: BridgeClient?
    private var generation: UInt64 = 0
    private var connectTask: Task<Void, Never>?
    private var microphoneTask: Task<Void, Never>?
    private var resolveTask: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?
    private let addressResolver = LaptopAddressResolver()

    private var activeFingerprint: String?
    private var activePairing: PairingInfo?
    private var audioPreparingAttempt = 0
    private var pendingPreparingRetry = false
    private var userDisconnected = false
    private static let maxAudioPreparingRetries = 5
    private static let audioPreparingRetryDelayNs: UInt64 = 2_500_000_000

    init() {
        laptops = SavedLaptopStore.load()
    }

    func acceptPairingLink(_ url: URL) {
        do {
            let pairing = try PairingInfo.parse(pairingLink: url)
            disconnect()
            linkInput = ""
            errorMessage = nil
            audioPreparingAttempt = 0
            pendingPreparingRetry = false
            userDisconnected = false
            // Keep one-time PIN strictly in memory; persist laptop only after auth_ok.
            startConnection(with: pairing, displayName: "Ноутбук")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult
    func applyPayload(_ payload: String) -> Bool {
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              url.scheme?.lowercased() == "remontevoice",
              url.host?.lowercased() == "pair",
              (try? PairingInfo.parse(pairingLink: url)) != nil else {
            errorMessage = "Это не ссылка сопряжения RemonteVoice."
            return false
        }
        acceptPairingLink(url)
        return true
    }

    func connectFromInput() {
        _ = applyPayload(linkInput)
    }

    func connect(to laptop: SavedLaptop) {
        guard !isConnecting, !isConnected else { return }
        guard CredentialStore.load(for: laptop.fingerprint) != nil else {
            laptops = SavedLaptopStore.remove(fingerprint: laptop.fingerprint)
            errorMessage = "Ключ этого ноутбука не найден. Отсканируйте новый QR-код."
            return
        }
        disconnect()
        generation &+= 1
        let resolveGeneration = generation
        userDisconnected = false
        audioPreparingAttempt = 0
        pendingPreparingRetry = false
        isConnecting = true
        errorMessage = nil
        activeFingerprint = laptop.fingerprint
        activeHostLabel = "\(laptop.name) · \(laptop.lastIP)"
        status = "Поиск «\(laptop.name)» в сети…"

        resolveTask = Task { [weak self] in
            guard let self else { return }
            let resolvedIP = await self.addressResolver.resolve(laptop: laptop)
            guard !Task.isCancelled, self.generation == resolveGeneration else { return }
            self.resolveTask = nil
            let pairing = PairingInfo(
                host: resolvedIP,
                port: laptop.port,
                fingerprint: laptop.fingerprint,
                pairingPIN: nil
            )
            self.startConnection(with: pairing, displayName: laptop.name, incrementGeneration: false)
        }
    }

    func removeLaptop(_ laptop: SavedLaptop) {
        if activeFingerprint == laptop.fingerprint && (isConnected || isConnecting) {
            client?.forgetDevice()
            disconnect()
        }
        CredentialStore.remove(for: laptop.fingerprint)
        laptops = SavedLaptopStore.remove(fingerprint: laptop.fingerprint)
        errorMessage = nil
        if !isConnected && !isConnecting {
            status = "Ноутбук удалён из сохранённых"
        }
    }

    func disconnect() {
        // Invalidate callbacks before cancelling suspended permission/network work.
        generation &+= 1
        userDisconnected = true
        pendingPreparingRetry = false
        resolveTask?.cancel()
        resolveTask = nil
        addressResolver.cancel()
        retryTask?.cancel()
        retryTask = nil
        connectTask?.cancel()
        connectTask = nil
        microphoneTask?.cancel()
        microphoneTask = nil
        let previous = client
        client = nil
        activePairing = nil
        activeFingerprint = nil
        // Synchronous local cleanup finishes before a new client can own AVAudioSession.
        previous?.disconnect()
        isConnected = false
        isConnecting = false
        microphoneEnabled = false
        isChangingMicrophone = false
        activeHostLabel = nil
        status = "Отключено · микрофон выключен"
    }

    func setMicrophoneEnabled(_ enabled: Bool) {
        guard isConnected, let client, !isChangingMicrophone else { return }
        let currentGeneration = generation
        isChangingMicrophone = true
        errorMessage = nil

        microphoneTask = Task { [weak self, weak client] in
            guard let self, let client, self.isCurrent(client, currentGeneration) else { return }
            do {
                try await client.setMicrophoneEnabled(enabled)
                guard !Task.isCancelled, self.isCurrent(client, currentGeneration) else { return }
                self.microphoneEnabled = enabled
                self.status = enabled
                    ? "Микрофон включён · голос идёт на ноутбук"
                    : "Подключено. Микрофон выключен"
                self.isChangingMicrophone = false
                self.microphoneTask = nil
            } catch {
                guard self.isCurrent(client, currentGeneration) else { return }
                self.microphoneEnabled = false
                self.isChangingMicrophone = false
                self.microphoneTask = nil
                self.errorMessage = error.localizedDescription
            }
        }
    }

    private func startConnection(
        with pairing: PairingInfo,
        displayName: String,
        incrementGeneration: Bool = true
    ) {
        if incrementGeneration {
            generation &+= 1
        }
        let currentGeneration = generation
        let client = BridgeClient(
            pairing: pairing,
            deviceID: InstallationIdentity.deviceID(),
            deviceName: InstallationIdentity.deviceName()
        )
        self.client = client
        self.activePairing = pairing
        self.activeFingerprint = pairing.fingerprint
        self.isConnecting = true
        self.isConnected = false
        self.microphoneEnabled = false
        self.isChangingMicrophone = false
        self.activeHostLabel = "\(displayName) · \(pairing.host)"
        self.status = "Подключение к \(pairing.host)…"

        client.onConnected = { [weak self, weak client] _, hostName in
            guard let self, let client, self.isCurrent(client, currentGeneration) else { return }
            let stored = SavedLaptopStore.remember(
                fingerprint: pairing.fingerprint,
                host: pairing.host,
                port: pairing.port,
                name: hostName
            )
            self.laptops = stored
            self.activePairing = PairingInfo(
                host: pairing.host,
                port: pairing.port,
                fingerprint: pairing.fingerprint,
                pairingPIN: nil
            )
            self.audioPreparingAttempt = 0
            self.pendingPreparingRetry = false
            self.isConnecting = false
            self.isConnected = true
            self.microphoneEnabled = false
            let labelName = hostName?.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedName = (labelName?.isEmpty == false ? labelName! : displayName)
            self.activeHostLabel = "\(resolvedName) · \(pairing.host)"
            self.status = "Подключено. Микрофон выключен"
            self.errorMessage = nil
        }

        client.onMicrophoneState = { [weak self, weak client] enabled in
            guard let self, let client, self.isCurrent(client, currentGeneration) else { return }
            self.microphoneEnabled = enabled
            // Only the matching operation completion clears the switching state.
        }

        client.onCloseCode = { [weak self, weak client] code in
            guard let self, let client, self.isCurrent(client, currentGeneration) else { return }
            if BridgeCloseCodes.isDeviceRemoved(code) {
                CredentialStore.remove(for: pairing.fingerprint)
                self.laptops = SavedLaptopStore.remove(fingerprint: pairing.fingerprint)
                self.pendingPreparingRetry = false
            } else if BridgeCloseCodes.isAudioPreparing(code) {
                self.pendingPreparingRetry = true
            }
        }

        client.onDisconnected = { [weak self, weak client] message in
            guard let self, let client, self.isCurrent(client, currentGeneration) else { return }
            self.handleClientTermination(
                client: client,
                pairing: pairing,
                displayName: displayName,
                message: message
            )
        }

        connectTask = Task { [weak self, weak client] in
            guard let self, let client, self.isCurrent(client, currentGeneration) else { return }
            do {
                try await client.connect()
                guard !Task.isCancelled, self.isCurrent(client, currentGeneration) else { return }
                self.connectTask = nil
            } catch {
                guard self.isCurrent(client, currentGeneration) else { return }
                let message = error.localizedDescription
                self.handleClientTermination(
                    client: client,
                    pairing: pairing,
                    displayName: displayName,
                    message: message
                )
            }
        }
    }

    private func handleClientTermination(
        client: BridgeClient,
        pairing: PairingInfo,
        displayName: String,
        message: String?
    ) {
        let wasConnecting = isConnecting
        let shouldRetryPreparing = pendingPreparingRetry
            && !userDisconnected
            && audioPreparingAttempt < Self.maxAudioPreparingRetries
        generation &+= 1
        let nextGeneration = generation
        pendingPreparingRetry = false
        self.client = nil
        connectTask?.cancel()
        connectTask = nil
        microphoneTask?.cancel()
        microphoneTask = nil
        client.disconnect()
        isConnected = false
        microphoneEnabled = false
        isChangingMicrophone = false

        if shouldRetryPreparing {
            audioPreparingAttempt += 1
            isConnecting = true
            status = "Ноутбук готовит звук — повторяем…"
            errorMessage = nil
            let retryPairing = PairingInfo(
                host: pairing.host,
                port: pairing.port,
                fingerprint: pairing.fingerprint,
                pairingPIN: pairing.pairingPIN
            )
            retryTask = Task { [weak self] in
                do { try await Task.sleep(nanoseconds: Self.audioPreparingRetryDelayNs) } catch { return }
                guard let self, !Task.isCancelled, self.generation == nextGeneration, !self.userDisconnected else { return }
                self.retryTask = nil
                self.startConnection(with: retryPairing, displayName: displayName, incrementGeneration: false)
            }
            return
        }

        isConnecting = false
        activePairing = nil
        activeFingerprint = nil
        activeHostLabel = nil
        status = wasConnecting
            ? "Не удалось подключиться"
            : "Соединение закрыто · микрофон выключен"
        errorMessage = message
    }

    private func isCurrent(_ candidate: BridgeClient, _ candidateGeneration: UInt64) -> Bool {
        generation == candidateGeneration && client === candidate
    }
}
