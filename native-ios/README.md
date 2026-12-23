# SnapSpeak for iPhone

Native SwiftUI prototype, iOS 18 or later. This folder is independent of the working web version at the repository root.

## Development milestones

1. Native iPhone app: SwiftUI, PhotosPicker, camera photo capture, editable OCR text, voice playback, adjustable reading speed, translation and app icon.
2. Automatic language recognition: Apple Vision OCR with automatic language detection and NaturalLanguage classification of recognized text. A manual source override is available.
3. Live camera reader: VisionKit Data Scanner on compatible devices, with live text, a 900ms stabilization delay, deduplication and automatic speech.
4. Offline support: OCR and language detection use the device; translation uses the Apple Translation framework. Check language availability and prepare downloads before going offline. Reading uses available device voices.

## Open on a Mac

1. Use Xcode 16 or newer and the iOS 18 SDK or newer. Clone the repository and open `native-ios/SnapSpeak.xcodeproj`.
2. Select the SnapSpeak scheme and a physical iPhone. In the target's Signing & Capabilities, choose your Apple developer team. Change the bundle identifier if the placeholder is already taken.
3. Build and run. Approve camera permission when prompted. For a test without a camera, select a photo from the library.
4. Translation and live scanning need real-device testing. Download the relevant supported pair while connected and test again in airplane mode.

## Test checklist (not yet executed on Xcode or iPhone)

- Build and run in Xcode; check Dynamic Type and VoiceOver.
- Scan English, Spanish, French and other supported printed text, including a rotated image.
- Confirm the detected language; select a manual language when recognition is uncertain.
- Verify automatic read, speed, pause/resume, stop, copy and manual playback.
- Open live camera, hold on a sentence, move to different text; verify repeated detections don't constantly restart speech.
- Deny camera permission; confirm that photo import still works.
- Translate between a supported pair. Test declining a language download and cancelling a translation.
- Download a supported source and target pair; switch to airplane mode and confirm OCR, translation and installed voice playback.
- Verify error handling for unsupported language pairs, low-quality images, and absent speech voices.

## Limitations and privacy

This is source code for an initial prototype, not an installed or signed app. Apple frameworks have differing language and hardware support. VisionKit's automatic live scanner prioritizes the user's preferred languages; use a source override when needed. Very short or mixed-language text can be misclassified. Installed translation models and voices are required for offline use; initial downloads need internet. The native app does not use MyMemory or a third-party cloud OCR service. Apple may collect non-content framework telemetry. Only the user's auto-read and speed preferences are stored by SnapSpeak. Translation packs are managed by iOS. The app remains foreground-focused; background audio is not enabled.

The Xcode project requires a build and hardware test before distribution. App Store release additionally needs signing, a developer account, privacy disclosures and App Review. No access tokens or hosting secrets are included.
