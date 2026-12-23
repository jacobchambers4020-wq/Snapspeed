import Foundation
import SwiftUI
import AVFoundation
import Vision
import NaturalLanguage
import ImageIO
import Translation

struct TranslationJob: Identifiable {
    let id = UUID()
    let source: String
    let target: String
    let text: String
    let prepareOnly: Bool
    var sourceLanguage: Locale.Language { .init(identifier: source) }
    var targetLanguage: Locale.Language { .init(identifier: target) }
}

struct LanguageChoice: Identifiable, Hashable {
    let id: String
    var name: String { Locale.current.localizedString(forIdentifier: id) ?? id }
}

enum TextRecognition {
    static func recognize(_ data: Data, preferredLanguage: String?) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = preferredLanguage == nil
        if let preferredLanguage {
            let languages = try request.supportedRecognitionLanguages()
            let base = preferredLanguage.split(separator: "-").first
            if let match = languages.first(where: { $0 == preferredLanguage })
                ?? languages.first(where: { $0.split(separator: "-").first == base }) {
                request.recognitionLanguages = [match]
            } else {
                request.automaticallyDetectsLanguage = true
            }
        }
        let orientation: CGImagePropertyOrientation
        if let imageSource = CGImageSourceCreateWithData(data as CFData, nil),
           let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil) as? [CFString: Any],
           let value = properties[kCGImagePropertyOrientation] as? UInt32,
           let valid = CGImagePropertyOrientation(rawValue: value) {
            orientation = valid
        } else { orientation = .up }
        try VNImageRequestHandler(data: data, orientation: orientation, options: [:]).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }

    static func detect(_ text: String) -> (String, Double)? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let language = recognizer.dominantLanguage,
              language != .undetermined,
              let confidence = recognizer.languageHypotheses(withMaximum: 1)[language] else { return nil }
        return (language.rawValue, confidence)
    }
}

@MainActor
final class ReaderModel: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published var original = ""
    @Published var translated = ""
    @Published var sourceOverride = "auto"
    @Published var detectedLanguage: String?
    @Published var detectedConfidence = 0.0
    @Published var target = "en"
    @Published var languages: [LanguageChoice] = []
    @Published var sourceChoices: [LanguageChoice] = []
    @Published var autoRead = UserDefaults.standard.object(forKey: "autoRead") as? Bool ?? true {
        didSet { UserDefaults.standard.set(autoRead, forKey: "autoRead"); if !autoRead { stop() } }
    }
    @Published var speed = UserDefaults.standard.object(forKey: "readingSpeed") as? Double ?? 1.0 {
        didSet { UserDefaults.standard.set(speed, forKey: "readingSpeed") }
    }
    @Published var scanStatus = "Take a photo or open an image to begin."
    @Published var speechStatus = "Ready to read."
    @Published var offlineStatus = "Select languages to check offline availability."
    @Published var translationStatus = ""
    @Published var isScanning = false
    @Published var isSpeaking = false
    @Published var isPaused = false
    @Published var job: TranslationJob?
    private var scanID = UUID()
    private var offlineCheckID = UUID()
    private let synthesizer = AVSpeechSynthesizer()
    private var currentUtterance: AVSpeechUtterance?
    private var lastLiveText = ""

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    var source: String? { sourceOverride == "auto" ? detectedLanguage : sourceOverride }
    var detectionLabel: String {
        guard let detectedLanguage else { return "Not detected yet" }
        let name = Locale.current.localizedString(forIdentifier: detectedLanguage) ?? detectedLanguage
        return detectedConfidence < 0.55 ? "\(name) (uncertain)" : name
    }

    func loadLanguages() async {
        let supported = await LanguageAvailability().supportedLanguages
        let targetIds = Set(supported.map(\.minimalIdentifier))
        languages = targetIds.map { LanguageChoice(id: $0) }.sorted { $0.name < $1.name }
        if !languages.contains(where: { $0.id == target }) {
            target = languages.first?.id ?? "en"
        }
        let speechIds = AVSpeechSynthesisVoice.speechVoices().map(\.language)
        let visionIds = (try? VNRecognizeTextRequest().supportedRecognitionLanguages()) ?? []
        let all = targetIds.union(speechIds).union(visionIds)
        sourceChoices = all.map { LanguageChoice(id: $0) }.sorted { $0.name < $1.name }
        await refreshOfflineStatus()
    }

    func scan(_ data: Data) async {
        let token = UUID()
        scanID = token
        isScanning = true
        scanStatus = "Recognizing text on your iPhone…"
        let language = sourceOverride == "auto" ? nil : sourceOverride
        do {
            let text = try await Task.detached(priority: .userInitiated) {
                try TextRecognition.recognize(data, preferredLanguage: language)
            }.value
            guard scanID == token else { return }
            isScanning = false
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                scanStatus = "No words found. Try a clear, well-lit image."
                return
            }
            ingest(text, speak: autoRead)
            scanStatus = "Scan complete. You can edit the recognized words."
        } catch {
            guard scanID == token else { return }
            isScanning = false
            scanStatus = "Could not recognize this image. Try another photo."
        }
    }

    func ingest(_ text: String, speak: Bool) {
        original = text
        let detected = TextRecognition.detect(text)
        detectedLanguage = detected?.0
        detectedConfidence = detected?.1 ?? 0
        invalidateTranslation()
        if speak { readOriginal() }
        Task { await refreshOfflineStatus() }
    }

    func editOriginal(_ text: String) { ingest(text, speak: false) }

    func changeSource(_ language: String) {
        sourceOverride = language
        invalidateTranslation()
        Task { await refreshOfflineStatus() }
    }

    func changeTarget(_ language: String) {
        target = language
        invalidateTranslation()
        Task { await refreshOfflineStatus() }
    }

    private func invalidateTranslation() {
        job = nil
        translated = ""
        translationStatus = ""
    }

    func clear() {
        scanID = UUID()
        isScanning = false
        stop()
        ingest("", speak: false)
        scanStatus = "Take a photo or open an image to begin."
    }

    func beginLive() { lastLiveText = "" }
    func acceptLive(_ text: String) {
        let normalized = text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        guard !normalized.isEmpty, normalized != lastLiveText else { return }
        lastLiveText = normalized
        ingest(text, speak: autoRead)
        scanStatus = "Live text captured."
    }

    func refreshOfflineStatus() async {
        let token = UUID()
        offlineCheckID = token
        guard let source else {
            offlineStatus = "Scan text or choose a source language to check availability."
            return
        }
        if Locale.Language(identifier: source).minimalIdentifier == Locale.Language(identifier: target).minimalIdentifier {
            offlineStatus = "Same language — no translation download needed."
            return
        }
        offlineStatus = "Checking downloaded languages…"
        let status = await LanguageAvailability().status(from: Locale.Language(identifier: source), to: Locale.Language(identifier: target))
        guard offlineCheckID == token else { return }
        switch status {
        case .installed: offlineStatus = "Ready to translate offline."
        case .supported: offlineStatus = "Download this language pair for offline translation."
        case .unsupported: offlineStatus = "Apple Translate does not support this language pair."
        @unknown default: offlineStatus = "Language availability could not be determined."
        }
    }

    func startTranslation(prepareOnly: Bool = false) {
        guard let source else {
            translationStatus = "Select a source language or scan a longer sentence."
            return
        }
        if !prepareOnly && original.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            translationStatus = "Scan or enter text first."
            return
        }
        if Locale.Language(identifier: source).minimalIdentifier == Locale.Language(identifier: target).minimalIdentifier {
            if !prepareOnly {
                translated = original
                translationStatus = "Both languages are the same."
                if autoRead { readTranslation() }
            } else { translationStatus = "No download required for the same language." }
            return
        }
        translationStatus = prepareOnly ? "Checking language download…" : "Preparing translation…"
        job = TranslationJob(source: source, target: target, text: original, prepareOnly: prepareOnly)
    }

    func execute(_ pending: TranslationJob, session: TranslationSession) async {
        guard job?.id == pending.id else { return }
        do {
            let availability = await LanguageAvailability().status(from: pending.sourceLanguage, to: pending.targetLanguage)
            guard job?.id == pending.id, !Task.isCancelled else { return }
            guard availability != .unsupported else {
                translationStatus = "This language pair isn't supported by Apple translation."
                job = nil
                return
            }
            if pending.prepareOnly {
                try await session.prepareTranslation()
                guard job?.id == pending.id, !Task.isCancelled else { return }
                translationStatus = "Language preparation complete. Check offline status below."
            } else {
                let response = try await session.translate(pending.text)
                guard job?.id == pending.id, !Task.isCancelled else { return }
                translated = response.targetText
                translationStatus = "Translation ready."
                if autoRead { readTranslation() }
            }
        } catch {
            guard job?.id == pending.id, !Task.isCancelled else { return }
            translationStatus = "Translation or download could not finish. Check the language pair and connection, then retry."
        }
        job = nil
        await refreshOfflineStatus()
    }

    func cancelTranslation() {
        job = nil
        translationStatus = "Cancelled."
    }

    func readOriginal() {
        guard let source else {
            speechStatus = "Choose the text language first."
            return
        }
        speak(original, language: source)
    }
    func readTranslation() { speak(translated, language: target) }

    func speak(_ text: String, language: String) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            speechStatus = "No text to read."
            return
        }
        let base = language.split(separator: "-").first
        let available = AVSpeechSynthesisVoice.speechVoices()
        guard let voice = AVSpeechSynthesisVoice(language: language)
                ?? available.first(where: { $0.language.split(separator: "-").first == base }) else {
            speechStatus = "No installed voice for this language. Add one in iPhone Accessibility settings."
            return
        }
        stop()
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            speechStatus = "Audio session could not start."
            return
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = min(AVSpeechUtteranceMaximumSpeechRate, max(AVSpeechUtteranceMinimumSpeechRate, AVSpeechUtteranceDefaultSpeechRate * Float(speed)))
        currentUtterance = utterance
        isSpeaking = true
        isPaused = false
        speechStatus = "Reading aloud…"
        synthesizer.speak(utterance)
    }

    func pauseResume() {
        guard isSpeaking else { return }
        if isPaused {
            if synthesizer.continueSpeaking() { isPaused = false; speechStatus = "Reading aloud…" }
        } else if synthesizer.pauseSpeaking(at: .immediate) {
            isPaused = true
            speechStatus = "Paused."
        }
    }

    func stop() {
        currentUtterance = nil
        synthesizer.stopSpeaking(at: .immediate)
        isSpeaking = false
        isPaused = false
        speechStatus = "Ready to read."
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    private func finished(_ utterance: AVSpeechUtterance) {
        guard currentUtterance === utterance else { return }
        currentUtterance = nil
        isSpeaking = false
        isPaused = false
        speechStatus = "Finished reading."
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.finished(utterance) }
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.finished(utterance) }
    }
}
