import SwiftUI
import UIKit

extension Color {
    /// 0xAARRGGBB, the same numbers as in the Android version
    init(_ x: UInt32) { self.init(.sRGB, red: Double(x >> 16 & 255) / 255, green: Double(x >> 8 & 255) / 255, blue: Double(x & 255) / 255, opacity: Double(x >> 24) / 255) }
}
func deviceName() -> String {
    // iOS gives every app just "iPhone"; a number tells two neighbours apart
    let d = UserDefaults.standard; if d.integer(forKey: "lq.phoneNo") == 0 { d.set(Int.random(in: 10...99), forKey: "lq.phoneNo") }
    return "iPhone \(d.integer(forKey: "lq.phoneNo"))"
}

/// Colours of a game; Go has its own Japanese evening set.
struct Pal {
    let night, night2, line, ink, mute, turq, gold: Color; let back: String; let tile: CGFloat; let shade: [Color]
    let onTurq = Color(0xFF06302F), sand = Color(0xFFECD092), onSand = Color(0xFF3B2A0C), red = Color(0xFFC8372D), deep = Color(0xFF0C5A5B)
    static let east = Pal(night: Color(0xFF0F2F4A), night2: Color(0xFF174264), line: Color(0xFF2B5B80), ink: Color(0xFFEEF6F8), mute: Color(0xFFA9C5D3), turq: Color(0xFF3CC6C0), gold: Color(0xFFF4B73F), back: "tex_mosaic", tile: 152, shade: [Color(0xD90F2F4A), Color(0xF20B2438)])
    static let japan = Pal(night: Color(0xFF161A35), night2: Color(0xFF272D55), line: Color(0xFF424A80), ink: Color(0xFFF7F1EA), mute: Color(0xFFB9B9D6), turq: Color(0xFFF4AEBD), gold: Color(0xFFEEB54C), back: "tex_seigaiha", tile: 420, shade: [Color(0xB8161A35), Color(0xE010132A)])
    static func of(_ id: String) -> Pal { id == "go" ? japan : east }
}
func heroOf(_ id: String, _ samurai: Bool = false) -> String { id == "sudoku" && samurai ? "hero_samurai" : "hero_" + id }

/// Pictures of the bundle, decoded once; the boards also need them multiplied by a colour.
enum Img {
    private static var ui = [String: UIImage](), sw = [String: Image]()
    static func raw(_ n: String) -> UIImage { if let x = ui[n] { return x }; let x = UIImage(data: Files.data(n + ".webp")) ?? UIImage(); ui[n] = x; return x }
    static func get(_ n: String) -> Image { if let x = sw[n] { return x }; let x = Image(uiImage: raw(n)); sw[n] = x; return x }
    /// drawn with exact pixels: `side` is the size in pixels, `part` a piece of the picture in 0..1
    private static func make(_ n: String, _ side: Int, _ tint: UInt32, _ part: CGRect?) -> Image {
        let s = CGFloat(side), src = raw(n), f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = tint != 0
        let r = UIGraphicsImageRenderer(size: CGSize(width: s, height: s), format: f).image { c in
            if let p = part { src.draw(in: CGRect(x: -p.minX / p.width * s, y: -p.minY / p.height * s, width: s / p.width, height: s / p.height)) } else { src.draw(in: CGRect(x: 0, y: 0, width: s, height: s)) }
            if tint != 0 { UIColor(Color(tint)).setFill(); c.fill(CGRect(x: 0, y: 0, width: s, height: s), blendMode: .multiply) }
        }
        return Image(uiImage: r)
    }
    static func tint(_ n: String, _ c: UInt32, side: Int = 128, part: CGRect? = nil) -> Image {
        let k = "\(n)#\(c)#\(side)#\(part.map { "\($0.minX),\($0.minY),\($0.width)" } ?? "")"
        if let x = sw[k] { return x }; let x = make(n, side, c, part); sw[k] = x; return x
    }
    /// a seamless pattern of `size` points
    static func tile(_ n: String, _ size: CGFloat) -> Image { let u = raw(n); return Image(uiImage: u.cgImage.map { UIImage(cgImage: $0, scale: CGFloat($0.width) / size, orientation: .up) } ?? u).resizable(resizingMode: .tile) }
}

/// Text of a fixed size. Lines with Arabic letters run from right to left although the screens are never mirrored.
struct Txt: View {
    var line = false
    var s: String; var size: CGFloat = 16; var color: Color = .white; var weight: Font.Weight = .regular; var align: TextAlignment = .leading; var lines: Int?
    init(_ s: String, _ size: CGFloat = 16, _ color: Color = .white, _ weight: Font.Weight = .regular, align: TextAlignment = .leading, lines: Int? = nil) { self.s = s; self.size = size; self.color = color; self.weight = weight; self.align = align; self.lines = lines }
    static func isRtl(_ s: String) -> Bool { s.unicodeScalars.contains { $0.value >= 0x590 && $0.value <= 0x8FF || $0.value >= 0xFB50 && $0.value <= 0xFEFC } }
    static func wrap(_ s: String) -> String { s.split(separator: "\n", omittingEmptySubsequences: false).map { "\u{202B}\($0)\u{202C}" }.joined(separator: "\n") }
    var body: some View {
        let r = Txt.isRtl(s), a: TextAlignment = r && align == .leading ? .trailing : align
        Text(verbatim: r ? Txt.wrap(s) : s).font(.system(size: size, weight: weight)).foregroundColor(color).underline(line).multilineTextAlignment(a).lineLimit(lines).fixedSize(horizontal: false, vertical: lines == nil)
    }
}
extension Txt { func underline() -> Txt { var x = self; x.line = true; return x } }
extension View {
    /// full width, at the start of the line (at the right for Arabic)
    func start(_ s: String = "") -> some View { frame(maxWidth: .infinity, alignment: Txt.isRtl(s) ? .trailing : .leading) }
    func card(_ c: Color, _ r: CGFloat = 14) -> some View { background(c).clipShape(RoundedRectangle(cornerRadius: r, style: .continuous)) }
    func edge(_ c: Color, _ r: CGFloat, _ w: CGFloat = 2) -> some View { overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(c, lineWidth: w)) }
}
struct Press: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.contentShape(Rectangle()).opacity(c.isPressed ? 0.65 : 1) } }
struct Tap<V: View>: View {
    var enabled = true, low: Double = 0.4; let action: () -> Void; let label: () -> V
    init(_ action: @escaping () -> Void, @ViewBuilder label: @escaping () -> V) { self.action = action; self.label = label }
    init(_ enabled: Bool, low: Double = 0.4, _ action: @escaping () -> Void, @ViewBuilder label: @escaping () -> V) { self.enabled = enabled; self.low = low; self.action = action; self.label = label }
    var body: some View { Button(action: action) { label().opacity(enabled ? 1 : low) }.buttonStyle(Press()).disabled(!enabled) }
}
func Gap(_ h: CGFloat) -> some View { Color.clear.frame(height: h) }

/// the pattern of the game under a dark veil
struct Backdrop: View {
    let p: Pal
    var body: some View { ZStack { p.night; Img.tile(p.back, p.tile); LinearGradient(colors: p.shade, startPoint: .top, endPoint: .bottom) }.ignoresSafeArea() }
}

// ---------------- icons, the same line drawings as in the HTML version ----------------
enum Ic {
    static let BACK = "M15 5l-7 7 7 7", NEXT = "M9 5l7 7-7 7", HOME = "M4 11l8-7 8 7M6 10v10h12V10M10 20v-6h4v6"
    static let SETS = "M4 7h9M19 7h1M4 17h1M11 17h9M13 7a3 3 0 1 0 6 0a3 3 0 1 0 -6 0M5 17a3 3 0 1 0 6 0a3 3 0 1 0 -6 0"
    static let RULES = "M3 12a9 9 0 1 0 18 0a9 9 0 1 0 -18 0M9.5 9.5a2.5 2.5 0 1 1 3.5 2.3c-.7 .3-1 .8-1 1.7M12 17v.01"
    static let UNDO = "M9 7L4 12l5 5M4 12h10a6 6 0 0 1 6 6", REDO = "M15 7l5 5-5 5M20 12H10a6 6 0 0 0-6 6", CLEAR = "M5 7h14M10 7V4h4v3M7 7l1 13h8l1-13"
    static let HINT = "M9 18h6M10 21h4M12 3a6 6 0 0 0-3.5 10.9c.6 .5 .9 1.2 .9 2.1h5.2c0-.9 .3-1.6 .9-2.1A6 6 0 0 0 12 3z"
    static let PASS = "M5 5v14M10 5l9 7-9 7z", EST = "M4 20V10M10 20V4M16 20v-7M21 20H3", FLAG = "M5 21V4M5 5h13l-3 4 3 4H5", PEN = "M4 20l1-5L16 4l4 4L9 19z"
    private static let SPK = "M4 9.5v5h3.5L12 19V5L7.5 9.5z"
    static let SOUND = SPK + "M15.5 9a4.5 4.5 0 0 1 0 6M18 6.5a8 8 0 0 1 0 11", MUTE = SPK + "M15.5 9.5l5 5M20.5 9.5l-5 5"
    static let NOTE = "M9 18V6l10-2v12M4 18a2.5 2.5 0 1 0 5 0a2.5 2.5 0 1 0 -5 0M14 16a2.5 2.5 0 1 0 5 0a2.5 2.5 0 1 0 -5 0", NOTE_OFF = NOTE + "M4 4l16 16"

    private static var cache = [String: Path]()
    static func path(_ d: String) -> Path { if let x = cache[d] { return x }; let x = parse(d); cache[d] = x; return x }
    /// the part of the SVG path language used above; arcs are always circular
    private static func parse(_ d: String) -> Path {
        var tk = [String](), cur = ""
        func flush() { if !cur.isEmpty { tk.append(cur); cur = "" } }
        for ch in d { if ch.isLetter { flush(); tk.append(String(ch)) } else if ch == " " || ch == "," { flush() } else if ch == "-" || (ch == "." && cur.contains(".")) { flush(); cur = String(ch) } else { cur.append(ch) } }
        flush()
        var o = Path(), i = 0, c = Character("M"), p = CGPoint.zero
        func n() -> CGFloat { defer { i += 1 }; return i < tk.count ? CGFloat(Double(tk[i]) ?? 0) : 0 }
        while i < tk.count {
            if let l = tk[i].first, l.isLetter { c = l; i += 1; if c == "z" || c == "Z" { o.closeSubpath(); continue } }
            let rel = c.isLowercase, bx = rel ? p.x : 0, by = rel ? p.y : 0
            switch c.lowercased() {
            case "m": p = CGPoint(x: bx + n(), y: by + n()); o.move(to: p); c = rel ? "l" : "L"
            case "l": p = CGPoint(x: bx + n(), y: by + n()); o.addLine(to: p)
            case "h": p = CGPoint(x: bx + n(), y: p.y); o.addLine(to: p)
            case "v": p = CGPoint(x: p.x, y: by + n()); o.addLine(to: p)
            case "c": let a = CGPoint(x: bx + n(), y: by + n()), b = CGPoint(x: bx + n(), y: by + n()); p = CGPoint(x: bx + n(), y: by + n()); o.addCurve(to: p, control1: a, control2: b)
            case "a":
                let r0 = n(); _ = n(); _ = n(); let large = n() == 1, sweep = n() == 1, e = CGPoint(x: bx + n(), y: by + n())
                let dx = e.x - p.x, dy = e.y - p.y, q = hypot(dx, dy), r = max(r0, q / 2), h = sqrt(max(0, r * r - q * q / 4)) * (large == sweep ? -1 : 1)
                let m = CGPoint(x: (p.x + e.x) / 2 - dy / q * h, y: (p.y + e.y) / 2 + dx / q * h)
                o.addArc(center: m, radius: r, startAngle: .radians(Double(atan2(p.y - m.y, p.x - m.x))), endAngle: .radians(Double(atan2(e.y - m.y, e.x - m.x))), clockwise: !sweep); p = e
            default: i += 1
            }
        }
        return o
    }
}
struct Icon: View {
    let d: String; let color: Color; var size: CGFloat = 24
    init(_ d: String, _ color: Color, _ size: CGFloat = 24) { self.d = d; self.color = color; self.size = size }
    var body: some View { Ic.path(d).applying(CGAffineTransform(scaleX: size / 24, y: size / 24)).stroke(color, style: StrokeStyle(lineWidth: size / 12, lineCap: .round, lineJoin: .round)).frame(width: size, height: size) }
}
func IconBtn(_ d: String, _ label: String, _ p: Pal, _ enabled: Bool = true, _ f: @escaping () -> Void) -> some View { Tap(enabled, low: 0.3, f) { Icon(d, p.ink).frame(width: 46, height: 46) }.accessibilityLabel(label) }

struct Btn: View {
    let text: String; let p: Pal; var bg: Color?; var fg: Color?; var min: CGFloat = 52; var wide = true; let f: () -> Void
    init(_ text: String, _ p: Pal, _ bg: Color? = nil, _ fg: Color? = nil, min: CGFloat = 52, wide: Bool = true, _ f: @escaping () -> Void) { self.text = text; self.p = p; self.bg = bg; self.fg = fg; self.min = min; self.wide = wide; self.f = f }
    var body: some View { Tap(f) { Txt(text, 16, fg ?? p.ink, .bold, align: .center).padding(.horizontal, 14).padding(.vertical, 8).frame(maxWidth: wide ? .infinity : nil, minHeight: min).card(bg ?? p.night2) } }
}
/// a row of choices, the picked one is sand-coloured
struct Seg: View {
    let items: [(Int, String)]; let picked: Int; let p: Pal; let pick: (Int) -> Void
    init(_ items: [(Int, String)], _ picked: Int, _ p: Pal, _ pick: @escaping (Int) -> Void) { self.items = items; self.picked = picked; self.p = p; self.pick = pick }
    var body: some View {
        let long = items.contains { $0.1.split(separator: " ").contains { $0.count > 8 } }
        HStack(spacing: 6) {
            ForEach(items, id: \.0) { v, x in
                Tap({ pick(v) }) { Txt(x, long ? 12 : 14, v == picked ? p.onSand : p.ink, .semibold, align: .center, lines: 2).minimumScaleFactor(0.7).padding(4).frame(maxWidth: .infinity, minHeight: 46).card(v == picked ? p.sand : p.night2, 12) }
            }
        }.padding(.bottom, 12)
    }
}
/// a button under the board
func Tool(_ d: String, _ label: String, _ p: Pal, _ enabled: Bool, _ on: Bool = false, _ f: @escaping () -> Void) -> some View {
    let c = (on ? p.onSand : p.ink).opacity(enabled ? 1 : 0.45)
    return Tap(enabled, low: 1, f) {
        VStack(spacing: 2) { Icon(d, c, 22); Txt(label, 12, c, .semibold, align: .center, lines: 1).minimumScaleFactor(0.7) }.padding(.horizontal, 3).frame(maxWidth: .infinity, minHeight: 58).card(on ? p.gold : p.night2)
    }
}
struct TopBar<L: View, R: View>: View {
    let title: String; let p: Pal; let left: L; let right: R
    init(_ title: String, _ p: Pal, @ViewBuilder left: () -> L, @ViewBuilder right: () -> R) { self.title = title; self.p = p; self.left = left(); self.right = right() }
    var body: some View { HStack(spacing: 0) { left; Txt(title, 17, p.ink, .bold, align: .center, lines: 2).minimumScaleFactor(0.8).frame(maxWidth: .infinity); right }.frame(height: 48) }
}
/// a centred scrolling page, not wider than a phone in portrait
struct Scroll<V: View>: View {
    let content: V; init(@ViewBuilder _ c: () -> V) { content = c() }
    var body: some View { ScrollView(showsIndicators: false) { VStack(spacing: 0) { content }.padding(.horizontal, 16).padding(.vertical, 8).frame(maxWidth: 592).frame(maxWidth: .infinity) } }
}
struct SoundBtn: View {
    @ObservedObject var app: App; let p: Pal
    var body: some View { let a = app.audio!; IconBtn((a.musicOn && a.music > 0) || (a.soundOn && a.sound > 0) ? Ic.SOUND : Ic.MUTE, app.t("music") + ", " + app.t("sound"), p) { app.snd("b"); app.panel.toggle() } }
}
/// music and sounds: a switch, minus and plus
struct SoundPanel: View {
    @ObservedObject var app: App; let p: Pal
    var body: some View { VStack(spacing: 14) { row(true); row(false) }.padding(14).frame(width: 320).card(p.night2, 18).edge(p.gold, 18) }
    private func row(_ m: Bool) -> some View {
        let a = app.audio!, on = m ? a.musicOn : a.soundOn, v = m ? a.music : a.sound, title = app.t(m ? "music" : "sound") + ": " + (on ? "\(v * 10)%" : "—")
        func click(_ f: () -> Void) { f(); if !m { a.play("go", "w") } }
        func square(_ x: String, _ en: Bool, _ d: Int) -> some View { Tap(en, low: 0.35, { click { a.step(m, d) } }) { Txt(x, 26, p.ink, .bold).frame(width: 48, height: 48).card(p.line, 12) } }
        return VStack(spacing: 6) {
            Txt(title, 16, p.ink, .bold).start(title)
            HStack(spacing: 6) {
                Tap({ click { a.toggle(m) } }) { Icon(m ? (on ? Ic.NOTE : Ic.NOTE_OFF) : on ? Ic.SOUND : Ic.MUTE, on ? p.onTurq : p.ink, 26).frame(width: 48, height: 48).card(on ? p.turq : p.line, 12) }
                square("−", v > 0, -1)
                HStack(alignment: .bottom, spacing: 3) { ForEach(1..<11) { q in RoundedRectangle(cornerRadius: 3).fill(q > v ? p.line : on ? p.gold : p.mute.opacity(0.5)).frame(height: 26 * (0.3 + CGFloat(q) * 0.07)) } }.frame(height: 26, alignment: .bottom)
                square("+", v < 10 || !on, 1)
            }
        }
    }
}
struct DialogView: View {
    @ObservedObject var app: App; let d: Dlg; let p: Pal
    var body: some View {
        ZStack {
            Color(0xCC071A2A).ignoresSafeArea().onTapGesture { if d.cancelable { app.dlg = nil } }
            Fit { VStack(spacing: 0) {
                if let i = d.pic { Image(uiImage: i).resizable().scaledToFit().padding(12).frame(width: 180, height: 180).card(Color(0xFFF7EFDC), 16); Gap(8) }
                if !d.title.isEmpty { Txt(d.title, 25, p.ink, .bold).start(d.title) }
                if !d.score.isEmpty { HStack(spacing: 8) { ForEach(d.score, id: \.0) { a, b in VStack(alignment: .leading, spacing: 2) { Txt(a, 14, p.mute, lines: 1); Txt(b, 26, p.ink, .bold) }.start().padding(12).card(p.line) } }.padding(.vertical, 10) }
                ForEach(Array(d.items.enumerated()), id: \.0) { i, x in
                    let r = Txt.isRtl(x)
                    HStack(alignment: .top, spacing: 0) { if !r { Txt("\(i + 1).", 15, p.gold, .bold).frame(width: 26, alignment: .leading) }; Txt(x, 15, p.ink).start(x); if r { Txt("\(i + 1).", 15, p.gold, .bold).frame(width: 26, alignment: .trailing) } }.padding(.top, 8)
                }
                if !d.body.isEmpty { Txt(d.body, 15, p.mute).start(d.body).padding(.top, 8) }
                Gap(8)
                ForEach(Array(d.buttons.enumerated()), id: \.0) { _, b in Btn(b.text, p, b.primary ? p.turq : p.line, b.primary ? p.onTurq : p.ink) { if !b.stay { app.dlg = nil }; b.run() }.padding(.top, 8) }
            }.padding(20) }.card(p.night2, 22).frame(maxWidth: 440).padding(16)
        }
    }
}
/// as high as its content, scrolls when the screen is lower
struct Fit<V: View>: View {
    let content: V; init(@ViewBuilder _ c: () -> V) { content = c() }
    var body: some View { ViewThatFits(in: .vertical) { content; ScrollView { content } } }
}
