import SwiftUI

/// Square cells of a board inside its canvas; `box` is an extra gap after every third cell (sudoku).
struct Cells {
    var x: CGFloat, y: CGFloat, s: CGFloat, n: Int, box: CGFloat = 0
    func left(_ c: Int) -> CGFloat { x + CGFloat(c) * s + CGFloat(c / 3) * box }
    func top(_ r: Int) -> CGFloat { y + CGFloat(r) * s + CGFloat(r / 3) * box }
    private func index(_ v: CGFloat) -> Int {
        if v < 0 || s <= 0 { return -1 }
        let w = 3 * s + box, k = box > 0 ? Int(v / w) * 3 + min(2, Int(v.truncatingRemainder(dividingBy: w) / s)) : Int(v / s)
        return k < n ? k : -1
    }
    /// cell number under a point or -1
    func at(_ p: CGPoint) -> Int { let c = index(p.x - x), r = index(p.y - y); return c < 0 || r < 0 ? -1 : r * n + c }
}
/// 0..1 of an animation that began at `t`, 1 when it is over or never was
private func part(_ now: Int, _ t: Int?, _ ms: Int) -> CGFloat { t == nil ? 1 : min(max(CGFloat(now - t!) / CGFloat(ms), 0), 1) }
private func wave(_ k: CGFloat) -> CGFloat { sin(k * .pi) }

/// short names for drawing; numbers are laid out once per picture
private final class Pen {
    var g: GraphicsContext; private var nums = [String: GraphicsContext.ResolvedText](), pics = [ObjectIdentifier: Image]()
    init(_ g: GraphicsContext) { self.g = g }
    func fill(_ c: Color, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat? = nil, _ a: CGFloat = 1) { g.fill(Path(CGRect(x: x, y: y, width: w, height: h ?? w)), with: .color(a < 1 ? c.opacity(a) : c)) }
    func frame(_ c: Color, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat, _ w: CGFloat) { g.stroke(Path(CGRect(x: x + w / 2, y: y + w / 2, width: s - w, height: s - w)), with: .color(c), lineWidth: w) }
    func round(_ c: Color, _ r: CGRect, _ q: CGFloat, _ a: CGFloat = 1) { g.fill(Path(roundedRect: r, cornerRadius: q), with: .color(c.opacity(a))) }
    func line(_ c: Color, _ x: CGFloat, _ y: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ w: CGFloat, _ cap: CGLineCap = .butt) { var p = Path(); p.move(to: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: x2, y: y2)); g.stroke(p, with: .color(c), style: StrokeStyle(lineWidth: w, lineCap: cap)) }
    func dot(_ c: Color, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ a: CGFloat = 1) { g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(c.opacity(a))) }
    func ring(_ c: Color, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ w: CGFloat, _ a: CGFloat = 1) { g.stroke(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(c.opacity(a)), lineWidth: w) }
    func pic(_ i: Image, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat? = nil, _ a: CGFloat = 1) { let r = CGRect(x: x, y: y, width: w, height: h ?? w); if a < 1 { var c = g; c.opacity = Double(a); c.draw(i, in: r) } else { g.draw(i, in: r) } }
    /// `m` is a scale around the point
    func num(_ v: Int, _ size: CGFloat, _ w: Font.Weight, _ c: Color, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat = 1) {
        let k = "\(v)|\(size)|\(w)|\(c)"; let t = nums[k] ?? { let t = g.resolve(Text(verbatim: "\(v)").font(.system(size: size, weight: w)).foregroundColor(c)); nums[k] = t; return t }()
        if m == 1 { g.draw(t, at: CGPoint(x: x, y: y)) } else { var q = g; q.translateBy(x: x, y: y); q.scaleBy(x: m, y: m); q.draw(t, at: .zero) }
    }
    func turned(_ deg: CGFloat, _ x: CGFloat, _ y: CGFloat, _ f: () -> Void) { let old = g; g.translateBy(x: x, y: y); g.rotate(by: .degrees(Double(deg))); g.translateBy(x: -x, y: -y); f(); g = old }
}
/// A canvas that redraws every frame while something is moving; the app redraws it after every change.
/// The games are classes, so SwiftUI does not see their changes: `at` (the time when the screen was built) and `now` make every picture a new one.
private struct Live: View {
    let at: Int; let end: Int; let draw: (Pen, Int) -> Void
    var body: some View { TimelineView(.animation(minimumInterval: nil, paused: at > end)) { _ in frame(nowMs()) } }
    private func frame(_ now: Int) -> some View { Canvas { g, _ in draw(Pen(g), now) } }
}
private func endOf(_ g: PuzzleCtl) -> Int { max((g.pops.values.max() ?? 0) + 800, max((g.shines.values.max() ?? 0) + 500, g.winAt > 0 ? g.winAt + 2700 : 0)) }

/// what the finger is doing on the board
private final class Touch { var from: CGPoint?, cell = -1, state = 0, last = -1, lastAt = 0, no = 0 }

/// taps, double and long taps, dragging: Wells and Padishah
private struct Taps: ViewModifier {
    let g: TapCtl; let k: Cells; @State private var t = Touch()
    func body(content: Content) -> some View {
        content.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 0).onChanged { e in
            if t.from != e.startLocation {
                // a new touch: state 0 = waiting, 1 = nothing more to do, 2 = dragging
                t.from = e.startLocation; t.no += 1; t.state = 1; let i = k.at(e.startLocation); t.cell = i
                if i < 0 || g.won || i >= g.fixed.count || g.fixed[i] != 0 { return }
                if i == t.last && nowMs() - t.lastAt < 400 { t.last = -1; g.double(i); return }
                t.state = 0; let no = t.no, r = g.round
                g.app.later(450) { if t.no == no && t.state == 0 && t.from != nil && r == g.round { t.state = 1; t.last = -1; g.long(i) } }
            }
            let j = k.at(e.location); if j < 0 || j >= g.fixed.count { return }
            if t.state == 0 && j != t.cell { t.state = 2; t.last = -1; g.dragStart(); g.drag(t.cell) }
            if t.state == 2 { g.drag(j) }
        }.onEnded { _ in if t.state == 0 && t.from != nil { t.last = t.cell; t.lastAt = nowMs(); g.tap(t.cell) }; t.from = nil; t.state = 1 })
    }
}

// ---------------- Wells ----------------
struct WellsBoard: View {
    let g: WellsCtl; let p: Pal; let at: Int
    var body: some View { GeometryReader { z in if let q = g.p { board(q, z.size) } } }
    private func board(_ q: WellsPuzzle, _ z: CGSize) -> some View {
        let n = q.n, cs = min(z.width, z.height) / (CGFloat(n) + 0.72), w = cs * (CGFloat(n) + 0.72), k = Cells(x: (z.width - w) / 2 + cs * 0.72, y: (z.height - w) / 2 + cs * 0.72, s: cs, n: n)
        return Live(at: at, end: endOf(g)) { d, t in draw(d, t, q, k) }.modifier(Taps(g: g, k: k))
    }
    private func draw(_ d: Pen, _ t: Int, _ q: WellsPuzzle, _ k: Cells) {
        let n = q.n, s = g.s, sh = g.shown, geo = Wells.geo(n), gap: CGFloat = 1, live = g.on("live"); var bad = Set<Int>()
        let tent = Img.get("tent"), well = Img.get("well"), stones = Img.get("stones")
        if s.count != n * n { return }
        if live { for i in s.indices {
            if s[i] == 1 && (geo.a[i].contains { s[$0] == 1 } || Wells.camps(q, i) != 1) { bad.insert(i) }
            if q.st[i] != 0 { let o = geo.o[i].filter { q.st[$0] == 0 }, c = o.filter { s[$0] == 1 }.count; if c > 1 || (c == 0 && o.allSatisfy { s[$0] == 2 }) { bad.insert(i) } }
        } }
        for i in s.indices {
            let r = i / n, c = i % n, x = k.left(c) + gap, y = k.top(r) + gap, z = k.s - 2 * gap
            var bg: Color?, rim: Color?
            if let h = sh, h.cells.contains(i), !h.err { bg = Color(0xFFA6E6DF); rim = p.deep } else if let h = sh, h.f.contains(i) { bg = Color(0xFFFFF0C4); rim = p.gold }
            else if bad.contains(i) || (sh?.err == true && sh!.cells.contains(i)) { bg = Color(0xFFF3B3A0); rim = p.red } else if let h = sh, h.l >= 0, geo.lines[h.l].contains(i) { bg = Color(0xFFFBE7B5) }
            if let b = bg { d.fill(b, x, y, z) } else { let f = 1 / CGFloat(n); d.pic(Img.tint("tex_sand", (r + c) % 2 == 1 ? 0xFFF3E6CC : 0xFFFFFFFF, part: CGRect(x: CGFloat(c) * f, y: CGFloat(r) * f, width: f, height: f)), x, y, z) }
            if let b = rim { d.frame(b, x, y, z, 3) }
            let at = g.pops[i], e = z * 0.04, f = z - 2 * e
            if q.st[i] != 0 { d.pic(tent, x + e, y + e, f) }
            else if s[i] == 1 {
                let a = part(t, at, 340), jump = g.winAt > 0 ? wave(min(CGFloat(t - g.winAt) / 700, 2).truncatingRemainder(dividingBy: 1)) * 0.18 : 0
                let m = (a < 0.55 ? 1.3 - 0.37 * a / 0.55 : 0.93 + 0.07 * (a - 0.55) / 0.45) + jump, dy = a < 0.55 ? -0.55 * (1 - a / 0.55) * z : 0
                d.pic(well, x + e - f * (m - 1) / 2, y + e - f * (m - 1) / 2 + dy, f * m, f * m, min(1, a * 2))
                let rp = at == nil ? 1 : min(max(CGFloat(t - at! - 180) / 700, 0), 1)
                if rp > 0 && rp < 1 { d.ring(Color(0xFF5CC4F5), x + z / 2, y + z / 2, z * 0.55 * (0.2 + rp), 3, 1 - rp) }
            } else if s[i] == 2 {
                let a = part(t, at, 220), m = a < 0.6 ? 1.5 - 0.58 * a / 0.6 : 0.92 + 0.08 * (a - 0.6) / 0.4
                d.turned(-14 * (1 - a), x + z / 2, y + z / 2) { d.pic(stones, x + e - f * (m - 1) / 2, y + e - f * (m - 1) / 2, f * m, f * m, min(1, a * 2)) }
            }
        }
        for l in 0..<2 * n {
            var a = 0, f = 0; for j in geo.lines[l] where q.st[j] == 0 { if s[j] == 1 { a += 1 } else if s[j] == 0 { f += 1 } }
            let need = q.cnt[l], x = l < n ? k.x - k.s * 0.36 : k.left(l - n) + k.s / 2, y = l < n ? k.top(l) + k.s / 2 : k.y - k.s * 0.36
            let hl = sh?.l == l, err = live && !hl && a != need && (a > need || a + f < need)
            if hl || err { d.round(hl ? p.gold : p.red, CGRect(x: x - k.s * 0.31, y: y - k.s * 0.31, width: k.s * 0.62, height: k.s * 0.62), 8) }
            d.num(need, k.s * 0.42, .bold, hl ? p.onSand : err ? .white : a == need ? p.turq : p.ink, x, y)
        }
    }
}

// ---------------- Padishah ----------------
private let REGION: [UInt32] = [0xFFEF8A74, 0xFFF4C958, 0xFF8FCD82, 0xFF5CC3CF, 0xFF86A5EC, 0xFFC39BEA, 0xFFF5B3CC, 0xFFE6DFCD, 0xFFC4966A]

struct PadishahBoard: View {
    let g: PadishahCtl; let p: Pal; let at: Int
    var body: some View { GeometryReader { z in if let q = g.p { board(q, z.size) } } }
    private func board(_ q: PadishahPuzzle, _ z: CGSize) -> some View {
        let side = min(z.width, z.height), k = Cells(x: (z.width - side) / 2 + 2, y: (z.height - side) / 2 + 2, s: (side - 4) / CGFloat(q.n), n: q.n)
        return Live(at: at, end: endOf(g)) { d, t in draw(d, t, q, k) }.modifier(Taps(g: g, k: k))
    }
    private func draw(_ d: Pen, _ t: Int, _ q: PadishahPuzzle, _ k: Cells) {
        let n = q.n, s = g.s, sh = g.shown, shah = Img.get("shah"); var bad = Set<Int>()
        if s.count != n * n { return }
        if g.on("live") { for i in s.indices where s[i] == 1 && q.peers[i].contains(where: { s[$0] == 1 }) { bad.insert(i) }; for u in q.units where u.allSatisfy({ s[$0] == 2 }) { bad.formUnion(u) } }
        for i in s.indices {
            let x = k.left(i % n), y = k.top(i / n), z = k.s, at = g.pops[i]
            d.pic(Img.tint("tex_tile", REGION[q.col[q.reg[i]]]), x, y, z)
            d.fill(Color(0x400F2F4A), x, y, z, 1); d.fill(Color(0x400F2F4A), x, y, 1, z)
            if s[i] == 1 {
                let gl = part(t, at, 700); if gl < 1 { d.fill(Color(0xFFFFF3B0), x, y, z, z, wave(gl) * 0.7) }
                let a = part(t, at, 420), f = z * 0.92, m = a < 0.5 ? 1.5 - 0.56 * a * 2 : 0.94 + 0.06 * (a - 0.5) * 2, dy = a < 0.5 ? -0.7 * (1 - a * 2) * z : 0
                let b = g.winAt > 0 ? min(CGFloat(t - g.winAt) / 550, 3).truncatingRemainder(dividingBy: 1) : 0
                d.turned(-5 * sin(b * 2 * .pi), x + z / 2, y + z) { d.pic(shah, x + z / 2 - f * m / 2, y + z * 0.5 - f * m / 2 + z * 0.02 + dy - wave(b) * z * 0.08, f * m, f * m, min(1, a * 2)) }
            } else if s[i] == 2 { d.dot(Color(0xFF17263A), x + z / 2, y + z / 2, z * 0.13 * (0.5 + 0.5 * part(t, at, 160)), 0.62) }
            if let h = sh { if h.cells.contains(i) { d.frame(p.night, x + 0.5, y + 0.5, z - 1, 6); d.frame(.white, x + 1.5, y + 1.5, z - 3, 3) } else if !h.f.contains(i) && !h.err { d.fill(.black, x, y, z, z, 0.5) } }
            else if bad.contains(i) { d.fill(Color(0x33C8372D), x, y, z); d.frame(p.red, x, y, z, 3) }
        }
        for i in s.indices {
            let c = i % n, r = i / n, x = k.left(c), y = k.top(r)
            if r > 0 && q.reg[i - n] != q.reg[i] { d.line(p.night, x, y, x + k.s, y, 3, .square) }
            if c > 0 && q.reg[i - 1] != q.reg[i] { d.line(p.night, x, y, x, y + k.s, 3, .square) }
        }
        let z = k.s * CGFloat(n); d.g.stroke(Path(roundedRect: CGRect(x: k.x, y: k.y, width: z, height: z), cornerRadius: 4), with: .color(p.night), lineWidth: 3)
    }
}

// ---------------- Mosaic ----------------
struct MosaicBoard: View {
    let g: MosaicCtl; let p: Pal; let at: Int; @State private var t = Touch()
    private struct Size { var fs, cw, ch: CGFloat }
    var body: some View { GeometryReader { z in if let q = g.p { board(q, z.size) } } }
    private func board(_ q: MosaicPuzzle, _ z: CGSize) -> some View {
        let n = q.n, mr = CGFloat((0..<n).map { max(1, q.clues[$0].count) }.max()!), mc = CGFloat((n..<2 * n).map { max(1, q.clues[$0].count) }.max()!)
        let fs: CGFloat = n > 10 ? 12.5 : n > 5 ? 16 : 20, m = Size(fs: fs, cw: fs * (n > 9 ? 1.12 : 0.9), ch: fs * 1.08), nn = CGFloat(n)
        let cs = floor(min((z.width - mr * m.cw - 6) / nn, (z.height - mc * m.ch - 5) / nn) * 3) / 3, bw = mr * m.cw + 6 + cs * nn, bh = mc * m.ch + 5 + cs * nn
        let k = Cells(x: (z.width - bw) / 2 + mr * m.cw + 6, y: (z.height - bh) / 2 + mc * m.ch + 5, s: cs, n: n)
        return Live(at: at, end: endOf(g)) { d, now in draw(d, now, q, k, m) }.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 0).onChanged { e in
            if t.from != e.startLocation { t.from = e.startLocation; let i = k.at(e.startLocation); t.state = i >= 0 ? 1 : 0; if i >= 0 { g.down(i) } }
            let j = k.at(e.location); if t.state == 1 && j >= 0 && j < g.s.count { g.move(j) }
        }.onEnded { _ in g.up(); t.from = nil })
    }
    private func draw(_ d: Pen, _ t: Int, _ q: MosaicPuzzle, _ k: Cells, _ m: Size) {
        let n = q.n, s = g.s, sh = g.shown, thin: CGFloat = 1, live = g.on("live"), base = Img.tint("tex_tile", 0xFFF3E7CB), blue = Img.tint("tex_tile", 0xFF2458B8)
        if s.count != n * n { return }
        for i in s.indices {
            let x = k.left(i % n), y = k.top(i / n), z = k.s
            d.pic(base, x, y, z - thin)
            if s[i] == 1 { let f = (z - thin) * part(t, g.pops[i], 260); d.pic(blue, x, y + (z - thin - f) / 2, z - thin, f) }
            else if s[i] == 2 { let a = z * 0.34, b = z * 0.66, c = Color(0xFF9A7440); d.line(c, x + a, y + a, x + b, y + b, z * 0.1, .round); d.line(c, x + b, y + a, x + a, y + b, z * 0.1, .round) }
            if let gl = g.shines[i], t >= gl { let a = part(t, gl, 420); if a < 1 { d.fill(.white, x, y, z, z, wave(a) * 0.55) } }
            if let h = sh { if h.cells.contains(i) { d.fill(h.v == 1 ? Color(0xAA3CC6C0) : Color(0x99FFFFFF), x, y, z - thin); d.frame(p.deep, x, y, z - thin, 2.5) } else if !h.f.contains(i) && !h.err { d.fill(.black, x, y, z, z, 0.45) } }
        }
        let side = k.s * CGFloat(n)
        for c in stride(from: 5, to: n, by: 5) { d.fill(p.night, k.left(c) - 2, k.y, 3, side); d.fill(p.night, k.x, k.top(c) - 2, side, 3) }
        for l in 0..<2 * n {
            let row = l < n, c = q.clues[l].isEmpty ? [0] : q.clues[l], done = Mosaic.done(q, s, l), hl = sh?.l == l, len = CGFloat(c.count)
            let err = live && !hl && !done && Mosaic.line(q.clues[l], Mosaic.get(q, s, l)) == nil
            if hl || err { d.round(hl ? p.gold : p.red, row ? CGRect(x: k.x - len * m.cw - 6, y: k.top(l) + 0.5, width: len * m.cw + 4, height: k.s - 1) : CGRect(x: k.left(l - n) + 0.5, y: k.y - len * m.ch - 5, width: k.s - 1, height: len * m.ch + 3), 5) }
            let col = hl ? p.onSand : err ? .white : done ? p.turq.opacity(0.75) : p.ink
            for (j, v) in c.enumerated() { let z = len - CGFloat(j) - 0.5; if row { d.num(v, m.fs, .bold, col, k.x - 4 - z * m.cw, k.top(l) + k.s / 2) } else { d.num(v, m.fs, .bold, col, k.left(l - n) + k.s / 2, k.y - 3 - z * m.ch) } }
        }
        // the solved board turns into the coloured picture
        let a = g.winAt > 0 ? min(max(CGFloat(t - g.winAt - 900) / 1100, 0), 1) : 0
        if a > 0, let b = g.pic(g.picIndex) {
            d.round(Color(0xFFF7EFDC), CGRect(x: k.x, y: k.y, width: side, height: side), 6, a); let old = d.g
            if q.mirror { d.g.translateBy(x: 2 * k.x + side, y: 0); d.g.scaleBy(x: -1, y: 1) }
            d.pic(Image(uiImage: b), k.x + side * 0.04, k.y + side * 0.04, side * 0.92, side * 0.92, a); d.g = old
        }
    }
}

// ---------------- Sudoku ----------------
struct SudokuBoard: View {
    let g: SudokuCtl; let p: Pal; let at: Int; let full: CGSize; @State private var t = Touch()
    var body: some View { GeometryReader { z in if let q = g.p { board(q, z) } } }
    private func board(_ q: SudokuPuzzle, _ geo: GeometryProxy) -> some View {
        let z = geo.size, side = min(z.width, z.height), k = Cells(x: (z.width - side) / 2 + 7, y: (z.height - side) / 2 + 7, s: (side - 22) / 9, n: 9, box: 4), o = geo.frame(in: .named("game")).origin
        return ZStack(alignment: .topLeading) {
            Live(at: at, end: endOf(g)) { d, now in draw(d, now, q, k, z, side) }.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 0).onChanged { e in
                if t.from != e.startLocation { t.from = e.startLocation; let i = k.at(e.startLocation); if i >= 0 { g.tap(i) } }
            }.onEnded { _ in t.from = nil })
            if g.window, g.on("pop"), g.sel >= 0, g.fixed[g.sel] == 0, g.steps == nil, !g.won, let c = g.grid.firstIndex(of: g.sel) { DigitWindow(g: g, p: p, at: at).offset(place(CGRect(x: k.left(c % 9), y: k.top(c / 9), width: k.s, height: k.s), c / 9, o)) }
        }
    }
    /// next to the chosen cell, never over it and never outside of the screen
    private func place(_ c: CGRect, _ row: Int, _ o: CGPoint) -> CGSize {
        let w = DigitWindow.w, h = DigitWindow.h, x = min(max(o.x + c.midX - w / 2, 2), max(2, full.width - w - 2)), below = o.y + c.maxY + 6, above = o.y + c.minY - 6 - h
        return CGSize(width: x - o.x, height: (above < 0 || (row < 5 && below + h <= full.height) ? below : above) - o.y)
    }
    private func draw(_ d: Pen, _ t: Int, _ q: SudokuPuzzle, _ k: Cells, _ size: CGSize, _ side: CGFloat) {
        let s = g.s, tp = q.t, sel = g.sel, sd = sel >= 0 ? Sudoku.dig(s[sel]) : 0, st = g.step, live = g.on("live"), x0 = (size.width - side) / 2, y0 = (size.height - side) / 2, cz = side / 2, grid = g.grid, fix = g.fixed
        for r in 0...1 { for c in 0...1 { d.pic(Img.get("tex_carpet"), x0 + CGFloat(c) * cz, y0 + CGFloat(r) * cz, cz) } }
        for r in 0..<3 { for c in 0..<3 { d.fill(Color(0xFF4B2416), k.left(c * 3), k.top(r * 3), k.s * 3) } }
        let cut = Set(st?.x.map { $0.0 } ?? []), foc = Set(st?.f ?? []), peers = sel >= 0 ? Set(tp.peers[sel]) : []
        for c in 0..<81 {
            let i = grid[c], v = s[i], dg = Sudoku.dig(v), giv = fix[i] != 0, x = k.left(c % 9) + 0.5, y = k.top(c / 9) + 0.5, z = k.s - 1
            let er = live && dg != 0 && tp.peers[i].contains { Sudoku.dig(s[$0]) == dg }, tg = st != nil && st!.i == i
            let bg: UInt32
            if tg { bg = 0xFF8FE0D8 } else if st != nil { bg = cut.contains(i) ? 0xFFF6B9A8 : giv ? 0xFFEFE0BD : 0xFFFBF1D9 }
            else if er { bg = 0xFFF6B9A8 } else if i == sel { bg = 0xFFF2A93B } else if sd != 0 && dg == sd { bg = 0xFFF3C65B } else if peers.contains(i) { bg = giv ? 0xFFD3C295 : 0xFFDCCFA9 } else { bg = giv ? 0xFFEFE0BD : 0xFFFBF1D9 }
            d.pic(Img.tint("tex_tile", bg), x, y, z)
            if g.n == 21 && tp.of[i].count > 4 { d.fill(Color(0x261C9A94), x, y, z) }
            if tg { d.frame(p.deep, x, y, z, 3) } else if st == nil && i == sel { d.frame(Color(0xFF7A1F2D), x, y, z, 2.5) }
            let mx = x + z / 2, my = y + z / 2
            if dg != 0 {
                let a = part(t, g.pops[i], 220), hop = g.winAt > 0 ? wave(min(max(CGFloat(t - g.winAt - (c / 9 + c % 9) * 45) / 500, 0), 1)) * 0.25 : 0
                d.num(dg, k.s * 0.62, giv ? .heavy : .bold, er ? Color(0xFFC2241B) : giv ? Color(0xFF1A2430) : Color(0xFF1B52B8), mx, my, 1.5 - 0.5 * a + hop)
            } else if v > 9 { for e in 1...9 where (v - 10) >> (e - 1) & 1 == 1 { d.num(e, k.s * 0.29, .semibold, e == sd ? Color(0xFF7A1F2D) : Color(0xFF4A5560), x + z * (0.2 + 0.3 * CGFloat((e - 1) % 3)), y + z * (0.19 + 0.31 * CGFloat((e - 1) / 3))) } }
            if let gl = g.shines[i], t >= gl { let a = part(t, gl, 420); if a < 1 { d.fill(.white, x, y, z, z, wave(a) * 0.6) } }
            if st != nil && !tg && !cut.contains(i) && !foc.contains(i) { d.fill(.black, x, y, z, z, 0.45) }
        }
    }
}

// ---------------- Go ----------------
private let STARS = [9: [20, 24, 40, 56, 60], 13: [42, 48, 84, 120, 126]]

struct GoBoardView: View {
    let g: GoCtl; let p: Pal; let at: Int; @State private var t = Touch()
    var body: some View { GeometryReader { z in board(z.size) } }
    private func board(_ z: CGSize) -> some View {
        let side = min(z.width, z.height), k = Cells(x: (z.width - side) / 2, y: (z.height - side) / 2, s: side / CGFloat(g.n), n: g.n)
        func point(_ o: CGPoint) -> Int { let i = k.at(o); return i < 0 ? 0 : (i / k.n + 1) * (k.n + 2) + i % k.n + 1 }
        return Live(at: at, end: g.animAt + 500) { d, now in draw(d, now, k, side) }.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 0).onChanged { e in
            if t.from != e.startLocation { t.from = e.startLocation; t.state = 1; if g.phase == "count" { t.state = 0; let v = point(e.startLocation); if v != 0 { g.toggleDead(v) } } }
            if t.state == 1 { g.aim(point(e.location)) }
        }.onEnded { _ in if t.state == 1 && t.from != nil { g.release(true) }; t.from = nil })
    }
    private func draw(_ d: Pen, _ now: Int, _ k: Cells, _ side: CGFloat) {
        let b = g.b, n = g.n, s = k.s, ink = Color(0xFF4A2D10), black = Img.get("go_black"), white = Img.get("go_white")
        if b.n != n { return }
        func cx(_ v: Int) -> CGFloat { k.x + s * (CGFloat(v % b.w) - 0.5) }
        func cy(_ v: Int) -> CGFloat { k.y + s * (CGFloat(v / b.w) - 0.5) }
        func stone(_ v: Int, _ c: Int, _ a: CGFloat, _ m: CGFloat = 1, _ dy: CGFloat = 0) { let z = s * 0.94 * m, x = cx(v), y = cy(v) - dy; d.dot(.black, x + s * 0.05, y + s * 0.09, z * 0.475, a * 0.35); d.pic(c == 1 ? black : white, x - z / 2, y - z / 2, z, z, a) }
        d.round(Color(0xFFA9702F), CGRect(x: k.x, y: k.y + 4, width: side, height: side), 8)
        d.pic(Img.get("tex_wood"), k.x, k.y, side)
        let lo = s * 0.5, hi = side - s * 0.5
        for i in 0..<n { let q = s * (CGFloat(i) + 0.5), lw: CGFloat = i == 0 || i == n - 1 ? 2 : 1; d.line(ink, k.x + q, k.y + lo, k.x + q, k.y + hi, lw); d.line(ink, k.x + lo, k.y + q, k.x + hi, k.y + q, lw) }
        for i in STARS[n] ?? [] { d.dot(ink, k.x + s * (CGFloat(i % n) + 0.5), k.y + s * (CGFloat(i / n) + 0.5), max(2.5, s * 0.075)) }
        let a = g.animAt > 0 ? CGFloat(max(0, now - g.animAt)) / 1000 : 9
        for v in 0..<b.size where b.c[v] == 1 || b.c[v] == 2 { let e = 1 - a / 0.17; stone(v, b.c[v], g.dead?.contains(v) == true ? 0.42 : 1, v == b.last && a < 0.17 ? 1 + 0.45 * e * e : 1) }
        if a < 0.4 { for x in g.gone { stone(x.0, x.1, 1 - a / 0.4, 1 - 0.25 * a / 0.4, s * 0.5 * a / 0.4) } }
        if let o = g.own { for v in 0..<b.size where b.c[v] != 3 && o[v] != 0 && b.c[v] != o[v] { let z = s * 0.3; d.fill(o[v] == 1 ? Color(0xFF111111) : .white, cx(v) - z / 2, cy(v) - z / 2, z); d.frame(o[v] == 1 ? Color(0x88FFFFFF) : Color(0x88000000), cx(v) - z / 2, cy(v) - z / 2, z, 1) } }
        let tg = g.target, l = b.last, onT = tg != 0 && (b.c[tg] == 1 || b.c[tg] == 2)
        if onT { for v in b.chain(tg) { let z = s * 0.2, x = cx(v), y = cy(v); var q = Path(); q.move(to: CGPoint(x: x, y: y - z)); q.addLine(to: CGPoint(x: x + z * 0.95, y: y + z * 0.7)); q.addLine(to: CGPoint(x: x - z * 0.95, y: y + z * 0.7)); q.closeSubpath(); d.g.fill(q, with: .color(b.c[v] == 1 ? Color(0xFFFFD34D) : Color(0xFFC8281E))) } }
        if l != 0 && (b.c[l] == 1 || b.c[l] == 2) && !(tg != 0 && b.head[l] == b.head[tg]) { d.ring(p.gold, cx(l), cy(l), s * 0.2, max(2, s * 0.07)) }
        if g.on("atr") && (g.mode == "ai" || g.mode == "net") && g.phase == "play" { for v in 0..<b.size where b.c[v] == g.me && b.atari(b.head[v]) { d.ring(Color(0xFFE0352B), cx(v), cy(v), s * 0.45, max(2, s * 0.06)) } }
        if g.mark != 0 { d.dot(Color(0xFFC4486B), cx(g.mark), cy(g.mark), s * 0.3, 0.85); d.ring(.white, cx(g.mark), cy(g.mark), s * 0.3, 2.5) }
        let gh = g.ghost
        if gh != 0 && b.c[gh] == 0 && g.ready { let red = Color(0xFFC8281E); d.line(red, cx(gh), k.y + lo, cx(gh), k.y + hi, 2); d.line(red, k.x + lo, cy(gh), k.x + hi, cy(gh), 2); stone(gh, g.turn, 0.7) }
    }
}
