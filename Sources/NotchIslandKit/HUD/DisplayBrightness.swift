import CoreGraphics
import Foundation

/// Reads and sets the built-in display brightness through the private DisplayServices framework.
/// If a symbol is missing (future macOS), the brightness HUD stays off or the keys stay with macOS.
enum DisplayBrightness {
    private typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32

    private typealias SetBrightness = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private static let framework = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    private static let getBrightness = symbol("DisplayServicesGetBrightness", as: GetBrightness.self)
    private static let setBrightness = symbol("DisplayServicesSetBrightness", as: SetBrightness.self)

    private static func symbol<Function>(_ name: String, as type: Function.Type) -> Function? {
        guard let framework, let symbol = dlsym(framework, name) else { return nil }
        return unsafeBitCast(symbol, to: type)
    }

    static var isAvailable: Bool { getBrightness != nil }

    static func builtInBrightness() -> Float? {
        guard let getBrightness, let display = builtInDisplay() else { return nil }
        var value: Float = 0
        return getBrightness(display, &value) == 0 ? value : nil
    }

    /// False when there is no built-in display (lid closed) or it can't be set.
    static func setBuiltInBrightness(_ level: Float) -> Bool {
        guard let setBrightness, let display = builtInDisplay() else { return false }
        return setBrightness(display, level) == 0
    }

    private static func builtInDisplay() -> CGDirectDisplayID? {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return nil }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &displays, &count) == .success else { return nil }
        return displays.first { CGDisplayIsBuiltin($0) != 0 }
    }
}
