import SwiftUI
import PhotosUI
import AVFoundation
import VisionKit
import Translation
import UIKit

@MainActor
struct ReaderView: View {
    @StateObject private var model = ReaderModel()
    @State private var photo: PhotosPickerItem?
    @State private var showCamera = false
    @State private var showLive = false
    @State private var cameraMessage: String?
    @State private var showHelp = false
    @Environment(\.scenePhase) private var scenePhase
    private let forest = Color(red: 0.07, green: 0.23, blue: 0.20)
    private let mint = Color(red: 0.76, green: 0.94, blue: 0.76)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    captureCard
                    textCard
                    translationCard
                    audioCard
                    offlineCard
                    if let job = model.job {
                        TranslationRunner(job: job, model: model)
                            .id(job.id)
                    }
                }
                .padding(16)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("SnapSpeak")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showHelp = true } label: { Image(systemName: "questionmark.circle") }
                        .accessibilityLabel("Help and privacy")
                }
            }
            .task { await model.loadLanguages() }
            .onChange(of: photo) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        await model.scan(data)
                    } else {
                        model.scanStatus = "Couldn't open that photo. Try another image."
                    }
                    photo = nil
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                PhotoCamera(onImage: { data in Task { await model.scan(data) } },
                            onError: { model.scanStatus = $0 })
                    .ignoresSafeArea()
            }
            .fullScreenCover(isPresented: $showLive, onDismiss: { model.stop() }) {
                liveView
            }
            .alert("Camera unavailable", isPresented: Binding(get: { cameraMessage != nil },
                   set: { if !$0 { cameraMessage = nil } })) {
                Button("OK", role: .cancel) { cameraMessage = nil }
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            } message: { Text(cameraMessage ?? "") }
            .sheet(isPresented: $showHelp) {
                NavigationStack {
                    List {
                        Section("Scan and listen") {
                            Text("Take a photo or select one from your library. Auto-read is on by default. Review and edit recognized words if needed.")
                            Text("For live reading, hold the camera steadily on a block of text. Move to new text when you're ready.")
                            Text("Short sentences and handwriting may cause recognition or language detection errors. Choose a source language manually if needed.")
                        }
                        Section("Offline and privacy") {
                            Text("Text recognition and language identification run on your iPhone. Translation uses Apple's on-device translation framework; download supported languages while online.")
                            Text("Some voices need an initial download. Available languages and voices differ by device. No photos or text are stored by SnapSpeak or sent to a separate translation service.")
                        }
                    }
                    .navigationTitle("How to use SnapSpeak")
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showHelp = false } } }
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await model.refreshOfflineStatus() } }
                if phase == .background { model.stop() }
            }
        }
        .tint(Color(red: 0.10, green: 0.42, blue: 0.30))
    }

    private var captureCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Image(systemName: "text.viewfinder").font(.system(size: 29, weight: .semibold))
                Text("Read the world")
                    .font(.title2.bold())
            }
            Text("Scan written words and listen in your language.")
                .font(.subheadline)
            HStack(spacing: 10) {
                Button { openCamera(live: false) } label: {
                    Label("Take photo", systemImage: "camera.fill")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(mint)
                .foregroundStyle(forest)
                .disabled(model.isScanning)
                PhotosPicker(selection: $photo, matching: .images) {
                    Label("Photos", systemImage: "photo.on.rectangle")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .tint(.white)
                .disabled(model.isScanning)
            }
            Button { openCamera(live: true) } label: {
                Label("Live camera reading", systemImage: "viewfinder")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .tint(.white)
            .disabled(model.isScanning)
            Toggle("Automatically read aloud", isOn: $model.autoRead)
                .tint(mint)
                .foregroundStyle(.white)
            HStack(alignment: .top) {
                if model.isScanning { ProgressView().tint(.white) }
                Text(model.scanStatus).font(.footnote)
            }
            .foregroundStyle(.white)
            .accessibilityAddTraits(.updatesFrequently)
        }
        .padding(18)
        .background(forest, in: RoundedRectangle(cornerRadius: 22))
        .foregroundStyle(.white)
    }

    private var textCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Your text").font(.title3.bold())
                Spacer()
                Button(role: .destructive) { model.clear() } label: { Image(systemName: "trash") }
                    .accessibilityLabel("Clear captured text")
            }
            Picker("Text language", selection: Binding(get: { model.sourceOverride }, set: { model.changeSource($0) })) {
                Text("Auto-detect").tag("auto")
                ForEach(model.sourceChoices) { choice in Text(choice.name).tag(choice.id) }
            }
            .pickerStyle(.menu)
            HStack {
                Image(systemName: "globe")
                Text("Detected: \(model.detectionLabel)")
                    .font(.subheadline)
            }
            .foregroundStyle(.secondary)
            editor(Binding(get: { model.original }, set: { model.editOriginal($0) }), label: "Original text", placeholder: "Recognized words will appear here.")
            HStack(spacing: 12) {
                Button { model.readOriginal() } label: { Label("Read original", systemImage: "speaker.wave.2.fill") }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.original.isEmpty)
                Button { UIPasteboard.general.string = model.original } label: { Image(systemName: "doc.on.doc") }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Copy original text")
                    .disabled(model.original.isEmpty)
            }
        }
        .card()
    }

    private var translationCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Translation").font(.title3.bold())
            Picker("Translate to", selection: Binding(get: { model.target }, set: { model.changeTarget($0) })) {
                if !model.languages.contains(where: { $0.id == model.target }) { Text(model.target).tag(model.target) }
                ForEach(model.languages) { choice in Text(choice.name).tag(choice.id) }
            }
            .pickerStyle(.menu)
            HStack {
                Button { model.startTranslation() } label: {
                    Label("Translate", systemImage: "character.book.closed")
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.original.isEmpty || model.job != nil)
                if model.job != nil {
                    ProgressView()
                    Button("Cancel", role: .cancel) { model.cancelTranslation() }
                }
            }
            if !model.translationStatus.isEmpty {
                Text(model.translationStatus).font(.footnote).foregroundStyle(.secondary)
            }
            if !model.translated.isEmpty {
                editor($model.translated, label: "Translation", placeholder: "")
                HStack {
                    Button { model.readTranslation() } label: { Label("Read translation", systemImage: "speaker.wave.2.fill") }
                        .buttonStyle(.borderedProminent)
                    Button { UIPasteboard.general.string = model.translated } label: { Image(systemName: "doc.on.doc") }
                        .buttonStyle(.bordered)
                        .accessibilityLabel("Copy translation")
                }
            }
        }
        .card()
    }

    private var audioCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Listen aloud", systemImage: "waveform").font(.title3.bold())
            Text(model.speechStatus).foregroundStyle(.secondary).font(.subheadline)
            HStack {
                Text("Reading speed")
                Spacer()
                Text(model.speed, format: .number.precision(.fractionLength(1))) + Text("×")
            }
            .font(.subheadline)
            Slider(value: $model.speed, in: 0.5...2.0, step: 0.1)
                .accessibilityLabel("Reading speed")
                .accessibilityValue(Text("\(model.speed, specifier: "%.1f") times"))
            HStack {
                Button { model.pauseResume() } label: {
                    Label(model.isPaused ? "Resume" : "Pause", systemImage: model.isPaused ? "play.fill" : "pause.fill")
                }
                .buttonStyle(.bordered)
                .disabled(!model.isSpeaking)
                Button { model.stop() } label: { Label("Stop", systemImage: "stop.fill") }
                    .buttonStyle(.bordered)
                    .disabled(!model.isSpeaking)
            }
            Text("Speed changes apply the next time you read.").font(.footnote).foregroundStyle(.secondary)
        }
        .card()
    }

    private var offlineCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Offline languages", systemImage: "arrow.down.circle").font(.title3.bold())
            Text(model.offlineStatus).font(.subheadline)
            Button { model.startTranslation(prepareOnly: true) } label: {
                Label("Download selected languages", systemImage: "arrow.down.to.line")
            }
            .buttonStyle(.bordered)
            .disabled(model.source == nil || model.job != nil)
            Button("Check availability") { Task { await model.refreshOfflineStatus() } }
                .font(.subheadline)
            Text("Initial downloads need internet. Recognition, available downloaded translation pairs, and installed speech voices can work offline.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .card()
    }

    private var liveView: some View {
        ZStack(alignment: .top) {
            LiveScanner(sourceOverride: model.sourceOverride,
                        onText: { model.acceptLive($0) },
                        onError: { message in model.scanStatus = message; showLive = false })
                .ignoresSafeArea()
            VStack {
                HStack {
                    Text("Live reading").font(.headline)
                    Spacer()
                    Button("Done") { showLive = false }
                        .fontWeight(.semibold)
                }
                .padding(16)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                Spacer()
                VStack(alignment: .leading, spacing: 12) {
                    Text(model.original.isEmpty ? "Point at printed text and hold steady." : model.original)
                        .font(.body)
                        .lineLimit(5)
                    Toggle("Automatically read aloud", isOn: $model.autoRead)
                    HStack {
                        Button { model.readOriginal() } label: { Label("Read", systemImage: "speaker.wave.2") }
                            .buttonStyle(.borderedProminent)
                        Button { model.stop() } label: { Label("Stop", systemImage: "stop.fill") }
                            .buttonStyle(.bordered)
                    }
                }
                .padding(16)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
            }
            .padding()
        }
    }

    private func editor(_ value: Binding<String>, label: String, placeholder: String) -> some View {
        ZStack(alignment: .topLeading) {
            if value.wrappedValue.isEmpty {
                Text(placeholder).foregroundStyle(.secondary).padding(14)
            }
            TextEditor(text: value)
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(minHeight: 120)
                .accessibilityLabel(label)
        }
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.secondary.opacity(0.25)))
    }

    private func openCamera(live: Bool) {
        Task {
            if live && !DataScannerViewController.isSupported {
                cameraMessage = "Live scanning requires a compatible iPhone. Use a photo instead."
                return
            }
            if !live && !UIImagePickerController.isSourceTypeAvailable(.camera) {
                cameraMessage = "No camera is available. Select a photo from the library instead."
                return
            }
            let status = AVCaptureDevice.authorizationStatus(for: .video)
            let allowed: Bool
            if status == .notDetermined { allowed = await AVCaptureDevice.requestAccess(for: .video) }
            else { allowed = status == .authorized }
            guard allowed else {
                cameraMessage = "Allow SnapSpeak to use the camera in iPhone Settings."
                return
            }
            if live {
                guard DataScannerViewController.isAvailable else {
                    cameraMessage = "Live scanner is temporarily unavailable. Use a photo instead."
                    return
                }
                model.beginLive()
                showLive = true
            } else { showCamera = true }
        }
    }
}

@MainActor
private struct TranslationRunner: View {
    let job: TranslationJob
    @ObservedObject var model: ReaderModel
    @State private var configuration: TranslationSession.Configuration?

    init(job: TranslationJob, model: ReaderModel) {
        self.job = job
        self.model = model
        _configuration = State(initialValue: TranslationSession.Configuration(source: job.sourceLanguage, target: job.targetLanguage))
    }

    var body: some View {
        Color.clear
            .frame(height: 1)
            .accessibilityHidden(true)
            .translationTask(configuration) { session in
                await model.execute(job, session: session)
            }
    }
}

private extension View {
    func card() -> some View {
        padding(16)
            .background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 20))
    }
}
