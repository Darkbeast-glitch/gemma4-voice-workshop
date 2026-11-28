# Gemma 4 Offline Voice

Starter project for the **Gemma 4 Offline Voice** educational AI workshop. Build a mobile voice assistant in Flutter powered by **Gemma 4 E2B** and local text-to-speech (`flutter_tts`) for **Android** and **iPhone**:

- **Track A — On-Device Offline (Android & iPhone):** Runs `gemma-4-E2B-it.litertlm` directly on your phone's GPU/CPU via `flutter_edge_ai` + `flutter_edge_ai_litertlm` (works in Airplane Mode).
- **Track B — Backend Fallback (Older iPhones / Windows-only iPhone Users / Web):** Connects the same Flutter app to `backend/server.py` + Ollama `gemma4:e2b` if you cannot sideload or run the 2.59 GB model on-device.

> **Following on the Web?** If you don't have a phone handy, you can follow along in your browser using the workshop web link (`https://colab.research.google.com/notebook#fileId=https%3A//huggingface.co/litert-community/gemma-4-E2B-it-litert-lm.ipynb` or `flutter run -d chrome`) with **Backend (Fallback)** mode.

---

## Prerequisites

- **All participants:** Flutter SDK installed (or managed via FVM)
- **Track A (Android):** Android 8.0+ (API 26+) phone with USB Debugging enabled, `adb`, and `gemma-4-E2B-it.litertlm`
- **Track A (iPhone):** iPhone (8 GB+ RAM recommended, e.g., iPhone 15 Pro / 16+) + Mac with Xcode, and `gemma-4-E2B-it.litertlm`
- **Track B (Backend Fallback):** [Ollama](https://ollama.com) + Python 3 (or the presenter's shared Backend URL)

---

## Track A: On-Device Offline (Android & iPhone)

### 1. Install dependencies

```bash
flutter pub get
```

### 2. Push `gemma-4-E2B-it.litertlm` onto your phone

- **Android (via ADB):**

  ```bash
  adb push gemma-4-E2B-it.litertlm /data/local/tmp/gemma-4-E2B-it.litertlm
  ```

- **iPhone (via Finder File Sharing — `UIFileSharingEnabled` is already enabled in `ios/Runner/Info.plist`):**
  1. Run `flutter run` once so the app is installed on your iPhone.
  2. Connect your iPhone to your Mac via USB and open **Finder → iPhone → Files → gemma4_offline_voice** (or **Apple Devices** on Windows).
  3. Drag `gemma-4-E2B-it.litertlm` into the app's folder.

### 3. Run the app

```bash
flutter run
```

### 4. Complete the 3 Workshop Exercises in `lib/main.dart`

- **TODO 1 (`main`)**: Initialize `FlutterEdgeAi` and register `LiteRtLmEngine()`.
- **TODO 2 (`_loadGemmaModel`)**: Call `_resolveOnDeviceModelPath()` (picks `/data/local/tmp/` on Android and `Documents/` on iPhone), mount the `.litertlm` bundle with `.fromFile(modelPath)`, and activate it on GPU (`maxTokens: 512`).
- **TODO 3 (`_generateAndSpeak`)**: Create a chat session, stream generated tokens live into the UI, speak the completed response with `FlutterTts`, and close the chat session in `finally`.

---

## Track B: Backend Fallback (Optional)

If an iPhone participant is on Windows/Linux (no Xcode), has an older 4–6 GB RAM iPhone, or wants to follow on the Web, switch the top toggle to **Backend (Fallback)**:

1. **Pull Gemma 4 E2B in Ollama & start the backend** (no `pip install` needed):

   ```bash
   ollama pull gemma4:e2b
   python3 backend/server.py
   ```

   _(If teaching online, expose port `8000` with `ngrok http 8000` or `cloudflared tunnel --url http://localhost:8000` and share the URL.)_

2. **Connect in the app**: Enter the Backend URL (e.g., `http://<YOUR_LAN_IP>:8000` or the presenter's tunnel URL), tap **Connect**, then tap **Generate & Speak**.
