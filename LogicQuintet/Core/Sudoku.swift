import Foundation

/// s[i]: 0 empty, 1..9 digit, 10 + mask = pencil notes (bit d-1 = digit d).
final class SudokuPuzzle {
    let n: Int; let dif: Int; let seed: Int64; let t: SudokuTopo; let giv: [Int]; let sol: [Int]
    init(_ n: Int, _ dif: Int, _ seed: Int64, _ t: SudokuTopo, giv: [Int], sol: [Int]) { self.n = n; self.dif = dif; self.seed = seed; self.t = t; self.giv = giv; self.sol = sol }
}

/// 9 = the usual 9x9 (81 cells), 21 = samurai (369 cells, five grids)
final class SudokuTopo {
    let n: Int
    let grids: [[Int]]
    /// row and column of every cell
    let pos: [(Int, Int)]
    let index: [Int: Int]
    /// units, their kind (0 row, 1 column, 2 box) and grid
    let units: [[Int]]; let kind: [Int]; let grid: [Int]
    let count: Int
    let of: [[Int]]; let peers: [[Int]]; let inter: [[Int]]

    init(_ n: Int) {
        self.n = n
        let org = n == 9 ? [(0, 0)] : [(0, 0), (0, 12), (6, 6), (12, 0), (12, 12)]
        var ps = [(Int, Int)](), ix = [Int: Int](), gs = [[Int]]()
        for o in org {
            var g = [Int]()
            for k in 0..<81 {
                let r = o.0 + k / 9, c = o.1 + k % 9, key = r * 32 + c
                if ix[key] == nil { ix[key] = ps.count; ps.append((r, c)) }
                g.append(ix[key]!)
            }
            gs.append(g)
        }
        grids = gs; pos = ps; index = ix; count = ps.count
        var us = [[Int]](), ks = [Int](), qs = [Int](), seen = Set<[Int]>()
        for (q, g) in gs.enumerated() { for t in 0..<3 { for u in 0..<9 {
            let a = (0..<9).map { k -> Int in g[t == 0 ? u * 9 + k : t == 1 ? k * 9 + u : (u / 3) * 27 + (u % 3) * 3 + (k / 3) * 9 + k % 3] }
            if seen.insert(a.sorted()).inserted { us.append(a); ks.append(t); qs.append(q) }
        } } }
        units = us; kind = ks; grid = qs
        var o = [[Int]](repeating: [], count: ps.count)
        for (u, a) in us.enumerated() { for i in a { o[i].append(u) } }
        of = o
        peers = o.indices.map { i in uniq(o[i].flatMap { us[$0] }).filter { $0 != i } }
        inter = us.indices.map { u in uniq(us[u].flatMap { o[$0] }).filter { v in v != u && us[v].filter { us[u].contains($0) }.count >= 2 } }
    }
}

/// One step of a sudoku hint: a digit (`i`, `d`) for "hid"/"nak", otherwise notes to cross out in `x` (cell and mask).
struct SudokuStep {
    var r: String; var lv = 1; var k = -1; var k2 = -1; var u = -1; var v = -1; var n = 0
    var ds: [Int] = []; var f: [Int] = []; var x: [(Int, Int)] = []; var i = -1; var d = 0
    var isDigit: Bool { r == "hid" || r == "nak" }
}

enum Sudoku {
    private static let t9 = SudokuTopo(9), t21 = SudokuTopo(21)
    static func topo(_ n: Int) -> SudokuTopo { n == 9 ? t9 : t21 }
    static func dig(_ v: Int) -> Int { v >= 1 && v <= 9 ? v : 0 }
    private static func pc(_ m: Int) -> Int { m.nonzeroBitCount }
    private static func low(_ m: Int) -> Int { m.trailingZeroBitCount + 1 }
    static func digits(_ m: Int) -> [Int] { (1...9).filter { m >> ($0 - 1) & 1 == 1 } }

    static func cands(_ t: SudokuTopo, _ s: [Int]) -> [Int] {
        (0..<t.count).map { i in
            if dig(s[i]) != 0 { return 0 }
            var m = 511; for j in t.peers[i] { let v = dig(s[j]); if v != 0 { m &= ~(1 << (v - 1)) } }; return m
        }
    }
    private static func nak(_ t: SudokuTopo, _ s: [Int], _ i: Int, _ c: Int) -> SudokuStep { SudokuStep(r: "nak", k: 3, f: t.peers[i].filter { dig(s[$0]) != 0 }, i: i, d: low(c)) }

    /// a box first, then rows and columns, then a cell with one digit left
    static func single(_ t: SudokuTopo, _ s: [Int], _ c: [Int]) -> SudokuStep? {
        for box in [true, false] { for u in t.units.indices where (t.kind[u] == 2) == box {
            var one = 0, two = 0
            for i in t.units[u] { let m = c[i]; two |= one & m; one |= m }
            one &= ~two
            if one != 0 { let d = low(one); return SudokuStep(r: "hid", k: t.kind[u], u: u, f: t.units[u], i: t.units[u].first { c[$0] >> (d - 1) & 1 == 1 }!, d: d) }
        } }
        for i in 0..<t.count where pc(c[i]) == 1 { return nak(t, s, i, c[i]) }
        return nil
    }
    /// every single on the board, the tutorial picks different kinds from it
    static func singles(_ t: SudokuTopo, _ s: [Int]) -> [SudokuStep] {
        let c = cands(t, s); var o = [SudokuStep]()
        for (u, a) in t.units.enumerated() { for d in 1...9 { let w = a.filter { c[$0] >> (d - 1) & 1 == 1 }; if w.count == 1 { o.append(SudokuStep(r: "hid", k: t.kind[u], u: u, f: a, i: w[0], d: d)) } } }
        for i in 0..<t.count where pc(c[i]) == 1 { o.append(nak(t, s, i, c[i])) }
        return o
    }
    /// steps that cross out notes; all = false stops at the first one
    static func elims(_ t: SudokuTopo, _ c: [Int], _ max: Int, _ all: Bool) -> [SudokuStep] {
        var out = [SudokuStep](); let us = t.units
        func add(_ o: SudokuStep) -> Bool { if !o.x.isEmpty { out.append(o); return !all }; return false }
        let at: [[[Int]]] = us.map { a in (0..<9).map { d in a.filter { c[$0] >> d & 1 == 1 } } }
        for u in us.indices { for d in 0..<9 {
            let s = at[u][d]; if s.count != 2 && s.count != 3 { continue }
            for v in t.inter[u] where s.allSatisfy({ us[v].contains($0) }) {
                if add(SudokuStep(r: "lock", lv: 2, k: t.kind[u], k2: t.kind[v], u: u, v: v, ds: [d + 1], f: s, x: at[v][d].filter { !s.contains($0) }.map { ($0, 1 << d) })) { return out }
            }
        } }
        for k in 2...3 { for u in us.indices {
            let e = us[u].filter { c[$0] != 0 && pc(c[$0]) <= k }; if e.count < k { continue }
            var stop = false
            func go(_ q: Int, _ sel: [Int], _ m: Int) {
                if stop || pc(m) > k { return }
                if sel.count == k {
                    if pc(m) == k && add(SudokuStep(r: "nset", lv: 2, k: t.kind[u], u: u, n: k, ds: digits(m), f: sel, x: us[u].filter { !sel.contains($0) && c[$0] & m != 0 }.map { ($0, c[$0] & m) })) { stop = true }
                    return
                }
                for y in q..<Swift.max(q, e.count) { go(y + 1, sel + [e[y]], m | c[e[y]]) }
            }
            go(0, [], 0)
            if stop { return out }
        } }
        func hset(_ k: Int, _ lv: Int) -> Bool {
            for u in us.indices {
                let e = (0..<9).filter { at[u][$0].count >= 1 && at[u][$0].count <= k }; if e.count < k { continue }
                var stop = false
                func go(_ q: Int, _ sel: [Int]) {
                    if stop { return }
                    let s = uniq(sel.flatMap { at[u][$0] }); if s.count > k { return }
                    if sel.count == k {
                        var m = 0; for d in sel { m |= 1 << d }
                        if s.count == k && add(SudokuStep(r: "hset", lv: lv, k: t.kind[u], u: u, n: k, ds: sel.map { $0 + 1 }, f: s, x: s.filter { c[$0] & ~m != 0 }.map { ($0, c[$0] & ~m) })) { stop = true }
                        return
                    }
                    for y in q..<Swift.max(q, e.count) { go(y + 1, sel + [e[y]]) }
                }
                go(0, [])
                if stop { return true }
            }
            return false
        }
        if hset(2, 2) { return out }
        if max < 3 { return out }
        if hset(3, 3) { return out }
        for a in us.indices where t.kind[a] < 2 {
            var b = a + 1
            while b < us.count && t.kind[b] == t.kind[a] && t.grid[b] == t.grid[a] {
                for d in 0..<9 {
                    let p = at[a][d], q = at[b][d]; if p.count != 2 || q.count != 2 { continue }
                    func cr(_ i: Int) -> Int { t.of[i].first { t.kind[$0] == 1 - t.kind[a] && t.grid[$0] == t.grid[a] } ?? -1 }
                    let c1 = cr(p[0]), c2 = cr(p[1]); if c1 < 0 || c2 < 0 || Set([c1, c2, cr(q[0]), cr(q[1])]).count != 2 { continue }
                    let s = p + q
                    if add(SudokuStep(r: "xw", lv: 3, k: t.kind[a], k2: 1 - t.kind[a], ds: [d + 1], f: s, x: (at[c1][d] + at[c2][d]).filter { !s.contains($0) }.map { ($0, 1 << d) })) { return out }
                }
                b += 1
            }
        }
        for p in 0..<t.count where pc(c[p]) == 2 {
            let w = t.peers[p].filter { pc(c[$0]) == 2 && pc(c[$0] & c[p]) == 1 }
            for a in w.indices { for b in w.indices where b > a {
                let x = c[w[a]], y = c[w[b]], z = x & y
                if pc(z) != 1 || z & c[p] != 0 || (x | y) != (c[p] | z) { continue }
                if add(SudokuStep(r: "xy", lv: 3, ds: [low(z)], f: [p, w[a], w[b]], x: t.peers[w[a]].filter { $0 != p && c[$0] & z != 0 && t.peers[w[b]].contains($0) }.map { ($0, z) })) { return out }
            } }
        }
        return out
    }
    /// solves by logic up to level `max`; returns the hardest level used or 0
    static func rate(_ t: SudokuTopo, _ giv: [Int], _ max: Int) -> Int {
        var s = giv.map(dig), c = cands(t, s), lv = 1, left = s.filter { $0 == 0 }.count
        while left > 0 {
            if let h = single(t, s, c) { s[h.i] = h.d; c[h.i] = 0; for j in t.peers[h.i] { c[j] &= ~(1 << (h.d - 1)) }; left -= 1; continue }
            if max < 2 { return 0 }
            guard let e = elims(t, c, max, false).first else { return 0 }
            lv = Swift.max(lv, e.lv)
            for (i, m) in e.x { c[i] &= ~m; if c[i] == 0 { return 0 } }
        }
        return lv
    }
    /// hint: a chain of steps ending with a digit; the shortest one is preferred
    static func chain(_ t: SudokuTopo, _ s0: [Int]) -> [SudokuStep]? {
        let s = s0.map(dig), c = cands(t, s)
        if let h = single(t, s, c) { return [h] }
        func ap(_ c: [Int], _ e: SudokuStep) -> [Int] { var d = c; for (i, m) in e.x { d[i] &= ~m }; return d }
        let es = elims(t, c, 3, true)
        for e in es { if let h = single(t, s, ap(c, e)) { return [e, h] } }
        for e in es.prefix(60) { let d = ap(c, e); for f in elims(t, d, 3, true) { if let h = single(t, s, ap(d, f)) { return [e, f, h] } } }
        var o = [SudokuStep](), d = c
        while true {
            guard let e = elims(t, d, 3, false).first else { return nil }
            o.append(e); d = ap(d, e)
            if let h = single(t, s, d) { return o + [h] }
        }
    }
    /// a board from the bank plus shuffles that keep the rules. A digit is a given, a letter a..i an answer.
    static func make(_ n: Int, _ dif: Int, _ str: String, _ seed: Int64) -> SudokuPuzzle {
        let t = topo(n), r = Rng(seed % TWO32), ch = Array(str.utf8)
        let dd = r.shuffle(Array(1...9)), fl = r.int(8)
        func ln() -> [Int] { n == 9 ? r.shuffle([0, 1, 2]).flatMap { b in r.shuffle([0, 1, 2]).map { b * 3 + $0 } } : Array(0...20) }
        let a = ln(), b = ln(); var giv = [Int](repeating: 0, count: t.count), sol = giv
        for (i, p) in t.pos.enumerated() {
            var y = a[p.0], x = b[p.1]
            if fl & 1 != 0 { x = n - 1 - x }
            if fl & 2 != 0 { y = n - 1 - y }
            if fl & 4 != 0 { swap(&x, &y) }
            let z = Int(ch[t.index[y * 32 + x]!]), g = z < 65
            let d = dd[(g ? z - 48 : z - 96) - 1]
            sol[i] = d; if g { giv[i] = d }
        }
        return SudokuPuzzle(n, dif, seed, t, giv: giv, sol: sol)
    }
}
