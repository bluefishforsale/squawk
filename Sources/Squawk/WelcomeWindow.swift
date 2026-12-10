// The only window Squawk opens on its own. With LSUIElement there is no Dock
// icon or window, so a first launch showed nothing but a crow in the menu bar,
// and a tester took that for Squawk not having started. This says it is
// running, where it lives, how to dictate, and which permission is missing.

import AVFoundation
import AppKit
import Combine
import FluidAudio
import SquawkCore
import SwiftUI

final class WelcomeWindow {
    private var window: NSWindow?

    /// Read before the model is first downloaded: a model already on disk
    /// means an earlier run, so an update never greets a current user.
    static var isDue: Bool {
        let modelOnDisk = AsrModels.modelsExist(at: ModelStore.active.directory, version: .v3)
        return FirstLaunch.shouldWelcome(completed: Preferences.hasCompletedFirstLaunch, modelOnDisk: modelOnDisk)
    }

    func show(icon: NSImage?, below button: NSStatusBarButton?) {
        // Made fresh each time, so the keycaps follow a changed dictation key.
        self.window?.close()
        let window = make(icon: icon)
        self.window = window
        place(window, below: button)
        // An accessory app is never active on its own; without this the
        // window opens behind whatever the user was doing.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func make(icon: NSImage?) -> NSWindow {
        let host = NSHostingController(
            rootView: WelcomeView(icon: icon) { [unowned self] in
                Preferences.hasCompletedFirstLaunch = true
                self.window?.close()
            })
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable]
        window.title = "Welcome to Squawk"
        window.isReleasedWhenClosed = false
        window.setContentSize(host.view.fittingSize)
        return window
    }

    /// Just under the crow, kept on screen, so the window itself points at
    /// where Squawk lives.
    private func place(_ window: NSWindow, below button: NSStatusBarButton?) {
        guard let button, let bar = button.window, let screen = bar.screen else { return window.center() }
        let icon = bar.convertToScreen(button.convert(button.bounds, to: nil))
        let visible = screen.visibleFrame
        let size = window.frame.size
        let x = min(max(icon.midX - size.width / 2, visible.minX + 8), visible.maxX - size.width - 8)
        window.setFrameOrigin(NSPoint(x: x, y: visible.maxY - size.height - 8))
    }
}

private struct WelcomeView: View {
    let icon: NSImage?
    let done: () -> Void

    @State private var microphone = AVCaptureDevice.authorizationStatus(for: .audio)
    @State private var accessibility = AXIsProcessTrusted()
    /// macOS sends nothing when either permission changes, so look again
    /// while the window is open.
    private let recheck = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Squawk is running").font(.title2.weight(.semibold))
                    Text("It has no window or Dock icon: it lives in the menu bar.")
                        .foregroundStyle(.secondary)
                }
            }

            section("Find it") {
                Text("Look for \(crow) at the top of your screen, above this window. Click it for settings, or to quit.")
                    .fixedSize(horizontal: false, vertical: true)
            }

            section("Dictate") {
                HStack(spacing: 6) {
                    Text("Hold")
                    Keycaps(labels: Preferences.binding.keycaps)
                    Text("and talk, then let go to paste.")
                }
                HStack(spacing: 6) {
                    Text("Double-tap")
                    Keycaps(labels: Preferences.binding.keycaps)
                    Text("to go hands-free; press it again to stop.")
                }
            }

            section("Permissions") {
                permission("Microphone", allowed: microphone == .authorized) {
                    if microphone == .notDetermined {
                        Button("Allow…") { AVCaptureDevice.requestAccess(for: .audio) { _ in } }
                    } else {
                        settingsButton("Privacy_Microphone")
                    }
                }
                Divider()
                permission("Accessibility, to see the key and paste", allowed: accessibility) {
                    // Not a plain link to Settings: a switch left on by a
                    // differently signed Squawk looks granted there but is not.
                    Button("Fix", action: PanelView.fixAccessibility)
                }
                if !accessibility {
                    Text("Fix clears any old Squawk entry and asks again: choose Open System Settings, then turn Squawk on.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack {
                Spacer()
                Button("Got it", action: done).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
        .onReceive(recheck) { _ in
            microphone = AVCaptureDevice.authorizationStatus(for: .audio)
            accessibility = AXIsProcessTrusted()
        }
    }

    private var crow: Image {
        icon.map { Image(nsImage: $0).renderingMode(.template) } ?? Image(systemName: "mic")
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            content()
        }
    }

    private func permission<Fix: View>(_ title: String, allowed: Bool, @ViewBuilder fix: () -> Fix) -> some View {
        HStack(spacing: 8) {
            Text(title)
            Spacer(minLength: 8)
            if allowed {
                Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Label("Not allowed", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                fix().controlSize(.small)
            }
        }
    }

    private func settingsButton(_ pane: String) -> some View {
        Button("Open System Settings") {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
        }
    }
}
