import AVFoundation
import Speech

final class Dictation {
    private let audio=AVAudioEngine()
    private var task:SFSpeechRecognitionTask?, request:SFSpeechAudioBufferRecognitionRequest?
    private var token=UUID(), tap=false
    func stop(){
        token=UUID()
        if audio.isRunning{audio.stop()};if tap{audio.inputNode.removeTap(onBus:0);tap=false}
        request?.endAudio();task?.cancel();task=nil;request=nil
    }
    @MainActor func start(update:@escaping(String)->Void,done:@escaping(String?)->Void) async{
        stop();let id=token
        let mic=await AVCaptureDevice.requestAccess(for:.audio)
        guard token==id else{return}
        guard mic else{done("Enable microphone access for NotchMate in Privacy & Security.");return}
        let auth=await withCheckedContinuation{c in SFSpeechRecognizer.requestAuthorization{c.resume(returning:$0)}}
        guard token==id else{return}
        guard auth == .authorized,let recognizer=SFSpeechRecognizer(locale:.current),recognizer.isAvailable else{done("Check Speech Recognition permissions and your dictation language in System Settings.");return}
        do{
            let req=SFSpeechAudioBufferRecognitionRequest();req.shouldReportPartialResults=true
            req.requiresOnDeviceRecognition=recognizer.supportsOnDeviceRecognition
            request=req;let node=audio.inputNode, format=node.outputFormat(forBus:0)
            guard format.sampleRate>0,format.channelCount>0 else{done("Choose a microphone in Sound settings.");return}
            node.installTap(onBus:0,bufferSize:1024,format:format){b,_ in req.append(b)};tap=true
            audio.prepare();try audio.start()
            task=recognizer.recognitionTask(with:req){result,error in
                DispatchQueue.main.async{guard self.token==id else{return}
                    if let result{update(result.bestTranscription.formattedString)}
                    if result?.isFinal==true || error != nil {self.stop();done(error?.localizedDescription)}
                }
            }
        }catch{stop();done(error.localizedDescription)}
    }
}
