import Foundation
import Testing

@testable import SquawkCore

private struct Rewriter: TranscriptRewriter {
    var reply: @Sendable (String) throws -> String

    func rewrite(_ transcript: String) async throws -> String {
        try reply(transcript)
    }
}

/// A model call that ignores cancellation, as a real one may.
private struct SlowRewriter: TranscriptRewriter {
    func rewrite(_ transcript: String) async throws -> String {
        let until = Date().addingTimeInterval(5)
        while Date() < until { try? await Task.sleep(for: .milliseconds(20)) }
        return straight
    }
}

private final class Calls: @unchecked Sendable {
    var count = 0
}

private struct Boom: Error {}

private let circular =
    "So the deploy failed, and the reason is the cert, well first I restarted it, the cert expired, and that is why the deploy failed."
private let straight =
    "The deploy failed because the cert expired. I restarted it first, but that did not help."

@Suite struct LinearRewriteTests {
    @Test func switchOffLeavesTextUnchanged() async {
        let result = await LinearRewrite.apply(circular, using: nil)
        #expect(result == RewriteResult(text: circular, fallback: nil))
    }

    @Test func modelReplyReplacesTranscript() async {
        let result = await LinearRewrite.apply(circular, using: Rewriter { _ in straight })
        #expect(result == RewriteResult(text: straight, fallback: nil))
    }

    @Test func modelReplyIsTrimmed() async {
        let result = await LinearRewrite.apply(circular, using: Rewriter { _ in "\n  \(straight)\n" })
        #expect(result.text == straight)
    }

    @Test func shortDictationIsNeverSentToTheModel() async {
        let calls = Calls()
        let short = "Search for the cert expiry date."
        let result = await LinearRewrite.apply(short, using: Rewriter { _ in calls.count += 1; return "nope" })
        #expect(calls.count == 0)
        #expect(result.text == short)
        #expect(result.fallback == nil)
    }

    @Test func modelErrorKeepsCleanedText() async {
        let result = await LinearRewrite.apply(circular, using: Rewriter { _ in throw Boom() })
        #expect(result.text == circular)
        #expect(result.fallback != nil)
    }

    @Test func emptyReplyKeepsCleanedText() async {
        let result = await LinearRewrite.apply(circular, using: Rewriter { _ in "  " })
        #expect(result.text == circular)
        #expect(result.fallback != nil)
    }

    @Test func replyThatDropsMostOfTheContentIsRejected() async {
        let result = await LinearRewrite.apply(circular, using: Rewriter { _ in "The deploy failed." })
        #expect(result.text == circular)
        #expect(result.fallback != nil)
    }

    @Test func replyThatPadsTheTextIsRejected() async {
        let padded = "Sure! Here is a clearer version of what you said:\n\n" + straight + " " + straight
        let result = await LinearRewrite.apply(circular, using: Rewriter { _ in padded })
        #expect(result.text == circular)
        #expect(result.fallback != nil)
    }

    @Test func slowModelIsNotWaitedForPastTheTimeLimit() async {
        let started = ContinuousClock.now
        let result = await LinearRewrite.apply(circular, using: SlowRewriter(), timeLimit: .milliseconds(50))
        #expect(result.text == circular)
        #expect(result.fallback?.hasPrefix("timed out") == true)
        #expect(ContinuousClock.now - started < .seconds(2))
    }

    @Test func fallbackReasonNeverQuotesTheTranscript() async {
        let result = await LinearRewrite.apply(circular, using: Rewriter { _ in "The deploy failed." })
        #expect(result.fallback?.contains("deploy") == false)
    }
}
