import AppKit
import SwiftUI
import UniformTypeIdentifiers

// Select the property-wrapper form supported by the command-line macOS SDK.
typealias ViewState<Value> = SwiftUI.State<Value>

enum NotchPage: String, CaseIterable {
    case assistant = "Assistant", translate = "Translate", music = "Music", shelf = "Shelf"
    var icon: String {
        switch self {
        case .assistant: return "waveform"
        case .translate: return "character.bubble"
        case .music: return "music.note"
        case .shelf: return "tray"
        }
    }
}

struct WorkspaceTabs: View {
    @ObservedObject var app: Assistant
    var body: some View {
        HStack(spacing: 4) {
            ForEach(NotchPage.allCases, id: \.self) { page in
                Button {
                    app.select(page)
                } label: {
                    Label(page.rawValue, systemImage: page.icon)
                        .font(.system(size: 12, weight: page == app.page ? .semibold : .regular))
                        .frame(maxWidth: .infinity).padding(.vertical, 7)
                        .background(page == app.page ? Color.white.opacity(0.15) : Color.clear, in: Capsule())
                }
                .accessibilityAddTraits(page == app.page ? .isSelected : [])
            }
        }.padding(3).background(.white.opacity(0.05), in: Capsule())
    }
}

struct TranslatorPane: View {
    @ObservedObject var app: Assistant
    @AppStorage("translationTarget") var language = "Dutch"
    static let languages = ["Arabic","Dutch","English","French","German","Italian","Japanese","Korean","Portuguese","Spanish","Turkish"]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Translate to").font(.headline)
                Picker("Language", selection: $language) {
                    ForEach(Self.languages, id: \.self) { Text($0) }
                }.labelsHidden().fixedSize()
                Spacer()
                Text(app.provider).font(.caption).foregroundStyle(.secondary)
            }
            TextEditor(text: $app.translationText)
                .font(.body).scrollContentBackground(.hidden).padding(6)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityLabel("Text to translate")
            HStack {
                Button("Paste text") {
                    if let text = NSPasteboard.general.string(forType: .string) { app.translationText = text }
                }
                Spacer()
                Button("Translate in assistant") {
                    let source = app.translationText.trimmingCharacters(in: .whitespacesAndNewlines)
                    app.select(.assistant)
                    app.ask("Translate the following text into " + language + ". Return the translation only.\n\n" + source)
                }.disabled(app.busy || app.preview != nil || app.translationText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if app.preview != nil {Text("Remove the attached screen in Assistant to translate text alone.").font(.caption)}
        }
    }
}

final class Shelf: ObservableObject {
    @Published private(set) var items = (UserDefaults.standard.stringArray(forKey: "shelfFiles") ?? []).map { URL(fileURLWithPath: $0) }
    func add(_ urls: [URL]) {
        for url in urls where url.isFileURL && !items.contains(url.standardizedFileURL) {
            items.append(url.standardizedFileURL)
        }
        save()
    }
    func remove(_ url: URL) { items.removeAll { $0 == url }; save() }
    private func save() { UserDefaults.standard.set(items.map(\.path), forKey: "shelfFiles") }
}

struct ShelfPane: View {
    @ObservedObject var shelf: Shelf
    @ViewState private var targeted = false
    @ViewState private var choosing = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("File shelf").font(.headline)
                Spacer()
                Button("Add files…") { choosing = true }
            }
            if shelf.items.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "tray.and.arrow.down").font(.largeTitle)
                    Text("Drop files here to keep them handy.")
                }.foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(shelf.items, id: \.self) { url in
                            HStack {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 20,height: 20)
                                Text(url.lastPathComponent).lineLimit(1).help(url.path)
                                Spacer()
                                Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: { Image(systemName: "magnifyingglass") }.help("Reveal in Finder")
                                Button { shelf.remove(url) } label: { Image(systemName: "xmark.circle") }.help("Remove from shelf")
                            }.padding(7).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                             .onDrag { NSItemProvider(object: url as NSURL) }
                        }
                    }
                }
            }
        }.padding(8).frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(targeted ? Color.white : .clear))
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            for provider in providers {
                provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data,_ in
                    guard let data, let url = URL(dataRepresentation: data, relativeTo: nil), url.isFileURL else { return }
                    DispatchQueue.main.async { shelf.add([url]) }
                }
            }
            return !providers.isEmpty
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case let .success(urls) = result { shelf.add(urls) }
        }
    }
}
