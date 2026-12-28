Prism 0.3.0 brings much faster on-device dictation, a quicker search field and three new commands.

**Dictation**

- Add Cohere Transcribe 2 Nano and Cohere Transcribe 2 as local models. They run on a speech engine inside Prism, so they need no Homebrew or whisper.cpp. On an M4 Mac with 100 Korean test clips, Nano made fewer errors than Whisper Large v3 Turbo Q5 and finished in about 0.24 s instead of 2.3 s per clip.
- Load the model while you speak, so the text arrives sooner after you stop.
- Say why speech refinement was skipped, for example when no text model is chosen. Before, the original text was inserted without a word.
- Ask refinement models for low reasoning effort, so refined text arrives sooner. List current speech models first.
- Whisper models keep working as before. Your current model is not changed; choose the new one in Settings → Dictation → Change model.

**New commands**

- Ask AI by Voice: speak a question and it opens in AI Chat as a draft. Nothing is sent until you press Return.
- Today’s Note: open or start the note for today.
- Type a color such as `#ff8800`, `rgb(255, 136, 0)` or `hsl(32, 100%, 50%)` to see it and copy it as HEX, RGB, HSL or SwiftUI.

**Improvements**

- Fix slow typing right after opening Prism, and in long AI chats.
- Sort AI models by newest and show release and shutdown dates.

Download the universal DMG or ZIP for Apple Silicon and Intel Macs running macOS 14 or later. The existing code-signing identity and updater key are preserved. This release is not Apple notarized; first installations may require System Settings → Privacy & Security → Open Anyway.

Validation covers the native and release-script test suites, rendered screens, the signed speech engine on recorded Korean clips on Apple Silicon, and the updater's archive and signature checks on the packaged app. The speech engine was only started, not timed, on the Intel build, and dictation with a live microphone was not part of these checks.
