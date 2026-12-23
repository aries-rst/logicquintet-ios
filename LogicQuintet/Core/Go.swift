import Foundation

private let Z: ([UInt32], [UInt32]) = {
    var za = [UInt32](), zb = [UInt32](), a: UInt32 = 123456789
    for i in 0..<675 { a = (a ^ (a >> 15)) &* 2246822519 &+ UInt32(i); a ^= a >> 13; za.append(a); zb.append(a &* 3266489917) }
    return (za, zb)
}()
typealias IntBuf = UnsafeMutablePointer<Int>

/// Colours: 0 empty, 1 black, 2 white, 3 edge. Point v = (r+1)*(n+2)+(c+1), 0 = pass.
/// Raw memory instead of arrays: the engine plays hundreds of thousands of moves per second.
final class GoBoard {
    let n: Int, w: Int, size: Int
    private let mem: IntBuf
    let c: IntBuf, head: IntBuf, next: IntBuf, sz: IntBuf, empty: IntBuf, cap: IntBuf
    /// pseudo-liberties of a chain: count, sum and sum of squares
    private let lc: IntBuf, ls: IntBuf, lq: IntBuf, pos: IntBuf
    private(set) var ne = 0
    var ko = 0, koc = 0, last = 0, last2 = 0, passes = 0, moves = 0
    /// side neighbours, then the diagonal ones
    let d4: (Int, Int, Int, Int), dx: (Int, Int, Int, Int)

    init(_ n: Int) {
        self.n = n; w = n + 2; size = w * w
        mem = IntBuf.allocate(capacity: size * 9 + 3); mem.initialize(repeating: 0, count: size * 9 + 3)
        c = mem; head = mem + size; next = mem + size * 2; sz = mem + size * 3; empty = mem + size * 4; pos = mem + size * 5; lc = mem + size * 6; ls = mem + size * 7; lq = mem + size * 8; cap = mem + size * 9
        d4 = (1, -1, w, -w); dx = (w + 1, w - 1, -w + 1, -w - 1)
        for i in 0..<size { c[i] = 3 }
        for r in 1...n { for q in 1...n { let v = r * w + q; c[v] = 0; pos[v] = ne; empty[ne] = v; ne += 1 } }
    }
    deinit { mem.deallocate() }
    func point(_ r: Int, _ col: Int) -> Int { (r + 1) * w + col + 1 }
    @inline(__always) func d(_ i: Int) -> Int { i == 0 ? 1 : i == 1 ? -1 : i == 2 ? w : -w }
    @inline(__always) func diag(_ i: Int) -> Int { i == 0 ? w + 1 : i == 1 ? w - 1 : i == 2 ? -w + 1 : -w - 1 }

    func copy(_ o: GoBoard) { mem.update(from: o.mem, count: size * 9 + 3); ne = o.ne; ko = o.ko; koc = o.koc; last = o.last; last2 = o.last2; passes = o.passes; moves = o.moves }
    func clone() -> GoBoard { let b = GoBoard(n); b.copy(self); return b }
    @inline(__always) func atari(_ h: Int) -> Bool { lc[h] * lq[h] == ls[h] * ls[h] }
    @inline(__always) func lib1(_ h: Int) -> Int { ls[h] / lc[h] }

    func legal(_ v: Int, _ col: Int) -> Bool {
        if c[v] != 0 || (v == ko && koc == col) { return false }
        for i in 0..<4 {
            let u = v + d(i), k = c[u]
            if k == 0 { return true }
            if k == 3 { continue }
            let a = atari(head[u])
            if k == col ? !a : a { return true }
        }
        return false
    }
    func eye(_ v: Int, _ col: Int) -> Bool {
        for i in 0..<4 { let k = c[v + d(i)]; if k != col && k != 3 { return false } }
        var e = 0, b = 0
        for i in 0..<4 { let k = c[v + diag(i)]; if k == 3 { b = 1 } else if k == 3 - col { e += 1 } }
        return e + b < 2
    }
    /// v = 0 is a pass; returns the number of captured stones
    @discardableResult func play(_ v: Int, _ col: Int) -> Int {
        last2 = last; last = v; moves += 1
        if v == 0 { passes += 1; ko = 0; return 0 }
        passes = 0; let op = 3 - col; var solo = true
        for i in 0..<4 { let k = c[v + d(i)]; if k == 0 || k == col { solo = false } }
        c[v] = col; let p = pos[v]; ne -= 1; let t = empty[ne]; empty[p] = t; pos[t] = p
        head[v] = v; next[v] = v; sz[v] = 1; var a = 0, b = 0, e = 0
        for i in 0..<4 { let u = v + d(i); if c[u] == 0 { a += 1; b += u; e += u * u } }
        lc[v] = a; ls[v] = b; lq[v] = e
        for i in 0..<4 { let u = v + d(i); if c[u] == 1 || c[u] == 2 { let h = head[u]; lc[h] -= 1; ls[h] -= v; lq[h] -= v * v } }
        for i in 0..<4 { let u = v + d(i); if c[u] == col && head[u] != head[v] { join(head[u], head[v]) } }
        var got = 0, cp = 0
        for i in 0..<4 { let u = v + d(i); if c[u] == op && lc[head[u]] == 0 { got += sz[head[u]]; cp = u; remove(head[u]) } }
        cap[col] += got
        if got == 1 && solo { ko = cp; koc = op } else { ko = 0 }
        return got
    }
    private func join(_ x: Int, _ y: Int) {
        var a = x, b = y
        if sz[a] < sz[b] { swap(&a, &b) }
        var u = b
        repeat { head[u] = a; u = next[u] } while u != b
        let t = next[a]; next[a] = next[b]; next[b] = t
        sz[a] += sz[b]; lc[a] += lc[b]; ls[a] += ls[b]; lq[a] += lq[b]
    }
    private func remove(_ h: Int) {
        let l = chain(h)
        for x in l { c[x] = 0; pos[x] = ne; empty[ne] = x; ne += 1 }
        for x in l { for i in 0..<4 { let y = x + d(i); if c[y] == 1 || c[y] == 2 { let g = head[y]; lc[g] += 1; ls[g] += x; lq[g] += x * x } } }
    }
    func chain(_ v: Int) -> [Int] {
        let h = head[v]; var o = [Int](), u = h; o.reserveCapacity(sz[h])
        repeat { o.append(u); u = next[u] } while u != h
        return o
    }
    func libs(_ v: Int) -> [Int] {
        var s = [Int]()
        for u in chain(v) { for i in 0..<4 { let x = u + d(i); if c[x] == 0 && !s.contains(x) { s.append(x) } } }
        return s
    }
    /// two 32-bit halves in one number, used to forbid repeating a position
    func hash() -> UInt64 {
        var a: UInt32 = 0, b: UInt32 = 0
        for v in 0..<size { let k = c[v]; if k == 1 || k == 2 { a ^= Z.0[k * 225 + v]; b ^= Z.1[k * 225 + v] } }
        return UInt64(a) << 32 | UInt64(b)
    }
    /// area score: + black, - white; own[v] tells whose point it is, 0 = neutral
    func area() -> (Int, [Int]) {
        var s = 0, seen = [Bool](repeating: false, count: size), own = [Int](repeating: 0, count: size)
        for i in 0..<size where c[i] != 3 {
            if c[i] != 0 { s += c[i] == 1 ? 1 : -1; own[i] = c[i]; continue }
            if seen[i] { continue }
            var st = [i], k = 0, m = 0; seen[i] = true
            while k < st.count { let v = st[k]; k += 1; for j in 0..<4 { let u = v + d(j), q = c[u]; if q == 0 { if !seen[u] { seen[u] = true; st.append(u) } } else if q < 3 { m |= q } } }
            let win = m == 3 ? 0 : m
            for q in st { own[q] = win }
            s += win == 1 ? st.count : win == 2 ? -st.count : 0
        }
        return (s, own)
    }
}

struct GoThought { var move: Int; var rate: Double; var visits: Int; var own: [Double]; var resign = false }
struct GoScore { let own: [Int]; let black: Int; let white: Double; let diff: Double }

/// Tree search with random games. One instance per task; all state is local to it.
final class GoAi: @unchecked Sendable {
    private var seed: UInt32
    var cancelled = false
    init(_ s: Int64 = Int64(truncatingIfNeeded: DispatchTime.now().uptimeNanoseconds)) { let x = UInt32(truncatingIfNeeded: s); seed = x == 0 ? 1 : x }

    @inline(__always) private func rnd(_ n: Int) -> Int { seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5; return Int(seed) % n }
    private func rnd1() -> Double { Double(rnd(1 << 24)) / 16777216.0 }

    @inline(__always) private func patAt(_ b: GoBoard, _ v: Int) -> Bool {
        let c = b.c + v, w = b.w
        let lo = c[-w - 1] | (c[-w] << 2) | (c[-w + 1] << 4) | (c[-1] << 6)
        let hi = (c[1] << 8) | (c[w - 1] << 10) | (c[w] << 12) | (c[w + 1] << 14)
        return pat[lo | hi]
    }
    private let pat = GoAi.PAT

    /// size of own chain that would be left with one liberty, 0 = safe
    private func selfAtari(_ b: GoBoard, _ v: Int, _ col: Int) -> Int {
        var f = 0, l1 = 0; let c = b.c
        for i in 0..<4 { let u = v + b.d(i), k = c[u]; if k == 0 { if l1 != u { f += 1; l1 = u } } else if k == 3 - col { if b.atari(b.head[u]) { return 0 } } }
        if f >= 2 { return 0 }
        var s = 1, lib = l1
        for i in 0..<4 {
            let u = v + b.d(i)
            if c[u] == col {
                let h = b.head[u]; s += b.sz[h]; var x = h
                repeat { for j in 0..<4 { let y = x + b.d(j); if c[y] == 0 && y != v && y != lib { if lib != 0 { return 0 }; lib = y } }; x = b.next[x] } while x != h
            }
        }
        return s
    }
    private let cand = IntBuf.allocate(capacity: 80)
    deinit { cand.deallocate() }
    private func policy(_ b: GoBoard, _ col: Int) -> Int {
        let last = b.last, op = 3 - col, c = b.c
        if last != 0 {
            var k = 0
            if c[last] == op {
                let h = b.head[last]
                if b.atari(h) { let v = b.lib1(h); if b.legal(v, col) { return v } }
                for i in 0..<4 {
                    let u = last + b.d(i)
                    if c[u] == col && b.atari(b.head[u]) {
                        let g = b.head[u]; var x = g
                        repeat {
                            for j in 0..<4 { let y = x + b.d(j); if c[y] == op && b.atari(b.head[y]) { let v = b.lib1(b.head[y]); if b.legal(v, col) && k < 60 { cand[k] = v; k += 1 } } }
                            x = b.next[x]
                        } while x != g
                        let v = b.lib1(g); if b.legal(v, col) && selfAtari(b, v, col) == 0 && k < 60 { cand[k] = v; k += 1 }
                    }
                }
                if k > 0 { return cand[rnd(k)] }
            }
            for q in 0..<8 { let v = last + (q < 4 ? b.d(q) : b.diag(q - 4)); if c[v] == 0 && patAt(b, v) && b.legal(v, col) && !b.eye(v, col) && selfAtari(b, v, col) == 0 { cand[k] = v; k += 1 } }
            if k > 0 { return cand[rnd(k)] }
        }
        if b.ne > 0 {
            var i = rnd(b.ne)
            for t in 0..<b.ne { let v = b.empty[i]; i += 1; if i == b.ne { i = 0 }; if !b.eye(v, col) && b.legal(v, col) && (t > 8 || selfAtari(b, v, col) < 2) { return v } }
        }
        return 0
    }
    private func playout(_ b: GoBoard, _ start: Int, _ am: IntBuf, _ own: IntBuf) -> Int {
        let mx = b.n * b.n * 3; var k = 0, col = start
        while b.passes < 2 && k < mx { k += 1; let v = policy(b, col); b.play(v, col); if v != 0 && am[v] == 0 { am[v] = col }; col = 3 - col }
        var s = 0; let c = b.c
        for i in 0..<b.size {
            var q = c[i]; if q == 3 { continue }
            if q == 0 { var m = 0; for j in 0..<4 { let e = c[i + b.d(j)]; if e < 3 { m |= e } }; q = m == 3 ? 0 : m }
            s += q == 1 ? 1 : q == 2 ? -1 : 0
            own[i] = q
        }
        return s
    }
    private final class Node {
        let v: Int; var n = 0, w = 0, rn = 0, rw = 0; var ch: [Node]?; let pn: Double, pw: Double
        init(_ v: Int, _ p: Double) { self.v = v; pn = 8 + abs(p); pw = pn * (0.5 + (p > 0 ? 0.5 : -0.5) * abs(p) / (abs(p) + 6)) }
    }
    private func prior(_ b: GoBoard, _ col: Int) -> [Node] {
        let n = b.n, w = b.w; var m = [Node](); let wide = Double(b.ne) > Double(n * n) * 0.75
        for i in 0..<b.ne {
            let v = b.empty[i]; if b.eye(v, col) || !b.legal(v, col) { continue }
            var p = 0, cap = 0, sv = 0
            for j in 0..<4 { let u = v + b.d(j), k = b.c[u]; if k == 3 - col && b.atari(b.head[u]) { cap += b.sz[b.head[u]] } else if k == col && b.atari(b.head[u]) { sv += b.sz[b.head[u]] } }
            let sa = selfAtari(b, v, col)
            if cap > 0 { p += 6 + min(cap, 10) * 2 }
            if sv > 0 && sa == 0 { p += 5 + min(sv, 10) * 2 }
            if sa > 0 { p -= 6 + min(sa, 6) * 2 }
            if patAt(b, v) { p += 3 }
            let r = v / w, c = v % w, e = min(min(r, c), min(n + 1 - r, n + 1 - c))
            if wide { if e == 1 { p -= 8 } else if e == 2 { p -= 2 } else if e == 3 || e == 4 { p += 3 } }
            if b.last != 0 { let dr = abs(b.last / w - r) + abs(b.last % w - c); if dr <= 3 { p += 4 - dr } }
            m.append(Node(v, Double(p)))
        }
        return m
    }
    func think(_ root: GoBoard, _ col: Int, _ sims: Int, _ komi: Double, ms: Int = .max, hist: Set<UInt64>? = nil, noise: Double = 0) -> GoThought {
        let size = root.size, b = root.clone(), am = IntBuf.allocate(capacity: size), po = IntBuf.allocate(capacity: size); var own = [Double](repeating: 0, count: size)
        am.initialize(repeating: 0, count: size); po.initialize(repeating: 0, count: size); defer { am.deallocate(); po.deallocate() }
        let r = Node(0, 0); var kids = prior(root, col)
        if let hist = hist { kids = kids.filter { x in let t = root.clone(); t.play(x.v, col); return !hist.contains(t.hash()) } }
        r.ch = kids
        let t0 = DispatchTime.now().uptimeNanoseconds; var done = 0; var path = [Node]()
        if !kids.isEmpty { while done < sims {
            if done & 31 == 0 && (cancelled || Int((DispatchTime.now().uptimeNanoseconds - t0) / 1_000_000) > ms) { break }
            b.copy(root); for i in 0..<size { am[i] = 0 }; var nd = r, c = col; path.removeAll(keepingCapacity: true); path.append(r)
            while let ch = nd.ch {
                if ch.isEmpty { b.play(0, c); c = 3 - c; break }
                var best = ch[0], bv = -1.0; let lg = log(Double(nd.n) + 1.0)
                for x in ch {
                    let nn = Double(x.n) + x.pn, q = (Double(x.w) + x.pw) / nn, rq = x.rn > 0 ? Double(x.rw) / Double(x.rn) : 0.5
                    let be = x.rn > 0 ? (600.0 / Double(3 * x.n + 600)).squareRoot() * Double(x.rn) / Double(x.rn + 12) : 0.0
                    let v = (1 - be) * q + be * rq + 0.04 * (lg / nn).squareRoot()
                    if v > bv { bv = v; best = x }
                }
                b.play(best.v, c); if am[best.v] == 0 { am[best.v] = c }
                c = 3 - c; path.append(best); nd = best
                if b.passes > 1 { break }
            }
            if nd.ch == nil && nd.n >= 4 { nd.ch = prior(b, c) }
            let s = Double(playout(b, c, am, po)) - komi, win = s > 0 ? 1 : s < 0 ? 2 : 0
            for i in 0..<size { if po[i] == 1 { own[i] += 1 } else if po[i] == 2 { own[i] -= 1 } }
            var k = col
            for (i, x) in path.enumerated() {
                x.n += 1
                if i > 0 && win == 3 - k { x.w += 1 }
                if let h = x.ch { for y in h where am[y.v] == k { y.rn += 1; if win == k { y.rw += 1 } } }
                k = 3 - k
            }
            done += 1
        } }
        if done > 0 { for i in 0..<size { own[i] /= Double(done) } }
        let l = kids.enumerated().sorted { $0.element.n != $1.element.n ? $0.element.n > $1.element.n : $0.offset < $1.offset }.map { $0.element }; var m = l.first
        if noise > 0 && l.count > 1 && rnd1() <= noise { let t = l.prefix(6).filter { Double($0.n) >= Double(l[0].n) * 0.12 }; m = t[rnd(t.count)] }
        return GoThought(move: m?.v ?? 0, rate: m != nil && m!.n > 0 ? Double(m!.w) / Double(m!.n) : 0, visits: done, own: own)
    }
    /// level 1..3: about 60 / 700 / 9000 random games per move, the top level stops after 4.5 s
    func genmove(_ b: GoBoard, _ col: Int, _ level: Int, _ komi: Double, _ hist: Set<UInt64>?) -> GoThought {
        var r = level == 1 ? think(b, col, 60, komi, hist: hist, noise: 0.55) : level == 2 ? think(b, col, 700, komi, hist: hist, noise: 0.12) : think(b, col, 9000, komi, ms: 4500, hist: hist)
        r.own = r.visits < 400 ? think(b, col, 400, komi).own : r.own
        if r.move == 0 || GoRules.wantsPass(b, col, r.own, komi, b.passes > 0) { r.move = 0; return r }
        r.resign = level == 3 && Double(b.moves) > Double(b.n * b.n) * 0.45 && r.rate < 0.04 && r.visits > 800
        return r
    }
    /// 3x3 shapes (hane, cut, edge): X/O colours, x = not X, o = not O, space = edge
    private static let PAT: [Bool] = {
        var o = [Bool](repeating: false, count: 65536)
        let shapes = ["XOX...???", "XO....?.?", "XO?X..x.?", ".O.X.....", "XO?O.o?o?", "XO?O.X???", "?X?O.Oooo", "OX?o.O???", "X.?O.?   ", "OX?X.O   ", "?X?x.O   ", "?XOx.x   ", "?OXX.O   "]
        let rot = [6, 3, 0, 7, 4, 1, 8, 5, 2], mir = [2, 1, 0, 5, 4, 3, 8, 7, 6], ks = [0, 1, 2, 3, 5, 6, 7, 8]
        let vals: [Character: [Int]] = ["X": [1], "O": [2], ".": [0], "x": [0, 2, 3], "o": [0, 1, 3], " ": [3], "?": [0, 1, 2, 3]], sw: [Character: Character] = ["X": "O", "O": "X", "x": "o", "o": "x"]
        func go(_ b: [Character], _ i: Int, _ k: Int) { if i == 8 { o[k] = true; return }; for v in vals[b[ks[i]]]! { go(b, i + 1, k | (v << (2 * i))) } }
        for p in shapes {
            var a = Array(p)
            for _ in 0..<2 { for _ in 0..<4 { go(a, 0, 0); go(a.map { sw[$0] ?? $0 }, 0, 0); let q = a; a = rot.map { q[$0] } }; let q = a; a = mir.map { q[$0] } }
        }
        return o
    }()
}

enum GoRules {
    /// stones the random games consider dead
    static func dead(_ b: GoBoard, _ own: [Double]) -> [Int] {
        var o = [Int]()
        for v in 0..<b.size where (b.c[v] == 1 || b.c[v] == 2) && b.head[v] == v {
            let ch = b.chain(v), a = ch.reduce(0.0) { $0 + own[$1] } / Double(ch.count)
            if (b.c[v] == 1 ? -a : a) > 0.35 { o += ch }
        }
        return o
    }
    static func score(_ b: GoBoard, _ dead: Set<Int>, _ komi: Double) -> GoScore {
        let t = GoBoard(b.n)
        for v in 0..<b.size where b.c[v] != 3 { t.c[v] = dead.contains(v) ? 0 : b.c[v] }
        let (s, own) = t.area(); var bl = 0, wh = 0
        for v in 0..<b.size where b.c[v] != 3 { if own[v] == 1 { bl += 1 } else if own[v] == 2 { wh += 1 } }
        return GoScore(own: own, black: bl, white: Double(wh) + komi, diff: Double(s) - komi)
    }
    static func wantsPass(_ b: GoBoard, _ col: Int, _ own: [Double], _ komi: Double, _ oppPassed: Bool) -> Bool {
        let dd = dead(b, own), sc = score(b, Set(dd), komi), lead = col == 1 ? sc.diff : -sc.diff
        if oppPassed && lead > 0 { return true }
        if Double(b.moves) < Double(b.n * b.n) * 0.35 { return false }
        for v in 0..<b.size where b.c[v] == 0 && b.legal(v, col) && !b.eye(v, col) && abs(own[v]) < 0.8 { return false }
        for v in dd where b.c[v] == col && abs(own[v]) < 0.8 { return false }
        return true
    }
}

/// Go problems: exact search "capture the group" / "save the group". A group with 4+ liberties has escaped.
final class Tsumego {
    private var nodes = 0, limit = 60000
    /// the search hit its depth or size limit, the answer is not known
    private(set) var cut = false

    private func near(_ b: GoBoard, _ l: [Int]) -> [Int] { var s = l; for v in l { for i in 0..<4 where b.c[v + b.d(i)] == 0 { s.append(v + b.d(i)) } }; return uniq(s) }
    private func caps(_ b: GoBoard, _ t: Int, _ side: Int) -> [Int] {
        var s = [Int]()
        for x in b.chain(t) { for i in 0..<4 { let y = x + b.d(i); if b.c[y] == 3 - side && b.atari(b.head[y]) { s.append(b.lib1(b.head[y])) } } }
        return uniq(s)
    }
    private func rank(_ b: GoBoard, _ v: Int, _ l: [Int]) -> Int { var k = 0; for i in 0..<4 where b.c[v + b.d(i)] == 0 { k += 1 }; return (l.contains(v) ? 4 : 0) + k }

    private func attack(_ b: GoBoard, _ t: Int, _ d: Int) -> Int {
        nodes += 1; if nodes > limit { cut = true; return 0 }
        let def = b.c[t], att = 3 - def, l = b.libs(t)
        if l.count == 1 { return b.legal(l[0], att) ? l[0] : 0 }
        if l.count > 3 { return 0 }
        if d <= 1 { cut = true; return 0 }
        var all: [Int] = l; for x in near(b, l) where !l.contains(x) { all.append(x) }
        var mv = [(at: Int, v: Int, k: Int)](); for (i, x) in all.enumerated() { mv.append((i, x, rank(b, x, l))) }
        mv.sort { p, q in p.k == q.k ? p.at < q.at : p.k > q.k }
        for (_, v, _) in mv {
            if !b.legal(v, att) { continue }
            let q = b.clone(); q.play(v, att)
            if q.c[t] != def { return v }
            if q.libs(t).count > 2 && !l.contains(v) { continue }
            if defend(q, t, d - 1) == 0 { return v }
        }
        return 0
    }
    /// moves the defender may try
    func defences(_ b: GoBoard, _ t: Int) -> [Int] { let l = b.libs(t); return uniq(caps(b, t, b.c[t]) + l + near(b, l)).filter { b.legal($0, b.c[t]) } }
    /// a saving move, -1 = even a pass is enough, 0 = no way out
    private func defend(_ b: GoBoard, _ t: Int, _ d: Int) -> Int {
        nodes += 1; if nodes > limit { cut = true; return -1 }
        let def = b.c[t], l = b.libs(t); if l.count > 3 { return -1 }
        for v in defences(b, t) {
            let q = b.clone(); q.play(v, def); if q.c[t] != def { continue }
            let x = q.libs(t); if x.count == 1 && q.legal(x[0], 3 - def) { continue }
            if attack(q, t, d) == 0 { return v }
        }
        if l.count > 1 { let q = b.clone(); q.play(0, def); if attack(q, t, d) == 0 { return -1 } }
        return 0
    }
    func canCapture(_ b: GoBoard, _ t: Int, _ d: Int, _ lim: Int = 60000) -> Int { nodes = 0; cut = false; limit = lim; return attack(b, t, d) }
    func canSave(_ b: GoBoard, _ t: Int, _ d: Int, _ lim: Int = 60000) -> Int { nodes = 0; cut = false; limit = lim; return defend(b, t, d) }

    /// '.', 'x' black, 'o' white
    static func parse(_ str: String, _ n: Int = 9) -> GoBoard {
        let b = GoBoard(n)
        for (i, ch) in str.utf8.enumerated() where ch != 46 { b.play(b.point(i / n, i % n), ch == 120 ? 1 : 2) }
        b.last = 0; b.last2 = 0; b.moves = 0; b.ko = 0; for i in 0..<3 { b.cap[i] = 0 }
        return b
    }
}
