import AVFoundation
import SwiftUI
import UIKit
import VisionKit

/// Semantic palette shared with Android (`MainActivity.java`) and Windows (`design_tokens.py`, REQ-039).
private enum BrandTheme {
    static let background = Color(red: 16 / 255, green: 24 / 255, blue: 21 / 255)      // #101815
    static let surface = Color(red: 27 / 255, green: 41 / 255, blue: 34 / 255)         // #1B2922
    static let control = Color(red: 36 / 255, green: 57 / 255, blue: 46 / 255)         // #24392E
    static let border = Color(red: 54 / 255, green: 81 / 255, blue: 68 / 255)          // #365144
    static let text = Color(red: 235 / 255, green: 245 / 255, blue: 240 / 255)         // #EBF5F0
    static let muted = Color(red: 164 / 255, green: 185 / 255, blue: 174 / 255)        // #A4B9AE
    static let accent = Color(red: 128 / 255, green: 232 / 255, blue: 186 / 255)       // #80E8BA
    static let accentText = Color(red: 16 / 255, green: 32 / 255, blue: 25 / 255)      // #102019
    static let warning = Color(red: 246 / 255, green: 166 / 255, blue: 150 / 255)      // #F6A696
    static let errorSurface = Color(red: 42 / 255, green: 24 / 255, blue: 22 / 255)
    static let disabled = Color(red: 35 / 255, green: 52 / 255, blue: 43 / 255)        // #23342B
    static let disabledText = Color(red: 131 / 255, green: 152 / 255, blue: 139 / 255) // #83988B
}

struct ContentView: View {
    @ObservedObject var model: BridgeModel
    @FocusState private var isLinkFieldFocused: Bool
    @State private var showingScanner = false
    @State private var showingFullScreenPreview = false
    @State private var fullScreenZoomResetToken = 0
    @State private var cameraAuth = AVCaptureDevice.authorizationStatus(for: .video)
    @State private var scannerNotice: String?
    @State private var laptopPendingDelete: SavedLaptop?

    private var activeSession: Bool {
        model.isConnected || model.isConnecting
    }

    var body: some View {
        ScrollView {
            ZStack {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if isLinkFieldFocused {
                            dismissKeyboard()
                        }
                    }

                VStack(alignment: .leading, spacing: 16) {
                    header
                    statusCard
                    if let error = model.errorMessage {
                        errorBanner(error)
                    }
                    if model.isConnected {
                        microphoneCard
                        screenCard
                    }
                    if !activeSession {
                        pairingCard
                    }
                    footer
                }
                .padding(20)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(
            BrandTheme.background
                .ignoresSafeArea()
                .onTapGesture {
                    if isLinkFieldFocused {
                        dismissKeyboard()
                    }
                }
        )
        .tint(BrandTheme.accent)
        .preferredColorScheme(.dark)
        .safeAreaInset(edge: .bottom) {
            if activeSession {
                sessionFooter
            }
        }
        .sheet(isPresented: $showingScanner) {
            scannerSheet
                .preferredColorScheme(.dark)
        }
        .fullScreenCover(isPresented: $showingFullScreenPreview) {
            fullScreenPreviewOverlay
        }
        .onChange(of: model.isScreenPreviewActive) { isActive in
            if !isActive {
                showingFullScreenPreview = false
            }
        }
        .onChange(of: model.isConnected) { connected in
            if !connected {
                showingFullScreenPreview = false
            }
        }
        .alert(
            "Удалить ноутбук?",
            isPresented: Binding(
                get: { laptopPendingDelete != nil },
                set: { if !$0 { laptopPendingDelete = nil } }
            ),
            presenting: laptopPendingDelete
        ) { laptop in
            Button("Удалить", role: .destructive) {
                model.removeLaptop(laptop)
                laptopPendingDelete = nil
            }
            Button("Отмена", role: .cancel) {
                laptopPendingDelete = nil
            }
        } message: { laptop in
            Text("Удалить «\(laptop.name)» из сохранённых? Чтобы подключить его снова, понадобится QR-код.")
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("ТЕЛЕФОН И НОУТБУК · ОДНО ПОДКЛЮЧЕНИЕ")
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(BrandTheme.accent)

            HStack(spacing: 12) {
                Image("Logo")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 32, height: 32)
                    .padding(4)
                    .background(BrandTheme.surface, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(BrandTheme.border, lineWidth: 1)
                    )
                    .accessibilityHidden(true)

                Text("RemonteVoice")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(BrandTheme.text)
            }

            Text("Говорите с телефона. Слушайте ноутбук в наушниках.")
                .font(.system(size: 14))
                .foregroundStyle(BrandTheme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 4)
    }

    // MARK: - Session status card

    private var statusCaption: String {
        if model.isConnected { return "● СЕАНС АКТИВЕН" }
        if model.isConnecting { return "● ПОДКЛЮЧЕНИЕ…" }
        if model.isStandbyConnected { return "● ОЖИДАНИЕ ПОДКЛЮЧЕНИЯ" }
        return "● СЕАНС НЕ АКТИВЕН"
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(statusCaption)
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.7)
                .foregroundStyle((activeSession || model.isStandbyConnected) ? BrandTheme.accent : BrandTheme.muted)

            Text(model.status)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(BrandTheme.text)
                .fixedSize(horizontal: false, vertical: true)

            Text(model.activeHostLabel ?? "Одна локальная сеть с ПК")
                .font(.system(size: 13))
                .foregroundStyle(BrandTheme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(BrandTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(BrandTheme.border, lineWidth: 1)
        )
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(BrandTheme.warning)
                .font(.system(size: 16))
                .padding(.top, 1)

            Text(message)
                .font(.system(size: 13))
                .foregroundStyle(BrandTheme.warning)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                model.errorMessage = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(BrandTheme.muted)
                    .padding(4)
            }
            .accessibilityLabel("Закрыть сообщение об ошибке")
        }
        .padding(14)
        .background(BrandTheme.errorSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(BrandTheme.warning.opacity(0.6), lineWidth: 1)
        )
    }

    // MARK: - Pairing card

    private var pairingCard: some View {
        brandCard(title: "Подключить ноутбук") {
            VStack(alignment: .leading, spacing: 14) {
                Text(model.laptops.isEmpty
                     ? "Откройте RemonteVoice на ноутбуке и отсканируйте QR-код. После подключения здесь появится сохранённый ноутбук."
                     : "Сохранённые ноутбуки. Подключитесь в одно нажатие или отсканируйте QR-код нового ноутбука.")
                    .font(.system(size: 14))
                    .foregroundStyle(BrandTheme.muted)

                if !model.laptops.isEmpty {
                    VStack(spacing: 10) {
                        ForEach(model.laptops) { laptop in
                            savedLaptopRow(laptop)
                        }
                    }
                }

                brandButton(
                    "Сканировать QR-код",
                    systemImage: "qrcode.viewfinder",
                    style: model.laptops.isEmpty ? .primary : .secondary
                ) {
                    openScanner()
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Или вставьте ссылку сопряжения")
                        .font(.system(size: 13))
                        .foregroundStyle(BrandTheme.muted)

                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(BrandTheme.control)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(isLinkFieldFocused ? BrandTheme.accent : BrandTheme.border, lineWidth: 1)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .onTapGesture {
                                isLinkFieldFocused = true
                            }

                        TextField(
                            "remontevoice://pair?…",
                            text: $model.linkInput,
                            prompt: Text("remontevoice://pair?…").foregroundColor(BrandTheme.disabledText)
                        )
                        .focused($isLinkFieldFocused)
                        .submitLabel(.go)
                        .onSubmit {
                            dismissKeyboard()
                            if !model.linkInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                model.connectFromInput()
                            }
                        }
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .font(.system(size: 14, design: .monospaced))
                        .foregroundStyle(BrandTheme.text)
                        .padding(12)
                    }

                    HStack(spacing: 10) {
                        brandButton("Из буфера", systemImage: "doc.on.clipboard", style: .secondary, expandWidth: false) {
                            pastePairingLink()
                        }
                        brandButton("Подключиться", systemImage: "arrow.right.circle", style: .secondary) {
                            dismissKeyboard()
                            model.connectFromInput()
                        }
                        .disabled(model.linkInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
    }

    private func savedLaptopRow(_ laptop: SavedLaptop) -> some View {
        let trimmedName = laptop.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let rowTitle = (trimmedName.isEmpty || trimmedName == "Ноутбук" || trimmedName == "ПК" || trimmedName == "Компьютер")
            ? "ПК · \(laptop.lastIP)"
            : trimmedName
        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .center, spacing: 8) {
                    Text(rowTitle)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(BrandTheme.text)

                    Spacer(minLength: 4)

                    if laptop.standbyEnabled {
                        Text(model.isStandbyConnected ? "● Ждёт" : "Ожидание")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(model.isStandbyConnected ? BrandTheme.accentText : BrandTheme.muted)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                model.isStandbyConnected ? BrandTheme.accent : BrandTheme.surface,
                                in: Capsule()
                            )
                    }
                }

                Text(laptopDetailText(laptop))
                    .font(.system(size: 13))
                    .foregroundStyle(BrandTheme.muted)
            }

            HStack(spacing: 10) {
                brandButton("Подключиться", systemImage: "play.fill", style: .primary, minHeight: 46) {
                    dismissKeyboard()
                    model.connect(to: laptop)
                }
                brandButton("Удалить", systemImage: "trash", style: .surface, minHeight: 46, expandWidth: false) {
                    dismissKeyboard()
                    laptopPendingDelete = laptop
                }
            }

            Rectangle()
                .fill(BrandTheme.border.opacity(0.6))
                .frame(height: 1)

            Toggle(isOn: Binding(
                get: { laptop.standbyEnabled },
                set: { enabled in
                    dismissKeyboard()
                    model.setStandbyEnabled(for: laptop, enabled: enabled)
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ждать подключения с ноутбука")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(BrandTheme.text)
                    Text(laptop.standbyEnabled && model.isStandbyConnected
                         ? "Ноутбук может запустить сеанс сам, пока открыт экран"
                         : "Пока RemonteVoice открыт на экране")
                        .font(.system(size: 12))
                        .foregroundStyle(laptop.standbyEnabled && model.isStandbyConnected ? BrandTheme.accent : BrandTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(BrandTheme.accent)
        }
        .padding(14)
        .background(BrandTheme.control, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(BrandTheme.border, lineWidth: 1)
        )
    }

    // MARK: - Microphone card

    private var microphoneCard: some View {
        brandCard(title: "Микрофон телефона") {
            VStack(alignment: .leading, spacing: 14) {
                Text("Звук ноутбука → телефон")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(BrandTheme.accent)

                brandButton(
                    model.isChangingMicrophone
                        ? "Подтверждение…"
                        : (model.microphoneEnabled ? "Выключить микрофон" : "Включить микрофон"),
                    systemImage: model.microphoneEnabled ? "mic.slash.fill" : "mic.fill",
                    style: model.microphoneEnabled ? .warning : .primary,
                    minHeight: 62
                ) {
                    model.setMicrophoneEnabled(!model.microphoneEnabled)
                }
                .disabled(!model.isConnected || model.isChangingMicrophone)

                Text("Микрофон включается только по вашему нажатию. Звук ноутбука работает и с выключенным микрофоном. Для разговора используйте наушники.")
                    .font(.system(size: 13))
                    .foregroundStyle(BrandTheme.muted)
            }
        }
    }

    // MARK: - Screen preview card

    private var screenCard: some View {
        brandCard(title: "Экран ноутбука") {
            VStack(alignment: .leading, spacing: 14) {
                if model.isScreenPreviewActive {
                    if let screenImage = model.screenImage {
                        Image(uiImage: screenImage)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: 240)
                            .background(Color.black)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(BrandTheme.border, lineWidth: 1)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .onTapGesture {
                                showingFullScreenPreview = true
                            }

                        brandButton("На весь экран", systemImage: "arrow.up.left.and.arrow.down.right", style: .secondary) {
                            showingFullScreenPreview = true
                        }
                    } else if model.isScreenLoading {
                        HStack(spacing: 10) {
                            ProgressView()
                                .tint(BrandTheme.accent)
                            Text(model.screenStatusMessage ?? "Загрузка экрана ноутбука…")
                                .font(.system(size: 13))
                                .foregroundStyle(BrandTheme.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 8)
                    }
                } else {
                    Text(model.screenStatusMessage ?? "Смотрите экран подключённого ноутбука здесь или откройте на весь экран.")
                        .font(.system(size: 13))
                        .foregroundStyle(model.screenStatusMessage != nil ? BrandTheme.warning : BrandTheme.muted)
                }

                brandButton(
                    model.isScreenPreviewActive ? "Скрыть экран ноутбука" : "Показать экран ноутбука",
                    systemImage: model.isScreenPreviewActive ? "eye.slash" : "display",
                    style: .secondary
                ) {
                    if model.isScreenPreviewActive {
                        showingFullScreenPreview = false
                    }
                    model.toggleScreenPreview()
                }
                .disabled(!model.isConnected)
            }
        }
    }

    // MARK: - Footer & Disconnect Bar

    private var footer: some View {
        Text("Прямое соединение внутри локальной сети. Звук и изображение не записываются.")
            .font(.system(size: 12))
            .foregroundStyle(BrandTheme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 2)
    }

    private var sessionFooter: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Завершить сеанс и вернуть звук на ноутбук")
                .font(.system(size: 12))
                .foregroundStyle(BrandTheme.muted)

            brandButton("Отключиться", systemImage: "stop.circle", style: .secondary) {
                model.disconnect()
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity)
        .background(BrandTheme.surface)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(BrandTheme.border)
                .frame(height: 1)
        }
    }

    // MARK: - Scanner sheet

    @ViewBuilder
    private var scannerSheet: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                BrandTheme.background.ignoresSafeArea()
                scannerContent
                if let scannerNotice {
                    Text(scannerNotice)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(BrandTheme.text)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(BrandTheme.surface.opacity(0.94), in: Capsule())
                        .overlay(Capsule().stroke(BrandTheme.warning, lineWidth: 1))
                        .padding(.top, 16)
                        .padding(.horizontal, 20)
                }
            }
            .navigationTitle("Сканирование QR")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { showingScanner = false }
                        .foregroundStyle(BrandTheme.accent)
                }
            }
            .task {
                await prepareCameraPermission()
            }
        }
    }

    @ViewBuilder
    private var scannerContent: some View {
        switch cameraAuth {
        case .authorized:
            if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                LinkScanner(
                    validatePayload: { payload in
                        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard let url = URL(string: trimmed) else { return false }
                        return (try? PairingInfo.parse(pairingLink: url)) != nil
                    },
                    onPayload: { payload in
                        showingScanner = false
                        scannerNotice = nil
                        _ = model.applyPayload(payload)
                    },
                    onInvalidCode: {
                        scannerNotice = "Это не QR-код RemonteVoice. Наведите камеру на QR в окне ноутбука."
                    },
                    onError: { message in
                        showingScanner = false
                        model.errorMessage = message
                    }
                )
                .ignoresSafeArea()
            } else {
                scannerUnavailable(
                    title: "Сканер недоступен",
                    description: "Камера для сканирования QR сейчас недоступна. Вставьте ссылку из буфера обмена на главном экране.",
                    showSettings: false
                )
            }
        case .notDetermined:
            VStack(spacing: 14) {
                ProgressView()
                    .tint(BrandTheme.accent)
                Text("Запрос доступа к камере…")
                    .font(.system(size: 15))
                    .foregroundStyle(BrandTheme.muted)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .denied, .restricted:
            scannerUnavailable(
                title: "Нет доступа к камере",
                description: "Разрешите RemonteVoice доступ к камере в Настройках iPhone или вставьте ссылку из буфера обмена.",
                showSettings: true
            )
        @unknown default:
            scannerUnavailable(
                title: "Сканер недоступен",
                description: "Отсканируйте QR-код камерой iPhone или вставьте ссылку из буфера обмена.",
                showSettings: false
            )
        }
    }

    private func scannerUnavailable(title: String, description: String, showSettings: Bool) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "camera")
                .font(.system(size: 40))
                .foregroundStyle(BrandTheme.accent)
            Text(title)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(BrandTheme.text)
            Text(description)
                .font(.system(size: 14))
                .foregroundStyle(BrandTheme.muted)
                .multilineTextAlignment(.center)
            if showSettings {
                brandButton("Открыть настройки", systemImage: "gearshape", style: .primary) {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Building blocks

    private enum ButtonTone {
        case primary
        case secondary
        case surface
        case warning
    }

    private func brandCard<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(BrandTheme.text)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(BrandTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(BrandTheme.border, lineWidth: 1)
        )
    }

    private func brandButton(
        _ title: String,
        systemImage: String,
        style: ButtonTone,
        minHeight: CGFloat = 52,
        expandWidth: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            BrandButtonLabel(
                title: title,
                systemImage: systemImage,
                style: style,
                minHeight: minHeight,
                expandWidth: expandWidth
            )
        }
        .buttonStyle(.plain)
    }

    private struct BrandButtonLabel: View {
        @Environment(\.isEnabled) private var isEnabled
        let title: String
        let systemImage: String
        let style: ButtonTone
        let minHeight: CGFloat
        let expandWidth: Bool

        private var backgroundColor: Color {
            guard isEnabled else { return BrandTheme.disabled }
            switch style {
            case .primary: return BrandTheme.accent
            case .secondary: return BrandTheme.control
            case .surface: return BrandTheme.surface
            case .warning: return BrandTheme.warning
            }
        }

        private var foregroundColor: Color {
            guard isEnabled else { return BrandTheme.disabledText }
            switch style {
            case .primary, .warning: return BrandTheme.accentText
            case .secondary, .surface: return BrandTheme.text
            }
        }

        private var borderColor: Color? {
            guard isEnabled else { return BrandTheme.border.opacity(0.5) }
            switch style {
            case .primary, .warning: return nil
            case .secondary, .surface: return BrandTheme.border
            }
        }

        var body: some View {
            Label(title, systemImage: systemImage)
                .font(.system(size: 16, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundStyle(foregroundColor)
                .padding(.horizontal, 12)
                .frame(maxWidth: expandWidth ? .infinity : nil, minHeight: minHeight)
                .fixedSize(horizontal: !expandWidth, vertical: false)
                .background(backgroundColor, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    if let borderColor {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(borderColor, lineWidth: 1)
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private var fullScreenPreviewOverlay: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()

            if let screenImage = model.screenImage {
                ZoomableScreenImageView(
                    image: screenImage,
                    resetToken: fullScreenZoomResetToken
                )
                .ignoresSafeArea()
            } else {
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(BrandTheme.accent)
                    Text("Ожидание кадра с ноутбука…")
                        .font(.system(size: 14))
                        .foregroundStyle(BrandTheme.muted)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            HStack {
                Spacer()
                HStack(spacing: 10) {
                    Button {
                        fullScreenZoomResetToken &+= 1
                    } label: {
                        Text("Вписать")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(BrandTheme.text)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(BrandTheme.surface.opacity(0.9), in: Capsule())
                            .overlay(Capsule().stroke(BrandTheme.border, lineWidth: 1))
                    }

                    Button {
                        showingFullScreenPreview = false
                    } label: {
                        Text("Свернуть")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(BrandTheme.accentText)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(BrandTheme.accent, in: Capsule())
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(false)
    }

    private func dismissKeyboard() {
        isLinkFieldFocused = false
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func openScanner() {
        dismissKeyboard()
        scannerNotice = nil
        cameraAuth = AVCaptureDevice.authorizationStatus(for: .video)
        showingScanner = true
    }

    private func prepareCameraPermission() async {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        cameraAuth = status
        if status == .notDetermined {
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            cameraAuth = granted ? .authorized : .denied
        }
    }

    private func pastePairingLink() {
        dismissKeyboard()
        guard let text = UIPasteboard.general.string,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            model.errorMessage = "Буфер обмена пуст."
            return
        }
        model.linkInput = text.trimmingCharacters(in: .whitespacesAndNewlines)
        _ = model.applyPayload(text)
    }

    private func laptopDetailText(_ laptop: SavedLaptop) -> String {
        guard laptop.lastConnectedAt > 0 else {
            return "Был подключён ранее · \(laptop.lastIP)"
        }
        let date = Date(timeIntervalSince1970: laptop.lastConnectedAt)
        let calendar = Calendar.current
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        let prefix: String
        if calendar.isDateInToday(date) {
            formatter.dateFormat = "HH:mm"
            prefix = "Был подключён сегодня в \(formatter.string(from: date))"
        } else if calendar.isDateInYesterday(date) {
            formatter.dateFormat = "HH:mm"
            prefix = "Был подключён вчера в \(formatter.string(from: date))"
        } else {
            formatter.dateFormat = "d MMM в HH:mm"
            prefix = "Был подключён \(formatter.string(from: date))"
        }
        return "\(prefix) · \(laptop.lastIP)"
    }
}

private final class ZoomContainerScrollView: UIScrollView {
    var onLayout: ((CGSize) -> Void)?

    override func layoutSubviews() {
        super.layoutSubviews()
        onLayout?(bounds.size)
    }
}

private struct ZoomableScreenImageView: UIViewRepresentable {
    let image: UIImage
    let resetToken: Int

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> ZoomContainerScrollView {
        let scrollView = ZoomContainerScrollView()
        scrollView.backgroundColor = .black
        scrollView.minimumZoomScale = 1.0
        scrollView.maximumZoomScale = 5.0
        scrollView.bouncesZoom = true
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.decelerationRate = .fast
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.delegate = context.coordinator

        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.isUserInteractionEnabled = false
        scrollView.addSubview(imageView)

        let coordinator = context.coordinator
        coordinator.scrollView = scrollView
        coordinator.imageView = imageView
        scrollView.onLayout = { [weak coordinator, weak scrollView] size in
            guard let coordinator, let scrollView else { return }
            coordinator.layoutIfNeeded(boundsSize: size, in: scrollView)
        }

        let doubleTap = UITapGestureRecognizer(
            target: coordinator,
            action: #selector(Coordinator.handleDoubleTap(_:))
        )
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)
        return scrollView
    }

    func updateUIView(_ scrollView: ZoomContainerScrollView, context: Context) {
        context.coordinator.update(image: image, resetToken: resetToken, in: scrollView)
    }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        weak var scrollView: ZoomContainerScrollView?
        weak var imageView: UIImageView?
        private var lastImageSize: CGSize = .zero
        private var lastBoundsSize: CGSize = .zero
        private var lastResetToken: Int = -1

        func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            imageView
        }

        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            centerImage(in: scrollView)
        }

        func layoutIfNeeded(boundsSize: CGSize, in scrollView: ZoomContainerScrollView) {
            guard boundsSize != lastBoundsSize, let image = imageView?.image else { return }
            applyLayout(imageSize: image.size, boundsSize: boundsSize, animated: false, in: scrollView)
        }

        func update(image: UIImage, resetToken: Int, in scrollView: ZoomContainerScrollView) {
            guard let imageView else { return }
            imageView.image = image
            let imageSize = image.size
            let boundsSize = scrollView.bounds.size
            let aspectChanged = imageSize != lastImageSize
            let resetRequested = resetToken != lastResetToken
            if aspectChanged || resetRequested || boundsSize != lastBoundsSize {
                lastResetToken = resetToken
                applyLayout(
                    imageSize: imageSize,
                    boundsSize: boundsSize,
                    animated: resetRequested,
                    in: scrollView
                )
            }
        }

        private func applyLayout(
            imageSize: CGSize,
            boundsSize: CGSize,
            animated: Bool,
            in scrollView: UIScrollView
        ) {
            guard let imageView,
                  boundsSize.width > 0, boundsSize.height > 0,
                  imageSize.width > 0, imageSize.height > 0 else {
                return
            }
            lastImageSize = imageSize
            lastBoundsSize = boundsSize
            scrollView.setZoomScale(1.0, animated: animated)
            let scale = min(boundsSize.width / imageSize.width, boundsSize.height / imageSize.height)
            let fitted = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
            imageView.frame = CGRect(origin: .zero, size: fitted)
            scrollView.contentSize = fitted
            centerImage(in: scrollView)
        }

        private func centerImage(in scrollView: UIScrollView) {
            guard let imageView else { return }
            let boundsSize = scrollView.bounds.size
            let frameSize = imageView.frame.size
            let horizontal = max(0, (boundsSize.width - frameSize.width) * 0.5)
            let vertical = max(0, (boundsSize.height - frameSize.height) * 0.5)
            scrollView.contentInset = UIEdgeInsets(top: vertical, left: horizontal, bottom: vertical, right: horizontal)
        }

        @objc func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
            guard let scrollView, let imageView else { return }
            if scrollView.zoomScale > 1.05 {
                scrollView.setZoomScale(1.0, animated: true)
            } else {
                let point = recognizer.location(in: imageView)
                let targetScale: CGFloat = 2.5
                let width = scrollView.bounds.width / targetScale
                let height = scrollView.bounds.height / targetScale
                let rect = CGRect(
                    x: point.x - width * 0.5,
                    y: point.y - height * 0.5,
                    width: width,
                    height: height
                )
                scrollView.zoom(to: rect, animated: true)
            }
        }
    }
}
