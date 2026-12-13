import Foundation

enum ColorHex {
    /// "#RRGGBB" from 0…1 components; out-of-range values are clamped.
    static func string(red: Double, green: Double, blue: Double) -> String {
        func byte(_ value: Double) -> Int { Int((min(max(value, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(red), byte(green), byte(blue))
    }
}
