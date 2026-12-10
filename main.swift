import AppKit
import SwiftUI
import ServiceManagement

final class Panel:NSPanel { override var canBecomeKey:Bool { true }; override func constrainFrameRect(_ frameRect:NSRect,to screen:NSScreen?)->NSRect{frameRect} }
final class WingHost:NSHostingView<Face>{
    override func acceptsFirstMouse(for event:NSEvent?)->Bool{true}
}
final class Assistant:NSObject,ObservableObject,NSApplicationDelegate {
    @Published var page = NotchPage.assistant
    @Published var translationText = ""
    let shelf = Shelf()
    private var captureGeneration = UUID()
    func select(_ next: NotchPage) {
        endDictation()
        page = next
        grace = Date().addingTimeInterval(3)
        if open { animate() }
    }
    @Published var open=false
    @Published var draft=""
    @Published var answer=""
    @Published var busy=false
    @Published var clearance:CGFloat=16
    @Published var preview:NSImage?
    @Published var capturing=false
    var outsideSince:Date?, grace=Date.distantPast
    let panel=Panel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    @Published var provider=UserDefaults.standard.string(forKey:"provider") ?? "ChatGPT"
    @Published var model=UserDefaults.standard.string(forKey:"ollamaModel") ?? ""
    @Published var models:[String]=[]
    @Published var providerNotice=""
    var localTask:Task<Void,Never>?, localHistory:[[String:String]]=[]
    var wingWidth:CGFloat {CGFloat(min(86,max(28,UserDefaults.standard.double(forKey:"wingWidth")+Double(UserDefaults.standard.integer(forKey:"notchWidthAdjustment"))/2)))}
    func refreshModels(){Task{@MainActor in
        do{models=try await Ollama.models();if !models.contains(model){chooseModel(models.first ?? "")}
            providerNotice=models.isEmpty ? "Install a model in Ollama, then refresh." : "Ollama connected on this Mac."}
        catch{providerNotice="Start Ollama on this Mac, then refresh."}
    }}
    func chooseModel(_ name:String){model=name;UserDefaults.standard.set(name,forKey:"ollamaModel");localHistory=[]}
    func chooseProvider(_ name:String){guard !busy else{return};provider=name;UserDefaults.standard.set(name,forKey:"provider");answer="";if name=="Ollama"{runtime.reset();refreshModels()}}
    func wing(_ action:WingAction){switch action{
        case .screen:snapshot()
        case .voice:show();dictate()
        case .chat:show()
        case .settings:settings()
    }}
    func askOllama(_ question:String){
        guard !model.isEmpty else {providerNotice="Choose an Ollama model to start chatting.";settings();return}
        let image:Data?
        if let preview {guard let tiff=preview.tiffRepresentation,let png=NSBitmapImageRep(data:tiff)?.representation(using:.png,properties:[:]) else{answer="Couldn’t attach the screenshot.";show();return};image=png}else{image=nil}
        endDictation();preview=nil;draft="";busy=true;answer="Asking Ollama…";show()
        let id=UUID();requestID=id
        localTask=Task{@MainActor in
            defer{if requestID==id{busy=false;localTask=nil}}
            do{let result=try await Ollama.answer(model:model,history:localHistory,question:question,image:image){text in if self.requestID==id{self.answer=text}}
                guard requestID==id else{return};answer=result;localHistory += [["role":"user","content":question],["role":"assistant","content":result]];localHistory=Array(localHistory.suffix(8))
            }catch{if requestID==id{answer=error is URLError ? "Ollama couldn’t respond. Check that it’s running, then try again." : error.localizedDescription}}
        }
    }
    let prompts=PromptBook()
    let promptEditor=PromptEditorModel()
    var promptWindow:NSWindow?
    @Published var pinned=false
    @Published var copied=false
    private var copyGeneration=0
    func copyAnswer(){
        guard !busy,!answer.isEmpty else{return}
        NSPasteboard.general.clearContents()
        copied=NSPasteboard.general.setString(answer,forType:.string)
        copyGeneration+=1;let current=copyGeneration
        DispatchQueue.main.asyncAfter(deadline:.now()+1.5){if self.copyGeneration==current{self.copied=false}}
    }
    @objc func managePrompts(){
        if open {hide()}
        if promptWindow==nil {
            let w=NSWindow(contentRect:.zero,styleMask:[.titled,.closable],backing:.buffered,defer:false)
            w.title="Saved prompts";w.isReleasedWhenClosed=false
            w.contentViewController=NSHostingController(rootView:PromptEditor(book:prompts,editor:promptEditor))
            w.setContentSize(NSSize(width:550,height:310));w.center();promptWindow=w
        }
        NSApp.activate(ignoringOtherApps:true);promptWindow?.makeKeyAndOrderFront(nil)
    }
    lazy var mailHints=MailHints(self)
    @Published var hintStatus=""
    let runtime=ChatRuntime()
    lazy var speech=Dictation()
    @Published var listening=false
    var pendingText:String?, flush:DispatchWorkItem?
    func dictate(){
        if listening {endDictation();return}
        guard !busy else{return}
        let prefix=draft.trimmingCharacters(in:.whitespacesAndNewlines)
        listening=true
        Task { @MainActor in
            guard listening else{return}
            await speech.start(update:{value in self.draft=prefix.isEmpty ? value : prefix+" "+value},done:{message in
                self.listening=false
                if let message{self.answer=message;self.show()}
            })
        }
    }
    func endDictation(){if listening{speech.stop();listening=false}}
    var runtimeBin:URL? {desktop?.appendingPathComponent("Contents/Resources/codex-cli/bin/codex")}
    let keys=GlobalKey()
    var status:NSStatusItem!, hover:Timer?, motion:Timer?
    var child:Process?, latest="", previous="", requestID=UUID()
    var welcomeWindow:NSWindow?
    var preferencesWindow:NSWindow?
    var gate=HoverGate()
    var compactFrame=CGRect.zero
    @Published var loginEnabled=false
    @Published var settingsNotice=""
    @Published var shortcut=Shortcut(rawValue:UserDefaults.standard.string(forKey:"shortcut") ?? "") ?? .alternate
    func applicationDidFinishLaunching(_ n:Notification) {
        Preferences.register()
        NSWindow.allowsAutomaticWindowTabbing = false
        NSApp.setActivationPolicy(.accessory)
        panel.isOpaque=false; panel.backgroundColor = .clear; panel.hidesOnDeactivate=false
        panel.level = .init(rawValue:NSWindow.Level.statusBar.rawValue+1)
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(spaceChanged),name:NSWorkspace.activeSpaceDidChangeNotification,object:nil)
        let host=WingHost(rootView:Face(a:self)); host.sizingOptions=[]; panel.contentView=host
        keys.pressed={ [weak self] in self?.toggle() }
        if !keys.use(shortcut) { shortcut = .alternate; _=keys.use(shortcut) }
        status=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        status.button?.image=NSImage(systemSymbolName:"waveform",accessibilityDescription:"NotchMate")
        menu()
        compactFrame=rect(false);panel.setFrame(compactFrame,display:true); panel.orderFrontRegardless()
        hover=Timer(timeInterval:0.10,repeats:true){ [weak self] _ in self?.track() }
        hover?.tolerance = 0.025
        RunLoop.main.add(hover!,forMode:.common)
        NotificationCenter.default.addObserver(self,selector:#selector(relayout),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        mailHints.start()
        if WelcomeState.shouldPresent(){welcome()}
    }
    func menu(){
        let m=NSMenu()
        for (title,action) in [("Open NotchMate",#selector(show)),("Welcome to NotchMate…",#selector(welcome)),("Saved prompts…",#selector(managePrompts)),("Settings…",#selector(settings)),("Open at login",#selector(login)),("Use ⌘ Space",#selector(changeKey)),("Quit NotchMate",#selector(quit))] {
            let item=m.addItem(withTitle:title,action:action,keyEquivalent:""); item.target=self
            if action == #selector(login) { item.state=SMAppService.mainApp.status == .enabled ? .on : .off }
            if action == #selector(changeKey) { item.state=shortcut == .command ? .on : .off }
        }
        let calibration=NSMenuItem(title:"Adjust collapsed width",action:nil,keyEquivalent:"")
        let sizes=NSMenu()
        for (name,tag) in [("Narrower by 4 pt",-4),("Wider by 4 pt",4),("Use display measurement",0)] {
            let item=sizes.addItem(withTitle:name,action:#selector(adjustWidth(_:)),keyEquivalent:"")
            item.tag=tag;item.target=self
        }
        calibration.submenu=sizes;m.addItem(calibration);status.menu=m
    }
    @objc func adjustWidth(_ item:NSMenuItem){
        let key="notchWidthAdjustment"
        let next=item.tag==0 ? 0 : min(48,max(-48,UserDefaults.standard.integer(forKey:key)+item.tag))
        UserDefaults.standard.set(next,forKey:key);relayout()
    }
    @objc func settings(){
        if open {hide()}
        loginEnabled = [.enabled,.requiresApproval].contains(SMAppService.mainApp.status)
        if preferencesWindow==nil {
            let w=NSWindow(contentRect:.zero,styleMask:[.titled,.closable,.miniaturizable],backing:.buffered,defer:false)
            w.collectionBehavior = [.moveToActiveSpace,.fullScreenAuxiliary]
            w.title="NotchMate Settings";w.isReleasedWhenClosed=false
            w.contentViewController=NSHostingController(rootView:PreferencesView(app:self))
            w.setContentSize(NSSize(width:600,height:455));w.center();preferencesWindow=w
        }
        NSApp.activate(ignoringOtherApps:true);preferencesWindow?.makeKeyAndOrderFront(nil)
    }
    @objc func quit(){endDictation();runtime.reset(); NSApp.terminate(nil)}
    @objc func login(){ do { if [.enabled,.requiresApproval].contains(SMAppService.mainApp.status) {try SMAppService.mainApp.unregister()} else {try SMAppService.mainApp.register()
        if SMAppService.mainApp.status == .requiresApproval {SMAppService.openSystemSettingsLoginItems()} };loginEnabled = [.enabled,.requiresApproval].contains(SMAppService.mainApp.status);settingsNotice="";menu() } catch { settingsNotice=error.localizedDescription;if preferencesWindow?.isVisible != true {answer=settingsNotice;show()} } }
    @objc func changeKey(){let next:Shortcut=shortcut == .command ? .alternate : .command
        if keys.use(next){shortcut=next;UserDefaults.standard.set(next.rawValue,forKey:"shortcut");menu()}else{settingsNotice="Shortcut unavailable. Change Spotlight’s shortcut in System Settings → Keyboard first.";if preferencesWindow?.isVisible != true {answer=settingsNotice;show()}} }
    func rect(_ expanded:Bool)->CGRect {
        guard let s=NSScreen.screens.first(where:{$0.safeAreaInsets.top>0}) ?? NSScreen.main else{return CGRect(x:0,y:0,width:200,height:28)}
        let inset=max(10,s.safeAreaInsets.top)
        if clearance != inset { clearance=inset }
        let measured=Motion.geometry(frame:s.frame,availableTop:s.visibleFrame.maxY,safe:s.safeAreaInsets.top,left:s.auxiliaryTopLeftArea,right:s.auxiliaryTopRightArea,size:expanded ? CGSize(width:510,height:page != .assistant ? clearance+318 : clearance+42+(answer.isEmpty && !busy ? 218:430)-(UserDefaults.standard.bool(forKey:"quickActions") ? 0:44)+(preview == nil ? 0:84)):nil)
        guard !expanded else{return measured}
        return Wings.frame(camera:measured,side:wingWidth)
    }
    @objc func relayout(){motion?.invalidate();compactFrame=rect(false);panel.setFrame(open ? rect(true):compactFrame,display:true)}
    @objc func spaceChanged() {
        captureGeneration = UUID()
        preview = nil
        mailHints.dismiss()
        if open && !pinned { hide() }
        gate.suppressed = true
        relayout()
        panel.orderFrontRegardless()
    }
    func track(){
        if mailHints.bubble?.isVisible==true{return}
        if RunLoop.current.currentMode == .eventTracking {outsideSince=nil;return}
        guard welcomeWindow?.isVisible != true, preferencesWindow?.isVisible != true, promptWindow?.isVisible != true, NSApp.modalWindow == nil, panel.attachedSheet == nil else{return}
        let now=Date(), p=NSEvent.mouseLocation
        if open {
            guard !pinned, !listening, !(panel.isKeyWindow && (panel.firstResponder as? NSTextView)?.isEditable == true && !draft.isEmpty), UserDefaults.standard.bool(forKey:"autoHide"), !capturing, now > grace, !panel.frame.insetBy(dx:-6,dy:-6).contains(p) else {outsideSince=nil;return}
            if let t=outsideSince {if now.timeIntervalSince(t)>UserDefaults.standard.double(forKey:"hideDelay") {hide()}} else {outsideSince=now}
        } else {
            let prefs=UserDefaults.standard
            guard prefs.bool(forKey:"hoverEnabled") else{gate.entered=nil;return}
            let center=Wings.center(frame:compactFrame,side:wingWidth)
            if p.x<center.minX || p.x>center.maxX {gate.entered=nil;gate.suppressed=false;return}
            if gate.triggered(point:p,notch:compactFrame,padding:prefs.double(forKey:"hoverPadding"),delay:prefs.double(forKey:"hoverDelay"),time:now.timeIntervalSinceReferenceDate){
                expand(focus:false)
            }
        }
    }
    func snapshot(){
        guard !capturing,!busy else{return}
        guard #available(macOS 14,*) else {answer="Screen snapshots need macOS 14 or later.";show();return}
        guard let screen=NSScreen.screens.first(where:{$0.frame.contains(NSEvent.mouseLocation)}) ?? panel.screen,
              let id=screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else{return}
        let token = UUID()
        captureGeneration = token
        preview = nil
        capturing=true
        Task { @MainActor in
            defer {capturing=false}
            do { let img=try await screenSnapshot(id.uint32Value)
                guard token == captureGeneration else { return }
                preview=NSImage(cgImage:img,size:.init(width:img.width,height:img.height))
                if draft.isEmpty {draft="Explain what’s on my screen."};show()
            } catch { guard token == captureGeneration else { return }; answer="Screen capture failed. Allow NotchMate in System Settings → Privacy & Security → Screen & System Audio Recording, then reopen it.";show() }
        }
    }
    func animate(){motion?.invalidate();let start=panel.frame,end=rect(open),begin=ProcessInfo.processInfo.systemUptime
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {panel.setFrame(end,display:true);return}
        let timer=Timer(timeInterval:1/60,repeats:true){[weak self] t in let f=(ProcessInfo.processInfo.systemUptime-begin)/0.22
            self?.panel.setFrame(Motion.frame(from:start,to:end,at:Motion.settle(f)),display:false);if f>=1{t.invalidate()} }
        motion=timer;RunLoop.main.add(timer,forMode:.common)
    }
    @objc func show(){page = .assistant; expand(focus:true)}
    func expand(focus:Bool){mailHints.dismiss();if !open,provider=="ChatGPT",let bin=runtimeBin,FileManager.default.isExecutableFile(atPath:bin.path){runtime.warm(bin)};open=true;gate.entered=nil;outsideSince=nil;grace=Date().addingTimeInterval(1.3);animate();if focus { panel.makeKeyAndOrderFront(nil) } else { panel.orderFrontRegardless() }}
    func hide(){captureGeneration=UUID();preview=nil;pinned=false;endDictation();open=false;gate.suppressed=true;gate.entered=nil;compactFrame=rect(false);animate();panel.resignKey()}
    func toggle(){open ? hide():show()}
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{show();return true}
    var desktop:URL? {NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.openai.codex") ?? (FileManager.default.fileExists(atPath:"/Applications/ChatGPT.app") ? URL(fileURLWithPath:"/Applications/ChatGPT.app"):nil)}
    func handoff(){
        guard let app=desktop else {answer="Install the current ChatGPT desktop app and sign in.";show();return}
        var url=URLComponents(string:"codex://threads/new")!
        url.queryItems=[URLQueryItem(name:"prompt",value:draft.isEmpty ? latest:draft)]
        url.percentEncodedQuery=url.percentEncodedQuery?.replacingOccurrences(of:"+",with:"%2B")
        NSWorkspace.shared.open([url.url!],withApplicationAt:app,configuration:NSWorkspace.OpenConfiguration()){[weak self] _,err in DispatchQueue.main.async{if let err {self?.answer=err.localizedDescription;self?.show()} else {self?.hide()}}}
    }
    func stop(){if provider=="Ollama"{requestID=UUID();localTask?.cancel();localTask=nil;busy=false;answer="Stopped."}else{runtime.reset()}}
    func ask(_ input:String){
        let q=input.trimmingCharacters(in:.whitespacesAndNewlines);guard !q.isEmpty && !busy else{return}
        latest=q
        if provider=="Ollama"{askOllama(q);return}
        guard let bin=runtimeBin,FileManager.default.isExecutableFile(atPath:bin.path) else{answer="Use Open in ChatGPT to continue with your connected plugins.";show();return}
        endDictation()
        var imageURL:URL?
        var attachment:URL?
        if let preview {
            let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            do {
                try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
                guard let tiff=preview.tiffRepresentation,let png=NSBitmapImageRep(data:tiff)?.representation(using:.png,properties:[:]) else {throw CocoaError(.fileWriteUnknown)}
                let file=folder.appendingPathComponent("screen.png");try png.write(to:file,options:.atomic)
                attachment=folder
                imageURL=file
            } catch {try? FileManager.default.removeItem(at:folder);answer="Couldn’t attach this snapshot. Try capturing it again.";show();return}
        }
        let cleanup=attachment
        preview=nil;busy=true;draft="";answer="Asking ChatGPT…";show()
        runtime.ask(q,image:imageURL,bin:bin,onUpdate:{ body in
            self.pendingText=body
            guard self.flush==nil else{return}
            let item=DispatchWorkItem {self.flush=nil;if let text=self.pendingText{self.answer=text};self.pendingText=nil}
            self.flush=item;DispatchQueue.main.asyncAfter(deadline:.now()+0.065,execute:item)
        },done:{ok,body in
            self.flush?.cancel();self.flush=nil;self.pendingText=nil
            if let cleanup {try? FileManager.default.removeItem(at:cleanup)}
            self.busy=false;self.answer=body;if self.open{self.animate()}
        })

    }
}
struct Face:View {
    @ObservedObject var a:Assistant
    @FocusState var focus:Bool
    @Environment(\.accessibilityReduceMotion) var reduce
    @AppStorage("quickActions") var quickActions=true
    @AppStorage("leftWing") var leftWing=WingAction.screen.rawValue
    @AppStorage("rightWing") var rightWing=WingAction.voice.rawValue
    let mint=Color.white
    var body:some View {
        let shape=NotchShape()
        ZStack {
            if a.open {
                Glass(busy:a.busy)
            }else{shape.fill(.black)}
            if a.open {
                GeometryReader { geo in VStack(alignment:.leading,spacing:12){
                    HStack {Image(systemName:"waveform").foregroundStyle(mint);Text("NotchMate X").font(.headline);Spacer();Button{a.pinned.toggle();a.outsideSince=nil}label:{Image(systemName:a.pinned ? "pin.fill":"pin")}.help(a.pinned ? "Unpin notch" : "Keep notch open").accessibilityLabel(a.pinned ? "Unpin notch" : "Keep notch open");Button{a.settings()} label:{Image(systemName:"gearshape")}.help("NotchMate Settings").accessibilityLabel("Settings");Button{a.snapshot()} label:{Label(a.capturing ? "Capturing…" : "Ask about screen",systemImage:"viewfinder")}.disabled(a.busy || a.capturing);Button{a.hide()} label:{Image(systemName:"chevron.up")} }
                    WorkspaceTabs(app:a)
                    switch a.page {
                    case .music: MusicPane()
                    case .shelf: ShelfPane(shelf:a.shelf)
                    case .translate: TranslatorPane(app:a)
                    case .assistant:
                    if let image=a.preview {HStack{Image(nsImage:image).resizable().scaledToFit().frame(height:68);Text("Captured screen").font(.caption);Spacer();Button("Retake"){a.snapshot()}.disabled(a.capturing);Button("Remove"){a.preview=nil;a.animate()}}}
                    HStack{TextField("Ask "+a.provider+"…",text:$a.draft).textFieldStyle(.plain).focused($focus).onSubmit{a.ask(a.draft)}
                        Button{a.dictate()}label:{Image(systemName:a.listening ? "waveform.circle.fill":"mic.fill")}.disabled(a.busy).help(a.listening ? "Stop dictation" : "Dictate a question").accessibilityLabel(a.listening ? "Stop dictation" : "Dictate a question")
                        Button{if a.busy{a.stop()}else{a.ask(a.draft)}}label:{Image(systemName:a.busy ? "stop.circle.fill":"arrow.up.circle.fill").font(.title2).foregroundStyle(mint)}}
                    .padding(10).background(.white.opacity(0.09),in:RoundedRectangle(cornerRadius:12))
                    if quickActions {QuickBar(a:a,book:a.prompts)}
                    if !a.answer.isEmpty {HStack{Spacer();Button{a.copyAnswer()} label:{Label(a.copied ? "Copied" : "Copy answer",systemImage:a.copied ? "checkmark":"doc.on.doc")}.disabled(a.busy)}.font(.caption);ScrollView{Text(a.answer).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}}
                    Spacer(minLength:0)
                    HStack{PromptMenu(app:a,book:a.prompts);Spacer();Text(a.provider).font(.caption).foregroundStyle(.secondary);if a.provider=="ChatGPT"{Button("Open in ChatGPT ↗"){a.handoff()}.disabled(a.preview != nil)}}
                    }
                }.padding(.horizontal,23).padding(.bottom,15).padding(.top,a.clearance+5).buttonStyle(.plain).frame(width:510).frame(width:geo.size.width,alignment:.center).opacity(min(1,max(0,(geo.size.height-a.clearance)/100))) }
                .onAppear{if a.panel.isKeyWindow {focus=true}}.onExitCommand{a.hide()}.onChange(of:a.draft){_ in a.grace=Date().addingTimeInterval(3)}
            }else{HStack(spacing:0){
                wingButton(WingAction(rawValue:leftWing) ?? .screen)
                Button{a.show()}label:{Color.clear.contentShape(Rectangle())}.buttonStyle(.plain).accessibilityLabel("Open assistant")
                wingButton(WingAction(rawValue:rightWing) ?? .voice)
            }}
        }.clipShape(shape).ignoresSafeArea().tint(.white).preferredColorScheme(.dark)
    }
    func wingButton(_ action:WingAction)->some View {
        Button{a.wing(action)}label:{Image(systemName:action.icon).font(.system(size:12,weight:.semibold)).foregroundColor(.white.opacity(0.9)).frame(width:a.wingWidth).frame(maxHeight:.infinity).contentShape(Rectangle())}.buttonStyle(.plain).help(action.rawValue).accessibilityLabel(action.rawValue).disabled((action == .screen || action == .voice) && (a.busy || a.capturing))
    }
    func card(_ title:String,_ icon:String,_ color:Color,_ prompt:String)->some View {Button{a.ask(prompt)}label:{HStack{Image(systemName:icon).foregroundStyle(color);Text(title).font(.caption)}.frame(maxWidth:.infinity).padding(.vertical,10).background(.white.opacity(0.075),in:RoundedRectangle(cornerRadius:10))}.disabled(a.busy || a.preview != nil)}
}
if CommandLine.arguments.contains("--version"){print("NotchMate X 10.1");exit(0)}
#if NOTCH_QA
if CommandLine.arguments.contains("--test-context"){
    var tracker=ArrivalTracker()
    precondition(!tracker.update(id:24,date:500,now:510))
    precondition(!tracker.update(id:24,date:500,now:520))
    precondition(tracker.update(id:25,date:523,now:525))
    precondition(!tracker.update(id:26,date:100,now:525))
    precondition(ContextSignal.gmail(URL(string:"https://mail.google.com/mail/u/0")))
    precondition(!ContextSignal.gmail(URL(string:"https://mail.google.com.example.org")))
    precondition(!ContextSignal.composing(app:"browser",role:"AXTextField",editable:true,gmailPage:true))
    precondition(ContextSignal.composing(app:"browser",role:"AXTextArea",editable:true,gmailPage:true))
    let custom=MainAction(id:"mine",title:"My prompt",icon:"star",prompt:"Test")
    precondition(MainAction.resolve("mine",index:0,options:[custom],chatGPT:false).id=="mine")
    precondition(MainAction.resolve("missing",index:2,options:[],chatGPT:true).id=="day")
    precondition(!MainAction.resolve("mail",index:0,options:MainAction.all,chatGPT:false).connected)
    print("PASS: arrival baseline, freshness, duplicates, compose signals, custom slots and provider fallbacks");exit(0)
}
#endif
let app=NSApplication.shared
let assistant=Assistant()
app.delegate=assistant;app.run()
