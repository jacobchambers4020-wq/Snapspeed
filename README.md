# Snapspeed — SnapSpeak

A mobile-first web app that scans printed text from a photo, translates it, and reads it aloud.

## Run locally

No build or API key is needed. Clone or download the repository, then serve its root folder over HTTP:

```sh
python3 -m http.server 8000
```

Open http://localhost:8000 in a browser. On iPhone, host the files on an HTTPS site and open it in Safari. Use Share > Add to Home Screen to create an app shortcut.

## Features

- Take a photo or select one from your photo library.
- Recognize printed text using Tesseract.js and a selected language model.
- Edit the recognized text before translating or listening.
- Translate between the listed languages through MyMemory.
- Read the original and translated text using browser speech synthesis.
- Adjust reading speed and switch automatic reading on or off.

## Limitations and privacy

This is a web prototype, not a native iOS or App Store app. Recognition downloads its engine and language models and runs in the browser. Translation sends text to MyMemory, an external service with service limits; avoid sensitive text. Supported speech voices depend on the device. Safari may require an initial user interaction before automatic playback. Photo accuracy varies with image quality, handwriting, and language. The app does not save uploaded photos or text on a server. The auto-read preference is stored locally in the browser.

## Source files

- `index.html` — interface
- `styles.css` — responsive styles
- `app.js` — OCR, translation, speech and interaction logic
- `icon.png` — app icon

This is the SnapSpeak prototype source, exported without private hosting configuration or credentials.
