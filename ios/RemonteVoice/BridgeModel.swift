import Foundation
import SwiftUI
import UIKit

@MainActor
final class BridgeModel: ObservableObject {
    @Published private(set) var laptops: [SavedLaptop] = []
    @Published private(set) var activeHostLabel: String?
    @Published private(set) var status = "Готов к подключению"
    @Published private(set) var isConnected = false
    @Published private(set) var isConnecting = false
    @Published private(set) var microphoneEnabled = false
    @Published private(set) var isChangingMicrophone = false
    @Published private(set) var isScreenPreviewActive = false
    @Published private(set) var isScreenLoading = false
    @Published private(set) var screenImage: UIImage?
    @Published private(set) var screenStatusMessage: String?
    @Published private(set) var isStandbyConnected = false
    @Published private(set) var standbyLaptopName: String?
    @Published var errorMessage: String?
    @Published var linkInput = ""

    private var client: BridgeClient?
    private var screenClient: ScreenClient?
    private var activeScreenRequestID: Int64?
    private let standbyController = StandbyController()
    private var isSceneActive = true
    private var generation: UInt64 = 0
    private var connectTask: Task<Void, Never>?
    private var microphoneTask: Task<Void, Never>?
    private var resolveTask: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?
    private let addressResolver = LaptopAddressResolver()

    private var activeFingerprint: String?
    private var activePairing: PairingInfo?
    private var activeHostName: String?
    private var audioPreparingAttempt = 0
    private var pendingPreparingRetry = false
    private var userDisconnected = false
    private static let maxAudioPreparingRetries = 5
    private static let audioPreparingRetryDelayNs: UInt64 = 2_500_000_000

    private static func cleanHostDisplayName(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        let generic = Set(["Ноутбук", "ПК", "Компьютер"])
        return generic.contains(trimmed) ? nil : String(trimmed.prefix(64))
    }

    init() {
        laptops = SavedLaptopStore.load()
        syncStandbyState()
    }

    func handleScenePhaseChange(_ phase: ScenePhase) {
        let active = (phase == .active)
        guard active != isSceneActive else {
            syncStandbyState()
            return
        }
        isSceneActive = active
        if !active, isScreenPreviewActive {
            stopScreenPreview()
        }
        syncStandbyState()
    }

    func acceptPairingLink(_ url: URL) {
        do {
            let pairing = try PairingInfo.parse(pairingLink: url)
            disconnect()
            standbyController.stop()
            linkInput = ""
            errorMessage = nil
            audioPreparingAttempt = 0
            pendingPreparingRetry = false
            userDisconnected = false
            // Keep one-time PIN strictly in memory; persist laptop only after auth_ok.
            startConnection(with: pairing, displayName: Self.cleanHostDisplayName(pairing.hostName) ?? "ПК")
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
            errorMessage = "Ключ этого компьютера не найден. Отсканируйте новый QR-код."
            syncStandbyState()
            return
        }
        disconnect()
        standbyController.stop()
        generation &+= 1
        let resolveGeneration = generation
        userDisconnected = false
        audioPreparingAttempt = 0
        pendingPreparingRetry = false
        isConnecting = true
        errorMessage = nil
        let targetName = Self.cleanHostDisplayName(laptop.name)
        activeFingerprint = laptop.fingerprint
        activeHostName = targetName
        activeHostLabel = "\(targetName ?? "ПК") · \(laptop.lastIP)"
        status = targetName != nil
            ? "Поиск «\(targetName!)» в сети…"
            : "Поиск ПК (\(laptop.lastIP)) в сети…"

        resolveTask = Task { [weak self] in
            guard let self else { return }
            let resolvedIP = await self.addressResolver.resolve(laptop: laptop)
            guard !Task.isCancelled, self.generation == resolveGeneration else { return }
            self.resolveTask = nil
            let pairing = PairingInfo(
                host: resolvedIP,
                port: laptop.port,
                fingerprint: laptop.fingerprint,
                pairingPIN: nil,
                hostName: targetName
            )
            self.startConnection(with: pairing, displayName: targetName ?? "ПК", incrementGeneration: false)
        }
    }

    func setStandbyEnabled(for laptop: SavedLaptop, enabled: Bool) {
        if enabled, CredentialStore.load(for: laptop.fingerprint) == nil {
            laptops = SavedLaptopStore.remove(fingerprint: laptop.fingerprint)
            errorMessage = "Ключ этого ноутбука не найден. Отсканируйте новый QR-код."
            syncStandbyState()
            return
        }
        errorMessage = nil
        laptops = SavedLaptopStore.setStandby(fingerprint: laptop.fingerprint, enabled: enabled)
        syncStandbyState()
    }

    func toggleScreenPreview() {
        if isScreenPreviewActive {
            stopScreenPreview()
            return
        }
        guard isConnected, let client, isSceneActive else { return }
        stopScreenPreview()
        isScreenPreviewActive = true
        isScreenLoading = true
        screenStatusMessage = "Запрос экрана ноутбука…"
        screenImage = nil
        guard let reqID = client.requestScreen() else {
            stopScreenPreview(message: "Не удалось запросить экран ноутбука.")
            return
        }
        activeScreenRequestID = reqID
    }

    func stopScreenPreview(message: String? = nil) {
        activeScreenRequestID = nil
        let previousScreen = screenClient
        screenClient = nil
        previousScreen?.close()
        isScreenPreviewActive = false
        isScreenLoading = false
        screenImage = nil
        screenStatusMessage = message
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
        syncStandbyState()
    }

    func disconnect() {
        // Invalidate callbacks before cancelling suspended permission/network work.
        generation &+= 1
        userDisconnected = true
        pendingPreparingRetry = false
        stopScreenPreview()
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
        activeHostName = nil
        activeHostLabel = nil
        status = "Отключено · микрофон выключен"
        syncStandbyState()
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
                let hostTitle = self.activeHostName ?? "ПК"
                self.status = enabled
                    ? "Микрофон включён · \(hostTitle)"
                    : "Подключено к \(hostTitle) · микрофон выключен"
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
        standbyController.stop()
        isStandbyConnected = false
        standbyLaptopName = nil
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
        let cleanDisplay = Self.cleanHostDisplayName(displayName)
        self.activeHostName = cleanDisplay
        self.isConnecting = true
        self.isConnected = false
        self.microphoneEnabled = false
        self.isChangingMicrophone = false
        self.activeHostLabel = "\(cleanDisplay ?? "ПК") · \(pairing.host)"
        self.status = cleanDisplay != nil
            ? "Подключение к \(cleanDisplay!)…"
            : "Подключение к ПК · \(pairing.host)…"

        client.onConnected = { [weak self, weak client] _, hostName in
            guard let self, let client, self.isCurrent(client, currentGeneration) else { return }
            let resolvedName = Self.cleanHostDisplayName(hostName)
                ?? Self.cleanHostDisplayName(displayName)
                ?? "ПК"
            let stored = SavedLaptopStore.remember(
                fingerprint: pairing.fingerprint,
                host: pairing.host,
                port: pairing.port,
                name: resolvedName
            )
            self.laptops = stored
            self.activePairing = PairingInfo(
                host: pairing.host,
                port: pairing.port,
                fingerprint: pairing.fingerprint,
                pairingPIN: nil,
                hostName: resolvedName
            )
            self.activeHostName = resolvedName
            self.audioPreparingAttempt = 0
            self.pendingPreparingRetry = false
            self.isConnecting = false
            self.isConnected = true
            self.microphoneEnabled = false
            self.activeHostLabel = "\(resolvedName) · \(pairing.host)"
            self.status = "Подключено к \(resolvedName) · микрофон выключен"
            self.errorMessage = nil
        }

        client.onMicrophoneState = { [weak self, weak client] enabled in
            guard let self, let client, self.isCurrent(client, currentGeneration) else { return }
            self.microphoneEnabled = enabled
            // Only the matching operation completion clears the switching state.
        }

        client.onScreenOffer = { [weak self, weak client] reqID, ticket in
            guard let self, let client, self.isCurrent(client, currentGeneration) else { return }
            guard self.isScreenPreviewActive,
                  self.activeScreenRequestID == reqID,
                  self.isSceneActive,
                  let activePairing = self.activePairing else {
                return
            }
            let nextScreen = ScreenClient(
                pairing: activePairing,
                ticket: ticket,
                onFrame: { [weak self] image in
                    guard let self, self.isScreenPreviewActive, self.screenClient != nil else { return }
                    self.isScreenLoading = false
                    self.screenStatusMessage = nil
                    self.screenImage = image
                },
                onClosed: { [weak self] message in
                    guard let self else { return }
                    self.stopScreenPreview(message: message)
                }
            )
            self.screenClient = nextScreen
            nextScreen.start()
        }

        client.onScreenError = { [weak self, weak client] reqID, message in
            guard let self, let client, self.isCurrent(client, currentGeneration) else { return }
            guard self.activeScreenRequestID == reqID else { return }
            self.stopScreenPreview(message: message)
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
        stopScreenPreview()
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
        activeHostName = nil
        activeHostLabel = nil
        status = wasConnecting
            ? "Не удалось подключиться"
            : "Соединение закрыто · микрофон выключен"
        errorMessage = message
        syncStandbyState()
    }

    private func syncStandbyState() {
        let targetLaptop = laptops.first(where: { $0.standbyEnabled })
        let shouldRun = isSceneActive
            && !isConnected
            && !isConnecting
            && client == nil
            && resolveTask == nil
            && retryTask == nil
            && targetLaptop != nil

        if !shouldRun {
            isStandbyConnected = false
            standbyLaptopName = nil
            if !isConnected && !isConnecting {
                activeHostLabel = nil
            }
        }

        standbyController.update(
            targetLaptop: targetLaptop,
            shouldRun: shouldRun,
            credentialProvider: { CredentialStore.load(for: $0) },
            deviceID: InstallationIdentity.deviceID(),
            deviceName: InstallationIdentity.deviceName(),
            onAuthenticated: { [weak self] laptop, hostName in
                guard let self else { return }
                let resolvedName = Self.cleanHostDisplayName(hostName)
                    ?? Self.cleanHostDisplayName(laptop.name)
                    ?? "ПК"
                self.laptops = SavedLaptopStore.updateHostInfo(
                    fingerprint: laptop.fingerprint,
                    host: laptop.lastIP,
                    name: resolvedName
                )
                self.isStandbyConnected = true
                self.standbyLaptopName = resolvedName
                if !self.isConnected && !self.isConnecting {
                    self.activeHostLabel = "\(resolvedName) · \(laptop.lastIP)"
                    self.status = "Ожидание подключения от «\(resolvedName)»"
                }
            },
            onDisconnectedRetry: { [weak self] laptop in
                guard let self else { return }
                self.isStandbyConnected = false
                self.standbyLaptopName = nil
                if !self.isConnected && !self.isConnecting && laptop.standbyEnabled {
                    let labelName = Self.cleanHostDisplayName(laptop.name)
                    self.activeHostLabel = "\(labelName ?? "ПК") · \(laptop.lastIP)"
                    self.status = labelName != nil
                        ? "Ожидание «\(labelName!)» в сети…"
                        : "Ожидание ПК (\(laptop.lastIP)) в сети…"
                }
            },
            onStartSession: { [weak self] laptop in
                guard let self else { return }
                self.isStandbyConnected = false
                self.standbyLaptopName = nil
                guard !self.isConnected, !self.isConnecting else { return }
                self.errorMessage = nil
                self.userDisconnected = false
                self.audioPreparingAttempt = 0
                self.pendingPreparingRetry = false
                self.startConnection(
                    with: laptop.pairingInfo(),
                    displayName: Self.cleanHostDisplayName(laptop.name) ?? "ПК"
                )
            },
            onForgotten: { [weak self] laptop, message in
                guard let self else { return }
                self.isStandbyConnected = false
                self.standbyLaptopName = nil
                CredentialStore.remove(for: laptop.fingerprint)
                self.laptops = SavedLaptopStore.remove(fingerprint: laptop.fingerprint)
                self.errorMessage = message
                if !self.isConnected && !self.isConnecting {
                    self.activeHostLabel = nil
                    self.status = "Готов к подключению"
                }
            },
            onFatalStop: { [weak self] laptop, code, message in
                guard let self else { return }
                self.isStandbyConnected = false
                self.standbyLaptopName = nil
                if code == 4001 {
                    self.laptops = SavedLaptopStore.setStandby(fingerprint: laptop.fingerprint, enabled: false)
                }
                self.errorMessage = message
                if !self.isConnected && !self.isConnecting {
                    self.activeHostLabel = nil
                    self.status = "Готов к подключению"
                }
            }
        )
    }

    private func isCurrent(_ candidate: BridgeClient, _ candidateGeneration: UInt64) -> Bool {
        generation == candidateGeneration && client === candidate
    }
}
