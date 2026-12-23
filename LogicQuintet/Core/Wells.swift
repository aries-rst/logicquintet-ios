import Foundation

/// "Wells": rules, logical solver, generator. s: 0 empty, 1 well, 2 stones.
final class WellsPuzzle: GridPuzzle {
    let st: [Int]; let cnt: [Int]; let tries: Int
    init(_ n: Int, _ dif: Int, _ seed: Int64, st: [Int], cnt: [Int], sol: [Int], total: Int, tries: Int) { self.st = st; self.cnt = cnt; self.tries = tries; super.init(n, dif, seed, sol: sol, fixed: st, total: total) }
    override func step(_ s: [Int], max: Int, first: Bool, best: Bool) -> Hint? { Wells.step(self, s, max, first, best) }
    override func around(_ i: Int) -> [Int] { Wells.geo(n).a[i] }
}

enum Wells {
    /// o: side neighbours, a: all 8 neighbours, lines: rows then columns
    struct Geo { let o: [[Int]]; let a: [[Int]]; let lines: [[Int]] }
    private static let geos: [Geo] = (0...15).map(make)
    static func geo(_ n: Int) -> Geo { geos[n] }
    private static func make(_ n: Int) -> Geo {
        var o = [[Int]](repeating: [], count: n * n), a = o
        for i in 0..<n * n {
            let r = i / n, c = i % n
            for dr in -1...1 { for dc in -1...1 where dr != 0 || dc != 0 {
                let rr = r + dr, cc = c + dc
                if rr < 0 || cc < 0 || rr >= n || cc >= n { continue }
                a[i].append(rr * n + cc); if dr == 0 || dc == 0 { o[i].append(rr * n + cc) }
            } }
        }
        return Geo(o: o, a: a, lines: (0..<2 * n).map { l in (0..<n).map { k in l < n ? l * n + k : k * n + l - n } })
    }
    static func camps(_ p: WellsPuzzle, _ i: Int) -> Int { var k = 0; for j in geo(p.n).o[i] { k += p.st[j] }; return k }

    static func conflict(_ p: WellsPuzzle, _ s: [Int]) -> Conflict? {
        let g = geo(p.n), st = p.st
        for i in s.indices {
            if st[i] != 0 {
                var w = 0, f = 0
                for j in g.o[i] where st[j] == 0 { if s[j] == 1 { w += 1 } else if s[j] == 0 { f += 1 } }
                if w > 1 { return Conflict(t: "st2", i: i) }
                if w == 0 && f == 0 { return Conflict(t: "st0", i: i) }
            } else if s[i] == 1 {
                for j in g.a[i] where s[j] == 1 { return Conflict(t: "touch", i: i) }
                if camps(p, i) != 1 { return Conflict(t: "own", i: i) }
            }
        }
        for l in 0..<2 * p.n {
            var w = 0, f = 0
            for j in g.lines[l] where st[j] == 0 { if s[j] == 1 { w += 1 } else if s[j] == 0 { f += 1 } }
            if w > p.cnt[l] { return Conflict(t: "over", l: l) }
            if w + f < p.cnt[l] { return Conflict(t: "under", l: l) }
        }
        return nil
    }
    private static func free(_ p: WellsPuzzle, _ s: [Int], _ a: [Int]) -> [Int] { a.filter { p.st[$0] == 0 && s[$0] == 0 } }
    private static func ones(_ s: [Int], _ a: [Int]) -> Int { var k = 0; for i in a where s[i] == 1 { k += 1 }; return k }

    private static func base(_ p: WellsPuzzle, _ s: [Int]) -> Hint? {
        let g = geo(p.n); var a = [Int](), b = [Int]()
        for i in s.indices where p.st[i] == 0 && s[i] == 0 { let k = camps(p, i); if k == 0 { a.append(i) } else if k > 1 { b.append(i) } }
        if !a.isEmpty { return Hint(r: "far", cells: a, v: 2) }
        if !b.isEmpty { return Hint(r: "two", cells: b, v: 2, f: uniq(b.flatMap { i in g.o[i].filter { p.st[$0] != 0 } })) }
        return nil
    }
    private static func wells(_ p: WellsPuzzle, _ s: [Int]) -> Hint? {
        let g = geo(p.n)
        for i in s.indices where p.st[i] != 0 && ones(s, g.o[i]) == 0 { let f = free(p, s, g.o[i]); if f.count == 1 { return Hint(r: "only", cells: f, v: 1, f: [i]) } }
        for l in 0..<2 * p.n {
            let f = free(p, s, g.lines[l]); if f.isEmpty { continue }
            if ones(s, g.lines[l]) + f.count == p.cnt[l] { return Hint(r: "fill", cells: f, v: 1, l: l) }
        }
        return nil
    }
    private static func stones(_ p: WellsPuzzle, _ s: [Int]) -> Hint? {
        let g = geo(p.n)
        for i in s.indices where s[i] == 1 { let f = free(p, s, g.a[i]); if !f.isEmpty { return Hint(r: "near", cells: f, v: 2, f: [i]) } }
        for i in s.indices where p.st[i] != 0 {
            guard let w = g.o[i].first(where: { s[$0] == 1 }) else { continue }
            let f = free(p, s, g.o[i]); if !f.isEmpty { return Hint(r: "served", cells: f, v: 2, f: [i, w]) }
        }
        for l in 0..<2 * p.n {
            let f = free(p, s, g.lines[l]); if f.isEmpty { continue }
            if ones(s, g.lines[l]) == p.cnt[l] { return Hint(r: "done", cells: f, v: 2, l: l) }
        }
        return nil
    }
    private static func level1(_ p: WellsPuzzle, _ s: [Int], _ first: Bool) -> Hint? {
        first ? wells(p, s) ?? stones(p, s) ?? base(p, s) : base(p, s) ?? stones(p, s) ?? wells(p, s)
    }
    private static func level2(_ p: WellsPuzzle, _ s: [Int]) -> Hint? {
        let g = geo(p.n), st = p.st
        for i in s.indices where st[i] != 0 && ones(s, g.o[i]) == 0 {
            let f = free(p, s, g.o[i]); if f.count < 2 { continue }
            let c = g.a[f[0]].filter { x in st[x] == 0 && s[x] == 0 && !f.contains(x) && f.allSatisfy { g.a[$0].contains(x) } }
            if !c.isEmpty { return Hint(r: "corner", cells: c, v: 2, f: [i], lv: 2) }
        }
        for l in 0..<2 * p.n {
            let f = free(p, s, g.lines[l]), need = p.cnt[l] - ones(s, g.lines[l])
            if need <= 0 || f.isEmpty { continue }
            let step = g.lines[l][1] - g.lines[l][0]; var all = -1, any = 0
            func go(_ k: Int, _ left: Int, _ m: Int, _ q: Int) {
                if left == 0 { all &= m; any |= m; return }
                if f.count - k < left { return }
                let x = f[k]
                if q < 0 || !(x - q == step || (x - q == 2 * step && st[q + step] != 0)) { go(k + 1, left - 1, m | (1 << k), x) }
                go(k + 1, left, m, q)
            }
            go(0, need, 0, -1)
            if any == 0 { continue }
            let w = f.indices.filter { all >> $0 & 1 == 1 }.map { f[$0] }, z = f.indices.filter { any >> $0 & 1 == 0 }.map { f[$0] }
            if !w.isEmpty { return Hint(r: "always", cells: w, v: 1, lv: 2, l: l) }
            if !z.isEmpty { return Hint(r: "never", cells: z, v: 2, lv: 2, l: l) }
        }
        return nil
    }
    private static func level3(_ p: WellsPuzzle, _ s: [Int], _ best: Bool) -> Hint? {
        var res: Hint?
        for i in s.indices where p.st[i] == 0 && s[i] == 0 { for v in 1...2 {
            var t = s; t[i] = v; var k = 0; var c: Conflict?
            while true {
                c = conflict(p, t); if c != nil { break }
                guard let h = level1(p, t, true) else { break }
                for x in h.cells { t[x] = h.v }
                k += 1
                if let q = res, k >= q.k { break }
            }
            if let c = c, res == nil || k < res!.k {
                res = Hint(r: v == 1 ? "tryW" : "tryS", cells: [i], v: 3 - v, f: c.i >= 0 && p.st[c.i] != 0 ? [c.i] : [], lv: 3, l: c.l, k: k, why: c.t)
                if !best || k == 0 { return res }
            }
        } }
        return res
    }
    static func step(_ p: WellsPuzzle, _ s: [Int], _ max: Int, _ first: Bool = false, _ best: Bool = false) -> Hint? {
        level1(p, s, first) ?? (max > 1 ? level2(p, s) : nil) ?? (max > 2 ? level3(p, s, best) : nil)
    }
    private static func solvable(_ p: WellsPuzzle, _ max: Int) -> Bool {
        var s = [Int](repeating: 0, count: p.n * p.n)
        while let h = step(p, s, max) { for i in h.cells { s[i] = h.v } }
        if conflict(p, s) != nil { return false }
        return s.indices.allSatisfy { p.st[$0] != 0 || s[$0] != 0 }
    }
    private static func build(_ n: Int, _ dif: Int, _ seed: Int64, _ tries: Int, _ r: Rng) -> WellsPuzzle? {
        let nn = n * n, g = geo(n); var st = [Int](repeating: 0, count: nn), w = st
        let target = Int((Double(nn) * (0.17 + r.next() * 0.05) + 0.5).rounded(.down)); var k = 0, t = 0
        while t < nn * 8 && k < target {
            t += 1
            let i = r.int(nn)
            if st[i] != 0 || w[i] != 0 || g.a[i].contains(where: { w[$0] != 0 }) || g.o[i].contains(where: { st[$0] != 0 }) { continue }
            let c = g.o[i].filter { j in st[j] == 0 && w[j] == 0 && !g.o[j].contains { w[$0] != 0 } }
            if c.isEmpty { continue }
            w[i] = 1; st[c[r.int(c.count)]] = 1; k += 1
        }
        if k < n - 1 { return nil }
        return WellsPuzzle(n, dif, seed, st: st, cnt: (0..<2 * n).map { l in g.lines[l].reduce(0) { $0 + w[$1] } }, sol: w, total: k, tries: tries)
    }
    /// dif 1..3 = the hardest idea the board needs. Being solvable by logic proves the solution is unique.
    static func generate(_ n: Int, _ dif: Int, _ seed: Int64) -> WellsPuzzle {
        let r = Rng(seed); var tries = 0
        while true {
            tries += 1
            guard let p = build(n, dif, seed, tries, r) else { continue }
            if dif > 1 && solvable(p, dif - 1) { continue }
            if solvable(p, dif) { return p }
        }
    }
}
