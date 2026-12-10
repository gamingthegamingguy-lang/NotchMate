import AppKit
import ApplicationServices
import AVFoundation
import Carbon
import Speech
import SwiftUI

enum SetupAccess: String, CaseIterable {
    case screen = "Screen capture", voice = "Microphone", speech = "Speech recognition"
    case access = "Accessibility", mail = "Apple Mail", music = "Apple Music", spotify = "Spotify"
    var target: String? {
        switch self {
        case .mail: return "com.apple.mail"
        case .music: return MusicPlayer.music.bundle
        case .spotify: return MusicPlayer.spotify.bundle
        default: return nil
        }
    }
    var explanation: String {
        switch self {
        case .screen: return "Attach a picture of your current display."
        case .voice: return "Use your microphone for dictation."
        case .speech: return "Turn your spoken question into text."
        case .access: return "Detect a focused mail editor for writing suggestions."
        case .mail: return "Prepare summaries of incoming messages."
        case .music, .spotify: return "Show the current track and control playback."
        }
    }
    var pane: String {
        switch self {
        case .screen: return "ScreenCapture"
        case .voice: return "Microphone"
        case .speech: return "SpeechRecognition"
        case .access: return "Accessibility"
        default: return "Automation"
        }
    }
    func settings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_" + pane) { NSWorkspace.shared.open(url) }
    }
    func automation(_ id: String, prompt: Bool) -> OSStatus {
        let target = NSAppleEventDescriptor(bundleIdentifier: id)
        return AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, prompt)
    }
    func state() -> String {
        if let target {
            guard !NSRunningApplication.runningApplications(withBundleIdentifier: target).isEmpty else {return "Open app first"}
            return automation(target,prompt:false) == noErr ? "Allowed" : "Set up"
        }
        switch self {
        case .screen:
            if #unavailable(macOS 14) {return "macOS 14+"}
            return CGPreflightScreenCaptureAccess() ? "Allowed" : "Set up"
        case .access: return AXIsProcessTrusted() ? "Allowed" : "Set up"
        case .voice: return AVCaptureDevice.authorizationStatus(for: .audio) == .authorized ? "Allowed" : "Set up"
        case .speech: return SFSpeechRecognizer.authorizationStatus() == .authorized ? "Allowed" : "Set up"
        default: return "Set up"
        }
    }
    @MainActor func request() async {
        if let target {
            if NSRunningApplication.runningApplications(withBundleIdentifier: target).isEmpty,
               let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: target) {
                _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            }
            guard !NSRunningApplication.runningApplications(withBundleIdentifier: target).isEmpty else { return }
            let status = await Task.detached { automation(target, prompt:true) }.value
            if status != noErr { settings() }
            return
        }
        switch self {
        case .screen: if !CGRequestScreenCaptureAccess() {settings()}
        case .access:
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt":true] as CFDictionary)
        case .voice: if !(await AVCaptureDevice.requestAccess(for:.audio)) {settings()}
        case .speech:
            let value = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization {c.resume(returning:$0)} }
            if value != .authorized {settings()}
        default: break
        }
    }
}

struct AccessPane: View {
    @ViewState private var states: [SetupAccess:String] = [:]
    @ViewState private var pending: SetupAccess?
    func refresh() { states = Dictionary(uniqueKeysWithValues: SetupAccess.allCases.map { ($0,$0.state()) }) }
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(SetupAccess.allCases, id: \.self) { item in
                    HStack {
                        VStack(alignment:.leading,spacing:3) {
                            Text(item.rawValue).font(.headline)
                            Text(item.explanation).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(pending == item ? "Waiting…" : (states[item] ?? "Set up")) {
                            pending = item
                            Task { @MainActor in await item.request(); refresh(); pending = nil }
                        }.disabled(pending != nil || states[item] == "Allowed" || states[item] == "macOS 14+" || (item.target.map { NSWorkspace.shared.urlForApplication(withBundleIdentifier:$0) == nil } ?? false))
                    }.padding(.vertical,8)
                    Divider()
                }
                Button("Refresh permissions") { refresh() }.padding(.top,10)
            }.padding(.horizontal,4)
        }.onAppear {refresh()}.onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in refresh() }
    }
}
