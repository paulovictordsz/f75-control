import F75Kit
import SwiftUI

extension RGB {
    var color: Color { Color(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255) }
    var luminance: Double { (0.299 * Double(r) + 0.587 * Double(g) + 0.114 * Double(b)) / 255 }

    var hsv: (h: Double, s: Double, v: Double) {
        let r = Double(self.r) / 255, g = Double(self.g) / 255, b = Double(self.b) / 255
        let mx = max(r, g, b), mn = min(r, g, b), d = mx - mn
        var h = 0.0
        if d > 0 {
            if mx == r { h = ((g - b) / d).truncatingRemainder(dividingBy: 6) }
            else if mx == g { h = (b - r) / d + 2 }
            else { h = (r - g) / d + 4 }
            h /= 6
            if h < 0 { h += 1 }
        }
        return (h, mx == 0 ? 0 : d / mx, mx)
    }
}

/// The F75 drawn from the official app's key rectangles.
struct KeyboardCanvas: View {
    var width: CGFloat = 500
    /// Key colour; nil draws a neutral key.
    var fill: (KeyCap) -> RGB?
    var label: (KeyCap) -> String = { $0.legend }
    var highlighted: Set<Int> = []
    var marked: Set<Int> = []
    var paintOnDrag = false
    var onKey: (KeyCap) -> Void

    private var scale: CGFloat { width / CGFloat(Layout.maxX - Layout.minX + 4) }
    private var height: CGFloat { CGFloat(Layout.maxY - Layout.minY + 4) * scale }

    private func rect(_ k: KeyCap) -> CGRect {
        CGRect(x: CGFloat(k.x1 - Layout.minX + 2) * scale, y: CGFloat(k.y1 - Layout.minY + 2) * scale,
               width: CGFloat(k.x2 - k.x1) * scale, height: CGFloat(k.y2 - k.y1) * scale)
    }

    private func hit(_ p: CGPoint) -> KeyCap? {
        Layout.keys.first { rect($0).insetBy(dx: -1, dy: -1).contains(p) }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(white: 0.12))
                .frame(width: width, height: height)
            ForEach(Layout.keys) { k in
                let r = rect(k)
                let rgb = fill(k)
                let isOn = highlighted.contains(k.id)
                RoundedRectangle(cornerRadius: 3)
                    .fill(rgb?.color ?? Color(white: 0.28))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .strokeBorder(isOn ? Color.accentColor : (marked.contains(k.id) ? Color.orange : Color.white.opacity(0.12)),
                                          lineWidth: isOn || marked.contains(k.id) ? 2 : 0.5)
                    )
                    .overlay(
                        Text(label(k))
                            .font(.system(size: k.legend.count > 3 ? 7 : 8, weight: .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .padding(.horizontal, 1)
                            .foregroundColor((rgb?.luminance ?? 0) > 0.6 ? .black : .white)
                    )
                    .frame(width: r.width, height: r.height)
                    .offset(x: r.minX, y: r.minY)
            }
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if paintOnDrag, let k = hit(v.location) { onKey(k) }
                }
                .onEnded { v in
                    if !paintOnDrag, abs(v.translation.width) < 4, abs(v.translation.height) < 4, let k = hit(v.location) { onKey(k) }
                }
        )
    }
}

/// Colour chooser that stays inside the menu bar window (the system colour panel
/// would steal focus and close it).
struct ColorChooser: View {
    @Binding var color: RGB
    @StateObject private var hexText = Box("")

    static let swatches: [RGB] = [
        RGB(255, 0, 0), RGB(255, 80, 0), RGB(255, 170, 0), RGB(255, 255, 0), RGB(120, 255, 0), RGB(0, 255, 0),
        RGB(0, 255, 140), RGB(0, 255, 255), RGB(0, 140, 255), RGB(0, 0, 255), RGB(120, 0, 255), RGB(200, 0, 255),
        RGB(255, 0, 200), RGB(255, 0, 90), RGB(255, 255, 255), RGB(255, 190, 120),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                ForEach(Self.swatches, id: \.self) { s in
                    Circle()
                        .fill(s.color)
                        .frame(width: 18, height: 18)
                        .overlay(Circle().strokeBorder(s == color ? Color.primary : Color.secondary.opacity(0.3), lineWidth: s == color ? 2 : 0.5))
                        .onTapGesture { color = s }
                }
            }
            HStack {
                Text("Tom").font(.caption).frame(width: 52, alignment: .leading)
                Slider(value: Binding(
                    get: { color.hsv.h },
                    set: { h in let c = color.hsv; color = RGB(hue: h, saturation: max(c.s, 0.01), value: max(c.v, 0.05)) }
                ), in: 0...1)
                .tint(RGB(hue: color.hsv.h).color)
            }
            HStack {
                Text("Saturação").font(.caption).frame(width: 52, alignment: .leading)
                Slider(value: Binding(
                    get: { color.hsv.s },
                    set: { s in let c = color.hsv; color = RGB(hue: c.h, saturation: s, value: max(c.v, 0.05)) }
                ), in: 0...1)
            }
            HStack {
                Text("Intensidade").font(.caption).frame(width: 52, alignment: .leading)
                Slider(value: Binding(
                    get: { color.hsv.v },
                    set: { v in let c = color.hsv; color = RGB(hue: c.h, saturation: c.s, value: v) }
                ), in: 0...1)
            }
            HStack {
                RoundedRectangle(cornerRadius: 4).fill(color.color).frame(width: 40, height: 20)
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.secondary.opacity(0.4)))
                TextField("#RRGGBB", text: $hexText.value)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 90)
                    .onSubmit { if let c = RGB(hex: hexText.value) { color = c } }
            }
        }
        .onAppear { hexText.value = color.hex }
        .onChange(of: color) { hexText.value = $0.hex }
    }
}

struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.caption.weight(.semibold)).foregroundColor(.secondary).textCase(.uppercase)
    }
}

/// View-local state holder (used instead of @State, which this SDK implements as
/// a macro that the Command Line Tools cannot expand).
final class Box<T>: ObservableObject {
    @Published var value: T
    init(_ value: T) { self.value = value }
}
