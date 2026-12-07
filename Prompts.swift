import AppKit
import SwiftUI

struct SavedPrompt:Codable,Identifiable,Equatable {
    let id:UUID
    var name:String
    var text:String
}
final class PromptBook:ObservableObject {
    @Published private(set) var items:[SavedPrompt]
    private let defaults:UserDefaults
    private let key="savedPromptsV1"
    init(_ defaults:UserDefaults = .standard){
        self.defaults=defaults
        if let data=defaults.data(forKey:key){items=(try? JSONDecoder().decode([SavedPrompt].self,from:data)) ?? []}
        else {items=[SavedPrompt(id:UUID(),name:"Quiz me",text:"Quiz me on the topic below. Ask one question at a time and explain any mistakes."),SavedPrompt(id:UUID(),name:"Explain step by step",text:"Explain this step by step, with a worked example I can follow.")]}
    }
    @discardableResult func save(id:UUID?,name:String,text:String)->UUID?{
        let title=name.trimmingCharacters(in:.whitespacesAndNewlines), body=text.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !title.isEmpty && !body.isEmpty else{return nil}
        let entry=SavedPrompt(id:id ?? UUID(),name:title,text:body)
        if let index=items.firstIndex(where:{$0.id==entry.id}){items[index]=entry}else{items.append(entry)}
        persist();return entry.id
    }
    func remove(_ id:UUID){items.removeAll{$0.id==id};persist()}
    private func persist(){if let data=try? JSONEncoder().encode(items){defaults.set(data,forKey:key)}}
    static func insert(_ prompt:String,into draft:String)->String{
        draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ? prompt : draft+"\n"+prompt
    }
}
final class PromptEditorModel:ObservableObject{
    @Published var id:UUID?
    @Published var name=""
    @Published var text=""
    func select(_ p:SavedPrompt?){id=p?.id;name=p?.name ?? "";text=p?.text ?? ""}
}
struct PromptEditor:View {
    @ObservedObject var book:PromptBook
    @ObservedObject var editor:PromptEditorModel
    var body:some View {
        HStack(spacing:16){
            VStack(alignment:.leading){
                Button{editor.select(nil)} label:{Label("New prompt",systemImage:"plus")}
                ScrollView{VStack(alignment:.leading){ForEach(book.items){p in
                    Button{editor.select(p)} label:{Text(p.name).frame(maxWidth:.infinity,alignment:.leading).padding(6).background(editor.id==p.id ? Color.white.opacity(0.13):.clear,in:RoundedRectangle(cornerRadius:6))}.buttonStyle(.plain)
                }}}
            }.frame(width:145)
            Divider()
            VStack(alignment:.leading,spacing:9){
                Text("Name").font(.caption)
                TextField("e.g. Plan my revision",text:$editor.name)
                Text("Prompt").font(.caption)
                TextEditor(text:$editor.text).font(.body).border(.secondary.opacity(0.3))
                HStack{
                    if let id=editor.id{Button("Delete",role:.destructive){book.remove(id);editor.select(nil)}}
                    Spacer()
                    Button("Save"){editor.id=book.save(id:editor.id,name:editor.name,text:editor.text)}.disabled(editor.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || editor.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                }
            }
        }.padding(18).frame(width:550,height:310).preferredColorScheme(.dark)
    }
}
struct PromptMenu:View{
    @ObservedObject var app:Assistant
    @ObservedObject var book:PromptBook
    var body:some View{
        Menu{
            ForEach(book.items){p in Button(p.name){app.draft=PromptBook.insert(p.text,into:app.draft);app.grace=Date().addingTimeInterval(4)}}
            Divider()
            Button("Manage prompts…"){app.managePrompts()}
        } label:{Label("Prompts",systemImage:"text.badge.plus")}.fixedSize().menuStyle(.borderlessButton).disabled(app.listening)
    }
}
