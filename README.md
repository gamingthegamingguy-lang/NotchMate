# NotchMate X

NotchMate is a native macOS notch assistant for ChatGPT and local Ollama models. Hover over the camera area or press Control–Option–Space. Use the left wing for a screen question and the right wing for dictation. Both wings and the three assistant shortcuts are customizable.

## Install

Run the macOS installer package, then launch NotchMate from Applications. For the ZIP build, extract the app and move it to Applications. The hello screen lets you choose a provider and enable optional permissions. Reopen it from the waveform menu in the menu bar. Enable login launch in Settings if desired.

## Using the workspace

- **Assistant** accepts questions, dictation and reviewed screen snapshots. Retake a snapshot to include the active browser tab. NotchMate discards an unsent image when the panel closes or the macOS Space changes.
- **Translate** detects the source language through the selected AI provider. Paste or enter text, select a target language and choose **Translate in assistant**. Results can be copied from Assistant.
- **Music** controls the running Apple Music or Spotify desktop app. Select the player and grant Automation access. Track information refreshes while the Music panel is visible.
- **Shelf** holds references to local files. Add files or drop them into the open Shelf, drag them out, or reveal them in Finder. Removing a reference leaves the original file alone.
- **Mail suggestions** can offer writing help in supported editors and summary drafts for new messages in a running Apple Mail app. Settings → Assistant controls both suggestions. Click Send to submit a reviewed draft.

## Providers and compatibility

ChatGPT uses the app-server executable bundled with a compatible signed-in ChatGPT/Codex desktop installation. Plugin availability depends on the connected account and the desktop runtime. Requests requiring interactive approval can be continued in the desktop app. This integration depends on the runtime shipped by the desktop app.

Ollama connects to the service on this Mac at 127.0.0.1:11434. Install a model and refresh the list in Settings → AI provider. Choose a vision model for questions with an image. Translations use the selected model.

The packaged binary targets Apple silicon and macOS 13 or later. Screen snapshots require macOS 14. Native Liquid Glass is used on macOS 26 and later. The collapsed surface uses opaque display black (#000000). macOS handles permission decisions per feature and may request an app restart.

## Build

Run `./build.sh` with a current macOS SDK and Swift compiler. It creates a host-architecture ZIP and a macOS installer package in `dist/`. The default signature is ad hoc. Set `SIGNING_IDENTITY` to an appropriate Developer ID Application identity for a distribution build. Notarization and stapling require the distributor's Apple credentials and are separate from this build script.

The feature research included [Boring Notch](https://github.com/TheBoredTeam/boring.notch) for playback and shelf interactions and [HideNotch](https://github.com/niklasravnsborg/HideNotch) for black menu-bar treatment. The new implementation uses native SwiftUI, AppKit and macOS automation.
