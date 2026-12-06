# Squawk

![Squawk: private dictation, right on your Mac. Apple Silicon, offline, free.](design/banner.svg)

Squawk is a free dictation app for Apple Silicon Macs: hold a key, talk, let
go, and the words are pasted wherever your cursor is. It runs NVIDIA's
Parakeet speech model on the Neural Engine, entirely on your Mac, and lives in
the menu bar as a crow.

It replaces the paid dictation apps, several of which run the same Parakeet
model. Their transcription is good, but it comes wrapped in meeting notes,
command modes, AI rewriting, accounts and sync, and in one case an Electron
shell carrying a whole browser to draw a settings screen. Squawk keeps the
transcription and stops there: the app itself takes 26 MB of memory, and it
will stay a dictation app.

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

Download the signed, notarized DMG from
[Releases](https://github.com/bluefishforsale/squawk/releases). Needs an Apple
Silicon Mac on macOS 14 or later.
