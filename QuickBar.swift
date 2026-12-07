import SwiftUI
import ApplicationServices

struct MainAction:Identifiable {
    let id:String,title:String,icon:String,prompt:String
    var connected=false
    static let all=[
        Self(id:"mail",title:"Check inbox",icon:"envelope",prompt:"Use my connected Gmail plugin to summarize my recent school email and flag messages needing a reply.",connected:true),
        Self(id:"school",title:"Deadlines",icon:"graduationcap",prompt:"Use my Gmail plugin to find school assignments and upcoming deadlines.",connected:true),
        Self(id:"day",title:"Plan my day",icon:"calendar",prompt:"Use my Google Calendar and Gmail plugins to plan the rest of today.",connected:true),
        Self(id:"write",title:"Draft email",icon:"square.and.pencil",prompt:"Help me write an email. Ask me about its recipient, purpose and tone."),
        Self(id:"reply",title:"Draft reply",icon:"arrowshape.turn.up.left",prompt:"Help me reply to the following message. Keep the reply clear and polite:\n"),
        Self(id:"polish",title:"Polish text",icon:"textformat",prompt:"Improve the clarity and punctuation of the following text while keeping my wording and tone:\n"),
        Self(id:"translate",title:"Translate",icon:"globe",prompt:"Translate the following text. Ask me for the target language if I haven’t specified it:\n"),
        Self(id:"quiz",title:"Quiz me",icon:"questionmark.bubble",prompt:"Quiz me on the following topic, one question at a time:\n"),
        Self(id:"summarize",title:"Summarize",icon:"list.bullet",prompt:"Summarize the following text and list any action items:\n")
    ]
    static func choices(_ book:PromptBook)->[Self]{all+book.items.map{Self(id:$0.id.uuidString,title:$0.name,icon:"bookmark",prompt:$0.text)}}
    static func resolve(_ id:String,index:Int,options:[Self],chatGPT:Bool)->Self{
        let item=options.first{$0.id==id} ?? all[index]
        return item.connected && !chatGPT ? all[[3,5,7][index]] : item
    }
}
struct ShortcutGlass:ViewModifier {
    @Environment(\.accessibilityReduceTransparency) var solid
    @ViewBuilder func body(content:Content)->some View {
        if #available(macOS 26,*),!solid{content.glassEffect(.regular.tint(Color.black.opacity(0.18)),in:Capsule())}
        else {content.background(Color(white:0.14),in:Capsule()).overlay(Capsule().strokeBorder(.white.opacity(0.12)))}
    }
}
struct QuickBar:View{
    @ObservedObject var a:Assistant
    @ObservedObject var book:PromptBook
    @AppStorage("slot1") var one="mail"
    @AppStorage("slot2") var two="school"
    @AppStorage("slot3") var three="day"
    var body:some View {
        HStack(spacing:6){ForEach(0..<3,id:\.self){i in
            let action=MainAction.resolve([one,two,three][i],index:i,options:MainAction.choices(book),chatGPT:a.provider=="ChatGPT")
            Button{
                if action.connected{a.ask(action.prompt)}else{a.draft=PromptBook.insert(action.prompt,into:a.draft);a.grace=Date().addingTimeInterval(4)}
            }label:{Label(action.title,systemImage:action.icon).lineLimit(1).font(.caption).frame(maxWidth:.infinity).padding(.vertical,9)
                .modifier(ShortcutGlass())}
            .buttonStyle(.plain).help(action.prompt).disabled(a.busy || a.listening || (action.connected && a.preview != nil))
        }}
    }
}
struct AwarenessPreferences:View {
    @ObservedObject var a:Assistant
    @ObservedObject var book:PromptBook
    @AppStorage("slot1") var one="mail"
    @AppStorage("slot2") var two="school"
    @AppStorage("slot3") var three="day"
    @AppStorage("composeHints") var compose=false
    @AppStorage("arrivalHints") var arrival=false
    func slot(_ name:String,_ binding:Binding<String>)->some View{
        Picker(name,selection:binding){ForEach(MainAction.choices(book)){action in Text(action.title).tag(action.id)}}
    }
    var body:some View{
        Form{
            Section("Main shortcuts"){
                slot("Left",$one);slot("Center",$two);slot("Right",$three)
                Button("Edit saved prompts…"){a.managePrompts()}
            }
            Section("Mail awareness"){
                Toggle("Offer writing help in a mail editor",isOn:$compose)
                Text("Checks the focused field in Apple Mail and supported Gmail browsers. Requires Accessibility access.").font(.caption)
                if compose && !AXIsProcessTrusted(){Button("Allow Accessibility access…"){let options=["AXTrustedCheckOptionPrompt":true] as CFDictionary;_=AXIsProcessTrustedWithOptions(options)}}
                Toggle("Offer a summary when Apple Mail receives mail",isOn:$arrival)
                Text("Keep Apple Mail running. Only the message ID and arrival time are checked until you choose Prepare summary. Review the draft before sending it.").font(.caption)
                if !a.hintStatus.isEmpty{Text(a.hintStatus).font(.caption)}
            }
        }.formStyle(.grouped).onChange(of:compose){_ in a.hintStatus="";a.mailHints.start()}.onChange(of:arrival){_ in a.hintStatus="";a.mailHints.start()}
    }
}
