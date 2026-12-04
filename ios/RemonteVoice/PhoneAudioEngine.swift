import AVFAudio
import Foundation

final class PhoneAudioEngine {
    var onFatalError: ((String) -> Void)?

    private var engine = AVAudioEngine()
    private var player = AVAudioPlayerNode()
    private let targetFormat = AVAudioFormat(
        commonFormat: .pcmFormatFloat32,
        sampleRate: 48_000,
        channels: 2,
        interleaved: false
    )!
    private var playerAttached = false
    private var captureInstalled = false
    private var microphoneHandler: ((Data) -> Void)?
    private var converter: AVAudioConverter?
    private var pendingSamples: [Float] = []
    private var scheduledFrames = 0
    private var playbackGeneration: UInt64 = 0
    private var sessionConfigured = false
    private var interrupted = false
    private var stopped = false
    private var observers: [NSObjectProtocol] = []
    private let eventQueue = DispatchQueue(label: "dev.remontevoice.audio-events")
    private let lock = NSRecursiveLock()
    // Never held across an AVAudioEngine/player call. Completion callbacks do
    // not wait for the configuration lock that native stop may itself await.
    private let playbackCounterLock = NSLock()

    deinit {
        removeObservers()
    }

    func startPlayback() throws {
        lock.lock()
        defer { lock.unlock() }
        guard !stopped else { throw CancellationError() }
        do {
            // One category for the whole connection. Switching between playback
            // and play-and-record restarts the engine and used to fail with
            // AVAudioEngineGraph error 2003329396 when the microphone was muted.
            try configureSession()
            installObserversLocked()
            try startEngineIfNeeded()
        } catch {
            stopLocked()
            throw error
        }
    }

    // Permission does not mutate an engine or the shared audio session. The
    // session owner must recheck its identity/cancellation after this await.
    static func requestMicrophonePermission() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    func startMicrophone(onFrame: @escaping (Data) -> Void) throws {
        lock.lock()
        defer { lock.unlock() }
        guard !stopped else { throw CancellationError() }
        guard !captureInstalled else { return }

        do {
            resetPlaybackLocked()
            try installMicrophoneTapLocked(handler: onFrame)
            try startEngine()
        } catch {
            let startupError = error
            removeCaptureLocked()
            do {
                try recoverPlaybackLocked()
            } catch {
                stopLocked()
                throw PhoneAudioError.playbackRecoveryFailed
            }
            throw startupError
        }
    }

    func stopMicrophoneAndReturnToPlayback() throws {
        lock.lock()
        defer { lock.unlock() }
        guard !stopped else { throw CancellationError() }
        guard captureInstalled else { return }
        do {
            engine.stop()
            player.stop()
            removeCaptureLocked()
            try startEngineIfNeeded()
        } catch {
            do {
                try recoverPlaybackLocked()
            } catch {
                stopLocked()
                throw PhoneAudioError.playbackRecoveryFailed
            }
        }
    }

    func playSystemFrame(_ payload: Data) throws {
        let bytesPerFrame = MemoryLayout<Float>.size * 2
        guard payload.count == 480 * bytesPerFrame else {
            throw PairingError.invalidAudioFrame
        }

        lock.lock()
        defer { lock.unlock() }
        guard !stopped else { throw CancellationError() }
        if interrupted { return }

        let frameCount = payload.count / bytesPerFrame
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: targetFormat,
            frameCapacity: AVAudioFrameCount(frameCount)
        ) else {
            throw PairingError.invalidAudioFrame
        }
        buffer.frameLength = AVAudioFrameCount(frameCount)
        guard let channels = buffer.floatChannelData else {
            throw PairingError.invalidAudioFrame
        }

        payload.withUnsafeBytes { rawBuffer in
            let samples = rawBuffer.bindMemory(to: Float.self)
            for frame in 0..<frameCount {
                channels[0][frame] = samples[frame * 2]
                channels[1][frame] = samples[frame * 2 + 1]
            }
        }

        if !engine.isRunning {
            try startEngineIfNeeded()
        }
        playbackCounterLock.lock()
        let discardPlaybackBacklog = scheduledFrames > 48_000 / 3
        if discardPlaybackBacklog {
            playbackGeneration &+= 1
            scheduledFrames = 0
        }
        playbackCounterLock.unlock()
        if discardPlaybackBacklog {
            player.stop()
            player.play()
        }
        playbackCounterLock.lock()
        scheduledFrames += frameCount
        let generation = playbackGeneration
        playbackCounterLock.unlock()
        player.scheduleBuffer(buffer) { [weak self] in
            guard let self else { return }
            self.playbackCounterLock.lock()
            if self.playbackGeneration == generation {
                self.scheduledFrames = max(0, self.scheduledFrames - frameCount)
            }
            self.playbackCounterLock.unlock()
        }
    }

    func stop() {
        lock.lock()
        defer { lock.unlock() }
        guard !stopped else { return }
        stopped = true
        onFatalError = nil
        stopLocked()
    }

    private func installMicrophoneTapLocked(handler: @escaping (Data) -> Void) throws {
        let input = engine.inputNode
        let sourceFormat = input.outputFormat(forBus: 0)
        guard sourceFormat.sampleRate > 0,
              let converter = AVAudioConverter(from: sourceFormat, to: monoFormat) else {
            throw PairingError.invalidAudioFrame
        }
        self.microphoneHandler = handler
        self.converter = converter
        pendingSamples.removeAll(keepingCapacity: true)

        input.installTap(onBus: 0, bufferSize: 480, format: sourceFormat) { [weak self] buffer, _ in
            self?.convertMicrophoneBuffer(buffer, onFrame: handler)
        }
        captureInstalled = true
    }

    private func resetPlaybackLocked() {
        playbackCounterLock.lock()
        playbackGeneration &+= 1
        scheduledFrames = 0
        playbackCounterLock.unlock()
        engine.stop()
        player.stop()
    }

    private func stopLocked() {
        removeObservers()
        resetPlaybackLocked()
        removeCaptureLocked()
        if sessionConfigured {
            try? AVAudioSession.sharedInstance().setActive(
                false,
                options: .notifyOthersOnDeactivation
            )
            sessionConfigured = false
        }
    }

    private func removeCaptureLocked() {
        if captureInstalled {
            engine.inputNode.removeTap(onBus: 0)
            captureInstalled = false
        }
        microphoneHandler = nil
        converter = nil
        pendingSamples.removeAll(keepingCapacity: false)
    }

    /// Builds a new engine and player after a failed restart or hardware route change.
    /// Reattaches the microphone tap if capture was active.
    private func recoverPlaybackLocked() throws {
        let activeMicHandler = captureInstalled ? microphoneHandler : nil
        resetPlaybackLocked()
        if captureInstalled {
            engine.inputNode.removeTap(onBus: 0)
            captureInstalled = false
            converter = nil
            pendingSamples.removeAll(keepingCapacity: false)
        }
        if playerAttached {
            engine.detach(player)
            playerAttached = false
        }
        engine = AVAudioEngine()
        player = AVAudioPlayerNode()
        try configureSession()
        if let activeMicHandler {
            try installMicrophoneTapLocked(handler: activeMicHandler)
        }
        try startEngineIfNeeded()
    }

    private var monoFormat: AVAudioFormat {
        AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 1, interleaved: false)!
    }

    private func configureSession() throws {
        let session = AVAudioSession.sharedInstance()
        sessionConfigured = true
        try session.setPreferredSampleRate(48_000)
        try? session.setPreferredIOBufferDuration(0.01)
        try session.setCategory(
            .playAndRecord,
            mode: .default,
            options: [.defaultToSpeaker, .allowBluetoothA2DP]
        )
        try session.setActive(true)
    }

    private func startEngine() throws {
        if !playerAttached {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: targetFormat)
            playerAttached = true
        }
        engine.prepare()
        try engine.start()
        if !player.isPlaying {
            player.play()
        }
    }

    private func startEngineIfNeeded() throws {
        if !engine.isRunning {
            try startEngine()
        } else if playerAttached, !player.isPlaying {
            player.play()
        }
    }

    private func installObserversLocked() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        let interrupt = center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: nil
        ) { [weak self] notification in
            let typeRaw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionsRaw = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            self?.eventQueue.async {
                self?.handleInterruption(typeRaw: typeRaw, optionsRaw: optionsRaw)
            }
        }
        let configChange = center.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: nil,
            queue: nil
        ) { [weak self] notification in
            let sender = notification.object as AnyObject?
            self?.eventQueue.async {
                self?.handleConfigurationChange(sender: sender)
            }
        }
        observers = [interrupt, configChange]
    }

    private func removeObservers() {
        let active = observers
        observers.removeAll()
        for token in active {
            NotificationCenter.default.removeObserver(token)
        }
    }

    private func handleInterruption(typeRaw: UInt?, optionsRaw: UInt) {
        guard let typeRaw,
              let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else {
            return
        }
        var fatalCallback: ((String) -> Void)?
        lock.lock()
        guard !stopped, sessionConfigured else {
            lock.unlock()
            return
        }
        switch type {
        case .began:
            interrupted = true
            playbackCounterLock.lock()
            playbackGeneration &+= 1
            scheduledFrames = 0
            playbackCounterLock.unlock()
            engine.pause()
            player.pause()
        case .ended:
            interrupted = false
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
            if options.contains(.shouldResume) {
                do {
                    try recoverPlaybackLocked()
                } catch {
                    fatalCallback = onFatalError
                    onFatalError = nil
                    stopped = true
                    stopLocked()
                }
            }
        @unknown default:
            break
        }
        lock.unlock()
        if let fatalCallback {
            fatalCallback(PhoneAudioError.playbackRecoveryFailed.localizedDescription)
        }
    }

    private func handleConfigurationChange(sender: AnyObject?) {
        var fatalCallback: ((String) -> Void)?
        lock.lock()
        guard !stopped, sessionConfigured, !interrupted, sender === engine else {
            lock.unlock()
            return
        }
        do {
            try recoverPlaybackLocked()
        } catch {
            fatalCallback = onFatalError
            onFatalError = nil
            stopped = true
            stopLocked()
        }
        lock.unlock()
        if let fatalCallback {
            fatalCallback(PhoneAudioError.playbackRecoveryFailed.localizedDescription)
        }
    }

    private func convertMicrophoneBuffer(
        _ inputBuffer: AVAudioPCMBuffer,
        onFrame: @escaping (Data) -> Void
    ) {
        // Native stop/removeTap may wait for a render callback to finish. The
        // tap must never wait for their configuration lock: drop this buffer.
        guard lock.try() else { return }
        defer { lock.unlock() }
        guard !stopped, captureInstalled, let converter else { return }
        if inputBuffer.format.sampleRate == 48_000,
           inputBuffer.format.channelCount == 1,
           inputBuffer.format.commonFormat == .pcmFormatFloat32,
           let monoSamples = inputBuffer.floatChannelData?[0],
           inputBuffer.frameLength > 0 {
            appendMonoSamplesAndEmit(monoSamples, count: Int(inputBuffer.frameLength), onFrame: onFrame)
            return
        }
        guard let output = AVAudioPCMBuffer(
                pcmFormat: monoFormat,
                frameCapacity: AVAudioFrameCount(
                    ceil(Double(inputBuffer.frameLength) * 48_000 / inputBuffer.format.sampleRate) + 16
                )
              ) else { return }

        var conversionError: NSError?
        var suppliedInput = false
        let status = converter.convert(to: output, error: &conversionError) { _, inputStatus in
            guard !suppliedInput else {
                inputStatus.pointee = .noDataNow
                return nil
            }
            suppliedInput = true
            inputStatus.pointee = .haveData
            return inputBuffer
        }
        guard status != .error,
              let monoSamples = output.floatChannelData?[0],
              output.frameLength > 0 else { return }

        appendMonoSamplesAndEmit(monoSamples, count: Int(output.frameLength), onFrame: onFrame)
    }

    private func appendMonoSamplesAndEmit(
        _ monoSamples: UnsafePointer<Float>,
        count: Int,
        onFrame: (Data) -> Void
    ) {
        pendingSamples.append(contentsOf: UnsafeBufferPointer(start: monoSamples, count: count))
        while pendingSamples.count >= 480 {
            let packetSamples = Array(pendingSamples.prefix(480))
            pendingSamples.removeFirst(480)
            let packet = packetSamples.withUnsafeBytes { Data($0) }
            onFrame(packet)
        }
    }
}

enum PhoneAudioError: LocalizedError {
    case playbackRecoveryFailed

    var errorDescription: String? {
        "Не удалось восстановить звук iPhone. Соединение закрыто для возврата звука ноутбуку."
    }
}
