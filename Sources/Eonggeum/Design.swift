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
    private func color(_ darkValue: UInt32, _ lightValue: UInt32) -> Color { Color(hex: dark ? darkValue : lightValue) }
    var page: Color { color(0x0B0C0D, lightPage ?? PageColor.standard) }
    var rail: Color { color(0x101112, 0xFFFFFF) }
    var card: Color { color(0x1D1E20, 0xFFFFFF) }
    var control: Color { color(0x27292C, 0xF4F7FA) }
    var line: Color { color(0x323437, 0xE4E4E4) }
    var menuDivider: Color { color(0x323437, 0xEFEFEF) }
    var paperRule: Color { color(0x323437, 0xBAD2FF) }
    var band: Color { color(0x323437, 0xD9E6FF) }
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
    static func readable(_ hex: UInt32) -> UInt32 {
        for step in 0...50 {
            let white = Double(step) / 50
            func mix(_ shift: UInt32) -> UInt32 {
                let value = Double(hex >> shift & 255)
                return UInt32((value + (255 - value) * white).rounded())
            }
            let mixed = mix(16) << 16 | mix(8) << 8 | mix(0)
            if luminance(mixed) >= 0.77 { return mixed }
        }
        return 0xFFFFFF
    }
    static func luminance(_ hex: UInt32) -> Double {
        func linear(_ shift: UInt32) -> Double {
            let value = Double(hex >> shift & 255) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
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
    var body: some View {
        Group {
            if let image = Media.image(name) {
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
        Art(name: important && level == 0 ? "flower-important" : "flower\(level)",
            fallback: "camera.aperture", width: size, height: size, color: level > 0 ? p.green : p.idle)
    }
}
struct Card<Content: View>: View {
    @Environment(\.palette) var p
    @Environment(\.pageLayout) var layout
    var padding: CGFloat? = nil
    var bandHeight: CGFloat = 8
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(p.band).frame(height: bandHeight)
            content.frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, padding ?? layout.cardPadding)
                .padding(.vertical, (padding ?? layout.cardPadding) - 4)
        }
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
            Text(title).font(.eong(22, .semibold)).layoutPriority(1)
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
            Text(title).font(.eong(26, .semibold))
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
struct AddButton: View {
    var title: String
    var icon = "plus.circle"
    var action: () -> Void
    var body: some View {
        ActionButton(title: title, icon: icon, tone: .quiet, action: action).padding(.trailing, -14)
    }
}
