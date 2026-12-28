import Foundation

/// A color typed as CSS: `#ff8800`, `rgb(255, 136, 0)` or `hsl(32, 100%, 50%)`, with optional alpha.
struct ColorConversion: Equatable, Sendable {
    enum Format: CaseIterable, Sendable {
        case hex, rgb, hsl, swiftUI

        var label: String {
            switch self {
            case .hex: "HEX"
            case .rgb: "RGB"
            case .hsl: "HSL"
            case .swiftUI: "SwiftUI"
            }
        }
    }

    /// sRGB channels and alpha, each 0...1.
    var red: Double
    var green: Double
    var blue: Double
    var alpha = 1.0
    /// How the color was written.
    var source: Format

    private static let hexPattern = Pattern(#"^#([0-9a-f]{3,4}|[0-9a-f]{6}|[0-9a-f]{8})$"#, caseInsensitive: true)
    private static let number = #"([+-]?(?:[0-9]{1,4}(?:\.[0-9]{0,6})?|\.[0-9]{1,6}))"#
    private static let separator = #"\s*[,\s]\s*"#
    private static let alphaPart = #"(?:\s*[,/\s]\s*"# + number + #"(%?))?"#
    private static let rgbPattern = Pattern(
        #"^rgba?\(\s*"# + number + separator + number + separator + number + alphaPart + #"\s*\)$"#, caseInsensitive: true)
    private static let hslPattern = Pattern(
        #"^hsla?\(\s*"# + number + #"(?:deg|°)?"# + separator + number + "%?" + separator + number + "%?" + alphaPart + #"\s*\)$"#,
        caseInsensitive: true)

    /// Nil unless the whole query is a color. A bare `ff8800` is not one: it could be any word or number.
    static func parse(_ query: String) -> ColorConversion? {
        let text = query.jsTrimmed
        guard text.utf16.count <= 64 else { return nil }
        if let digits = hexPattern.match(text)?[1] { return hex(digits) }
        if let parts = rgbPattern.match(text) {
            let values = parts[1...3].compactMap { $0.flatMap(Double.init) }
            guard values.count == 3, values.allSatisfy({ (0...255).contains($0) }), let alpha = alpha(parts[4], parts[5]) else { return nil }
            return ColorConversion(red: values[0] / 255, green: values[1] / 255, blue: values[2] / 255, alpha: alpha, source: .rgb)
        }
        if let parts = hslPattern.match(text) {
            let values = parts[1...3].compactMap { $0.flatMap(Double.init) }
            guard values.count == 3, values[1...].allSatisfy({ (0...100).contains($0) }), let alpha = alpha(parts[4], parts[5]) else { return nil }
            let rgb = rgb(hue: values[0], saturation: values[1] / 100, lightness: values[2] / 100)
            return ColorConversion(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: alpha, source: .hsl)
        }
        return nil
    }

    private static func hex(_ digits: String) -> ColorConversion? {
        let full = digits.count <= 4 ? digits.map { "\($0)\($0)" }.joined() : digits
        guard let value = UInt32(full, radix: 16) else { return nil }
        let hasAlpha = full.count == 8
        func channel(_ shift: UInt32) -> Double { Double((value >> shift) & 0xFF) / 255 }
        return hasAlpha
            ? ColorConversion(red: channel(24), green: channel(16), blue: channel(8), alpha: channel(0), source: .hex)
            : ColorConversion(red: channel(16), green: channel(8), blue: channel(0), source: .hex)
    }

    private static func alpha(_ text: String?, _ percent: String?) -> Double? {
        guard let text else { return 1 }
        guard let value = Double(text) else { return nil }
        let alpha = percent == "%" ? value / 100 : value
        return (0...1).contains(alpha) ? alpha : nil
    }

    private static func rgb(hue: Double, saturation: Double, lightness: Double) -> (Double, Double, Double) {
        let turned = hue.truncatingRemainder(dividingBy: 360)
        let degrees = turned < 0 ? turned + 360 : turned
        func channel(_ n: Double) -> Double {
            let k = (n + degrees / 30).truncatingRemainder(dividingBy: 12)
            return lightness - saturation * min(lightness, 1 - lightness) * max(-1, min(k - 3, 9 - k, 1))
        }
        return (channel(0), channel(8), channel(4))
    }

    // MARK: Output

    func text(_ format: Format) -> String {
        let bytes = [red, green, blue].map { Int(($0 * 255).rounded()) }
        let opaque = alpha >= 1
        switch format {
        case .hex:
            let channels = opaque ? bytes : bytes + [Int((alpha * 255).rounded())]
            return "#" + channels.map { String(format: "%02X", $0) }.joined()
        case .rgb:
            let list = bytes.map(String.init).joined(separator: ", ")
            return opaque ? "rgb(\(list))" : "rgba(\(list), \(Self.decimal(alpha, 2)))"
        case .hsl:
            let (hue, saturation, lightness) = hsl
            let list = "\(Self.decimal(hue, 0)), \(Self.decimal(saturation * 100, 0))%, \(Self.decimal(lightness * 100, 0))%"
            return opaque ? "hsl(\(list))" : "hsla(\(list), \(Self.decimal(alpha, 2)))"
        case .swiftUI:
            let channels = "red: \(Self.decimal(red, 3)), green: \(Self.decimal(green, 3)), blue: \(Self.decimal(blue, 3))"
            return opaque ? "Color(\(channels))" : "Color(\(channels), opacity: \(Self.decimal(alpha, 2)))"
        }
    }

    private var hsl: (Double, Double, Double) {
        let high = max(red, green, blue), low = min(red, green, blue), delta = high - low
        let lightness = (high + low) / 2
        guard delta > 0.000_001 else { return (0, 0, lightness) }
        let saturation = delta / (1 - abs(2 * lightness - 1))
        let sector = if high == red { (green - blue) / delta } else if high == green { (blue - red) / delta + 2 } else { (red - green) / delta + 4 }
        let hue = (sector * 60 + 360).truncatingRemainder(dividingBy: 360)
        return (hue.rounded() == 360 ? 0 : hue, saturation, lightness)
    }

    /// At most `places` decimals, without trailing zeros.
    private static func decimal(_ value: Double, _ places: Int) -> String {
        var text = String(format: "%.\(places)f", locale: Locale(identifier: "en_US_POSIX"), value)
        if text.contains(".") {
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
        }
        return text
    }
}
