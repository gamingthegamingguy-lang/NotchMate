import Foundation

// A single stdio server retains the thread across requests. All state belongs to the main queue.
final class ChatRuntime {
    typealias Object = [String:Any]
    private var process:Process?, writer:FileHandle?
    private var nextID=0, generation=UUID()
    private var pending=[Int:(Result<Object,Error>)->Void]()
    private var ready=false, thread="", turn="", text=""
    private var queued:(String,URL?)?
    private var update:((String)->Void)?, finish:((Bool,String)->Void)?
    var active:Bool { finish != nil }
    func warm(_ bin:URL) {
        guard process==nil else{return}
        let p=Process(), input=Pipe(), out=Pipe(), token=UUID()
        generation=token
        p.executableURL=bin
        p.arguments=["app-server","--enable","apps","--disable","shell_tool","--disable","unified_exec","--disable","computer_use","--stdio"]
        p.standardInput=input;p.standardOutput=out;p.standardError=FileHandle.nullDevice
        p.currentDirectoryURL=FileManager.default.temporaryDirectory
        do{try p.run()}catch{return}
        process=p;writer=input.fileHandleForWriting
        DispatchQueue.global(qos:.userInitiated).async {
            var buffer=Data()
            while true {
                let bytes=out.fileHandleForReading.availableData
                if bytes.isEmpty{break};buffer.append(bytes)
                while let end=buffer.firstIndex(of:10) {
                    let line=Data(buffer[..<end]);buffer.removeSubrange(...end)
                    if let obj=(try? JSONSerialization.jsonObject(with:line)) as? Object{
                        DispatchQueue.main.async{if self.generation==token{self.receive(obj)}}
                    }
                }
            }
            DispatchQueue.main.async{if self.generation==token{self.reset("ChatGPT disconnected. Try again or open ChatGPT desktop.")}}
        }
        request("initialize",["clientInfo":["name":"notchmate","version":"10.1"],"capabilities":["experimentalApi":true]]){result in
            guard case .success=result else{self.reset("ChatGPT initialization failed.");return}
            self.send(["method":"initialized"])
            self.request("thread/start",["ephemeral":true,"sandbox":"read-only","approvalPolicy":"never","cwd":FileManager.default.temporaryDirectory.path,"developerInstructions":"You are a concise Mac personal assistant. Use connected ChatGPT plugins for mail, calendar and personal information. If access or approval is missing, explain it."]){r in
                guard case let .success(v)=r,let t=v["thread"] as? Object,let id=t["id"] as? String else{self.reset("Couldn’t open a ChatGPT thread. Try Open in ChatGPT.");return}
                self.thread=id;self.ready=true;self.dispatchTurn()
            }
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+20){if self.generation==token && !self.ready{self.reset("ChatGPT startup timed out. Check the desktop app and try again.")}}
    }
    func ask(_ prompt:String,image:URL?,bin:URL,onUpdate:@escaping(String)->Void,done:@escaping(Bool,String)->Void){
        warm(bin);guard process != nil else{done(false,"Couldn’t launch the ChatGPT runtime.");return}
        update=onUpdate;finish=done;queued=(prompt,image);text="";dispatchTurn()
    }
    private func dispatchTurn(){
        guard ready,let (prompt,image)=queued else{return};queued=nil
        var items:[Object]=[["type":"text","text":prompt]]
        if let image {items.append(["type":"localImage","path":image.path])}
        request("turn/start",["threadId":thread,"input":items,"effort":"low"]){r in
            if case let .success(o)=r {self.turn=(o["turn"] as? Object)?["id"] as? String ?? ""}
            else{self.complete(false,"ChatGPT couldn’t start the reply. Try Open in ChatGPT.")}
        }
    }
    private func send(_ obj:Object){
        guard let writer, var bytes=try? JSONSerialization.data(withJSONObject:obj) else{return}
        bytes.append(10);do{try writer.write(contentsOf:bytes)}catch{reset("ChatGPT connection closed.")}
    }
    private func request(_ method:String,_ params:Object,_ callback:@escaping(Result<Object,Error>)->Void){
        nextID+=1;pending[nextID]=callback;send(["id":nextID,"method":method,"params":params])
    }
    private func receive(_ obj:Object){
        if let method=obj["method"] as? String {
            let p=obj["params"] as? Object ?? [:]
            if let id=obj["id"]{
                if method=="mcpServer/elicitation/request"{send(["id":id,"result":["action":"decline"]]);update?("This plugin needs approval in ChatGPT desktop.")}
                else{send(["id":id,"error":["code":-32601,"message":"Use the desktop app for this interaction."]])};return
            }
            guard active,p["threadId"] as? String==thread else{return}
            switch method {
            case "item/agentMessage/delta":if let delta=p["delta"] as? String{text+=delta;update?(text)}
            case "item/completed":if let i=p["item"] as? Object,i["type"] as? String=="agentMessage",let s=i["text"] as? String{text=s;update?(s)}
            case "turn/completed":let t=p["turn"] as? Object;let ok=t?["status"] as? String=="completed" && !text.isEmpty
                complete(ok,ok ? text : ((t?["error"] as? Object)?["message"] as? String ?? "ChatGPT could not complete the request. Try Open in ChatGPT."))
            default:break
            }
        }else if let id=obj["id"] as? Int,let callback=pending.removeValue(forKey:id){
            if let result=obj["result"] as? Object{callback(.success(result))}else{callback(.failure(NSError(domain:"NotchMate",code:1)))}
        }
    }
    private func complete(_ ok:Bool,_ message:String){let f=finish;finish=nil;update=nil;queued=nil;turn="";f?(ok,message)}
    func reset(_ reason:String="Stopped."){
        generation=UUID();let p=process;process=nil;try? writer?.close();writer=nil
        if p?.isRunning==true{p?.terminate()};ready=false;thread="";pending.removeAll();complete(false,reason)
    }
}
