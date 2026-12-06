# Squawk

![Squawk dictation app: free, private, local, customizable, configurable, low memory.](design/banner.png)

Squawk is a free dictation app for the Mac: hold a key, talk, let go, and the
words are pasted wherever your cursor is. It runs NVIDIA's Parakeet speech
model entirely on your Mac, on the Neural Engine where there is one, and lives
in the menu bar as a crow.

It replaces both macOS Dictation and the paid dictation apps. macOS Dictation
would not let me put it on the key I wanted, and like every other dictation
app it mishears my name, every time. The paid apps transcribe well (several
run the same Parakeet model) but wrap it in meeting notes, command modes, AI
rewriting, accounts and sync, and in one case an Electron shell carrying a
whole browser to draw a settings screen. Squawk keeps the transcription, adds
the two things I was missing, and stops there: the app itself takes 26 MB of
memory, and it will stay a dictation app.

- **Free:** no price, no account, no subscription, and the source is open.
- **Local:** speech is recognized on your Mac and works with no network once
  the model is downloaded.
- **Configurable:** bind dictation to any modifier, combination or F-key, with
  left and right modifiers told apart. Hold to talk, or double-tap to go
  hands-free.
- **Customizable:** teach it names it gets wrong by listing how they come out
  or clicking Train and saying them, and add `spoken => written` replacements
  for jargon. Each cleanup rule has its own switch.
- **Private:** audio never leaves memory and nothing is sent anywhere; details
  below.

<table>
  <tr>
    <td valign="top" width="50%"><img src="design/screenshots/dictation.png" width="100%" alt="The dictation pane: Accessibility status, the dictation key with its on/off switch, sounds, how long the microphone stays open, and muting the Mac while dictating."></td>
    <td valign="top" width="50%"><img src="design/screenshots/cleanup.png" width="100%" alt="The cleanup pane: switches for removing fillers, filler like, spacing after punctuation, ending with a full stop, numbers as digits, and straightening circular speech."></td>
  </tr>
  <tr>
    <td valign="top" width="50%"><img src="design/screenshots/names.png" width="100%" alt="The names pane: a list of names, each with the spellings it is misheard as and a Train button."></td>
    <td valign="top" width="50%"><img src="design/screenshots/replacements.png" width="100%" alt="The replacements pane: a text box of spoken => written pairs, one per line."></td>
  </tr>
  <tr>
    <td valign="top" width="50%"><img src="design/screenshots/general.png" width="100%" alt="The general pane: when to free model memory, launch at login, the daily update check, and the speech model in use."></td>
    <td valign="top" width="50%"><img src="design/screenshots/updates.png" width="100%" alt="The panel with two banners above the panes, one offering a newer Squawk and one a newer speech model, each with its own Update button."></td>
  </tr>
</table>

**Privacy and telemetry**

- Audio is held in memory, transcribed on the Mac and discarded. It is never
  written to disk or sent anywhere, and Squawk keeps no transcript history.
- No accounts, no analytics, no telemetry, no crash reporting. The log records
  sizes and state changes, never what was said.
- The only network traffic: a one-time model download from Hugging Face, and a
  daily check of this repo's GitHub releases and the model's Hugging Face page
  for updates, which one switch turns off. None of it carries anything about
  you; the servers see your IP address, as any server does.
- The optional "Straighten circular speech" switch uses Apple's on-device
  model, so that text never leaves the Mac either.

**License**

- Squawk, crow artwork included, is GPL-3.0 (see `LICENSE`).
- [FluidAudio](https://github.com/FluidInference/FluidAudio), which runs the
  models, is Apache-2.0.
- The speech models are NVIDIA's
  [Parakeet TDT 0.6B v3](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3)
  and [Parakeet TDT-CTC 110M](https://huggingface.co/nvidia/parakeet-tdt_ctc-110m),
  CC-BY-4.0, in CoreML conversions by
  [FluidInference](https://huggingface.co/FluidInference). They are downloaded
  on first use, not shipped in this repo or the app.

**Requirements**

- macOS 14 Sonoma or later, on Apple Silicon or (from v0.5.0) Intel. Intel
  Macs have no Neural Engine, so transcription there runs on the CPU or GPU
  and is slower.
- "Straighten circular speech" needs macOS 26 and Apple Intelligence, so it
  only appears on Macs that can run it.

Download the signed, notarized DMG from
[Releases](https://github.com/bluefishforsale/squawk/releases).
