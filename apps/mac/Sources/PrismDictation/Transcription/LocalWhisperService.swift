import PrismKit
// Adapted from Whisp. Copyright (c) 2026 Whisp contributors. MIT; see Resources/LICENSE-Whisp.txt.
import Foundation

/// Serializes launch and cancellation. No pipe that can fill while awaiting exit.
private final class WhisperProcess: @unchecked Sendable {
    let process = Process()
    private let lock = NSLock()
    private var cancelled = false

    func launch() throws {
        lock.lock(); defer { lock.unlock() }
        if cancelled { throw CancellationError() }
        try process.run()
    }

    func cancel() {
        lock.lock(); defer { lock.unlock() }
        cancelled = true
        guard process.isRunning else { return }
        process.terminate()
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) { [self] in
            lock.lock(); defer { lock.unlock() }
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
    }
}

struct LocalTranscript: Equatable, Sendable {
    var text: String
    /// Speech after this text was not transcribed.
    var isPartial = false
}

/// Runs `whisper-cli`, or the bundled engine with the same options, on a WAV file and reads its `.txt` output.
struct LocalWhisperService: Sendable {
    private static let partialExitCode: Int32 = 4

    /// Transcribes a moment of silence, so a model's files and GPU programs are loaded before real speech arrives.
    /// The first run after an install, update or restart otherwise adds several seconds to a transcription.
    static func warmUp(executableURL: URL, modelURL: URL) async {
        let audio = FileManager.default.temporaryDirectory.appending(path: "prism-warm-up-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: audio) }
        guard (try? silence.write(to: audio)) != nil else { return }
        _ = try? await LocalWhisperService().transcribe(audioURL: audio, executableURL: executableURL, modelURL: modelURL, language: "auto", prompt: "")
    }

    /// One second of 16 kHz mono 16-bit silence as a WAV file.
    static let silence: Data = {
        func bytes(_ value: UInt32, _ count: Int) -> [UInt8] { (0..<count).map { UInt8(truncatingIfNeeded: value >> (8 * $0)) } }
        let size: UInt32 = 32_000
        var data = Data("RIFF".utf8) + bytes(36 + size, 4) + Data("WAVEfmt ".utf8) + bytes(16, 4)
        data += bytes(1, 2) + bytes(1, 2) + bytes(16_000, 4) + bytes(32_000, 4) + bytes(2, 2) + bytes(16, 2)
        return data + Data("data".utf8) + bytes(size, 4) + Data(count: Int(size))
    }()

    func transcribe(audioURL: URL, executableURL: URL, modelURL: URL, language: String, prompt: String) async throws -> LocalTranscript {
        let output = audioURL.deletingPathExtension().appendingPathExtension("transcript")
        let textURL = output.appendingPathExtension("txt")
        defer { try? FileManager.default.removeItem(at: textURL) }
        let child = WhisperProcess()
        child.process.executableURL = executableURL
        child.process.standardOutput = FileHandle.nullDevice
        child.process.standardError = FileHandle.nullDevice
        child.process.arguments = ["-m", modelURL.path, "-f", audioURL.path, "-l", language, "-otxt", "-of", output.path, "-np"]
            + (prompt.isEmpty ? [] : ["--prompt", prompt])
        let code: Int32 = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                child.process.terminationHandler = { process in continuation.resume(returning: process.terminationStatus) }
                do { try child.launch() } catch { continuation.resume(throwing: error) }
            }
        } onCancel: { child.cancel() }
        try Task.checkCancellation()
        // The bundled engine exits with 4 when it stopped early but kept the text so far.
        guard code == 0 || code == Self.partialExitCode else {
            throw DictationError(String(localized: "Local transcription failed. Check the executable and model.", bundle: .module.prismLocalized))
        }
        guard let size = try? textURL.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 1_048_576,
              let text = try? String(contentsOf: textURL, encoding: .utf8) else {
            throw DictationError(String(localized: "Could not read the local transcription result.", bundle: .module.prismLocalized))
        }
        return LocalTranscript(text: text, isPartial: code == Self.partialExitCode)
    }
}
