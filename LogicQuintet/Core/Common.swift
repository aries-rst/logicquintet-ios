import Foundation

let TWO32: Int64 = 4_294_967_296

/// mulberry32: must match the JS and Android versions bit for bit, the puzzle banks depend on it.
final class Rng {
    private var a: UInt32
    init(_ seed: Int64) { a = UInt32(truncatingIfNeeded: seed) }
    func next() -> Double {
        a = a &+ 0x6D2B79F5
        var t = (a ^ (a >> 15)) &* (1 | a)
        t = (t &+ (t ^ (t >> 7)) &* (61 | t)) ^ t
        return Double(t ^ (t >> 14)) / 4294967296.0
    }
    /// 0..<n
    func int(_ n: Int) -> Int { Int(next() * Double(n)) }
    func state() -> Int64 { Int64(a) }
    func shuffle(_ y: [Int]) -> [Int] {
        var x = y; if x.count < 2 { return x }
        for i in stride(from: x.count - 1, through: 1, by: -1) { x.swapAt(i, int(i + 1)) }
        return x
    }
}

/// FNV-1a over UTF-16 units, as in the HTML version (daily puzzle numbers).
func hash32(_ s: String) -> Int64 {
    var h: UInt32 = 2166136261
    for c in s.utf16 { h = (h ^ UInt32(c)) &* 16777619 }
    return Int64(h)
}

/// Mirror / rotate a square n x n array, t = 0..7.
func flipIndex(_ i: Int, _ n: Int, _ t: Int) -> Int {
    var r = i / n, c = i % n
    if t & 1 != 0 { c = n - 1 - c }
    if t & 2 != 0 { r = n - 1 - r }
    if t & 4 != 0 { swap(&r, &c) }
    return r * n + c
}
/// keeps the first of equal values, the order stays
func uniq(_ a: [Int]) -> [Int] { var s = Set<Int>(); return a.filter { s.insert($0).inserted } }
func floorDiv(_ a: Int, _ b: Int) -> Int { let q = a / b; return a % b != 0 && (a < 0) != (b < 0) ? q - 1 : q }
func floorMod(_ a: Int, _ b: Int) -> Int { a - floorDiv(a, b) * b }

/// One logical step. `r` is the reason key, `cells` get value `v`, `f` are the cells that explain it,
/// `lv` is the difficulty (1..3). The other fields are used by some reasons only.
struct Hint {
    var r: String; var cells: [Int]; var v: Int; var f: [Int] = []; var lv = 1
    var l = -1; var u = -1; var a = -1; var b = -1; var k = 0; var why = ""
}
struct Conflict { var t: String; var i = -1; var l = -1; var u = -1; var f: [Int] = [] }

/// A grid puzzle where every cell is empty (0), the figure (1) or a mark (2).
class GridPuzzle {
    let n: Int; let dif: Int; let seed: Int64
    let sol: [Int]
    /// 1 = the cell is a fixed camp and cannot be changed
    let fixed: [Int]
    /// how many figures the solution has
    let total: Int
    init(_ n: Int, _ dif: Int, _ seed: Int64, sol: [Int], fixed: [Int], total: Int) { self.n = n; self.dif = dif; self.seed = seed; self.sol = sol; self.fixed = fixed; self.total = total }
    func step(_ s: [Int], max: Int = 3, first: Bool = false, best: Bool = false) -> Hint? { nil }
    /// cells that may not hold a second figure once `i` has one (used by "place marks for me")
    func around(_ i: Int) -> [Int] { [] }
}
