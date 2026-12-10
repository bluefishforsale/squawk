// Wires shortcut, recorder, models and paste together and owns the menu-bar
// item and the panel that drops from it, which is all the UI there is.

import AVFoundation
import AppKit
import SquawkCore
import SwiftUI
import os

/// Read with: /usr/bin/log show --last 5m --predicate 'subsystem == "com.bluefishforsale.squawk"'
/// Never logs what was said, only sizes and state changes.
let log = Logger(subsystem: "com.bluefishforsale.squawk", category: "app")

final class AppController: NSObject, NSApplicationDelegate {
    private enum Status {
        case preparing
        case idle
        case recording
        case working
        case problem(String)
    }

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let panel = PanelModel()
    private let popover = NSPopover()
    private let welcome = WelcomeWindow()
    private var updateTimer: Timer?
    private var updateRetryTimer: Timer?
    private var failedUpdateChecks = 0
    private lazy var hotkeys = HotkeyMonitor(binding: Preferences.binding)
    private let recorder = Recorder()
    private let overlay = ListeningOverlay()
    private let muter = OutputMuter()
    private let transcriber = Transcriber()
    private var gesture = HoldGesture()
    private var status = Status.preparing
    private var isLearningShortcut = false
    private var unloadTimer: Timer?
    private var pendingFinish: DispatchWorkItem?
    private var tail = SpeechTail()
    /// This dictation's rewriter, made at key-down so the model warms up
    /// while the user talks. Nil with the switch off.
    private var rewriter: TranscriptRewriter?
    /// The app the last dictation went into, cleared as soon as the user types
    /// or clicks. While it is set, the cursor is still right after that text.
    private var continuingIn: pid_t?
    private var lastPasteAt: TimeInterval = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        Preferences.registerDefaults()

        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePanel)
        statusItem.button?.imagePosition = .imageLeading
        popover.behavior = .transient
        let host = NSHostingController(
            rootView: PanelView(
                model: panel,
                setLearning: { [unowned self] learning in
                    isLearningShortcut = learning
                    applyPause()
                },
                hear: { [unowned self] in await hear() },
                installUpdate: { [unowned self] in installUpdate() },
                installModel: { [unowned self] in installModel() },
                showWelcome: { [unowned self] in
                    popover.performClose(nil)
                    welcome.show(icon: crow, below: statusItem.button)
                }))
        // Without this the popover is not told when the panel grows while
        // open (a warning wrapping to two lines, the Accessibility hint), and
        // the window grows up from its bottom edge, under the menu bar.
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host

        hotkeys.onEdge = { [unowned self] edge in
            if edge != .chord {
                log.notice("shortcut edge: \(String(describing: edge), privacy: .public)")
            }
            let now = ProcessInfo.processInfo.systemUptime
            switch edge {
            case .down: perform(gesture.keyDown(at: now))
            case .up: perform(gesture.keyUp(at: now))
            case .chord: perform(gesture.otherKeyDown())
            }
        }
        hotkeys.onUserInput = { [unowned self] click in
            // The paste's own Cmd+V arrives back through the tap a moment
            // after it is posted; it must not count as the user typing.
            guard ProcessInfo.processInfo.systemUptime - lastPasteAt > 0.4, let target = continuingIn else { return }
            // Only input that reaches the app dictated into can move its
            // cursor. Starting a video in a browser and coming back leaves
            // the cursor where the last dictation ended, and the next one
            // still needs its leading space.
            guard let click else {
                if NSWorkspace.shared.frontmostApplication?.processIdentifier == target { continuingIn = nil }
                return
            }
            // Off the event tap's path: the window lookup must not delay input.
            DispatchQueue.main.async { [unowned self] in
                if continuingIn == target, Self.applicationUnder(click) == target { continuingIn = nil }
            }
        }
        recorder.onLevel = { [unowned self] rms in
            overlay.history.push(rms: rms)
            tail.heard(rms: rms, at: ProcessInfo.processInfo.systemUptime)
        }
        recorder.onError = { [unowned self] error in
            muter.restore()
            overlay.hide()
            gesture = HoldGesture()
            show(.problem("Microphone: \(error.localizedDescription)"))
        }
        overlay.prepare()
        NotificationCenter.default.addObserver(
            self, selector: #selector(preferencesChanged), name: UserDefaults.didChangeNotification, object: nil)
        preferencesChanged()

        // Decided before warmModel, whose first download would make a new
        // install look like an existing one.
        let welcomeDue = WelcomeWindow.isDue
        Preferences.hasCompletedFirstLaunch = !welcomeDue

        AVCaptureDevice.requestAccess(for: .audio) { _ in }
        let prompt = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(prompt)
        warmModel()

        if welcomeDue {
            // A turn of the run loop first, so the crow has a place in the
            // menu bar for the window to sit under.
            DispatchQueue.main.async { [unowned self] in welcome.show(icon: crow, below: statusItem.button) }
        }

        checkForUpdate()
        updateTimer = .scheduledTimer(withTimeInterval: 24 * 60 * 60, repeats: true) { [unowned self] _ in
            checkForUpdate()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Never leave the Mac silent because Squawk quit mid-dictation.
        muter.restore()
    }

    private func checkForUpdate() {
        guard Preferences.checkForUpdates else { return }
        updateRetryTimer?.invalidate()
        Task { @MainActor in
            let appChecked = await checkAppUpdate()
            let modelChecked = await checkModelUpdate()
            show(status)
            if appChecked && modelChecked {
                failedUpdateChecks = 0
                return
            }
            scheduleUpdateRetry()
        }
    }

    /// Offline is normal for this app, but waiting for tomorrow's check once
    /// hid a release for good. Try again soon, backing off.
    private func scheduleUpdateRetry() {
        failedUpdateChecks += 1
        let delay = UpdateRetry.delay(afterFailures: failedUpdateChecks)
        log.notice("retrying update checks in \(Int(delay), privacy: .public)s")
        updateRetryTimer = .scheduledTimer(withTimeInterval: delay, repeats: false) { [unowned self] _ in
            checkForUpdate()
        }
    }

    private func checkAppUpdate() async -> Bool {
        do {
            panel.update = try await Updater.check()
            log.notice("update check: \(self.panel.update?.version.description ?? "none", privacy: .public)")
            return true
        } catch {
            log.notice("update check failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    // The speech model is checked on the same schedule but separately, and
    // unlike the app check it also runs in local builds.
    private func checkModelUpdate() async -> Bool {
        if case .installing = panel.modelProgress { return true }
        do {
            panel.modelUpdate = try await ModelStore.check()
            log.notice("model check: \(self.panel.modelUpdate?.revision ?? "none", privacy: .public)")
            return true
        } catch {
            log.notice("model check failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    private func installModel() {
        guard let update = panel.modelUpdate else { return }
        if case .installing = panel.modelProgress { return }
        panel.modelProgress = .installing(0)
        unloadTimer?.invalidate()
        Task { @MainActor in
            do {
                try await transcriber.install(revision: update.revision) { [panel] fraction in
                    DispatchQueue.main.async {
                        if case .installing = panel.modelProgress { panel.modelProgress = .installing(fraction) }
                    }
                }
                log.notice("model installed: \(update.revision, privacy: .public)")
                panel.modelUpdate = nil
                panel.modelProgress = .idle
                panel.modelRevision = ModelStore.active.revision
            } catch {
                log.error("model install failed: \(error.localizedDescription, privacy: .public)")
                panel.modelProgress = .failed(error.localizedDescription)
            }
            scheduleUnload()
            show(status)
        }
    }

    private func installUpdate() {
        guard let update = panel.update, panel.updateProgress != .installing else { return }
        panel.updateProgress = .installing
        Task { @MainActor in
            do {
                try await Updater.install(update)
            } catch {
                log.error("update failed: \(error.localizedDescription, privacy: .public)")
                panel.updateProgress = .failed(error.localizedDescription)
            }
        }
    }

    @objc private func togglePanel() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            return popover.performClose(nil)
        }
        // Accessibility can be revoked at any time, and macOS does not say so.
        panel.accessibilityTrusted = AXIsProcessTrusted()
        // The panel has text fields and the shortcut recorder, which only get
        // key presses if Squawk is the active app while it is open.
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    /// CoreML compiles the encoder for the Neural Engine the first time a given
    /// build of the app loads it, which takes around half a minute. Paying that
    /// at launch keeps it out of the first dictation; the idle timer then frees
    /// the memory again.
    private func warmModel() {
        show(.preparing)
        Task { @MainActor in
            do {
                try await transcriber.prepare(names: Preferences.names)
                installHotkeyTap()
            } catch {
                // Still install the tap: the next key press retries the load.
                installHotkeyTap()
                show(.problem("Speech model: \(error.localizedDescription)"))
            }
            scheduleUnload()
        }
    }

    /// The tap cannot be created until Accessibility is granted, and macOS
    /// sends no notification when that happens, so poll.
    private func installHotkeyTap() {
        panel.accessibilityTrusted = AXIsProcessTrusted()
        // Creating the tap while untrusted makes macOS show its Accessibility
        // dialog, which on a 2 second poll stacks on top of the one launch or
        // the Fix button already asked for.
        guard !(panel.accessibilityTrusted && hotkeys.start()) else {
            log.notice("event tap installed, trusted=\(AXIsProcessTrusted(), privacy: .public)")
            return show(.idle)
        }
        log.notice("event tap refused, trusted=\(AXIsProcessTrusted(), privacy: .public)")
        show(.problem("Grant Accessibility in System Settings, Privacy & Security"))
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.installHotkeyTap() }
    }

    @objc private func preferencesChanged() {
        DispatchQueue.main.async { [self] in
            hotkeys.binding = Preferences.binding
            applyPause()
            recorder.setReadiness(Preferences.microphone, enabled: Preferences.isEnabled)
            if !Preferences.checkForUpdates {
                panel.update = nil
                if panel.modelProgress == .idle { panel.modelUpdate = nil }
            }
            show(status)
        }
    }

    private func applyPause() {
        let paused = !Preferences.isEnabled || isLearningShortcut
        guard paused != hotkeys.isPaused else { return }
        hotkeys.isPaused = paused
        guard paused else { return }
        // Whatever was in flight when dictation was switched off is dropped.
        muter.restore()
        recorder.cancel()
        overlay.hide()
        gesture = HoldGesture()
        if case .recording = status { show(.idle) }
    }

    private func perform(_ action: HoldGesture.Action?) {
        if let action {
            log.notice("gesture: \(String(describing: action), privacy: .public)")
        }
        switch action {
        case .start:
            flushPendingFinish()
            // Opening the microphone blocks for 150 ms or more, so the overlay
            // goes up and is pushed to the screen before that starts.
            show(.recording)
            overlay.show()
            CATransaction.flush()
            playSound("Tink")
            if Preferences.muteOutput {
                // After the start sound has had time to be heard. The check
                // keeps a quick tap from muting after it has already ended.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [unowned self] in
                    if case .recording = status { muter.mute() }
                }
            }
            tail = SpeechTail()
            recorder.start()
            unloadTimer?.invalidate()
            // Warm the models while the user is still talking.
            Task { try? await transcriber.prepare(names: Preferences.names) }
            rewriter = Preferences.rewriter
        case .discard:
            muter.restore()
            recorder.cancel()
            overlay.hide()
            show(.idle)
            scheduleUnload()
        case .finish:
            // Keep listening past key release until the voice goes quiet:
            // people let go on the last syllable, and a recording that ends
            // mid-word comes back from the model empty or as a wrong word.
            show(.working)
            overlay.hide()
            // While muted the stop sound waits for the tail to end, or it
            // would not be heard.
            let wasMuting = Preferences.muteOutput
            if !wasMuting { playSound("Pop") }
            let releasedAt = ProcessInfo.processInfo.systemUptime
            let work = DispatchWorkItem { [unowned self] in
                pendingFinish = nil
                let waited = ProcessInfo.processInfo.systemUptime - releasedAt
                log.notice("tail: \(Int(waited * 1000), privacy: .public) ms")
                finish()
                muter.restore()
                if wasMuting { playSound("Pop") }
            }
            pendingFinish = work
            finishWhenQuiet(work, releasedAt: releasedAt)
        case nil:
            break
        }
    }

    private func playSound(_ name: String) {
        guard Preferences.playSounds else { return }
        NSSound(named: name)?.play()
    }

    private func finishWhenQuiet(_ work: DispatchWorkItem, releasedAt: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [unowned self] in
            // A new key press or a cancel has already dealt with this one.
            guard pendingFinish === work else { return }
            if tail.isFinished(releasedAt: releasedAt, now: ProcessInfo.processInfo.systemUptime) {
                work.perform()
            } else {
                finishWhenQuiet(work, releasedAt: releasedAt)
            }
        }
    }

    private func flushPendingFinish() {
        guard let work = pendingFinish else { return }
        work.perform()
        work.cancel()
    }

    private func finish() {
        let samples: [Float]
        do {
            samples = try recorder.stop()
        } catch {
            return show(.problem("Audio: \(error.localizedDescription)"))
        }
        // The level says whether a silent recording or a noisy room is behind
        // an empty transcript, without logging anything that was said.
        let level = (samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1))).squareRoot()
        log.notice("recorded \(samples.count, privacy: .public) samples at 16 kHz, rms \(level, privacy: .public)")
        guard samples.count >= Transcriber.minimumSamples else {
            show(.idle)
            return scheduleUnload()
        }
        show(.working)
        let cleanup = Preferences.cleanup
        let names = Preferences.names
        let rewriter = self.rewriter ?? Preferences.rewriter
        self.rewriter = nil
        Task { @MainActor in
            do {
                let output = try await transcriber.transcribe(samples, names: names)
                let started = ContinuousClock.now
                let rewrite = await LinearRewrite.apply(cleanup.apply(output.text), using: rewriter)
                if rewriter != nil {
                    log.notice("linear rewrite took \(String(describing: ContinuousClock.now - started), privacy: .public)")
                }
                if let fallback = rewrite.fallback {
                    log.notice("linear rewrite not used: \(fallback, privacy: .public)")
                }
                let text = rewrite.text
                log.notice("transcribed \(output.text.count, privacy: .public) characters, pasting \(text.count, privacy: .public)")
                if !text.isEmpty {
                    TextInserter.paste(text, leadingSpace: cleanup.spaceAfterPunctuation && needsLeadingSpace(text))
                    continuingIn = NSWorkspace.shared.frontmostApplication?.processIdentifier
                    lastPasteAt = ProcessInfo.processInfo.systemUptime
                }
                show(output.warning.map(Status.problem) ?? .idle)
            } catch {
                show(.problem("Transcription: \(error.localizedDescription)"))
            }
            scheduleUnload()
        }
    }

    /// The process whose window is frontmost at a screen point, from the
    /// window server's own list, so no other app is asked anything.
    private static func applicationUnder(_ point: CGPoint) -> pid_t? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return nil }
        // Front to back. Layer 0 is ordinary app windows; the menu bar,
        // overlays and Squawk's own level meter sit on other layers.
        for window in windows where window[kCGWindowLayer as String] as? Int == 0 {
            guard let bounds = window[kCGWindowBounds as String] as? [String: CGFloat],
                let x = bounds["X"], let y = bounds["Y"], let width = bounds["Width"], let height = bounds["Height"],
                CGRect(x: x, y: y, width: width, height: height).contains(point)
            else { continue }
            return (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value
        }
        return nil
    }

    /// Whether the text about to be pasted follows directly on other text, so
    /// that back-to-back dictations do not run together as "one.Two".
    private func needsLeadingSpace(_ text: String) -> Bool {
        guard let first = text.first, !first.isPunctuation else { return false }
        // Squawk's own knowledge comes first: it just dictated into this app
        // and nothing was typed or clicked since, so the cursor sits right
        // after that text. Terminals answer the accessibility query below with
        // nonsense (position zero, or a blank cell), so it cannot be trusted
        // to overrule this.
        let frontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let continuing = continuingIn != nil && continuingIn == frontmost
        var before: Character?
        if case .some(.some(let character)) = TextInserter.characterBeforeCursor() {
            before = character
        }
        let afterText = before.map { !$0.isWhitespace && !"([{\"'“‘".contains($0) } ?? false
        log.notice("leading space: continuing=\(continuing, privacy: .public) afterText=\(afterText, privacy: .public)")
        return continuing || afterText
    }

    /// Settings' Train button: listen briefly and report what the recognizer
    /// wrote, with name correction off so the raw mishearing comes back.
    private func hear() async -> String? {
        do {
            recorder.start()
            try await Task.sleep(for: .seconds(2.5))
            let samples = try recorder.stop()
            guard samples.count >= Transcriber.minimumSamples else { return nil }
            let heard = try await transcriber.transcribe(samples).text
            scheduleUnload()
            return heard
        } catch {
            recorder.cancel()
            show(.problem("Training: \(error.localizedDescription)"))
            return nil
        }
    }

    private func scheduleUnload() {
        unloadTimer?.invalidate()
        let minutes = Preferences.unloadMinutes
        guard minutes > 0 else { return }
        unloadTimer = .scheduledTimer(withTimeInterval: TimeInterval(minutes * 60), repeats: false) { [transcriber] _ in
            Task { await transcriber.unload() }
        }
    }

    private func show(_ status: Status) {
        if case .problem(let message) = status {
            log.error("problem: \(message, privacy: .public)")
        }
        self.status = status
        let enabled = Preferences.isEnabled

        // The crow is a template image, which macOS draws in whatever
        // contrasts with the menu bar, light or dark. It is dimmed when Squawk
        // is not listening for the key, and red while it is recording.
        var image = crow
        var dimmed = false
        panel.isProblem = false
        switch status {
        case .preparing:
            dimmed = true
            panel.status = "Preparing speech model…"
        case .idle:
            dimmed = !enabled
            panel.status =
                enabled ? "Hold \(Preferences.binding.keycaps.joined(separator: " + ")) to dictate" : "Dictation is off"
        case .recording:
            image = crow.map { Self.tinted($0, .systemRed) }
            panel.status = "Listening…"
        case .working:
            panel.status = "Transcribing…"
        case .problem(let message):
            image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(paletteColors: [.systemYellow]))
            panel.status = message
            panel.isProblem = true
        }
        image?.accessibilityDescription = panel.status
        statusItem.button?.image = image
        statusItem.button?.appearsDisabled = dimmed
        // An orange dot beside the crow is the whole update notice: it never
        // interrupts, and the panel explains it.
        statusItem.button?.attributedTitle = NSAttributedString(
            string: panel.update == nil && panel.modelUpdate == nil ? "" : "●",
            attributes: [.foregroundColor: NSColor.systemOrange, .font: NSFont.systemFont(ofSize: 7)])
    }

    private lazy var crow: NSImage? = {
        // Missing when run outside the app bundle (swift run); fall back to a symbol.
        guard let url = Bundle.main.url(forResource: "MenuBarCrow", withExtension: "png"),
            let image = NSImage(contentsOf: url)
        else { return NSImage(systemSymbolName: "mic", accessibilityDescription: nil) }
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        return image
    }()

    private static func tinted(_ image: NSImage, _ color: NSColor) -> NSImage {
        NSImage(size: image.size, flipped: false) { rect in
            image.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
    }
}
