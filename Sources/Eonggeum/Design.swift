import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ImageIO

// Use the SwiftUI property wrapper with the standalone command-line toolchain.
typealias ViewState<Value> = SwiftUI.State<Value>

struct Palette {
    let dark: Bool
    /// The person's own page color for the light theme.
    var lightPage: UInt32? = nil
    /// The person's own color for petals that are not filled in yet.
    var petal: UInt32? = nil
    private func color(_ darkValue: UInt32, _ lightValue: UInt32) -> Color { Color(hex: dark ? darkValue : lightValue) }
    var page: Color { color(0x0B0C0D, lightPage ?? PageColor.standard) }
    var rail: Color { color(0x101112, 0xFFFFFF) }
    var card: Color { color(0x1D1E20, 0xFFFFFF) }
    var control: Color { color(0x27292C, 0xF4F7FA) }
    var line: Color { color(0x323437, 0xE4E4E4) }
    var menuDivider: Color { color(0x323437, 0xEFEFEF) }
    var paperRule: Color { color(0x323437, 0xBAD2FF) }
    var text: Color { color(0xF0F2F2, 0x404040) }
    var muted: Color { color(0xB1B6B8, 0x656565) }
    var icon: Color { color(0xA0A7AB, 0x777777) }
    var idle: Color { Color(hex: 0xE9F0FF) }
    var green: Color { Color(hex: 0x65DE5F) }
    var star: Color { color(0xFABF12, 0xA07411) }
    var leaf: Color { color(0x1C3626, 0xCCF9CA) }
    var greenText: Color { color(0x86E581, 0x0C7608) }
    var blue: Color { color(0x1D2A40, 0xE9F0FF) }
    var blueText: Color { color(0x91BFFF, 0x184DB5) }
    var pink: Color { color(0x372126, 0xFBE8E8) }
    var redText: Color { color(0xFF9BA8, 0x951414) }
}

/// Page colors offered for the light theme.
enum PageColor {
    static let standard: UInt32 = 0xEDF1F6
    static let presets: [(name: String, hex: UInt32)] = [
        ("기본", standard), ("회색", 0xF0F0F0), ("크림", 0xF8F1E2), ("분홍", 0xFAE8ED),
        ("연두", 0xE7F3E4), ("하늘", 0xDDEDFA), ("보라", 0xEDE8F8)
    ]
    static func hex(_ color: Color) -> UInt32? {
        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        func byte(_ value: CGFloat) -> UInt32 { UInt32((min(1, max(0, value)) * 255).rounded()) }
        return byte(rgb.redComponent) << 16 | byte(rgb.greenComponent) << 8 | byte(rgb.blueComponent)
    }
    /// Mixes in just enough white to keep the gray text on the page readable (4.5:1).
    static func readable(_ hex: UInt32) -> UInt32 { mixed(hex, with: 255) { luminance($0) >= 0.77 } }
    /// Moves a color towards white (255) or black (0) in small steps until it fits.
    static func mixed(_ hex: UInt32, with end: Double, until fits: (UInt32) -> Bool) -> UInt32 {
        for step in 0...50 {
            func mix(_ shift: UInt32) -> UInt32 {
                let value = Double(hex >> shift & 255)
                return UInt32((value + (end - value) * Double(step) / 50).rounded()) << shift
            }
            let color = mix(16) | mix(8) | mix(0)
            if fits(color) { return color }
        }
        return hex
    }
    static func luminance(_ hex: UInt32) -> Double {
        func linear(_ shift: UInt32) -> Double {
            let value = Double(hex >> shift & 255) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
    }
}
/// Colors offered for the petals that are not filled in yet. Finished parts are always green.
enum FlowerColor {
    static let standard: UInt32 = 0xEDF3FF
    static let filled: UInt32 = 0x74E072
    static let presets: [(name: String, hex: UInt32)] = [
        ("기본", standard), ("분홍", 0xFFD9E4), ("살구", 0xFFDDC7), ("노랑", 0xFFEDB0),
        ("하늘", 0xC9E5FF), ("보라", 0xE2D8FB), ("회색", 0xE4E4E4)
    ]
    /// Keeps petals apart from the card behind them and from the green that fills them.
    static func visible(_ hex: UInt32) -> UInt32 {
        let dimmed = PageColor.mixed(hex, with: 0) { PageColor.luminance($0) <= 0.9 }
        let lit = PageColor.mixed(dimmed, with: 255) { PageColor.luminance($0) >= 0.08 }
        return PageColor.mixed(lit, with: 255) { color in
            zip(parts(color), parts(filled)).reduce(0) { $0 + ($1.0 - $1.1) * ($1.0 - $1.1) } >= 90 * 90
        }
    }
    private static func parts(_ hex: UInt32) -> [Double] { [16, 8, 0].map { Double(hex >> UInt32($0) & 255) } }
    /// A stronger shade of the same color, for important plans.
    private static func strong(_ hex: UInt32) -> [Double] {
        let rgb = parts(hex)
        let color = NSColor(srgbRed: rgb[0] / 255, green: rgb[1] / 255, blue: rgb[2] / 255, alpha: 1)
        let deep = NSColor(colorSpace: .sRGB, hue: color.hueComponent, saturation: min(1, color.saturationComponent * 2.2),
                           brightness: color.brightnessComponent * 0.96, alpha: 1)
        return [deep.redComponent, deep.greenComponent, deep.blueComponent].map { Double($0) * 255 }
    }

    // Only one color is in use at a time, so earlier ones are dropped.
    private static var cache: (hex: UInt32, images: [Int: NSImage]) = (standard, [:])
    /// The flower artwork with its unfilled petals changed and the green left as drawn.
    static func image(level: Int, important: Bool = false, hex: UInt32) -> NSImage? {
        if cache.hex != hex { cache = (hex, [:]) }
        let strongly = important && level == 0
        let key = strongly ? -1 : level
        if let image = cache.images[key] { return image }
        guard let source = Media.image("flower\(level)"),
              let art = source.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let context = CGContext(data: nil, width: art.width, height: art.height, bitsPerComponent: 8, bytesPerRow: art.width * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(art, in: CGRect(x: 0, y: 0, width: art.width, height: art.height))
        guard let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let pale = parts(standard), green = parts(filled), chosen = strongly ? strong(hex) : parts(hex)
        let span = zip(green, pale).map { $0 - $1 }
        let length = span.reduce(0) { $0 + $1 * $1 }
        for i in stride(from: 0, to: art.width * art.height * 4, by: 4) where pixels[i + 3] > 0 {
            let alpha = Double(pixels[i + 3]) / 255
            // How green this pixel is, from the pale petal (0) to the finished one (1).
            let along = (0..<3).reduce(0) { $0 + (Double(pixels[i + $1]) / alpha - pale[$1]) * span[$1] }
            let amount = min(1, max(0, along / length))
            for part in 0..<3 {
                pixels[i + part] = UInt8(((chosen[part] + (green[part] - chosen[part]) * amount) * alpha).rounded())
            }
        }
        guard let result = context.makeImage() else { return nil }
        let image = NSImage(cgImage: result, size: source.size)
        cache.images[key] = image
        return image
    }
}
extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 255) / 255,
                  green: Double((hex >> 8) & 255) / 255,
                  blue: Double(hex & 255) / 255)
    }
}
extension Font {
    // Call sites use the Figma size; the Mac app shows every size 2pt smaller.
    static let eongReduction: CGFloat = 2
    static func eong(_ designSize: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let size = designSize - eongReduction
        let name = weight == .semibold ? "Pretendard-SemiBold" : weight == .medium ? "Pretendard-Medium" : "Pretendard-Regular"
        return NSFont(name: name, size: size) == nil ? .system(size: size, weight: weight) : .custom(name, size: size)
    }
}
struct PaletteKey: EnvironmentKey { static let defaultValue = Palette(dark: true) }
extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}
struct PageLayout: Equatable {
    var width: CGFloat = 1_136
    // Two tight columns below 1120pt, then a single column below 820pt.
    var compact: Bool { width < 1_120 }
    var stacked: Bool { width < 820 }
    var margin: CGFloat { stacked ? 20 : compact ? 32 : 48 }
    var gap: CGFloat { stacked ? 22 : compact ? 28 : 32 }
    var cardPadding: CGFloat { compact ? 20 : 24 }
    var verticalGap: CGFloat { stacked ? 12 : gap - 4 }
    var bodyWidth: CGFloat { max(0, min(stacked ? 640 : 1_136, width - 2 * margin)) }
    var leftWidth: CGFloat { min(456, max(335, (bodyWidth - gap) * 0.413)) }
    var sheetLimit: CGFloat { max(360, width - 40) }
}
struct PageLayoutKey: EnvironmentKey { static let defaultValue = PageLayout() }
extension EnvironmentValues {
    var pageLayout: PageLayout {
        get { self[PageLayoutKey.self] }
        set { self[PageLayoutKey.self] = newValue }
    }
}
// Switching with AnyLayout keeps the state of both columns while the window is resized.
struct Columns<Leading: View, Trailing: View>: View {
    @Environment(\.pageLayout) var layout
    var leadingWidth: CGFloat? = nil
    var trailingWidth: CGFloat? = nil
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing
    var body: some View {
        let container = layout.stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: layout.gap - 4))
            : AnyLayout(HStackLayout(alignment: .top, spacing: layout.gap))
        container {
            leading.frame(width: layout.stacked ? nil : leadingWidth).frame(maxWidth: maxWidth(leadingWidth))
            trailing.frame(width: layout.stacked ? nil : trailingWidth).frame(maxWidth: maxWidth(trailingWidth))
        }
    }
    private func maxWidth(_ fixed: CGFloat?) -> CGFloat? { layout.stacked || fixed == nil ? .infinity : nil }
}
enum Media {
    static func image(_ name: String) -> NSImage? {
        if let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Media"),
           let image = NSImage(contentsOf: url) { return image }
        #if SWIFT_PACKAGE
        if let url = Bundle.module.url(forResource: name, withExtension: "png", subdirectory: "Media") {
            return NSImage(contentsOf: url)
        }
        #endif
        return nil
    }
    static func photo(_ url: URL) throws -> Data {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let src = CGImageSourceCreateWithURL(url as CFURL, options),
              let image = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: 1600
              ] as CFDictionary) else { throw NotebookError.invalidPhoto }
        guard let data = NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.85])
        else { throw NotebookError.invalidPhoto }
        return data
    }
    static func selectPhoto() throws -> Data? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        return panel.runModal() == .OK ? try panel.url.map(photo) : nil
    }
}

struct Art: View {
    @Environment(\.palette) var p
    let name: String
    let fallback: String
    var width: CGFloat = 24
    var height: CGFloat = 24
    var color: Color? = nil
    /// Shown instead of the bundled artwork.
    var picture: NSImage? = nil
    var body: some View {
        Group {
            if let image = picture ?? Media.image(name) {
                Image(nsImage: image).resizable().scaledToFit()
            } else {
                Image(systemName: fallback).font(.system(size: min(width, height) * 0.74)).foregroundStyle(color ?? p.icon)
            }
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }
}
struct Flower: View {
    @Environment(\.palette) var p
    let level: Int
    var important: Bool = false
    var size: CGFloat = 26
    var body: some View {
        // One view for every state: swapping views would cut off the click animation.
        let recolored = level < 6 ? p.petal.flatMap { FlowerColor.image(level: level, important: important, hex: $0) } : nil
        Art(name: important && level == 0 ? "flower-important" : "flower\(level)",
            fallback: "camera.aperture", width: size, height: size, color: level > 0 ? p.green : p.idle, picture: recolored)
    }
}
struct Card<Content: View>: View {
    @Environment(\.palette) var p
    @Environment(\.pageLayout) var layout
    var padding: CGFloat? = nil
    @ViewBuilder let content: Content
    var body: some View {
        content.frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, padding ?? layout.cardPadding)
            .padding(.vertical, (padding ?? layout.cardPadding) - 4)
            .background(p.card, in: .rect(cornerRadius: 6))
            .clipShape(.rect(cornerRadius: 6))
            .overlay(alignment: .top) { SeasonCap() }
    }
}
struct ActionStyle: ButtonStyle {
    @Environment(\.palette) var p
    var tone: Tone = .normal
    enum Tone { case normal, primary, selected, danger, quiet }
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.eong(16, .semibold)).lineLimit(1)
            .foregroundStyle(tone == .primary ? Color(hex: 0x0B0C0D) : tone == .danger ? p.redText : tone == .selected ? p.blueText : p.text)
            .padding(.horizontal, 14).frame(minHeight: 44)
            .background(background.opacity(configuration.isPressed ? 0.65 : 1), in: .rect(cornerRadius: 6))
            .contentShape(Rectangle())
    }
    var background: Color {
        switch tone {
        case .normal: p.control
        case .primary: p.green
        case .selected: p.blue
        case .danger: p.pink
        case .quiet: .clear
        }
    }
}
struct IconStyle: ButtonStyle {
    @Environment(\.palette) var p
    var danger = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 16, weight: .medium))
            .foregroundStyle(danger ? p.redText : p.text)
            .frame(width: 40, height: 44)
            .opacity(configuration.isPressed ? 0.5 : 1)
            .contentShape(Rectangle())
    }
}
struct ActionButton: View {
    var title: String
    var icon: String? = nil
    var tone: ActionStyle.Tone = .normal
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            if let icon { Label(title, systemImage: icon) } else { Text(title) }
        }
        .buttonStyle(ActionStyle(tone: tone))
    }
}
struct CardHeadline<Trailing: View>: View {
    let title: String
    @ViewBuilder let trailing: Trailing
    var body: some View {
        HStack(spacing: 12) {
            Text(title).font(.eong(18, .semibold)).layoutPriority(1)
            Spacer(minLength: 8)
            trailing
        }.frame(minHeight: 44)
    }
}
struct EmptyLine: View {
    @Environment(\.palette) var p
    let text: String
    var body: some View {
        Text(text).font(.eong(16)).foregroundStyle(p.muted).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
    }
}
struct SheetBody<Body: View, Footer: View>: View {
    @Environment(\.palette) var p
    @Environment(\.pageLayout) var layout
    var title: String
    var width: CGFloat = 510
    @ViewBuilder var content: Body
    @ViewBuilder var footer: Footer
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.eong(22, .semibold))
            content
            HStack(spacing: 8) { Spacer(); footer }
        }
        .foregroundStyle(p.text)
        .padding(.horizontal, 26).padding(.vertical, 22).frame(width: min(width, layout.sheetLimit))
        .background(p.card)
    }
}
struct FieldLabel: View {
    @Environment(\.palette) var p
    let text: String
    var body: some View { Text(text).font(.eong(16, .medium)).foregroundStyle(p.muted) }
}
struct SoftField: View {
    @Environment(\.palette) var p
    let title: String
    @Binding var text: String
    var body: some View {
        TextField(title, text: $text).textFieldStyle(.plain).font(.eong(18))
            .padding(12).background(p.control, in: .rect(cornerRadius: 6))
    }
}
struct PhotoTile: View {
    let data: Data
    var size: CGFloat = 150
    var body: some View {
        if let image = NSImage(data: data) {
            Image(nsImage: image).resizable().scaledToFill().frame(width: size, height: size)
                .clipShape(.rect(cornerRadius: 6)).accessibilityLabel("첨부 사진")
        }
    }
}

/// A card's add or edit button: no box, with its text lined up with the card's right edge.
/// The round plus from the Figma design (ic_add_24dp). Its ring ends where the card's content ends.
struct PlusButton: View {
    /// The width of the ring; icons below it use the same width to share its center.
    static let ring: CGFloat = 20
    @Environment(\.palette) var p
    let title: String
    /// Shows a pencil instead, for something that already exists.
    var editing = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Group {
                if editing {
                    Image(systemName: "pencil").font(.system(size: 19)).frame(width: 22, alignment: .trailing)
                } else if let image = Media.image("add") {
                    Image(nsImage: image).renderingMode(.template).resizable().scaledToFit()
                } else {
                    Image(systemName: "plus.circle").font(.system(size: 20))
                }
            }
            .foregroundStyle(p.icon)
            .frame(width: 24, height: 24)
            .frame(width: 44, height: 44, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).padding(.trailing, -2)
        .help(title).accessibilityLabel(title)
    }
}
