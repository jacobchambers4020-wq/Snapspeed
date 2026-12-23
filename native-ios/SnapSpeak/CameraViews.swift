import SwiftUI
import UIKit
import VisionKit
import AVFoundation

struct PhotoCamera: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    var onImage: (Data) -> Void
    var onError: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let controller = UIImagePickerController()
        controller.sourceType = .camera
        controller.cameraCaptureMode = .photo
        controller.delegate = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    @MainActor final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: PhotoCamera
        init(_ parent: PhotoCamera) { self.parent = parent }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            parent.dismiss()
            guard let image = info[.originalImage] as? UIImage, let data = image.jpegData(compressionQuality: 0.9) else {
                parent.onError("The captured photo could not be loaded.")
                return
            }
            parent.onImage(data)
        }
    }
}

struct LiveScanner: UIViewControllerRepresentable {
    let sourceOverride: String
    let onText: (String) -> Void
    let onError: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let supported = DataScannerViewController.supportedTextRecognitionLanguages
        let preferred: [String]
        if sourceOverride == "auto" {
            preferred = []
        } else {
            let base = sourceOverride.split(separator: "-").first
            preferred = supported.filter { $0 == sourceOverride || $0.split(separator: "-").first == base }
        }
        let dataType: DataScannerViewController.RecognizedDataType = preferred.isEmpty ? .text() : .text(languages: preferred)
        let scanner = DataScannerViewController(recognizedDataTypes: [dataType],
            qualityLevel: .balanced, recognizesMultipleItems: true,
            isHighFrameRateTrackingEnabled: false, isPinchToZoomEnabled: true,
            isGuidanceEnabled: true, isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        // The main queue call allows the controller to finish attaching before scanning.
        DispatchQueue.main.async {
            do { try scanner.startScanning() }
            catch { onError("Live camera is unavailable. Try a still photo.") }
        }
        return scanner
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {
        context.coordinator.parent = self
    }

    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) {
        coordinator.pending?.cancel()
        controller.stopScanning()
    }

    @MainActor final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var parent: LiveScanner
        var pending: Task<Void, Never>?
        private var candidate = ""
        private var lastEmitted = ""

        init(_ parent: LiveScanner) { self.parent = parent }

        private func receive(_ items: [RecognizedItem]) {
            let text = items.compactMap { item -> String? in
                if case .text(let recognized) = item { return recognized.transcript }
                return nil
            }.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            guard text != candidate else { return }
            candidate = text
            pending?.cancel()
            guard !text.isEmpty, text != lastEmitted else { return }
            pending = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(900))
                guard let self, !Task.isCancelled, self.candidate == text else { return }
                self.lastEmitted = text
                self.parent.onText(text)
            }
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) { receive(allItems) }
        func dataScanner(_ dataScanner: DataScannerViewController, didUpdate updatedItems: [RecognizedItem], allItems: [RecognizedItem]) { receive(allItems) }
        func dataScanner(_ dataScanner: DataScannerViewController, didRemove removedItems: [RecognizedItem], allItems: [RecognizedItem]) { receive(allItems) }
        func dataScanner(_ dataScanner: DataScannerViewController, becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
            pending?.cancel()
            parent.onError("Live scanning stopped. Check camera permissions or try a photo.")
        }
    }
}
