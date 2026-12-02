import Testing

@testable import SquawkCore

@Suite struct SpokenHostnameTests {
    @Test func halfJoinedHostnameFromDictationIsFinished() {
        #expect(SpokenHostname.joining("example.com docs.example dot com.") == "example.com docs.example.com.")
    }

    @Test func fullySpokenHostnameIsJoinedAndLowercased() {
        #expect(SpokenHostname.joining("Go to Docs dot Example dot com now") == "Go to docs.example.com now")
    }

    @Test func localHostnameEndingInHomeIsJoined() {
        #expect(SpokenHostname.joining("ssh to printer dot home") == "ssh to printer.home")
    }

    @Test func hostnameCapitalizedAtSentenceStartIsLowercased() {
        #expect(SpokenHostname.joining("Docs.example.com SSH to Printer.home") == "docs.example.com SSH to printer.home")
    }

    @Test func missingSpaceBeforeACapitalizedWordIsNotAHostname() {
        let text = "We walked by the Lake.Home is far."
        #expect(SpokenHostname.joining(text) == text)
    }

    @Test func dotInProseIsLeftAlone() {
        let text = "Connect the dot to the line, then dot the i."
        #expect(SpokenHostname.joining(text) == text)
    }

    @Test func emailAndPathAreNotJoinedFromTheMiddle() {
        let text = "Mail me@home dot com or open a/b dot com"
        #expect(SpokenHostname.joining(text) == text)
    }
}
