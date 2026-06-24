# La Doublure

**Redouble n'importe quel clip — dans ta propre voix.**

La Doublure (« the understudy / the dub ») is a native iOS app for re-dubbing a single
line of a short video clip in **your own voice**, with optional fun voice effects, then
exporting the remixed clip to share.

It's the backstage / dubbing-booth instrument of the Atelier: dark charcoal, a warm
film-amber accent, a VU-meter motif while you record.

---

## Honest scope

La Doublure is deliberately honest about what it does:

- **No AI voice cloning.** It records *your* voice.
- **No lip-sync.** It replaces the audio over a marked range — the mouth on screen won't
  match.
- The genuine magic is: **on-device speech transcription** to find the line, **precise audio
  replacement** over a marked in/out range, **voice FX** (pitch / rate / a "radio" band),
  and an optional **Souffleur** that asks Claude for funnier alternate lines to perform.

Everything runs **on the device**, with one exception: the optional **Souffleur** calls the
Anthropic API — and only when you tap it, using *your own* API key stored in the Keychain.

---

## The four-step flow

1. **Importe** — pick a short video clip from your photo library; it's copied into the app.
2. **Trouve la réplique** — La Doublure transcribes the audio on-device into tappable,
   timestamped segments. Tap one to auto-mark the in/out range (or mark it by hand with the
   scrubber). Edit the line, or ask the **Souffleur** for three funnier alternates.
3. **Double-la** — the marked passage **loops** while you record your voice over it, with a
   live VU meter and elapsed time. Pick a voice FX preset (Naturel, Lutin, Géant, Radio,
   Ralenti) and preview the processed take. Re-record as many times as you like.
4. **Exporte** — La Doublure builds an `AVMutableComposition` (full video, original audio
   ducked to ~0 across the range, your processed take inserted at the in-point), exports a
   highest-quality `.mov`, saves it into **Mes doublures**, and offers a share sheet.

Finished dubs live in a SwiftData library with a first-frame thumbnail; replay in-app,
re-share, or delete.

---

## Build

Requires [XcodeGen](https://github.com/yonyz/XcodeGen) (`brew install xcodegen`) and Xcode.
The `.xcodeproj` is generated and gitignored.

```bash
./gen.sh
xcodebuild -scheme LaDoublure -destination 'platform=iOS Simulator,name=iPhone 17' build
```

To regenerate the app icon (charcoal squircle, amber speech-bubble / clapper hybrid):

```bash
swift scripts/make-icon.swift
```

---

## Architecture

- **App/** — `@main` entry, `RootView` (onboarding ↔ library), `Theme` (booth identity).
- **Model/** — SwiftData `Doublure`, the `DoublureStore` container + media directories, and
  the `EditorSession` observable that drives the multi-step editor.
- **Views/** — onboarding, library, settings, and the four editor steps.
- **Media/** — `Transcriber` (Speech, on-device), `AudioRecorder` (m4a + level metering),
  `VoiceFX` (AVAudioEngine offline manual rendering with `AVAudioUnitTimePitch`),
  `Compositor` (the `AVMutableComposition` + `AVAssetExportSession`), `VideoThumb`,
  `TakePreviewPlayer`.
- **AI/** — `Keychain` (the one secret), `Souffleur` (forced-tool-use call to
  `claude-opus-4-8`).

Local-first, no accounts, no backend. FR-first (Québécois), dark theme.

---

© 2026 Jacques Gautreau · part of the Atelier.
