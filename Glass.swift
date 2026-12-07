import SwiftUI
import AppKit
import ScreenCaptureKit

struct NotchShape: Shape {
    func path(in r:CGRect)->Path {
        let c=min(24,r.height/2), w=min(8,r.height/4)
        var p=Path();p.move(to:.zero);p.addLine(to:.init(x:r.width,y:0))
        p.addQuadCurve(to:.init(x:r.width-w,y:w),control:.init(x:r.width-w,y:0))
        p.addLine(to:.init(x:r.width-w,y:r.height-c))
        p.addQuadCurve(to:.init(x:r.width-w-c,y:r.height),control:.init(x:r.width-w,y:r.height))
        p.addLine(to:.init(x:w+c,y:r.height));p.addQuadCurve(to:.init(x:w,y:r.height-c),control:.init(x:w,y:r.height))
        p.addLine(to:.init(x:w,y:w));p.addQuadCurve(to:.zero,control:.init(x:w,y:0));p.closeSubpath();return p
    }
}
struct DesktopBlur:NSViewRepresentable {
    func makeNSView(context:Context)->NSVisualEffectView {
        let v=NSVisualEffectView();v.material = .hudWindow;v.blendingMode = .behindWindow;v.state = .active;return v
    }
    func updateNSView(_ v:NSVisualEffectView,context:Context){}
}
struct Glass:View {
    @AppStorage("glassGlow") var glow=0.72
    @AppStorage("edgeMotion") var shimmer=true
    let busy:Bool
    @Environment(\.accessibilityReduceMotion) var reduce
    @Environment(\.accessibilityReduceTransparency) var solid
    var body:some View {
        let shell=NotchShape()
        ZStack {
            if solid {Color(white:0.09)}else{
                if #available(macOS 26,*) {Color.clear.glassEffect(.regular.tint(Color.black.opacity(0.42)),in:shell)} else {DesktopBlur()}
                LinearGradient(colors:[.black.opacity(0.65),Color(white:0.16).opacity(0.38),.black.opacity(0.34)],startPoint:.top,endPoint:.bottom)
            }
            TimelineView(.animation(minimumInterval:1/12,paused:reduce || !shimmer || !busy)){ctx in
                let cycle:Double=busy ? 3.4:10
                let phase=(reduce || !shimmer || !busy) ? 30:360*ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:cycle)/cycle
                let edge=AngularGradient(colors:[.white,Color(white:0.32),Color(white:0.76),.white,Color(white:0.16),Color(white:0.64),.white],center:.center,angle:.degrees(phase))
                ZStack {
                    shell.stroke(edge,lineWidth:busy ? 9:6).opacity(0.15)
                    shell.stroke(edge,lineWidth:4).opacity(0.36)
                    shell.stroke(edge,lineWidth:2.8)
                    shell.stroke(LinearGradient(colors:[.white.opacity(0.7),.clear,.white.opacity(0.35)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:1.4)
                }.opacity(glow)
            }
        }.clipShape(shell).saturation(0).allowsHitTesting(false)
    }
}
@available(macOS 14,*)
func screenSnapshot(_ id:CGDirectDisplayID) async throws -> CGImage {
    let content=try await SCShareableContent.excludingDesktopWindows(false,onScreenWindowsOnly:true)
    guard let display=content.displays.first(where:{$0.displayID==id}) else{throw NSError(domain:"NotchMate",code:1,userInfo:[NSLocalizedDescriptionKey:"The selected display disconnected. Try again."])}
    let excluded=content.applications.filter{$0.processID==ProcessInfo.processInfo.processIdentifier}
    let filter=SCContentFilter(display:display,excludingApplications:excluded,exceptingWindows:[])
    let config=SCStreamConfiguration()
    config.width=min(2400,Int(Double(display.width)*2))
    config.height=max(1,config.width*display.height/max(1,display.width))
    config.showsCursor=false
    return try await SCScreenshotManager.captureImage(contentFilter:filter,configuration:config)
}
