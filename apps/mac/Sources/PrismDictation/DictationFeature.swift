import PrismCore
import PrismKit
import SwiftUI

/// Dictation: recording, transcription, overlay and text insertion.
public enum DictationFeature {
    public static let settingsPaneID = "dictation"
    public static let askAICommandID = "prism:ask-ai-voice"

    /// Opens the AI chat with spoken text. The app shell sets it, so the modules do not import each other;
    /// the command is hidden without it.
    @MainActor public static var onAskAI: ((String) -> Void)?

    @MainActor
    public static func make(context: any PrismContext) -> FeatureContribution {
        let service = DictationService(paths: context.paths, context: context)
        return FeatureContribution(
            providers: [DictationCommandsProvider(service: service, context: context)],
            settingsPanes: [
                SettingsPane(id: settingsPaneID, title: String(localized: "Dictation", bundle: .module.prismLocalized), systemImage: "mic", order: 30,
                             keywords: ["Current model", "Dictation enhancement", "Refine speech", "Structure prompt", "Default action",
                                        "Waveform overlay", "Spoken language", "Recognition hints and vocabulary", "Permissions", "Dictation Recovery"]
                                 .map { String(localized: String.LocalizationValue($0), bundle: .module.prismLocalized) } + ["Whisper", "whisper.cpp", "STT"]) {
                    DictationSettingsView(service: service)
                },
            ],
            notchWidgets: [NotchWidget(id: "dictation", title: String(localized: "Dictation", bundle: .module.prismLocalized), systemImage: "mic",
                                       activity: { service.controller.busy ? DictationNotchView.title(service.controller.phase) : nil },
                                       compactContent: { AnyView(DictationCompactView(controller: service.controller)) }) { [weak context] dismiss in
                DictationNotchView(service: service, dismiss: dismiss, settings: { [weak context] in
                    dismiss()
                    context?.openSettings(paneID: settingsPaneID)
                })
            }],
            start: { service.start() }
        )
    }
}

/// The two launcher commands. Their IDs match the Tauri app, so saved command shortcuts keep working.
@MainActor
final class DictationCommandsProvider: PaletteProvider {
    let id = "dictation"
    private let service: DictationService
    private weak var context: (any PrismContext)?

    init(service: DictationService, context: any PrismContext) {
        self.service = service
        self.context = context
    }

    func results(for query: String) async -> [PaletteItem] {
        let recording = service.controller.phase == .recording
        let section = String(localized: "Productivity", bundle: .module.prismLocalized)
        var items = [
            PaletteItem(
                candidate: SearchCandidate(
                    id: CommandShortcutsFile.dictationCommand,
                    title: String(localized: "Dictation", bundle: .module.prismLocalized),
                    subtitle: String(localized: "Start recording · Run again to transcribe and insert", bundle: .module.prismLocalized),
                    section: section,
                    keywords: ["dictation", "whisp", "voice", "speech", "transcribe", "음성", "받아쓰기", "녹음", "전사"]),
                icon: .symbol("mic.fill", tint: .red),
                accessory: String(localized: "Command", bundle: .module.prismLocalized),
                actions: [
                    PaletteAction(id: "toggle-dictation",
                                  title: recording ? String(localized: "Finish Dictation", bundle: .module.prismLocalized) : String(localized: "Start Dictation", bundle: .module.prismLocalized),
                                  systemImage: recording ? "stop.circle" : "mic") { [service] in
                        service.toggle()
                        return .dismiss
                    },
                    settingsAction,
                ]),
            PaletteItem(
                candidate: SearchCandidate(
                    id: CommandShortcutsFile.promptCommand,
                    title: String(localized: "Structure prompt", bundle: .module.prismLocalized),
                    subtitle: String(localized: "Speak to create a clear prompt · Run again to insert", bundle: .module.prismLocalized),
                    section: section,
                    keywords: ["dictation", "prompt", "프롬프트", "정리", "음성"]),
                icon: .symbol("wand.and.stars", tint: .purple),
                accessory: String(localized: "Command", bundle: .module.prismLocalized),
                actions: [
                    PaletteAction(id: "toggle-dictation-prompt", title: String(localized: "Structure prompt", bundle: .module.prismLocalized),
                                  systemImage: "wand.and.stars") { [service] in
                        service.toggle(.prompt)
                        return .dismiss
                    },
                    settingsAction,
                ]),
        ]
        if DictationFeature.onAskAI != nil {
            let title = String(localized: "Ask AI by Voice", bundle: .module.prismLocalized)
            items.append(PaletteItem(
                candidate: SearchCandidate(
                    id: DictationFeature.askAICommandID, title: title,
                    subtitle: String(localized: "Speak a question · Run again to open it in AI Chat", bundle: .module.prismLocalized),
                    section: section,
                    keywords: ["ask", "ai", "chat", "voice", "speech", "질문", "음성", "대화"],
                    searchAliases: ["Ask AI by Voice", "음성으로 AI에게 질문"]),
                icon: .symbol("waveform", tint: .purple),
                accessory: String(localized: "Command", bundle: .module.prismLocalized),
                actions: [
                    PaletteAction(id: "ask-ai-voice", title: title, systemImage: "waveform") { [service] in
                        service.toggle(.askAI)
                        return .dismiss
                    },
                    settingsAction,
                ]))
        }
        return items
    }

    private var settingsAction: PaletteAction {
        PaletteAction(id: "dictation-settings", title: String(localized: "Dictation Settings", bundle: .module.prismLocalized), systemImage: "gearshape") { [weak context] in
            context?.openSettings(paneID: DictationFeature.settingsPaneID)
            return .dismiss
        }
    }
}
