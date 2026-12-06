// Squawk's only language model, used only when the user turns on the linear
// rewrite. It is Apple's on-device model, so the transcript still never
// leaves the Mac. On macOS before 26, or without Apple Intelligence, there is
// no rewriter and the switch is greyed out.

import SquawkCore
#if canImport(FoundationModels)
import FoundationModels
#endif

enum AppleRewriter {
    /// Why this Mac cannot rewrite, for the panel, or nil when it can.
    static var unavailableReason: String? {
        #if canImport(FoundationModels)
        guard #available(macOS 26, *) else { return "Needs macOS 26 or later." }
        switch SystemLanguageModel.default.availability {
        case .available: return nil
        case .unavailable(.deviceNotEligible): return "This Mac cannot run Apple Intelligence."
        case .unavailable(.appleIntelligenceNotEnabled): return "Turn on Apple Intelligence in System Settings."
        case .unavailable(.modelNotReady): return "Apple Intelligence is still downloading."
        case .unavailable: return "Apple Intelligence is unavailable."
        }
        #else
        return "Needs macOS 26 or later."
        #endif
    }

    static var rewriter: TranscriptRewriter? {
        #if canImport(FoundationModels)
        guard #available(macOS 26, *), unavailableReason == nil else { return nil }
        return Model()
        #else
        return nil
        #endif
    }
}

#if canImport(FoundationModels)
@available(macOS 26, *)
// NOTE: one Model per dictation, made when the key goes down. A reused
// session carries the earlier dictations in its context and the model starts
// merging them into this one. Unchecked Sendable because the session is only
// ever used by that one dictation, once.
private final class Model: TranscriptRewriter, @unchecked Sendable {
    private let session = LanguageModelSession(instructions: LinearRewrite.instructions)

    init() {
        // Loads the model and the instructions while the user is still
        // talking, instead of after the key is released.
        session.prewarm()
    }

    func rewrite(_ transcript: String) async throws -> String {
        try await session.respond(to: transcript, options: GenerationOptions(temperature: 0)).content
    }
}
#endif
