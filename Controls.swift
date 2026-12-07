import AppKit
import Carbon

enum Shortcut: String, CaseIterable {
    case alternate, command
    var title: String { self == .command ? "⌘ Space" : "⌃ ⌥ Space" }
    var flags: UInt32 { UInt32(self == .command ? cmdKey : controlKey | optionKey) }
}

final class GlobalKey {
    var pressed: (() -> Void)?
    private var reference: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var current: Shortcut?
    private let signature = OSType(0x4E4D6174)
    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, opaque in
            guard let event, let opaque else { return OSStatus(eventNotHandledErr) }
            let owner = Unmanaged<GlobalKey>.fromOpaque(opaque).takeUnretainedValue()
            var id = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard status == noErr, id.signature == owner.signature else { return OSStatus(eventNotHandledErr) }
            DispatchQueue.main.async { owner.pressed?() }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }
    func use(_ key: Shortcut) -> Bool {
        guard handler != nil else { return false }
        if key == current { return true }
        var fresh: EventHotKeyRef?
        let id = EventHotKeyID(signature: signature, id: key == .command ? 2 : 1)
        guard RegisterEventHotKey(UInt32(kVK_Space), key.flags, id, GetApplicationEventTarget(), 0, &fresh) == noErr,
              let fresh else { return false }
        if let reference { UnregisterEventHotKey(reference) }
        reference = fresh
        current = key
        return true
    }
    deinit {
        if let reference { UnregisterEventHotKey(reference) }
        if let handler { RemoveEventHandler(handler) }
    }
}

enum Motion {
    static func settle(_ elapsed: Double) -> Double {
        let t = min(max(elapsed, 0), 1)
        let normal = 1 - 8 * exp(-7.0)
        return (1 - (1 + 7 * t) * exp(-7 * t)) / normal
    }
    static func frame(from a: CGRect, to b: CGRect, at t: Double) -> CGRect {
        func mix(_ x: CGFloat, _ y: CGFloat) -> CGFloat { x + (y - x) * t }
        let w = mix(a.width,b.width), h = mix(a.height,b.height)
        return CGRect(x: mix(a.midX,b.midX) - w/2, y: mix(a.maxY,b.maxY) - h, width: w, height: h)
    }
    static func geometry(frame: CGRect, availableTop: CGFloat, safe: CGFloat, left: CGRect?, right: CGRect?,
                         size: CGSize?) -> CGRect {
        let edge = frame.maxY
        var center = frame.midX, notch: CGFloat = 160
        if safe > 0, let left, let right, right.minX > left.maxX {
            notch = right.minX - left.maxX
            center = (left.maxX + right.minX) / 2
        }
        let wanted = size ?? CGSize(width: safe > 0 ? notch : 96, height: safe > 0 ? safe : 23)
        let w = min(wanted.width, frame.width - 12)
        let h = min(wanted.height, max(80, edge-frame.minY-58))
        return CGRect(x: round(min(max(frame.minX+6, center-w/2),frame.maxX-w-6)), y: round(edge-h), width: round(w), height: round(h))
    }
}

enum Wings {
    static func frame(camera:CGRect,side:CGFloat)->CGRect { camera.insetBy(dx:-side,dy:0) }
    static func center(frame:CGRect,side:CGFloat)->CGRect { frame.insetBy(dx:side,dy:0) }
}
