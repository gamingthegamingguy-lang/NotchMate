import Foundation
import CoreGraphics

enum Preferences {
    static func register(_ store:UserDefaults = .standard) {
        store.register(defaults:["wingWidth":44.0, "hoverEnabled":true, "hoverDelay":0.0, "hoverPadding":16.0,
                                 "autoHide":true, "hideDelay":0.75, "glassGlow":0.72,
                                 "edgeMotion":true, "quickActions":true])
    }
}
struct HoverGate {
    var entered:TimeInterval?
    var suppressed=false
    mutating func triggered(point:CGPoint, notch:CGRect, padding:CGFloat, delay:Double, time:TimeInterval)->Bool {
        let area=notch.insetBy(dx:-padding,dy:-padding)
        guard area.contains(point) else {entered=nil;suppressed=false;return false}
        guard !suppressed else{return false}
        if entered==nil {entered=time}
        return time-(entered ?? time)>=delay
    }
}
