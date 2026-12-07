import AppKit
import SwiftUI

enum WelcomeState {
    static let key="hasShownNotchMateWelcome"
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
            w.setContentSize(NSSize(width:520,height:460));w.center();welcomeWindow=w
        }
        NSApp.activate(ignoringOtherApps:true)
        welcomeWindow?.makeKeyAndOrderFront(nil)
        WelcomeState.remember()
    }
}

struct WelcomeView:View {
    @ObservedObject var app:Assistant
    @AppStorage("leftWing") private var left=WingAction.screen.rawValue
    @AppStorage("rightWing") private var right=WingAction.voice.rawValue
    @AppStorage("hoverEnabled") private var hover=true
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Spacer()
                HStack {
                    Image(systemName:(WingAction(rawValue:left) ?? .screen).icon)
                    Spacer()
                    Image(systemName:(WingAction(rawValue:right) ?? .voice).icon)
                }.padding(.horizontal,18).frame(width:214,height:38)
                    .background(Color.black,in:NotchShape()).accessibilityHidden(true)
                Spacer()
            }
            Text("Welcome to NotchMate").font(.system(size:31,weight:.semibold))
            Text(hover ? "Hover over the camera to open your assistant, or press " + app.shortcut.title + "." : "Press " + app.shortcut.title + " to open your assistant. You can turn on hover in Settings.")
                .foregroundStyle(.secondary)
            HStack(spacing:10){wing("Left side",left);wing("Right side",right)}
            Divider()
            HStack {
                Text("Answer with").font(.headline)
                Spacer()
                Picker("AI provider",selection:Binding(get:{app.provider},set:{app.chooseProvider($0)})){
                    Text("ChatGPT").tag("ChatGPT");Text("Ollama").tag("Ollama")
                }.pickerStyle(.segmented).labelsHidden().frame(width:210).disabled(app.busy)
            }
            if app.provider=="ChatGPT" {
                Text("Sign in to the ChatGPT desktop app to use your connected plugins from the notch.").foregroundStyle(.secondary)
            } else {
                HStack {
                    Picker("Model",selection:Binding(get:{app.model},set:{app.chooseModel($0)})){
                        if !app.models.contains(app.model){Text(app.model.isEmpty ? "Choose a model" : app.model).tag(app.model)}
                        ForEach(app.models,id:\.self){Text($0).tag($0)}
                    }.disabled(app.busy)
                    Button("Refresh"){app.refreshModels()}
                }
                Text(app.providerNotice.isEmpty ? "Start Ollama on your Mac and refresh the model list." : app.providerNotice).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength:0)
            HStack {
                Button("Settings…"){app.welcomeWindow?.close();app.settings()}
                Spacer()
                Button("Open my notch"){app.welcomeWindow?.close();app.show()}.keyboardShortcut(.defaultAction)
            }
        }.padding(.horizontal,32).padding(.bottom,26).frame(width:520,height:460)
            .background(LinearGradient(colors:[Color(white:0.14),Color(white:0.055)],startPoint:.topLeading,endPoint:.bottomTrailing))
            .preferredColorScheme(.dark).tint(.gray)
    }
    private func wing(_ side:String,_ raw:String)->some View {
        let action=WingAction(rawValue:raw) ?? .chat
        return VStack(alignment:.leading,spacing:6){
            Text(side).font(.caption).foregroundStyle(.secondary)
            Label(action.rawValue,systemImage:action.icon).font(.headline)
        }.padding(12).frame(maxWidth:.infinity,alignment:.leading).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:12))
    }
}
