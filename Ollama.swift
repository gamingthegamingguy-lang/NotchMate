import Foundation
struct OllamaError:LocalizedError {
    var errorDescription:String?
    init(_ message:String){errorDescription=message}
}
enum Ollama {
    private static let base=URL(string:"http://127.0.0.1:11434/api/")!
    private static let session:URLSession={
        let c=URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest=120
        c.connectionProxyDictionary=[:]
        #if NOTCH_QA
        c.protocolClasses=[OllamaFixture.self]
        #endif
        return URLSession(configuration:c)
    }()
    static func models() async throws->[String]{
        let (data,response)=try await session.data(from:base.appendingPathComponent("tags"))
        guard (response as? HTTPURLResponse)?.statusCode==200,
              let obj=try JSONSerialization.jsonObject(with:data) as? [String:Any],
              let models=obj["models"] as? [[String:Any]] else{throw OllamaError("Couldn’t list Ollama models.")}
        return models.compactMap{$0["name"] as? String}.sorted()
    }
    static func answer(model:String,history:[[String:String]],question:String,image:Data?,update:@escaping @MainActor(String)->Void) async throws->String {
        guard !model.isEmpty else{throw OllamaError("Choose an installed model in Settings → AI provider.")}
        var current:[String:Any]=["role":"user","content":question]
        if let image{current["images"]=[image.base64EncodedString()]}
        var messages:[[String:Any]]=history.suffix(8).map{$0};messages.append(current)
        var r=URLRequest(url:base.appendingPathComponent("chat"));r.httpMethod="POST"
        r.setValue("application/json",forHTTPHeaderField:"Content-Type")
        r.httpBody=try JSONSerialization.data(withJSONObject:["model":model,"messages":messages,"stream":true])
        let (stream,response)=try await session.bytes(for:r)
        guard (response as? HTTPURLResponse)?.statusCode==200 else{throw OllamaError("Ollama rejected the request. Check the model, and choose a vision model for screenshots.")}
        var text="",last=Date.distantPast
        for try await line in stream.lines where !line.isEmpty{
            try Task.checkCancellation()
            guard let obj=try JSONSerialization.jsonObject(with:Data(line.utf8)) as? [String:Any] else{continue}
            if let error=obj["error"] as? String{throw OllamaError(error)}
            if let m=obj["message"] as? [String:Any],let part=m["content"] as? String{text+=part}
            if Date().timeIntervalSince(last)>0.06{await update(text);last=Date()}
            if obj["done"] as? Bool==true && !text.isEmpty{return text}
        }
        throw OllamaError("Ollama ended the stream before the reply was complete.")
    }
}
enum WingAction:String,CaseIterable {
    case screen="Ask about screen",voice="Dictate",chat="Open assistant",settings="Settings"
    var icon:String {switch self{case .screen:return "viewfinder";case .voice:return "waveform";case .chat:return "bubble.left";case .settings:return "gearshape"}}
}
