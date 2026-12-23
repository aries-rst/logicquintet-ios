import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Puzzles with "figure / mark" cells: Wells, Padishah, Mosaic.
class GridCtl: PuzzleCtl {
    private(set) var puzzle: GridPuzzle?
    override var fixed: [Int] { puzzle?.fixed ?? [] }
    override var solution: [Int] { puzzle?.sol ?? [] }
    var total: Int { puzzle?.total ?? 0 }
    var placed: Int { s.reduce(0) { $0 + ($1 == 1 ? 1 : 0) } }
    fileprivate(set) var shown: Shown?

    override func clearHint() { shown = nil }
    func closeHint() { shown = nil; bump() }
    override func solvedNow() -> Bool { let q = solution; return !s.isEmpty && s.indices.allSatisfy { (s[$0] == 1) == (q[$0] == 1) } }
    override func onWin() { let f = fixed; for i in s.indices where f[i] == 0 && s[i] == 0 { s[i] = 2 } }
    override func boardName() -> String { "\(n)×\(n) (\(t("d", dif - 1).lowercased()))" }
    override func netInfo(_ n: Int, _ dif: Int) -> String { "\(n)×\(n), " + t("d", dif - 1).lowercased() }
    override func part() -> Int { total == 0 ? 0 : min(placed * 100 / total, 99) }
    override func title() -> String { mode == "tut" ? t("learn") : mode == "day" ? dayName() + ", \(n)×\(n)" : "\(n)×\(n), " + t("d", dif - 1).lowercased() }

    func set(_ p: GridPuzzle) { puzzle = p; n = p.n; dif = p.dif; seed = p.seed; s = [Int](repeating: 0, count: p.n * p.n) }
    func explain(_ h: Hint) -> String { "" }
    private func show(_ h: Hint) { shown = Shown(text: explain(h), cells: h.cells, v: h.v, f: h.f, l: h.l) }

    /// a mistake first, then the simplest logical step from the current position
    override func hint() {
        guard let p = puzzle, !won, mode != "tut", mode != "race" else { return }
        app.hintGate(hints) {
            self.snd("h"); let s = self.s, q = self.solution, f = self.fixed
            if let e = s.indices.first(where: { s[$0] != 0 && f[$0] == 0 && (s[$0] == 1) != (q[$0] == 1) }) { self.shown = Shown(text: self.t(s[e] == 1 ? "wrongW" : "wrongS"), cells: [e], v: 0, f: [], err: true) }
            else if let h = p.step(s, max: 3, first: true, best: true) { self.show(h) } else { return }
            self.hints += 1; self.keep(); self.bump()
        }
    }
    func applyHint() { guard let h = shown else { return }; commit(h.cells.map { ($0, h.v) }); if !won { snd(h.v == 1 ? "w" : h.v == 2 ? "s" : "r") } }

    override func tutStep() { guard let p = puzzle, !won, let h = p.step(s, max: 3, first: false, best: false) else { return }; show(h); onTutStep(h); bump() }
    func onTutStep(_ h: Hint) {}
    override func relabel() { if mode == "tut" { tutStep() } else { shown = nil } }
    /// in the tutorial only the cells of the current step are accepted
    func tutPut(_ i: Int) {
        guard var h = shown else { return }
        tutPlace(i, h.v); snd(h.v == 1 ? "w" : "s")
        h.cells.removeAll { $0 == i }
        if !h.cells.isEmpty { shown = h; bump() } else { after() }
    }
}

/// One tap = mark, double or long tap = figure, dragging = marks.
class TapCtl: GridCtl {
    private var before = 0, changed = false, dragged = 0
    override func def(_ k: String) -> Bool { k != "auto" }
    override var switches: [(String, String)] { [("auto", "s1"), ("live", "s2")] }
    override func follow(_ list: [Move], _ put: (Int, Int) -> Void) {
        guard let p = puzzle, on("auto") else { return }
        for x in list where x.v == 1 { for j in p.around(x.i) where s[j] == 0 { put(j, 2) } }
    }
    private func put(_ i: Int, _ v: Int, _ merge: Bool = false) -> Bool {
        if mode == "tut" {
            guard let h = shown, h.cells.contains(i), !(v == 1 && h.v != 1) else { snd("x"); return false }
            if h.v == 1 && v != 1 { return false }
            tutPut(i); return true
        }
        let c = commit([(i, v)], merge: merge); if !won { snd(v == 1 ? "w" : v == 2 ? "s" : "r") }
        return c
    }
    func tap(_ i: Int) { before = s[i]; changed = put(i, before != 0 ? 0 : 2) }
    /// second quick tap on the same cell: its first tap becomes a part of this move
    func double(_ i: Int) { if before != 1 { _ = put(i, 1, changed) } }
    func long(_ i: Int) { _ = put(i, 1) }
    func dragStart() { dragged = 0 }
    func drag(_ i: Int) {
        if won || fixed[i] != 0 || s[i] != 0 { return }
        if mode == "tut" { if let h = shown, h.v == 2, h.cells.contains(i) { tutPut(i) }; return }
        commit([(i, 2)], merge: dragged > 0); dragged += 1; if !won { snd("s") }
    }
    /// size and difficulty grow towards Sunday
    let week = [(6, 1), (6, 2), (7, 1), (7, 2), (8, 2), (8, 3), (9, 3)]
    override func dayInfo(_ e: Int) -> String { let (n, d) = week[Dates.dow(e)]; return "\(n)×\(n), " + (solved(e) ? t("done") : t("d", d - 1).lowercased()) }
}

final class WellsCtl: TapCtl {
    init(_ app: App) { super.init(app, "wells") }
    var p: WellsPuzzle? { puzzle as? WellsPuzzle }
    override func load(_ n: Int, _ dif: Int, _ seed: Int64) -> () -> Void { let p = Wells.generate(n, dif, seed); return { self.set(p) } }
    override func openDay(_ e: Int) { if !resumeDay(e) { let (n, d) = week[Dates.dow(e)]; open("day", Dates.iso(e), n, d, hash32("wells:" + Dates.iso(e))) } }
    override func freshSeed(_ n: Int, _ dif: Int) -> Int64 { Int64.random(in: 0..<TWO32) }
    override func newFree() { open("free", "", size, level, freshSeed(0, 0)) }
    override func tutorial() { open("tut", "", 5, 1, 1170) }
    override func explain(_ h: Hint) -> String {
        if h.lv == 3 { return t("h." + h.r) + t("why." + h.why) + t(h.r == "tryW" ? "h.eW" : "h.eS") }
        if h.r == "done" && p!.cnt[h.l] == 0 { return t("zero") }
        return t("h." + h.r, h.l >= n ? 1 : 0)
    }
}

final class PadishahCtl: TapCtl {
    init(_ app: App) { super.init(app, "padishah") }
    var p: PadishahPuzzle? { puzzle as? PadishahPuzzle }
    /// the seed is a code from the bank, see Padishah.generate
    override func load(_ n: Int, _ dif: Int, _ seed: Int64) -> () -> Void { let p = Padishah.generate(n, dif, seed); return { self.set(p) } }
    private func pick(_ mode: String, _ day: String, _ n: Int, _ d: Int, _ q: Int, _ turn: Int) {
        app.work({ let b = self.app.banks.padishah(n, d); return Int64(b[q % b.count], radix: 36)! + Int64(turn) * TWO32 }) { self.open(mode, day, n, d, $0) }
    }
    override func openDay(_ e: Int) { if !resumeDay(e) { let (n, d) = week[Dates.dow(e)], w = Dates.week(e); pick("day", Dates.iso(e), n, d, w * 7 + 3, w % 8) } }
    override func freshSeed(_ n: Int, _ dif: Int) -> Int64 { Int64(app.banks.padishah(n, dif).randomElement()!, radix: 36)! + Int64.random(in: 0..<8) * TWO32 }
    override func newFree() { pick("free", "", size, level, Int.random(in: 0..<1_000_000), Int.random(in: 0..<8)) }
    override func tutorial() { open("tut", "", 6, 1, 2129032957) }
    override func explain(_ h: Hint) -> String {
        let q = p!, u = h.u >= 0 ? q.kind(h.u) : 0
        switch h.r {
        case "try": return t("h.try") + t("why." + h.why, u) + t("why.end")
        case "inside": return t("h.inA", q.kind(h.a)) + t("h.inM") + t("h.inB", q.kind(h.b))
        case "sets": return t("h.sets_\(h.k)\(h.a)\(h.b)")
        default: return t("h." + h.r, u)
        }
    }
}

final class MosaicCtl: GridCtl {
    init(_ app: App) { super.init(app, "mosaic") }
    static let HEART: Int64 = 999
    var p: MosaicPuzzle? { puzzle as? MosaicPuzzle }
    override var defaultSize: Int { 10 }
    override var winDelay: Int { 3000 }
    override var switches: [(String, String)] { [("auto", "s1"), ("live", "s2")] }
    var brush: Int { get { data.int("brush", 1) } set { data.set("brush", newValue); bump() } }
    private var pics = [Int: UIImage]()
    var count: Int { app.banks.pics.count }

    /// code: picture number, +1000 when mirrored; 999 is the tutorial heart
    override func load(_ n: Int, _ dif: Int, _ seed: Int64) -> () -> Void {
        let p: MosaicPuzzle
        if seed == MosaicCtl.HEART { p = Mosaic.make(["01010", "11111", "11111", "01110", "00100"], seed, false) }
        else { let x = app.banks.pics[Int(seed % 1000)]; p = Mosaic.make(n == 15 ? x.rows15 : x.rows10, seed, seed >= 1000) }
        return { self.set(p) }
    }
    override func freshSeed(_ n: Int, _ dif: Int) -> Int64 { Int64.random(in: 0..<96) + (Bool.random() ? 1000 : 0) }
    override var netLevel: Int { 1 }
    override func netInfo(_ n: Int, _ dif: Int) -> String { "\(n)×\(n)" }
    private func daySize(_ e: Int) -> Int { e % 2 != 0 ? 15 : 10 }
    override func openDay(_ e: Int) {
        if resumeDay(e) { return }
        let q = floorDiv(e, 2) % 192, n = daySize(e), i = ((q % 96) * 37 + (n == 15 ? 48 : 0) + 11) % 96
        open("day", Dates.iso(e), n, 1, Int64(i + (q >= 96 ? 1000 : 0)))
    }
    override func dayInfo(_ e: Int) -> String { "\(daySize(e))×\(daySize(e))" + (solved(e) ? ", " + t("done") : "") }
    override func newFree() {
        let now = n == size ? Int(seed) : -1, all = (0..<96).filter { $0 != now }, left = all.filter { !opened(size, $0) }
        open("free", "", size, 1, Int64((left.isEmpty ? all : left).randomElement()!))
    }
    /// a picture chosen in the collection
    func openPic(_ i: Int) {
        if let c = data.objOrNull("cur"), c.int("n") == size && c.int("seed", -1) == i { resumeSaved() } else { open("free", "", size, 1, Int64(i)) }
    }
    override func tutorial() { open("tut", "", 5, 1, MosaicCtl.HEART) }
    override func boardName() -> String { "\(n)×\(n)" }
    override func title() -> String { mode == "tut" ? t("learn") : mode == "day" ? dayName() + ", \(n)×\(n)" : "\(n)×\(n)" }
    override func explain(_ h: Hint) -> String { t("h." + h.r, h.l >= n ? 1 : 0) }
    override func onTutStep(_ h: Hint) { data.set("brush", h.v) }

    override func follow(_ list: [Move], _ put: (Int, Int) -> Void) {
        guard let p = p, on("auto") else { return }
        for l in uniq(list.filter { $0.v == 1 }.flatMap { [$0.i / n, n + $0.i % n] }) where Mosaic.done(p, s, l) { for j in Mosaic.lineIdx(n, l) where s[j] == 0 { put(j, 2) } }
    }
    override func doneLines() -> Set<Int> { guard let p = p else { return [] }; return Set((0..<2 * n).filter { !p.clues[$0].isEmpty && Mosaic.done(p, s, $0) }) }
    override func lineCells(_ l: Int) -> [Int] { Mosaic.lineIdx(n, l) }

    // drawing with a finger: only cells like the first one change, the line keeps its row or column
    private var first = -1, last = -1, was = 0, to = 0, axis = 0, k = 0
    func down(_ i: Int) {
        if won { return }
        first = i; last = i; axis = 0; k = 0
        if mode == "tut" { tut(i); return }
        was = s[i]
        // tile brush: empty -> tile -> cross -> empty; cross brush: cross on and off
        to = brush == 1 ? (was + 1) % 3 : was == 2 ? 0 : 2
        paint(i)
    }
    func move(_ i: Int) {
        if won || first < 0 || i == last { return }
        if mode == "tut" { last = i; tut(i); return }
        let r0 = first / n, c0 = first % n, r = i / n, c = i % n
        if axis == 0 { axis = abs(c - c0) >= abs(r - r0) ? 1 : 2 }
        let e = axis == 1 ? r0 * n + c : r * n + c0
        if e == last { return }
        let st = (axis == 1 ? 1 : n) * (e > last ? 1 : -1); var j = last
        repeat { j += st; paint(j) } while j != e && !won
        last = e
    }
    func up() { first = -1 }
    private func paint(_ i: Int) { if won || s[i] != was { return }; commit([(i, to)], merge: k > 0); k += 1; if !won { snd(to == 1 ? "w" : to == 2 ? "s" : "r") } }
    private func tut(_ i: Int) { if let h = shown, h.cells.contains(i) { tutPut(i) } else if s[i] == 0 { snd("x") } }

    // collection
    func opened(_ n: Int, _ i: Int) -> Bool { data.obj("done")["\(n):\(i)"] != nil }
    func openedCount(_ n: Int) -> Int { let d = data.obj("done"); return (0..<96).filter { d["\(n):\($0)"] != nil }.count }
    var picIndex: Int { seed == MosaicCtl.HEART ? count - 1 : Int(seed % 1000) }
    func pic(_ i: Int) -> UIImage? { if let x = pics[i] { return x }; let x = UIImage(data: app.banks.picData(i)); pics[i] = x; return x }
    func picName(_ i: Int) -> String { let a = app.banks.pics[i].name, k = Langs.index(app.lang); return k < a.count ? a[k] : a.first ?? "" }
    override func onWin() { super.onWin(); first = -1; if mode != "tut" { data.put("done", "\(n):\(picIndex)", 1) } }
    override func winPic() -> UIImage? { pic(picIndex) }
    override func winTitle() -> String { picName(picIndex) }
}
