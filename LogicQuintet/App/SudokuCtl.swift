import Foundation

final class SudokuCtl: PuzzleCtl {
    init(_ app: App) { super.init(app, "sudoku") }
    private(set) var p: SudokuPuzzle?
    private var given: [Int] = []
    override var fixed: [Int] { given }
    override var solution: [Int] { p?.sol ?? [] }
    override var defaultSize: Int { 9 }
    /// selected cell and the visible grid (samurai has five)
    private(set) var sel = -1, view = 0
    /// the digit window next to the cell is open
    var window = false
    private(set) var steps: [SudokuStep]?
    private(set) var at = 0
    private(set) var isMistake = false
    var note: Bool { data.bool("note", false) }
    var step: SudokuStep? { steps.flatMap { at < $0.count ? $0[at] : nil } }
    var grid: [Int] { p!.t.grids[view] }
    override var switches: [(String, String)] { [("auto", "s1"), ("live", "s2"), ("pop", "s4")] }

    private static let TUT: Int64 = 55835320304
    private static let TUT_OPEN: Set<Int> = [79, 20, 63, 18, 14, 34, 54, 9, 16, 50, 11, 71, 30, 10]
    override func load(_ n: Int, _ dif: Int, _ seed: Int64) -> () -> Void {
        let b = app.banks.sudoku(n, dif), q = Sudoku.make(n, dif, b[Int(seed / TWO32) % b.count], seed)
        let g = seed == SudokuCtl.TUT ? q.sol.enumerated().map { SudokuCtl.TUT_OPEN.contains($0.offset) ? 0 : $0.element } : q.giv
        return {
            self.p = q; self.n = n; self.dif = dif; self.seed = seed
            self.given = g.map { $0 != 0 ? 1 : 0 }; self.s = g; self.sel = -1; self.view = n == 21 ? 2 : 0; self.window = false
        }
    }
    private let week = [(9, 1), (9, 2), (9, 2), (9, 3), (9, 3), (9, 4), (21, 1)]
    override func openDay(_ e: Int) {
        if resumeDay(e) { return }
        let (n, d) = week[Dates.dow(e)], k = (Dates.week(e) * 7 + Dates.dow(e) * 53) % (n == 9 ? 500 : 120)
        open("day", Dates.iso(e), n, d, Int64(k) * TWO32 + hash32("sudoku:" + Dates.iso(e)))
    }
    override var netLevel: Int { min(level, size == 21 ? 3 : 4) }
    override func freshSeed(_ n: Int, _ dif: Int) -> Int64 { Int64.random(in: 0..<500) * TWO32 + Int64.random(in: 0..<TWO32) }
    override func netInfo(_ n: Int, _ dif: Int) -> String { kindName(n, dif) }
    override func part() -> Int { let all = given.filter { $0 == 0 }.count; return all == 0 ? 0 : min((all - left) * 100 / all, 99) }
    override func newFree() { open("free", "", size, netLevel, freshSeed(size, netLevel)) }
    override func tutorial() { open("tut", "", 9, 1, SudokuCtl.TUT) }

    func kindName(_ n: Int, _ d: Int) -> String { (n == 21 ? t("mode21") + ", " : "") + t("d", d - 1).lowercased() }
    override func boardName() -> String { "(\(kindName(n, dif)))" }
    override func title() -> String { if mode == "tut" { return t("learn") }; if mode == "day" { return dayName() + ", " + kindName(n, dif) }; let k = kindName(n, dif); return k.prefix(1).uppercased() + k.dropFirst() }
    override func dayInfo(_ e: Int) -> String { let (n, d) = week[Dates.dow(e)]; return kindName(n, d) + (solved(e) ? ", " + t("done") : "") }

    var left: Int { s.reduce(0) { $0 + (Sudoku.dig($1) == 0 ? 1 : 0) } }
    /// how many of digit d are still missing in the visible grid
    func missing(_ d: Int) -> Int { 9 - grid.filter { s[$0] == d }.count }

    override func clearHint() { steps = nil; at = 0; isMistake = false }
    func closeHint() { clearHint(); bump() }
    override func solvedNow() -> Bool { !s.isEmpty && s == solution }
    override func onWin() { sel = -1; window = false }

    func text() -> String {
        guard let h = step else { return "" }
        if isMistake { return t("wrongW") }
        let x: String
        switch h.r {
        case "hid": x = t("h.hid", h.k)
        case "lock": x = t("h.lock_\(h.k)\(h.k2)")
        case "nset", "hset": x = t("h.\(h.r)_\(h.n)\(h.k)")
        case "xw": x = t("h.xw", h.k)
        default: x = t("h." + h.r)
        }
        return x.replacingOccurrences(of: "{d}", with: h.d > 0 ? "\(h.d)" : h.ds.map(String.init).joined(separator: ", "))
    }
    override func hint() {
        guard let q = p, !won, mode != "tut", mode != "race" else { return }
        app.hintGate(hints) {
            self.snd("h"); let s = self.s
            if let e = s.indices.first(where: { Sudoku.dig(s[$0]) != 0 && self.given[$0] == 0 && s[$0] != q.sol[$0] }) { self.steps = [SudokuStep(r: "nak", f: [e], i: e, d: s[e])]; self.isMistake = true }
            else { guard let c = Sudoku.chain(q.t, s) else { return }; self.steps = c; self.isMistake = false }
            self.at = 0; self.hints += 1; self.sel = -1; self.window = false; self.look(); self.keep(); self.bump()
        }
    }
    func nextStep() { at += 1; look(); bump() }
    func applyHint() { guard let h = step else { return }; let v = isMistake ? 0 : h.d; sel = h.i; commit([(h.i, v)]); if !won { snd(v == 0 ? "r" : "w") } }
    /// samurai: switch to the grid that shows most of the step
    private func look() {
        guard let h = step, let g = p?.t.grids else { return }
        let need = h.f + h.x.map { $0.0 }; var best = -1, k = view
        for (q, a) in g.enumerated() { let m = Set(a); let w = need.filter { m.contains($0) }.count * 2 + (q == view ? 1 : 0) + (h.i >= 0 && m.contains(h.i) ? 40 : 0); if w > best { best = w; k = q } }
        view = k
    }
    func showGrid(_ q: Int) { view = q; window = false; bump() }

    override func tutStep() {
        guard let q = p, !won else { return }
        let all = Sudoku.singles(q.t, s), kind = [2, 0, 1, 3][moves % 4]
        guard let h = all.first(where: { $0.k == kind }) ?? all.first else { return }
        steps = [h]; at = 0; isMistake = false; sel = h.i; bump()
    }
    /// a cell of the visible grid, 0..80
    func tap(_ k: Int) {
        if won || mode == "tut" { return }
        let i = grid[k]; window = !(window && sel == i); sel = i; clearHint(); bump()
    }
    func enter(_ d: Int) {
        if won { return }
        if mode == "tut" { guard let h = step, h.d == d else { snd("x"); return }; tutPlace(h.i, d); snd("w"); after(); return }
        if sel < 0 || given[sel] != 0 { snd("x"); return }
        let v = s[sel]
        if note {
            if Sudoku.dig(v) != 0 { snd("x"); return }
            let m = (v > 9 ? v - 10 : 0) ^ (1 << (d - 1)); commit([(sel, m != 0 ? 10 + m : 0)]); snd("s")
        } else { window = false; commit([(sel, v == d ? 0 : d)]); if !won { snd(v == d ? "r" : "w") } }
    }
    var canErase: Bool { !won && mode != "tut" && sel >= 0 && given[sel] == 0 && s[sel] != 0 }
    func erase() { if canErase { window = false; commit([(sel, 0)]); snd("r") } }
    func flipNote() { data.set("note", !note); snd("b"); bump() }
    func fillNotes() { let c = Sudoku.cands(p!.t, s); commit(s.indices.filter { Sudoku.dig(s[$0]) == 0 }.map { ($0, c[$0] != 0 ? 10 + c[$0] : s[$0]) }); snd("s") }

    override func follow(_ list: [Move], _ put: (Int, Int) -> Void) {
        if !on("auto") { return }
        for x in list where Sudoku.dig(x.v) != 0 { for j in p!.t.peers[x.i] where s[j] > 9 && (s[j] - 10) >> (x.v - 1) & 1 == 1 { let m = (s[j] - 10) & ~(1 << (x.v - 1)); put(j, m != 0 ? 10 + m : 0) } }
    }
    override func doneLines() -> Set<Int> {
        guard let t = p?.t else { return [] }
        return Set(t.units.indices.filter { u in var m = 0; for i in t.units[u] { let d = Sudoku.dig(s[i]); if d != 0 { m |= 1 << d } }; return m == 1022 })
    }
    override func lineCells(_ l: Int) -> [Int] { p!.t.units[l] }
}
