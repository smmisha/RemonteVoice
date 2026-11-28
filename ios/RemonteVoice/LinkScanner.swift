import SwiftUI
import VisionKit

/// In-app QR scanner for the pairing link. The host shows the link as a QR code;
/// the phone reads it here instead of leaving the app for the Camera.
struct LinkScanner: UIViewControllerRepresentable {
    let validatePayload: (String) -> Bool
    let onPayload: (String) -> Void
    let onInvalidCode: () -> Void
    let onError: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true
        )
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {
        guard !context.coordinator.handled, !controller.isScanning else { return }
        do {
            try controller.startScanning()
        } catch {
            if !context.coordinator.reportedStartError {
                context.coordinator.reportedStartError = true
                onError("Не удалось запустить сканер камеры. Вставьте ссылку из буфера обмена.")
            }
        }
    }

    static func dismantleUIViewController(
        _ uiViewController: DataScannerViewController,
        coordinator: Coordinator
    ) {
        if uiViewController.isScanning {
            uiViewController.stopScanning()
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(
            validatePayload: validatePayload,
            onPayload: onPayload,
            onInvalidCode: onInvalidCode
        )
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        private let validatePayload: (String) -> Bool
        private let onPayload: (String) -> Void
        private let onInvalidCode: () -> Void
        var handled = false
        var reportedStartError = false
        private var lastInvalidAt: Date = .distantPast

        init(
            validatePayload: @escaping (String) -> Bool,
            onPayload: @escaping (String) -> Void,
            onInvalidCode: @escaping () -> Void
        ) {
            self.validatePayload = validatePayload
            self.onPayload = onPayload
            self.onInvalidCode = onInvalidCode
        }

        func dataScanner(
            _ dataScanner: DataScannerViewController,
            didAdd addedItems: [RecognizedItem],
            allItems: [RecognizedItem]
        ) {
            guard !handled else { return }
            for item in addedItems {
                guard case let .barcode(barcode) = item,
                      let payload = barcode.payloadStringValue,
                      !payload.isEmpty else { continue }
                if validatePayload(payload) {
                    handled = true
                    dataScanner.stopScanning()
                    onPayload(payload)
                    return
                }
                let now = Date()
                if now.timeIntervalSince(lastInvalidAt) > 2.0 {
                    lastInvalidAt = now
                    onInvalidCode()
                }
            }
        }
    }
}
