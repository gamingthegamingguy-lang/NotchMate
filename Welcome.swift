import AppKit
import SwiftUI

enum WelcomeState {
    static let key="hasCompletedNotchMateXSetup"
    static func shouldPresent(_ defaults:UserDefaults = .standard)->Bool { !defaults.bool(forKey:key) }
    static func remember(_ defaults:UserDefaults = .standard){ defaults.set(true,forKey:key) }
}

extension Assistant {
    @objc func welcome(){
        if open {hide()}
        if welcomeWindow==nil {
            let w=NSWindow(contentRect:.zero,styleMask:[.titled,.closable,.fullSizeContentView],backing:.buffered,defer:false)
            w.title="Welcome to NotchMate";w.titleVisibility = .hidden;w.titlebarAppearsTransparent=true
            w.appearance=NSAppearance(named:.darkAqua);w.isReleasedWhenClosed=false
            w.contentViewController=NSHostingController(rootView:WelcomeView(app:self))
            w.setContentSize(NSSize(width:540,height:480));w.center();welcomeWindow=w
        }
        NSApp.activate(ignoringOtherApps:true)
        welcomeWindow?.makeKeyAndOrderFront(nil)

    }
}

struct WelcomeView:View {
    @ObservedObject var app:Assistant
    @AppStorage("leftWing") private var left=WingAction.screen.rawValue
    @AppStorage("rightWing") private var right=WingAction.voice.rawValue
    @AppStorage("hoverEnabled") private var hover=true
    @AppStorage("composeHints") private var composeHints = false
    @AppStorage("arrivalHints") private var arrivalHints = false
    @ViewState private var step = 0
    @Environment(\.accessibilityReduceMotion) var reduce
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer().frame(height: 8)
            if step == 0 {
                Spacer()
                Text("hello").font(.system(size: 82, weight: .light, design: .serif).italic())
                    .foregroundStyle(LinearGradient(colors:[.white,Color(white:0.64)], startPoint:.topLeading,endPoint:.bottomTrailing))
                Text("Welcome to NotchMate X").font(.largeTitle.bold())
                Text("Hover over your camera to open your assistant. Ask about your screen, translate a message, or control your music.").foregroundStyle(.secondary)
                Spacer()
            } else if step == 1 {
                Text("Choose your assistant").font(.largeTitle.bold())
                Picker("AI provider",selection:Binding(get:{app.provider},set:{app.chooseProvider($0)})){
                    Text("ChatGPT").tag("ChatGPT"); Text("Ollama").tag("Ollama")
                }.pickerStyle(.segmented)
                if app.provider == "Ollama" {
                    Text("Run Ollama locally and select an installed model. Screen questions use a vision model.")
                    Picker("Model",selection:Binding(get:{app.model},set:{app.chooseModel($0)})){
                        if !app.models.contains(app.model){Text("Choose a model").tag(app.model)}
                        ForEach(app.models,id:\.self){Text($0).tag($0)}
                    }
                    Button("Refresh models"){app.refreshModels()}
                    Text(app.providerNotice).font(.caption)
                } else {
                    Text("Uses the Codex runtime bundled with a compatible signed-in ChatGPT desktop app.")
                    Label(app.runtimeBin.map { FileManager.default.isExecutableFile(atPath:$0.path) } == true ? "Desktop runtime found" : "Install a compatible ChatGPT desktop app",systemImage:"desktopcomputer").foregroundStyle(.secondary)
                }
                Spacer()
            } else {
                Text("Choose what to allow").font(.largeTitle.bold())
                Text("Enable the features you want. You can revisit these controls in Settings.").foregroundStyle(.secondary)
                HStack {
                    Toggle("Mail writing suggestions",isOn:$composeHints)
                    Toggle("New mail summaries",isOn:$arrivalHints)
                }.font(.caption).onChange(of:composeHints){ _ in app.mailHints.start() }.onChange(of:arrivalHints){ _ in app.mailHints.start() }
                AccessPane()
            }
            HStack {
                if step > 0 {Button("Back"){step -= 1}}
                Spacer()
                Button(step == 2 ? "Open my notch" : "Continue"){
                    if step < 2 {step += 1}
                    else {WelcomeState.remember();app.welcomeWindow?.close();app.welcomeWindow=nil;app.show()}
                }.keyboardShortcut(.defaultAction)
            }
        }.padding(30).frame(width:540,height:480,alignment:.leading)
        .animation(reduce ? nil : .easeInOut(duration:0.22),value:step)
        .background(LinearGradient(colors:[Color(white:0.13),.black],startPoint:.topLeading,endPoint:.bottomTrailing))
        .preferredColorScheme(.dark)
    }
}
