import Foundation

/// "Mosaic" (Japanese crossword). s: 0 empty, 1 tile, 2 cross.
final class MosaicPuzzle: GridPuzzle {
    let clues: [[Int]]; let mirror: Bool
    init(_ n: Int, _ seed: Int64, sol: [Int], clues: [[Int]], mirror: Bool) { self.clues = clues; self.mirror = mirror; super.init(n, 1, seed, sol: sol, fixed: [Int](repeating: 0, count: n * n), total: sol.reduce(0, +)) }
    override func step(_ s: [Int], max: Int, first: Bool, best: Bool) -> Hint? { Mosaic.step(self, s) }
}

enum Mosaic {
    static func clue(_ v: [Int]) -> [Int] {
        var o = [Int](), k = 0
        for x in v { if x == 1 { k += 1 } else if k > 0 { o.append(k); k = 0 } }
        if k > 0 { o.append(k) }
        return o
    }
    static func lineIdx(_ n: Int, _ l: Int) -> [Int] { (0..<n).map { l < n ? l * n + $0 : $0 * n + l - n } }
    static func get(_ p: MosaicPuzzle, _ s: [Int], _ l: Int) -> [Int] { lineIdx(p.n, l).map { s[$0] } }
    static func done(_ p: MosaicPuzzle, _ s: [Int], _ l: Int) -> Bool { clue(get(p, s, l)) == p.clues[l] }

    /// every cell of a line that follows from the clues and the marks; nil = the clues do not fit
    static func line(_ c: [Int], _ st: [Int]) -> [Int]? {
        let n = st.count, m = c.count, w = m + 1
        var memo = [Int8](repeating: -1, count: (n + 1) * w), can1 = [Bool](repeating: false, count: n), can2 = can1
        func go(_ i: Int, _ j: Int) -> Bool {
            if memo[i * w + j] >= 0 { return memo[i * w + j] == 1 }
            var r = false
            if i == n { r = j == m } else {
                if st[i] != 1 && go(i + 1, j) { r = true; can2[i] = true }
                if j < m && i + c[j] <= n {
                    let e = i + c[j], ok = !st[i..<e].contains(2)
                    if ok && (e == n || st[e] != 1) && go(e == n ? n : e + 1, j + 1) { r = true; for k in i..<e { can1[k] = true }; if e < n { can2[e] = true } }
                }
            }
            memo[i * w + j] = r ? 1 : 0
            return r
        }
        if !go(0, 0) { return nil }
        return (0..<n).map { st[$0] != 0 ? st[$0] : can1[$0] && can2[$0] ? 0 : can1[$0] ? 1 : 2 }
    }
    static func make(_ rows: [String], _ seed: Int64, _ mirror: Bool) -> MosaicPuzzle {
        let n = rows.count; let a = rows.map { Array($0.utf8).map { Int($0) - 48 } }
        var sol = [Int](); for r in 0..<n { sol += mirror ? a[r].reversed() : a[r] }
        var clues = [[Int]](); for l in 0..<2 * n { clues.append(clue(lineIdx(n, l).map { sol[$0] })) }
        return MosaicPuzzle(n, seed, sol: sol, clues: clues, mirror: mirror)
    }
    /// the simplest useful line: finished, empty, full, then the one that gives most cells
    static func step(_ p: MosaicPuzzle, _ s: [Int]) -> Hint? {
        var best: Hint?; var bw = 0
        for l in 0..<2 * p.n {
            let a = get(p, s, l); if !a.contains(0) { continue }
            guard let r = line(p.clues[l], a) else { continue }
            let idx = lineIdx(p.n, l)
            let x = idx.indices.filter { a[$0] == 0 && r[$0] == 1 }.map { idx[$0] }, y = idx.indices.filter { a[$0] == 0 && r[$0] == 2 }.map { idx[$0] }
            if x.isEmpty && y.isEmpty { continue }
            let need = p.clues[l].reduce(0, +) + p.clues[l].count - 1
            let t = p.clues[l].isEmpty ? "zero" : done(p, s, l) ? "done" : a.allSatisfy({ $0 == 0 }) && need == p.n ? "full" : !x.isEmpty ? "fill" : "none"
            let v = t == "zero" || t == "done" || x.isEmpty ? 2 : 1, cells = v == 1 ? x : y
            let w = (["zero": 300, "done": 200, "full": 100][t] ?? 0) + cells.count + (v == 1 ? 20 : 0)
            if best == nil || w > bw { best = Hint(r: t, cells: cells, v: v, f: idx, l: l); bw = w }
        }
        return best
    }
}
