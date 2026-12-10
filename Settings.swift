import AppKit
import SwiftUI
import ServiceManagement

struct PreferencesView:View {
    @ObservedObject var app:Assistant
    @AppStorage("hoverEnabled") var hover=true
    @AppStorage("hoverDelay") var delay=0.0
    @AppStorage("hoverPadding") var padding=16.0
    @AppStorage("autoHide") var retract=true
    @AppStorage("hideDelay") var hideDelay=0.75
    @AppStorage("glassGlow") var glow=0.72
    @AppStorage("edgeMotion") var shimmer=true
    @AppStorage("quickActions") var actions=true
    @AppStorage("notchWidthAdjustment") var width=0
    @AppStorage("leftWing") var leftWing=WingAction.screen.rawValue
    @AppStorage("rightWing") var rightWing=WingAction.voice.rawValue
    @AppStorage("wingWidth") var wingWidth=44.0
    var body:some View {
        TabView {
            Form {
                Toggle("Open when the pointer reaches the notch",isOn:$hover)
                Picker("Hover delay",selection:$delay){Text("Immediate").tag(0.0);Text("Brief").tag(0.18);Text("Deliberate").tag(0.45)}.disabled(!hover)
                Picker("Hover area",selection:$padding){Text("Tight").tag(6.0);Text("Standard").tag(16.0);Text("Wide").tag(28.0)}.disabled(!hover)
                Toggle("Retract when the pointer leaves",isOn:$retract)
                Picker("Retraction delay",selection:$hideDelay){Text("Fast").tag(0.35);Text("Standard").tag(0.75);Text("Relaxed").tag(1.6)}.disabled(!retract)
            }.tabItem{Label("Behavior",systemImage:"cursorarrow")}
            Form {
                Slider(value:$glow,in:0...1){Text("Silver edge glow")}
                Toggle("Animate the glass shimmer",isOn:$shimmer)
                Toggle("Show main shortcuts",isOn:$actions)
                Stepper("Notch width adjustment  \(width) pt",value:$width,in:-48...48,step:4)
                Button("Use measured notch width"){width=0}
            }.tabItem{Label("Appearance",systemImage:"circle.lefthalf.filled")}
            Form {
                Picker("Left control",selection:$leftWing){ForEach(WingAction.allCases,id:\.self){Text($0.rawValue).tag($0.rawValue)}}
                Picker("Right control",selection:$rightWing){ForEach(WingAction.allCases,id:\.self){Text($0.rawValue).tag($0.rawValue)}}
                Slider(value:$wingWidth,in:36...62,step:2){Text("Side width")}
                Text("Hover over the camera to expand. Click either side to run its action.").font(.caption).foregroundStyle(.secondary)
            }.tabItem{Label("Closed notch",systemImage:"rectangle.split.3x1")}
            Form {
                Picker("Answer with",selection:Binding(get:{app.provider},set:{app.chooseProvider($0)})){Text("ChatGPT").tag("ChatGPT");Text("Ollama").tag("Ollama")}.disabled(app.busy)
                if app.provider=="ChatGPT" {
                    Text("Uses your signed-in ChatGPT desktop app and its connected plugins.").font(.caption)
                }else{
                    Picker("Model",selection:Binding(get:{app.model},set:{app.chooseModel($0)})){
                        if !app.models.contains(app.model){Text(app.model.isEmpty ? "Choose model" : app.model).tag(app.model)}
                        ForEach(app.models,id:\.self){Text($0).tag($0)}
                    }.disabled(app.busy)
                    Button("Refresh installed models"){app.refreshModels()}.disabled(app.busy)
                    Text(app.providerNotice.isEmpty ? "Start Ollama and install a model, then refresh. Screen questions require a vision model. Gmail and Calendar use ChatGPT." : app.providerNotice).font(.caption)
                }
            }.tabItem{Label("AI provider",systemImage:"cpu")}
            AccessPane().tabItem{Label("Access",systemImage:"hand.raised")}
            AwarenessPreferences(a:app,book:app.prompts).tabItem{Label("Assistant",systemImage:"sparkles")}
            Form {
                Toggle("Open NotchMate at login",isOn:Binding(get:{app.loginEnabled},set:{_ in app.login()}))
                Picker("Keyboard shortcut",selection:Binding(get:{app.shortcut},set:{if $0 != app.shortcut {app.changeKey()}})){
                    Text("Control + Option + Space").tag(Shortcut.alternate)
                    Text("Command + Space").tag(Shortcut.command)
                }
                Text("For Command + Space, change Spotlight’s shortcut in System Settings → Keyboard first.").font(.caption).foregroundStyle(.secondary)
                if !app.settingsNotice.isEmpty{Text(app.settingsNotice).font(.caption)}
            }.tabItem{Label("General",systemImage:"gearshape")}
        }.formStyle(.grouped).padding(14).frame(width:600,height:455).tint(.gray).preferredColorScheme(.dark)
        .onChange(of:wingWidth){_ in app.relayout()}.onChange(of:width){_ in app.relayout()}.onChange(of:actions){_ in app.relayout()}
    }
}
