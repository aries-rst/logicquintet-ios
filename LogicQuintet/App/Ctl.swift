import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// What every game shares: daily puzzles, streak, saved data.
class GameCtl {
    unowned let app: App
    let id: String
    let data: GameData
    /// free | day | tut, race = against a neighbour; Go also has ai | two | tsu | net
    var mode = "free"
    /// the day of a daily puzzle, "2026-12-23"
    var day = ""
    var hints = 0
    /// grows with every new board, so that delayed actions of an old one are dropped
    var round = 0
    /// grows with every change, the boards use it to find the end of an animation
    private(set) var rev = 0
    init(_ app: App, _ id: String) { self.app = app; self.id = id; data = GameData(app.store, id) }
    func bump() { rev += 1; app.changed() }

    func t(_ k: String, _ i: Int = 0) -> String { app.texts.get(id, k, i) }
    func tl(_ k: String) -> [String] { app.texts.list(id, k) }
    func snd(_ k: String) { app.audio.play(id, k) }
    func later(_ ms: Int, _ f: @escaping () -> Void) { let r = round; app.later(ms) { if r == self.round { f() } } }

    // play nearby: what the host offers, the start, messages of the other phone
    var netSize: Int { 0 }
    var netLevel: Int { 1 }
    func netInfo(_ n: Int, _ dif: Int) -> String { "" }
    /// host: prepares round number `round` + 1
    func netSetup(_ round: Int, _ done: @escaping (Dict) -> Void) {}
    func netStart(_ s: Dict, _ host: Bool) {}
    func netGo() {}
    func netMsg(_ t: String, _ j: Dict) {}
    /// sends everything the other phone may have missed
    func netState() {}
    /// shows the result again after the connection is back
    func netShow() {}
    func netLeft() {}

    func title() -> String { "" }
    func dayInfo(_ e: Int) -> String { "" }
    func openDay(_ e: Int) {}
    func newFree() {}
    func hasSaved() -> Bool { data.objOrNull("cur") != nil }
    func resumeSaved() {}
    func tutorial() {}
    func undo() {}
    func hint() {}
    func keep() {}
    func leave() { keep() }
    func tick() {}
    /// the language has changed: texts that are kept in memory are out of date
    func relabel() {}
    /// switches shown in the settings: key and text
    var switches: [(String, String)] { [] }
    func def(_ k: String) -> Bool { true }
    func on(_ k: String) -> Bool { data.bool(k, def(k)) }
    func flip(_ k: String) { data.set(k, !on(k)); bump() }

    // daily puzzles
    func solved(_ e: Int) -> Bool { data.obj("days")[Dates.iso(e)] != nil }
    func solvedCount() -> Int { data.obj("days").count }
    /// only puzzles solved on their own day count
    func streak() -> Int {
        let d = data.obj("days"); func onTime(_ e: Int) -> Bool { (d[Dates.iso(e)] as? Dict)?.int("on") == 1 }
        var e = Dates.today(), k = 0; if !onTime(e) { e -= 1 }; while onTime(e) { k += 1; e -= 1 }; return k
    }
    func markDay(_ sec: Int) {
        if data.obj("days")[day] == nil { data.put("days", day, ["sec": sec, "h": hints, "on": day == Dates.iso(Dates.today()) ? 1 : 0] as Dict) }
        data.save()
    }
    func dayName() -> String { Dates.name(Dates.parse(day), app.lang) }
    func showRules() { app.dlg = Dlg(title: t("ruleh"), body: t("ctl"), items: tl("rl"), buttons: [DlgBtn(t("ok"), true)], cancelable: true) }
    var homeBtn: DlgBtn { DlgBtn(t("home")) { self.app.afterGame { self.app.show(.home) } } }
}

/// A hint shown on the board.
struct Shown { var text: String; var cells: [Int]; var v: Int; var f: [Int]; var l = -1; var err = false }

/// The four single-player puzzles: moves, undo, timer, saving, win.
class PuzzleCtl: GameCtl {
    typealias Move = (i: Int, v: Int)
    /// side, difficulty and code of the current board
    var n = 0, dif = 1; var seed: Int64 = 0
    var s: [Int] = []
    var fixed: [Int] { [] }
    var solution: [Int] { [] }
    private typealias Change = (i: Int, was: Int, to: Int)
    private var un = [[Change]](), re = [[Change]]()
    private(set) var sec = 0
    private(set) var won = false
    /// cell -> start time of its appearing / light animation
    private(set) var pops = [Int: Int](), shines = [Int: Int]()
    private(set) var winAt = 0
    private var lines = Set<Int>()

    var size: Int { data.int("size", defaultSize) }
    var level: Int { data.int("dif", 1) }
    var defaultSize: Int { 6 }
    func clearHint() {}
    func solvedNow() -> Bool { false }
    /// extra changes the game makes by itself after the player's move
    func follow(_ list: [Move], _ put: (Int, Int) -> Void) {}
    /// finished lines, a new one gets a sound and a wave of light
    func doneLines() -> Set<Int> { [] }
    func lineCells(_ l: Int) -> [Int] { [] }
    func tutStep() {}
    var winDelay: Int { 1300 }
    func boardName() -> String { "" }
    /// builds the board for a size, difficulty and code; runs on a background thread, the result is applied on the main one
    func load(_ n: Int, _ dif: Int, _ seed: Int64) -> () -> Void { {} }

    func open(_ mode: String, _ day: String, _ n: Int, _ dif: Int, _ seed: Int64, _ saved: Dict? = nil) {
        app.work({ self.load(n, dif, seed) }) { set in
            self.round += 1; set()
            self.mode = mode; self.day = day; self.hints = saved?.int("hints") ?? 0; self.sec = saved?.int("sec") ?? 0
            self.un = []; self.re = []; self.won = false; self.winAt = 0; self.pops = [:]; self.shines = [:]; self.clearHint()
            if let x = saved?.str("s").split(separator: ",").compactMap({ Int($0) }), x.count == self.s.count { self.s = x }
            self.lines = self.doneLines(); self.bump(); self.app.show(.game)
            if mode == "tut" { self.tutStep() }
            if mode == "race" { self.app.net.loaded() }
        }
    }
    private var slot: String { mode == "day" ? "dcur" : "cur" }
    override func keep() {
        if (mode != "free" && mode != "day") || s.isEmpty { return }
        data.set(slot, won ? nil : ["n": n, "dif": dif, "seed": NSNumber(value: seed), "s": s.map(String.init).joined(separator: ","), "sec": sec, "hints": hints, "day": day] as Dict)
    }
    private func resume(_ slot: String) { guard let c = data.objOrNull(slot) else { return }; open(slot == "cur" ? "free" : "day", c.str("day"), c.int("n"), c.int("dif"), (c["seed"] as? NSNumber)?.int64Value ?? 0, c) }
    override func resumeSaved() { resume("cur") }
    /// continues the daily puzzle if it was started
    func resumeDay(_ e: Int) -> Bool { guard let c = data.objOrNull("dcur"), c.str("day") == Dates.iso(e) else { return false }; resume("dcur"); return true }

    override func tick() {
        if mode == "race" { if !won && startAt > 0 { sec = (nowMs() - startAt) / 1000 }; return }
        if !won && mode != "tut" { sec += 1; if sec % 5 == 0 { keep() } }
    }

    var canUndo: Bool { !un.isEmpty && !won }
    var canRedo: Bool { !re.isEmpty && !won }
    var hasMarks: Bool { !won && mode != "tut" && s.indices.contains { s[$0] != 0 && fixed[$0] == 0 } }

    /// one undo step, or a part of the previous one when `merge`
    @discardableResult func commit(_ list: [Move], merge: Bool = false) -> Bool {
        if won { return false }
        var ch = [Change](); let now = nowMs(), fix = fixed
        func put(_ i: Int, _ v: Int) { if fix[i] == 0 && s[i] != v { ch.append((i, s[i], v)); s[i] = v; pops[i] = now } }
        for x in list { put(x.i, x.v) }
        if mode != "tut" { follow(list, put) }
        if !ch.isEmpty { if merge && !un.isEmpty { un[un.count - 1] += ch } else { un.append(ch) }; re = [] }
        after()
        return !ch.isEmpty
    }
    /// a correct move of the tutorial, checked by the caller
    func tutPlace(_ i: Int, _ v: Int) { un.append([(i, s[i], v)]); re = []; s[i] = v; pops[i] = nowMs() }
    var moves: Int { un.count }

    func after() {
        clearHint()
        let l = doneLines(), fresh = l.subtracting(lines); lines = l
        let ok = solvedNow()
        if !fresh.isEmpty && !ok { snd("l"); wave(fresh) }
        if ok { win(); return }
        keep(); bump()
        if mode == "tut" { tutStep() }
        if mode == "race" { sendPart() }
    }
    private func wave(_ ls: Set<Int>) { let now = nowMs(); for l in ls { for (k, i) in lineCells(l).enumerated() { shines[i] = now + k * 32 } } }

    override func undo() { if !canUndo { return }; let c = un.removeLast(); snd("u"); for x in c.reversed() { s[x.i] = x.was }; re.append(c); after() }
    func redo() { if !canRedo { return }; let c = re.removeLast(); snd("u"); for x in c { s[x.i] = x.to }; un.append(c); after() }
    func clear() { if hasMarks { commit(s.indices.filter { s[$0] != 0 && fixed[$0] == 0 }.map { ($0, 0) }); snd("r") } }

    func onWin() {}
    func winPic() -> UIImage? { nil }
    func winTitle() -> String { t("win") }
    private func win() {
        won = true; clearHint(); onWin(); winAt = nowMs()
        if mode == "race" { myMs = max(1, winAt - startAt); sec = myMs / 1000; netState() }
        let bk = "\(n)-\(dif)", best = data.obj("best")
        if mode == "day" { markDay(sec) }
        if mode != "tut" && hints == 0 && (best[bk] == nil || sec < best.int(bk)) { data.put("best", bk, sec) }
        keep(); data.save(); bump(); snd("v"); app.celebrate()
        later(winDelay) {
            if self.app.screen != .game { return }
            if self.mode == "race" { self.netShow(); return }
            self.winDialog()
        }
    }
    private func winDialog() {
        let tut = mode == "tut", best = data.obj("best"), bk = "\(n)-\(dif)"
        let stats = "\(t("time")): \(clock(sec)). \(t("hints")): \(hints)." + (best[bk] != nil ? " \(t("best")): \(clock(best.int(bk)))." : "")
        var b = [DlgBtn(t("nw"), true) { self.app.afterGame { self.newFree() } }]
        if !tut { b.append(DlgBtn(t("share"), stay: true) { self.app.share("\(self.t("sh")) \(self.mode == "day" ? self.dayName() + " " : "")\(self.boardName()): \(clock(self.sec))\n\(self.t("brand"))") }) }
        b.append(homeBtn)
        app.dlg = Dlg(title: tut ? t("tw") : winTitle(), body: tut ? t("twp") : stats, pic: winPic(), buttons: b)
    }

    // ---------- a race with a neighbour on the same board ----------
    /// how much the opponent has filled, percent
    private(set) var oppPart = 0
    private var sent = -1, startAt = 0
    /// time of solving in ms, 0 = not yet
    private var myMs = 0, oppMs = 0
    func freshSeed(_ n: Int, _ dif: Int) -> Int64 { 0 }
    /// 0..99, the share of the board that is filled, right or wrong
    func part() -> Int { 0 }
    override var netSize: Int { size }
    override var netLevel: Int { level }

    override func netSetup(_ round: Int, _ done: @escaping (Dict) -> Void) {
        let n = netSize, d = netLevel
        app.work({ self.freshSeed(n, d) }) { done(["n": n, "dif": d, "seed": NSNumber(value: $0)]) }
    }
    override func netStart(_ s: Dict, _ host: Bool) { oppPart = 0; sent = -1; startAt = 0; myMs = 0; oppMs = 0; open("race", "", s.int("n"), s.int("dif"), (s["seed"] as? NSNumber)?.int64Value ?? 0) }
    override func netGo() { startAt = nowMs(); bump() }
    private func sendPart(_ force: Bool = false) { let k = won ? 100 : part(); if force || k != sent { sent = k; app.net.send("pr", ["p": k]) } }
    override func netState() { sendPart(true); if myMs > 0 { app.net.send("win", ["ms": myMs]) } }
    override func netMsg(_ t: String, _ j: Dict) {
        if t == "pr" { oppPart = min(max(j.int("p"), 0), 100) }
        if t == "win" && oppMs == 0 {
            oppMs = j.int("ms"); oppPart = 100
            // when both have solved it, the dialog that is open or about to open gets the final result
            if !won { app.audio.play("go", "x2"); netShow() } else if app.dlg != nil { netShow() }
        }
        bump()
    }
    override func netShow() {
        if myMs == 0 && oppMs == 0 { return }
        let first = myMs > 0 && (oppMs == 0 || myMs < oppMs || (myMs == oppMs && app.net.isHost)); app.net.report(first)
        func ms(_ x: Int) -> String { x == 0 ? "…" : clock(x / 1000) + ".\(x % 1000 / 100)" }
        let b = app.net.resultButtons(), w = app.net.waitText()
        app.dlg = Dlg(title: app.t(first ? "raceWon" : "raceLost"), body: app.net.score() + (w.isEmpty ? "" : "\n" + w), pic: won ? winPic() : nil,
                      score: [(app.t("you"), ms(myMs)), (app.net.opp, ms(oppMs))], buttons: won ? b : [DlgBtn(app.t("raceGoOn"), !app.net.isHost)] + b)
    }
    override func netLeft() {
        var b = [DlgBtn(app.t("netExit"), won) { self.app.quitNet() }]; if !won && !s.isEmpty { b.insert(DlgBtn(app.t("raceAlone"), true), at: 0) }
        app.dlg = Dlg(title: app.t("netLeft"), buttons: b)
    }
}
