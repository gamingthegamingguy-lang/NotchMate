import AppKit
import SwiftUI

enum MusicPlayer: String, CaseIterable {
    case music = "Music", spotify = "Spotify"
    var bundle: String { self == .music ? "com.apple.Music" : "com.spotify.client" }
}

enum PlaybackCommand: String {
    case status, playpause, nextTrack, previousTrack
}

enum Playback {
    struct Track: Decodable { let name: String; let artist: String; let playing: Bool }
    static func run(_ player: MusicPlayer, _ command: PlaybackCommand) throws -> Track {
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: player.bundle).isEmpty else {
            throw OllamaError("Open " + player.rawValue + " and choose a track.")
        }
        let script = """
        function run(args) {
            const player = Application(args[0]);
            if (args[1] !== "status") player[args[1]]();
            const playing = player.playerState() === "playing";
            let name = "", artist = "";
            try { const track = player.currentTrack; name = track.name(); artist = track.artist(); } catch (_) {}
            return JSON.stringify({name:name || "",artist:artist || "",playing:playing});
        }
        """
        let proc = Process(), output = Pipe()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-l","JavaScript","-e",script,player.bundle,command.rawValue]
        proc.standardOutput = output
        proc.standardError = FileHandle.nullDevice
        try proc.run()
        let timeout = DispatchWorkItem { if proc.isRunning { proc.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now()+30, execute: timeout)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        timeout.cancel()
        guard proc.terminationStatus == 0 else { throw OllamaError("Check Automation access for " + player.rawValue + " in System Settings, then refresh.") }
        return try JSONDecoder().decode(Track.self, from: data)
    }
}

struct MusicPane: View {
    @AppStorage("musicPlayer") var player = MusicPlayer.music
    @ViewState private var track: Playback.Track?
    @ViewState private var notice = ""
    @ViewState private var working = false
    @ViewState private var generation = UUID()
    func refresh(_ command: PlaybackCommand = .status) {
        guard !working else { return }
        let selected = player, token = UUID()
        working = true; generation = token
        DispatchQueue.global(qos: .utility).async {
            let result = Result { try Playback.run(selected, command) }
            DispatchQueue.main.async {
                guard token == generation else { return }
                working = false
                switch result {
                case let .success(value): track = value; notice = value.name.isEmpty ? "Choose a track in " + selected.rawValue + "." : ""
                case let .failure(error): track = nil; notice = error.localizedDescription
                }
            }
        }
    }
    var body: some View {
        VStack(spacing: 14) {
            Picker("Player", selection: $player) {
                ForEach(MusicPlayer.allCases,id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).disabled(working)
            Spacer(minLength: 0)
            Image(systemName: "music.note").font(.title2).foregroundStyle(.secondary)
            Text(track?.name.isEmpty == false ? track!.name : "Now playing").font(.headline).lineLimit(1)
            Text(notice.isEmpty ? (track?.artist ?? "Looking for playback…") : notice)
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            HStack(spacing: 26) {
                control(.previousTrack,"backward.fill","Previous")
                control(.playpause,track?.playing == true ? "pause.fill":"play.fill","Play or pause")
                control(.nextTrack,"forward.fill","Next")
                control(.status,"arrow.clockwise","Refresh")
            }
            Spacer(minLength: 0)
        }.onChange(of: player) { _ in track = nil; refresh() }
        .task {
            refresh()
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 5_000_000_000) } catch { break }
                if notice.isEmpty { refresh() }
            }
        }
    }
    private func control(_ command: PlaybackCommand,_ symbol: String,_ title: String) -> some View {
        Button { refresh(command) } label: { Image(systemName: symbol).frame(width: 30,height: 28) }
            .help(title).accessibilityLabel(title).disabled(working)
    }
}
