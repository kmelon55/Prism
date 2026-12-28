import Foundation
import Observation
import PrismKit
import Testing
@testable import PrismAI

@MainActor
struct ChatDraftTests {
    private final class Flag: @unchecked Sendable { var raised = false }

    private func observing(_ read: () -> Void) -> Flag {
        let flag = Flag()
        withObservationTracking(read) { flag.raised = true }
        return flag
    }

    /// Typing must not rebuild views that only read the conversation (sidebar, transcript).
    @Test func typingNotifiesOnlyDraftReaders() {
        let directory = FileManager.default.temporaryDirectory.appending(path: "prism-draft-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = ChatModel(service: AIService(paths: AppPaths(dataDirectory: directory)), store: nil)
        let conversation = observing { _ = model.current.messages }
        let draft = observing { _ = model.draft }
        let title = observing { _ = model.title }
        model.updateDraft("hello")
        #expect(!conversation.raised)
        #expect(draft.raised && title.raised)
        #expect(model.current.draft == "hello" && model.title == "hello")

        // Replacing the conversation reaches both.
        let nextConversation = observing { _ = model.current.messages }
        let nextDraft = observing { _ = model.draft }
        model.removeDraftImage()
        #expect(nextConversation.raised && nextDraft.raised)
    }
}
