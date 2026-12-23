import Foundation

/// "Padishah": one shah in every row, column and region; shahs never touch. s: 0 empty, 1 shah, 2 dot.
final class PadishahPuzzle: GridPuzzle {
    let reg: [Int]; let col: [Int]; let tries: Int
    /// 0..n-1 rows, n..2n-1 columns, 2n..3n-1 regions
    let units: [[Int]]; let peers: [[Int]]
    init(_ n: Int, _ dif: Int, _ seed: Int64, reg: [Int], sol: [Int], col: [Int], tries: Int) {
        self.reg = reg; self.col = col; self.tries = tries
        var us = [[Int]](repeating: [], count: 3 * n)
        for i in 0..<n * n { us[i / n].append(i); us[n + i % n].append(i); us[2 * n + reg[i]].append(i) }
        units = us
        var ps = [[Int]]()
        for i in 0..<n * n { var x: [Int] = Padishah.near(n)[i]; x += us[i / n]; x += us[n + i % n]; x += us[2 * n + reg[i]]; ps.append(uniq(x).filter { $0 != i }) }
        peers = ps
        super.init(n, dif, seed, sol: sol, fixed: [Int](repeating: 0, count: n * n), total: n)
    }
    func own(_ i: Int) -> [Int] { [i / n, n + i % n, 2 * n + reg[i]] }
    override func step(_ s: [Int], max: Int, first: Bool, best: Bool) -> Hint? { Padishah.step(self, s, max, first, best) }
    override func around(_ i: Int) -> [Int] { peers[i] }
    /// 0 row, 1 column, 2 region
    func kind(_ u: Int) -> Int { u / n }
}

enum Padishah {
    static func near(_ n: Int) -> [[Int]] { Wells.geo(n).a }
    private static func side(_ n: Int) -> [[Int]] { Wells.geo(n).o }

    static func conflict(_ p: PadishahPuzzle, _ s: [Int]) -> Conflict? {
        for i in s.indices where s[i] == 1 { for j in near(p.n)[i] where s[j] == 1 { return Conflict(t: "touch", f: [i, j]) } }
        for u in p.units.indices {
            var w = 0, f = 0
            for j in p.units[u] { if s[j] == 1 { w += 1 } else if s[j] == 0 { f += 1 } }
            if w > 1 { return Conflict(t: "twice", u: u, f: p.units[u]) }
            if w == 0 && f == 0 { return Conflict(t: "none", u: u, f: p.units[u]) }
        }
        return nil
    }
    private static func open(_ p: PadishahPuzzle, _ s: [Int]) -> [[Int]?] { p.units.map { a in a.contains { s[$0] == 1 } ? nil : a.filter { s[$0] == 0 } } }

    private static func one(_ p: PadishahPuzzle, _ s: [Int]) -> Hint? {
        let f = open(p, s)
        for u in f.indices { if let x = f[u], x.count == 1 { return Hint(r: "only", cells: x, v: 1, f: p.units[u], u: u) } }
        return nil
    }
    private static func mark(_ p: PadishahPuzzle, _ s: [Int]) -> Hint? {
        for i in s.indices where s[i] == 1 {
            let c = near(p.n)[i].filter { s[$0] == 0 }
            if !c.isEmpty { return Hint(r: "near", cells: c, v: 2, f: [i]) }
            for u in p.own(i) { let d = p.units[u].filter { s[$0] == 0 }; if !d.isEmpty { return Hint(r: "full", cells: d, v: 2, f: p.units[u], u: u) } }
        }
        return nil
    }
    private static func basic(_ p: PadishahPuzzle, _ s: [Int], _ first: Bool) -> Hint? { first ? one(p, s) ?? mark(p, s) : mark(p, s) ?? one(p, s) }

    private static func mid(_ p: PadishahPuzzle, _ s: [Int]) -> Hint? {
        let f = open(p, s)
        for a in f.indices {
            guard let x = f[a], x.count > 1 else { continue }
            for b in p.own(x[0]) where b != a {
                if let y = f[b], x.allSatisfy({ p.units[b].contains($0) }) {
                    let c = y.filter { !x.contains($0) }; if !c.isEmpty { return Hint(r: "inside", cells: c, v: 2, f: x, a: a, b: b) }
                }
            }
        }
        var best: Hint?
        for a in f.indices {
            guard let x = f[a], (2...6).contains(x.count), best == nil || x.count < best!.f.count else { continue }
            let c = p.peers[x[0]].filter { i in s[i] == 0 && x.allSatisfy { $0 != i && p.peers[$0].contains(i) } }
            if !c.isEmpty { best = Hint(r: "common", cells: c, v: 2, f: x, u: a) }
        }
        return best
    }
    private static let PAIRS = [(2, 0), (2, 1), (0, 2), (1, 2)]
    /// k regions fit into k rows (columns) and the other way round
    private static func sets(_ p: PadishahPuzzle, _ s: [Int]) -> Hint? {
        let f = open(p, s), n = p.n
        for k in 2...4 { for (ka, kb) in PAIRS {
            var src = [(Int, Int)]()
            for q in 0..<n { let u = ka * n + q; guard let x = f[u] else { continue }; var m = 0; for i in x { m |= 1 << (p.own(i)[kb] - kb * n) }; src.append((u, m)) }
            if src.count <= k { continue }
            var res: Hint?
            func go(_ x: Int, _ left: Int, _ m: Int, _ us: [Int]) {
                if res != nil || m.nonzeroBitCount > k { return }
                if left == 0 {
                    var cells = [Int]()
                    for q in 0..<n where m >> q & 1 == 1 { if let y = f[kb * n + q] { for i in y where !us.contains(p.own(i)[ka]) { cells.append(i) } } }
                    if !cells.isEmpty { res = Hint(r: "sets", cells: cells, v: 2, f: us.flatMap { f[$0] ?? [] }, lv: 2, a: ka, b: kb, k: k) }
                    return
                }
                if x > src.count - left { return }
                for y in x...src.count - left { go(y + 1, left - 1, m | src[y].1, us + [src[y].0]) }
            }
            go(0, k, 0, [])
            if res != nil { return res }
        } }
        return nil
    }
    private static func attempt(_ p: PadishahPuzzle, _ s: [Int], _ best: Bool) -> Hint? {
        var res: Hint?
        for i in s.indices where s[i] == 0 {
            var t = s; t[i] = 1; var k = 0; var c: Conflict?
            while true {
                c = conflict(p, t); if c != nil { break }
                guard let h = basic(p, t, false) else { break }
                for x in h.cells { t[x] = h.v }
                if h.v == 1 { k += 1 }
                if let q = res, k >= q.k { break }
            }
            if let c = c, res == nil || k < res!.k {
                res = Hint(r: "try", cells: [i], v: 2, f: c.f, lv: 3, u: c.u, k: k, why: c.t)
                if !best || k == 0 { return res }
            }
        }
        return res
    }
    static func step(_ p: PadishahPuzzle, _ s: [Int], _ max: Int, _ first: Bool = false, _ best: Bool = false) -> Hint? {
        basic(p, s, first) ?? mid(p, s) ?? (max > 1 ? sets(p, s) : nil) ?? (max > 2 ? attempt(p, s, best) : nil)
    }
    /// hardest level used, or 0 when logic of level `max` is not enough
    private static func rate(_ p: PadishahPuzzle, _ max: Int) -> Int {
        var s = [Int](repeating: 0, count: p.n * p.n), lv = 1
        while let h = step(p, s, max) { lv = Swift.max(lv, h.lv); for i in h.cells { s[i] = h.v } }
        return s.contains(0) ? 0 : lv
    }
    private static func connected(_ reg: [Int], _ n: Int, _ q: Int, _ skip: Int) -> Bool {
        let all = reg.indices.filter { reg[$0] == q && $0 != skip }; guard let start = all.first else { return false }
        var seen = [Bool](repeating: false, count: reg.count); seen[start] = true; var st = [start], k = 1
        while let v = st.popLast() { for j in side(n)[v] where j != skip && reg[j] == q && !seen[j] { seen[j] = true; st.append(j); k += 1 } }
        return k == all.count
    }
    private static func layout(_ n: Int, _ r: Rng) -> ([Int], [Int]) {
        var q: [Int]
        repeat { q = r.shuffle(Array(0..<n)) } while !(1..<n).allSatisfy { abs(q[$0] - q[$0 - 1]) > 1 }
        let nn = n * n; var reg = [Int](repeating: -1, count: nn), sol = [Int](repeating: 0, count: nn)
        var w = [Double](); for _ in 0..<n { let x = r.next(); let y = r.next(); w.append(0.15 + x * y * 2) }
        for i in 0..<n { reg[i * n + q[i]] = i; sol[i * n + q[i]] = 1 }
        var ci = [Int](repeating: 0, count: nn * 4), cr = ci, cw = [Double](repeating: 0, count: nn * 4)
        for _ in 0..<nn - n {
            var m = 0, sum = 0.0
            for i in 0..<nn where reg[i] < 0 { for j in side(n)[i] where reg[j] >= 0 { sum += w[reg[j]]; ci[m] = i; cr[m] = reg[j]; cw[m] = sum; m += 1 } }
            let x = r.next() * sum; var e = 0
            while e < m - 1 && cw[e] < x { e += 1 }
            reg[ci[e]] = cr[e]
        }
        return (reg, sol)
    }
    private static func sizesOk(_ reg: [Int], _ n: Int, _ dif: Int) -> Bool {
        var c = [Int](repeating: 0, count: n); for x in reg { c[x] += 1 }
        return c.filter { $0 == 1 }.count <= (dif == 1 ? 1 : 0) && Double(c.max()!) <= Double(n) * 2.4
    }
    /// another solution of the same map, or nil
    private static func other(_ reg: [Int], _ n: Int, _ sol: [Int]) -> [Int]? {
        var q = [Int](repeating: 0, count: n)
        func go(_ r: Int, _ pc: Int, _ cm: Int, _ rm: Int, _ same: Bool) -> Bool {
            if r == n { return !same }
            for c in 0..<n {
                let x = reg[r * n + c]
                if cm >> c & 1 == 1 || rm >> x & 1 == 1 || (r > 0 && abs(c - pc) < 2) { continue }
                q[r] = c
                if go(r + 1, c, cm | (1 << c), rm | (1 << x), same && sol[r * n + c] == 1) { return true }
            }
            return false
        }
        return go(0, -9, 0, 0, true) ? q : nil
    }
    /// code = generator state + 2^32 * turn (0..7)
    static func generate(_ n: Int, _ dif: Int, _ code: Int64) -> PadishahPuzzle {
        let r = Rng(code % TWO32), turn = Int(code / TWO32); var tries = 0
        while true {
            tries += 1
            let at = r.state(); var (reg, sol) = layout(n, r); var ok = false
            for _ in 0..<60 {
                guard let q = other(reg, n, sol) else { ok = true; break }
                var mv = [(Int, Int)]()
                for y in 0..<n {
                    let i = y * n + q[y]
                    if sol[i] != 0 || !connected(reg, n, reg[i], i) { continue }
                    for j in side(n)[i] where reg[j] != reg[i] { mv.append((i, reg[j])) }
                }
                if mv.isEmpty { break }
                let (i, to) = mv[r.int(mv.count)]; reg[i] = to
            }
            if !ok || !sizesOk(reg, n, dif) { continue }
            if rate(PadishahPuzzle(n, dif, 0, reg: reg, sol: sol, col: [], tries: 0), dif) != dif { continue }
            let pal = r.shuffle(Array(0..<9)), turned = (0..<n * n).map { flipIndex($0, n, turn) }
            return PadishahPuzzle(n, dif, at + Int64(turn) * TWO32, reg: turned.map { reg[$0] }, sol: turned.map { sol[$0] }, col: Array(pal[0..<n]), tries: tries)
        }
    }
}
