import AppKit
import ApplicationServices
import SwiftUI

enum ContextSignal {
    static func gmail(_ url:URL?)->Bool {url?.scheme=="https" && url?.host?.lowercased()=="mail.google.com"}
    static func composing(app:String,role:String,editable:Bool,gmailPage:Bool)->Bool{
        // Multi-line editors exclude recipient, password, address and search fields.
        role=="AXTextArea" && (app=="com.apple.mail" || (gmailPage && editable))
    }
}
private func attribute(_ node:AXUIElement,_ key:String)->CFTypeRef?{
    var value:CFTypeRef?
    guard AXUIElementCopyAttributeValue(node,key as CFString,&value) == .success else{return nil}
    return value
}
private func element(_ value:CFTypeRef?)->AXUIElement?{
    guard let value,CFGetTypeID(value)==AXUIElementGetTypeID() else{return nil}
    return (value as! AXUIElement)
}
enum MailContext {
    static let browsers:Set<String>=["com.apple.Safari","com.google.Chrome","com.microsoft.edgemac","com.brave.Browser","company.thebrowser.Browser","org.mozilla.firefox"]
    static func editor(pid:pid_t,bundle:String)->Bool {
        guard AXIsProcessTrusted(),bundle=="com.apple.mail" || browsers.contains(bundle) else{return false}
        let application=AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application,0.2)
        guard let focus=element(attribute(application,"AXFocusedUIElement")),
              let role=attribute(focus,"AXRole") as? String,role=="AXTextArea" else{return false}
        if bundle=="com.apple.mail"{return true}
        var cursor:AXUIElement?=focus
        for _ in 0..<18 {
            guard let node=cursor else{break}
            if attribute(node,"AXRole") as? String=="AXWebArea" {
                let url=attribute(node,"AXURL") as? URL
                return ContextSignal.composing(app:bundle,role:role,editable:true,gmailPage:ContextSignal.gmail(url))
            }
            cursor=element(attribute(node,"AXParent"))
        }
        return false
    }
    // Script receives only an integer message ID; queries run only while Apple Mail is open.
    static func mail(_ id:Int?=nil)throws->String{
        let js:String
        if let id {
            js="const m=Application('com.apple.mail').inbox.messages.byId("+String(id)+"); String(m.subject()).slice(0,200)+'\\n'+String(m.content()).slice(0,5000)"
        }else{
            js="const m=Application('com.apple.mail').inbox.messages.whose({dateReceived:{_greaterThan:new Date(Date.now()-120000)}}); const dates=m.dateReceived(); let k=-1; for(let i=0;i<dates.length;i++){if(k<0 || dates[i]>dates[k])k=i}; JSON.stringify(k<0?{id:0,time:0}:{id:m[k].id(),time:new Date(dates[k]).getTime()})"
        }
        let proc=Process(),pipe=Pipe()
        proc.executableURL=URL(fileURLWithPath:"/usr/bin/osascript")
        proc.arguments=["-l","JavaScript","-e",js];proc.standardOutput=pipe;proc.standardError=FileHandle.nullDevice
        try proc.run()
        let timeout=DispatchWorkItem{if proc.isRunning{proc.terminate()}}
        DispatchQueue.global().asyncAfter(deadline:.now()+20,execute:timeout)
        let data=pipe.fileHandleForReading.readDataToEndOfFile();proc.waitUntilExit();timeout.cancel()
        guard proc.terminationStatus==0 else{throw NSError(domain:"NotchMate",code:1,userInfo:[NSLocalizedDescriptionKey:"Apple Mail could not be read. Check Automation permissions and that Mail is open."])}
        return String(decoding:data,as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines)
    }
}
struct ArrivalTracker {
    var baseline:Int?
    mutating func update(id:Int,date:Double,now:Double)->Bool{
        let prior=baseline;baseline=id
        return prior != nil && prior != id && now-date >= -5 && now-date<120
    }
}
final class MailHints {
    weak var owner:Assistant?
    var timer:Timer?, bubble:NSPanel?
    var scanning=false,mailScanning=false,composeShown=false
    var lastCompose=Date.distantPast
    var lastMail=Date.distantPast, arrival=ArrivalTracker(), expiry:DispatchWorkItem?
    var permissionIssue=false
    init(_ owner:Assistant){self.owner=owner}
    func start(){
        timer?.invalidate();timer=nil;dismiss();composeShown=false;arrival=ArrivalTracker();lastMail = .distantPast;permissionIssue=false
        let d=UserDefaults.standard
        guard d.bool(forKey:"composeHints") || d.bool(forKey:"arrivalHints") else{return}
        let t=Timer(timeInterval:2,repeats:true){[weak self] _ in self?.tick()};timer=t;RunLoop.main.add(t,forMode:.common)
    }
    func dismiss(){expiry?.cancel();bubble?.orderOut(nil);bubble=nil}
    func tick(){
        guard let a=owner else{return}
        let d=UserDefaults.standard
        guard !a.open,a.welcomeWindow?.isVisible != true,a.preferencesWindow?.isVisible != true,!a.busy else{dismiss();return}
        if d.bool(forKey:"composeHints"),!scanning,let front=NSWorkspace.shared.frontmostApplication,let bundle=front.bundleIdentifier{
            let pid=front.processIdentifier;scanning=true
            DispatchQueue.global(qos:.utility).async{
                let active=MailContext.editor(pid:pid,bundle:bundle)
                DispatchQueue.main.async{
                    self.scanning=false
                    guard d.bool(forKey:"composeHints"),NSWorkspace.shared.frontmostApplication?.processIdentifier==pid else{return}
                    if !active{self.composeShown=false}
                    if active && !self.composeShown && Date().timeIntervalSince(self.lastCompose)>120 && self.present("Writing an email?",button:"Help me draft",action:{
                        a.draft=PromptBook.insert("Help me draft an email. Ask me who it’s for, what I want to say, and the tone.",into:a.draft);a.show()
                    }){self.composeShown=true;self.lastCompose=Date()}
                }
            }
        }
        guard d.bool(forKey:"arrivalHints"),!permissionIssue,!mailScanning,Date().timeIntervalSince(lastMail)>25 else{return}
        guard !NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.mail").isEmpty else{arrival=ArrivalTracker();return}
        lastMail=Date();mailScanning=true
        DispatchQueue.global(qos:.utility).async{
            let result=Result{try MailContext.mail()}
            DispatchQueue.main.async{
                self.mailScanning=false
                guard d.bool(forKey:"arrivalHints") else{return}
                guard case let .success(raw)=result else{self.permissionIssue=true;a.hintStatus="Mail access failed. Check Privacy & Security → Automation, then toggle new-mail suggestions off and on.";return}
                guard let row=(try? JSONSerialization.jsonObject(with:Data(raw.utf8))) as? [String:Any],let id=row["id"] as? Int,let ms=row["time"] as? Double else{return}
                if self.arrival.update(id:id,date:ms/1000,now:Date().timeIntervalSince1970){
                    _=self.present("New message in Apple Mail",button:"Prepare summary"){
                        DispatchQueue.global().async{
                            let message=Result{try MailContext.mail(id)}
                            DispatchQueue.main.async{switch message{
                            case .success(let body):a.draft=PromptBook.insert("Summarize this email and flag any action I need to take.\n\n"+body,into:a.draft)
                            case .failure(let e):a.answer=e.localizedDescription
                            };a.show()}
                        }
                    }
                }
            }
        }
    }
    func present(_ title:String,button:String,action:@escaping()->Void)->Bool{
        guard let a=owner,!a.open,!a.busy,bubble==nil,a.welcomeWindow?.isVisible != true,a.preferencesWindow?.isVisible != true else{return false}
        let panel=NSPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isOpaque=false;panel.backgroundColor = .clear;panel.hidesOnDeactivate=false;panel.level = .statusBar;panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary]
        let view=HStack(spacing:10){Image(systemName:"envelope");Text(title).font(.caption);Button(button){self.dismiss();action()};Button{self.dismiss()}label:{Image(systemName:"xmark")}.help("Dismiss")}.padding(11).background(.regularMaterial,in:Capsule()).preferredColorScheme(.dark)
        let host=NSHostingView(rootView:view);panel.contentView=host
        let size=host.fittingSize;panel.setFrame(CGRect(x:a.compactFrame.midX-size.width/2,y:a.compactFrame.minY-size.height-5,width:size.width,height:size.height),display:true)
        bubble=panel;panel.orderFrontRegardless()
        let end=DispatchWorkItem{[weak self] in self?.dismiss()};expiry=end;DispatchQueue.main.asyncAfter(deadline:.now()+10,execute:end);return true
    }
}
