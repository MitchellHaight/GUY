import SwiftUI
import CoreText

extension Color {
    init(_ h: UInt32, _ a: Double = 1) { self.init(.sRGB, red: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255, opacity: a) }
}
/// Clatt's glass and type, with GUY's instrument colours: cyan at rest, amber for effort, ember when he's pushing.
enum Look {
    static let ink = Color(0xF6FCFA), soft = Color(0xF6FCFA, 0.80), faint = Color(0xF6FCFA, 0.62), line = Color(0xF4FBF9, 0.18)
    static let cyan = Color(0x86E6F5), amber = Color(0xFFBE6B), ember = Color(0xFF8A66)

    private static let base: CTFontDescriptor? = {
        guard let u = Bundle.main.url(forResource: "Urbanist", withExtension: "woff2") ?? dev("Urbanist.woff2"), let d = try? Data(contentsOf: u) else { return nil }
        return (CTFontManagerCreateFontDescriptorsFromData(d as CFData) as? [CTFontDescriptor])?.first
    }()
    /// Running from the source folder, without the app bundle around it.
    static func dev(_ n: String) -> URL? {
        let u = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Resources/\(n)").standardizedFileURL
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }
    static func font(_ size: CGFloat, _ weight: CGFloat = 500) -> Font {
        guard let b = base else { return .system(size: size, weight: weight < 350 ? .light : .medium) }
        let v = CTFontDescriptorCreateCopyWithVariation(b, 2003265652 as CFNumber, weight)
        return Font(CTFontCreateWithFontDescriptor(v, size, nil))
    }
}
extension View {
    func type(_ s: CGFloat, _ w: CGFloat = 500, _ c: Color = Look.ink) -> some View { font(Look.font(s, w)).foregroundStyle(c) }
}
/// Clatt's button: clear glass inside a fine double line.
struct GlassButton: ButtonStyle {
    var tint = Look.ink
    func makeBody(configuration c: Configuration) -> some View {
        c.label.type(14, 550, tint).padding(.horizontal, 15).frame(minHeight: 32)
            .background(Capsule().fill(.white.opacity(c.isPressed ? 0.2 : 0.07)))
            .overlay(Capsule().strokeBorder(tint.opacity(0.85), lineWidth: 1.1))
            .overlay(Capsule().inset(by: 2.5).strokeBorder(tint.opacity(0.2), lineWidth: 0.8))
            .contentShape(Capsule()).scaleEffect(c.isPressed ? 0.97 : 1).animation(.easeOut(duration: 0.12), value: c.isPressed)
    }
}
struct WordButton: ButtonStyle {
    var color = Look.soft
    func makeBody(configuration c: Configuration) -> some View { c.label.type(14, 550, color).padding(.vertical, 7).padding(.horizontal, 3).contentShape(Rectangle()).opacity(c.isPressed ? 0.6 : 1) }
}
