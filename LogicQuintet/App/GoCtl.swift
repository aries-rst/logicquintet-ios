import Foundation

/// modes: ai, two, net (a neighbour), tsu (problems), day, tut. phases: play, count, end, fail (problem), ok (tutorial)
final class GoCtl: GameCtl {
    init(_ app: App) { super.init(app, "go") }
    static let KOMI = 7.5
    private static let DAY_TIER = [1, 1, 2, 2, 2, 3, 3], DAY_ORDER = [0, 1, 0, 1, 2, 0, 1], PER_WEEK = [0, 2, 3, 2]
    /// board and the cell of the right move, -1 = just read
    private static let LESSONS: [(String, Int)] = [
        ("......................x.......xo........x........................................", 32),
        (".....................xxx.....xooo......xxx.......................................", 33),
        ("......................o.......ox........o........................................", 32),
        (".x.xo....xxxxo....oooo...........................................................", -1),
        (".....................xo......xo.o......xo........................................", 31),
        ("...xo.......xo......xxo.......xo.......xoo......xxo.......xo......xxo......xo....", -1)
    ]
    private(set) var n = 9
    private var level = 1
    /// the player's colour against the computer
    private(set) var me = 1
    private var moves = [Int]()
    private var start: GoBoard?
    private(set) var b = GoBoard(9)
    private(set) var turn = 1
    private var past = Set<UInt64>()
    private(set) var phase = "play", note = "", mark = 0
    /// point under the finger
    private(set) var ghost = 0
    /// territory squares: 1 black, 2 white
    private(set) var own: [Int]?
    private(set) var dead: Set<Int>?
    /// hint or estimate is being calculated
    private(set) var waiting = false
    private var ai: GoAi?
    // problems
    private var tier = 1, number = 0; private var kind: Character = "c"
    private(set) var target = 0
    private var answer = 0
    private(set) var lesson = 0
    // animation: the last stone and captured ones
    private(set) var animAt = 0, gone = [(Int, Int)]()

    var gm: Int { data.int("gm", 0) }
    var setSize: Int { data.int("size", 9) }
    var setLevel: Int { data.int("dif", 1) }
    var setSide: Int { data.int("me", 1) }
    var isProblem: Bool { mode == "tsu" || mode == "day" }
    private var versus: Bool { mode == "ai" || mode == "net" }
    var busy: Bool { versus && turn != me }
    /// the board accepts a move now
    var ready: Bool { phase == "play" && !busy && !waiting && !(mode == "net" && !app.net.started && app.net.on) && !(isProblem && turn != 1) && !(mode == "tut" && answer == 0) }
    var canUndo: Bool { !moves.isEmpty && phase != "end" && mode != "tut" && mode != "net" }
    override var switches: [(String, String)] { [("atr", "s1")] }

    private func begin(_ mode: String) {
        stopAi(); round += 1; self.mode = mode; moves = []; start = nil; phase = "play"; note = ""; mark = 0; ghost = 0; own = nil; dead = nil; waiting = false; hints = 0; target = 0; answer = 0; animAt = 0; gone = []
    }
    private func stopAi() { ai?.cancelled = true; ai = nil }

    /// replays all moves: board, side to move, forbidden earlier positions
    private func sync() {
        let x = start?.clone() ?? GoBoard(n); var c = 1; past = []
        for v in moves { if start == nil { past.insert(x.hash()) }; x.play(v, c); c = 3 - c }
        b = x; turn = c
    }
    private func push(_ v: Int) {
        let old = b, side = turn, c0 = b.cap[turn]
        moves.append(v); sync()
        gone = (0..<old.size).filter { (old.c[$0] == 1 || old.c[$0] == 2) && b.c[$0] == 0 }.map { ($0, old.c[$0]) }
        animAt = nowMs(); mark = 0; own = nil; note = ""
        snd(v == 0 ? "p" : b.cap[side] > c0 ? "c" : "w")
    }

    override func newFree() {
        if gm == 2 { newProblem(); return }
        begin(gm == 1 ? "two" : "ai"); n = setSize; level = setLevel; me = gm == 1 ? 0 : setSide
        sync(); app.show(.game); aiTurn()
    }
    override func keep() {
        if mode != "ai" && mode != "two" { return }
        data.set("cur", phase == "end" || moves.isEmpty ? nil : ["mode": mode, "n": n, "lv": level, "me": me, "mv": moves, "hints": hints] as Dict)
    }
    override func resumeSaved() {
        guard let c = data.objOrNull("cur") else { return }
        begin(c.str("mode")); n = c.int("n", 9); level = c.int("lv", 1); me = c.int("me", 1); hints = c.int("hints"); moves = c.ints("mv")
        sync(); app.show(.game); if b.passes > 1 { count() } else { aiTurn() }
    }
    override func leave() { stopAi(); waiting = false; round += 1; keep() }

    /// runs the engine in the background; the answer is dropped if the position has changed
    private func think<T>(_ job: @escaping (GoAi) -> T, _ done: @escaping (T) -> Void) {
        stopAi(); let e = GoAi(); ai = e; let r = round, k = moves.count
        DispatchQueue.global(qos: .userInitiated).async { let x = job(e); DispatchQueue.main.async { if !e.cancelled && r == self.round && k == self.moves.count { self.ai = nil; done(x) } } }
    }
    private func aiTurn() {
        bump(); if mode != "ai" || phase != "play" || !busy { return }
        let q = b.clone(), c = turn, h = past, lv = level, t0 = nowMs()
        think({ $0.genmove(q, c, lv, GoCtl.KOMI, h) }) { r in
            let k = self.moves.count
            self.later(max(0, 450 - (nowMs() - t0))) { if k == self.moves.count && self.phase == "play" && self.busy { if r.resign { self.finish(self.me, true) } else { self.put(r.move) } } }
        }
    }
    private func put(_ v: Int) {
        let c = turn; push(v)
        if mode == "net" && c == me { app.net.send("mv", ["n": moves.count - 1, "v": v, "h": "\(b.hash())"]) }
        if v == 0 {
            if b.passes > 1 { keep(); count(); return }
            note = mode == "ai" ? (c == me ? "" : t("passed")) : mode == "net" && c == me ? "" : t("passed2")
        } else if on("atr") && versus && c != me && (0..<b.size).contains(where: { b.c[$0] == me && b.head[$0] == $0 && b.atari($0) }) { note = t("atari") }
        keep(); aiTurn()
    }
    func pass() { if ready && !isProblem { put(0) } }

    func aim(_ v: Int) { if ready && ghost != v { ghost = v; bump() } }
    func release(_ ok: Bool) { let v = ghost; ghost = 0; if ok && v != 0 && ready { tryMove(v) }; bump() }
    private func tryMove(_ v: Int) {
        if b.c[v] != 0 { return }
        if !b.legal(v, turn) { note = v == b.ko ? t("ko") : t("suic"); snd("x"); return }
        if !isProblem && mode != "tut" { let q = b.clone(); q.play(v, turn); if past.contains(q.hash()) { note = t("ko"); snd("x"); return } }
        if isProblem { problemMove(v) } else if mode == "tut" { if v != answer { snd("x") } else { push(v); answer = 0; phase = "ok" } } else { put(v) }
    }

    // counting: the computer proposes dead stones, the player may correct them
    private func count() {
        phase = "count"; dead = nil; own = nil; agreed = false; oppAgreed = false; bump(); let q = b.clone(), c = turn
        think({ e in Set(GoRules.dead(q, e.think(q, c, q.n == 9 ? 2500 : 1600, GoCtl.KOMI, ms: 3500).own)) }) { d in
            if self.phase == "count" && !(self.mode == "net" && !self.app.net.isHost && self.app.net.on) { self.dead = d; self.recount(); self.sendDead(); self.bump() }
        }
    }
    @discardableResult private func recount() -> GoScore { let x = GoRules.score(b, dead ?? [], GoCtl.KOMI); own = x.own; return x }
    func toggleDead(_ v: Int) { guard let d = dead, phase == "count", b.c[v] == 1 || b.c[v] == 2 else { return }; let ch = Set(b.chain(v)); dead = d.contains(v) ? d.subtracting(ch) : d.union(ch); recount(); snd("b"); sendDead(); bump() }
    func endCount() {
        if mode == "net" && app.net.on { agreed = true; app.net.send("fin", ["d": deadKey]); if !oppAgreed { bump(); return } }
        finish(recount().diff > 0 ? 1 : 2, false)
    }
    func playOn() { if mode == "net" { epoch += 1; app.net.send("on", ["e": epoch]) }; resumePlay() }
    private func resumePlay() { phase = "play"; while moves.last == 0 { moves.removeLast() }; sync(); own = nil; dead = nil; keep(); aiTurn() }

    private func num(_ x: Double) -> String { let y = x == x.rounded() ? "\(Int(x))" : "\(x)"; return ["en", "hi", "ar", "fa", "ja", "ko", "zh-CN", "zh-TW"].contains(app.lang) ? y : y.replacingOccurrences(of: ".", with: ",") }
    private func finish(_ win: Int, _ resigned: Bool) {
        stopAi(); let sc = resigned ? nil : recount(); phase = "end"
        let ok = !versus || win == me
        if mode == "ai" && ok { let k = "\(n)-\(level)"; data.put("wins", k, data.obj("wins").int(k) + 1) }
        keep(); data.save(); mark = 0; bump(); snd(ok ? "v" : "x2"); if ok { app.celebrate() }
        if mode == "net" { app.net.report(ok) }
        let head = mode == "net" ? (ok ? t("wonY") : app.t("goLost")) : mode == "ai" ? t(ok ? "wonY" : "lostY") : t(win == 1 ? "wonB" : "wonW")
        let body = sc != nil ? t("diff") + num(abs(sc!.diff)) + ". " + t("komi") : versus ? t(ok ? "byres" : "byresY") : ""
        resignedBy = resigned ? 3 - win : 0
        app.dlg = Dlg(title: head, body: mode == "net" ? [body, app.net.score(), app.net.waitText()].filter { !$0.isEmpty }.joined(separator: "\n") : body,
                      score: sc != nil ? [(t("black"), num(Double(sc!.black))), (t("white"), num(sc!.white))] : [],
                      buttons: mode == "net" ? app.net.resultButtons() : [DlgBtn(t("again"), true) { self.app.afterGame { self.newFree() } }, homeBtn])
    }
    func resign() {
        if phase != "play" || isProblem { return }
        app.dlg = Dlg(title: t("surely"), buttons: [DlgBtn(t("no"), true), DlgBtn(t("yes")) { if self.mode == "net" { self.app.net.send("rs") }; if self.phase != "end" { self.finish(self.versus ? 3 - self.me : 3 - self.turn, true) } }], cancelable: true)
    }

    // problems
    private func loadProblem(_ d: Int, _ q: Int, _ turnTo: Int, _ mode: String, _ day: String) {
        begin(mode); self.day = day; n = 9; tier = d; number = q; let x = app.banks.go[d][q], a = Array(x.board); kind = x.kind; var z = ""
        for i in 0..<81 { let j = flipIndex(i, 9, turnTo); z.append(a[j]); if j == x.target { target = b9(i) }; if j == x.answer { answer = b9(i) } }
        start = Tsumego.parse(z); sync(); bump(); app.show(.game)
    }
    private func b9(_ i: Int) -> Int { (i / 9 + 1) * 11 + i % 9 + 1 }
    private func newProblem() {
        let d = setLevel
        app.work({ self.app.banks.go[d].count }) { size in
            let sv = self.data.obj("sv"), all = (0..<size).filter { !(self.isProblem && $0 == self.number && self.tier == d) }, left = all.filter { sv["\(d):\($0)"] == nil }
            self.loadProblem(d, (left.isEmpty ? all : left).randomElement()!, Int.random(in: 0..<8), "tsu", "")
        }
    }
    private func dayTier(_ e: Int) -> Int { GoCtl.DAY_TIER[Dates.dow(e)] }
    override func dayInfo(_ e: Int) -> String { solved(e) ? t("done") : t("dt", dayTier(e) - 1).lowercased() }
    override func openDay(_ e: Int) {
        let d = dayTier(e), q = Dates.week(e) * GoCtl.PER_WEEK[d] + GoCtl.DAY_ORDER[Dates.dow(e)]
        app.work({ self.app.banks.go[d].count }) { l in self.loadProblem(d, (q * 7 + 3) % l, (q / l) % 8, "day", Dates.iso(e)) }
    }
    private func reply(_ v: Int) { later(420) { self.push(v); self.note = self.phase == "play" ? self.t("cont2") : ""; self.bump() } }
    private func problemMove(_ v: Int) {
        push(v)
        if kind == "c" && b.c[target] != 2 { problemWon(); return }
        let q = b.clone(), tg = target; waiting = true; bump()
        if kind == "c" {
            think({ _ -> (Int, Bool) in
                let ts = Tsumego(), r = ts.canSave(q, tg, 9)
                if r != 0 { return (r, true) }
                // the defence that lasts longest
                var bm = 0, bd = -1
                for u in ts.defences(q, tg) {
                    let z = q.clone(); z.play(u, 2); if z.c[tg] != 2 { continue }
                    var d = 1; while d < 9 && ts.canCapture(z, tg, d) == 0 { d += 1 }
                    let w = d * 10 + z.cap[2] - q.cap[2]; if w > bd { bd = w; bm = u }
                }
                return (bm, false)
            }) { x in
                self.waiting = false; if x.1 { self.phase = "fail"; if x.0 > 0 { self.reply(x.0) } } else { self.note = self.t("cont2"); self.reply(x.0) }; self.bump()
            }
        } else {
            if b.c[target] != 1 { waiting = false; phase = "fail"; bump(); return }
            think({ _ in Tsumego().canCapture(q, tg, 8) }) { r in self.waiting = false; if r != 0 { self.phase = "fail"; self.reply(r); self.bump() } else { self.problemWon() } }
        }
    }
    private func problemWon() {
        waiting = false; phase = "end"; data.put("sv", "\(tier):\(number)", 1); data.save(); if mode == "day" { markDay(0) }
        snd("v"); app.celebrate(); bump()
    }
    func retry() { stopAi(); round += 1; moves = []; phase = "play"; mark = 0; note = ""; waiting = false; gone = []; sync(); bump() }
    func nextProblem() { if mode == "day" { data.set("dif", tier) }; app.afterGame { self.newProblem() } }

    // tutorial
    override func tutorial() { lesson(0) }
    private func lesson(_ i: Int) {
        begin("tut"); n = 9; lesson = i; let (z, q) = GoCtl.LESSONS[i]; start = Tsumego.parse(z); sync()
        if q >= 0 { answer = b9(q); mark = answer }
        if i == 5 { own = GoRules.score(b, [], 0).own }
        bump(); app.show(.game)
    }
    var lessonDone: Bool { answer == 0 }
    func nextLesson() {
        if lesson < GoCtl.LESSONS.count - 1 { lesson(lesson + 1); return }
        app.dlg = Dlg(title: t("tw"), body: t("twp"), buttons: [DlgBtn(t("m", 2), true) { self.data.set("gm", 2); self.data.set("dif", 1); self.newProblem() }, DlgBtn(t("home")) { self.app.show(.home) }])
    }

    // help
    private func reason(_ v: Int, _ side: Int) -> (Int, String) {
        var conn = Set<Int>(), save = false, atari = false
        for i in 0..<4 where b.c[v + b.d(i)] == side { let h = b.head[v + b.d(i)]; conn.insert(h); if b.atari(h) { save = true } }
        let q = b.clone(), got = q.play(v, side)
        for i in 0..<4 where q.c[v + b.d(i)] == 3 - side && q.atari(q.head[v + b.d(i)]) { atari = true }
        return (got, got > 0 ? "cap" : save ? "save" : atari ? "atari" : conn.count > 1 ? "conn" : "ter")
    }
    override func hint() {
        if !ready || mode == "tut" { return }
        app.hintGate(hints) {
            self.snd("h"); self.hints += 1
            if self.isProblem { self.problemHint() } else { self.gameHint() }
        }
    }
    private func problemHint() {
        let q = b.clone(), tg = target, k = kind, a = answer; waiting = true; bump()
        think({ _ in k == "c" ? Tsumego().canCapture(q, tg, 9) : a }) { r in
            self.waiting = false
            if r > 0 {
                let (got, why) = self.reason(r, 1), z = self.b.clone(); z.play(r, 1); let key: String
                if k == "c" { key = got > 0 && z.c[tg] != 2 ? "cap" : z.c[tg] == 2 && z.libs(tg).count == 1 ? "atari" : "net" } else { key = got > 0 ? "eat" : why == "conn" ? "conn" : "ext" }
                self.note = self.t("hc." + key); self.mark = r
            }
            self.bump()
        }
    }
    private func gameHint() {
        note = t("think"); waiting = true; bump(); let q = b.clone(), c = turn, h = past
        think({ $0.genmove(q, c, 3, GoCtl.KOMI, h) }) { r in
            self.waiting = false
            if r.move == 0 { self.note = self.t("hg.pass") } else { let (got, why) = self.reason(r.move, self.turn); self.note = self.t("hg." + why).replacingOccurrences(of: "{n}", with: "\(got)"); self.mark = r.move }
            self.bump()
        }
    }
    /// who is ahead, about how much
    func estimate() {
        if phase != "play" || busy || waiting || isProblem { return }
        if own != nil { own = nil; note = ""; bump(); return }
        note = t("counting"); waiting = true; bump(); let q = b.clone(), c = turn
        think({ $0.think(q, c, q.n == 9 ? 2500 : 1600, GoCtl.KOMI, ms: 3500).own }) { o in
            self.waiting = false; self.own = o.map { $0 > 0.45 ? 1 : $0 < -0.45 ? 2 : 0 }
            let e = ((o.reduce(0, +) - GoCtl.KOMI) * 2 + 0.5).rounded(.down) / 2, side = self.t(e > 0 ? "black" : "white")
            self.note = self.t("lead2").replacingOccurrences(of: "{c}", with: ["ru", "uz"].contains(self.app.lang) ? side.lowercased() : side).replacingOccurrences(of: "{x}", with: self.num(abs(e))); self.bump()
        }
    }
    override func undo() {
        if !canUndo { return }
        snd("u"); if isProblem { retry(); return }
        stopAi(); round += 1; waiting = false; phase = "play"; moves.removeLast()
        if mode == "ai" { while !moves.isEmpty && (moves.count % 2 == 1 ? 2 : 1) != me { moves.removeLast() } }
        sync(); gone = []; animAt = 0; mark = 0; own = nil; dead = nil; note = ""; keep(); aiTurn()
    }

    // ---------- a game with a neighbour ----------
    private var agreed = false, oppAgreed = false
    /// grows when the players return from counting to playing
    private var epoch = 0, resignedBy = 0
    var hasAgreed: Bool { agreed }
    override var netSize: Int { setSize }
    override func netInfo(_ n: Int, _ dif: Int) -> String { "\(n)×\(n)" }
    override func netSetup(_ round: Int, _ done: @escaping (Dict) -> Void) { done(["n": setSize, "side": round % 2 == 0 ? setSide : 3 - setSide]) }
    override func netStart(_ s: Dict, _ host: Bool) {
        begin("net"); n = s.int("n", 9); let x = s.int("side", 1); me = host ? x : 3 - x; epoch = 0; resignedBy = 0; agreed = false; oppAgreed = false
        sync(); bump(); app.show(.game); app.net.loaded()
    }
    override func netGo() { bump() }
    private var deadKey: String { (dead ?? []).sorted().map(String.init).joined(separator: ",") }
    private func sendDead() { agreed = false; oppAgreed = false; if mode == "net" && app.net.on { app.net.send("dead", ["d": deadKey]) } }
    override func netState() {
        app.net.send("st", ["e": epoch, "mv": moves, "rs": resignedBy, "fin": phase == "end" && resignedBy == 0 ? 1 : 0])
        if phase == "count" && dead != nil && app.net.isHost { sendDead() }
    }
    override func netShow() { if phase == "end" { finish(resignedBy > 0 ? 3 - resignedBy : recount().diff > 0 ? 1 : 2, resignedBy > 0) } }
    override func netMsg(_ t: String, _ j: Dict) {
        switch t {
        case "mv":
            if j.int("n", -1) != moves.count || phase != "play" || turn == me { app.net.send("ask"); return }
            let v = j.int("v"); if v != 0 && (v < 0 || v >= b.size || !b.legal(v, turn)) { app.net.send("ask"); return }
            let h = j.str("h"); put(v); if "\(b.hash())" != h { app.net.send("ask") }
        case "ask": netState()
        case "st":
            let e = j.int("e"), l = j.ints("mv")
            if phase != "end" && (e > epoch || (e == epoch && (l.count > moves.count || (l.count == moves.count && l != moves && !app.net.isHost)))) {
                stopAi(); epoch = e; moves = l; phase = "play"; own = nil; dead = nil; note = ""; gone = []; sync()
                if b.passes > 1 { count() } else { bump() }
            }
            if j.int("rs") > 0 && phase != "end" { finish(3 - j.int("rs"), true) }
            else if j.int("fin") == 1 && phase == "count" && agreed { finish(recount().diff > 0 ? 1 : 2, false) }
        case "dead": if phase == "count" { stopAi(); agreed = false; oppAgreed = false; dead = Set(j.str("d").split(separator: ",").compactMap { Int($0) }); recount(); bump() }
        case "fin": if phase == "count" && j.str("d") == deadKey && dead != nil { oppAgreed = true; if agreed { finish(recount().diff > 0 ? 1 : 2, false) } else { bump() } }
        case "on": if phase == "count" && j.int("e") > epoch { epoch = j.int("e"); stopAi(); resumePlay() }
        case "rs": if phase != "end" { finish(me, true) }
        default: break
        }
    }
    override func netLeft() { stopAi(); app.dlg = Dlg(title: app.t("netLeft"), buttons: [DlgBtn(app.t("netExit"), true) { self.app.quitNet() }]) }

    override func relabel() { note = "" }
    override func title() -> String {
        switch mode {
        case "tut": return "\(t("learn")) \(lesson + 1)/\(GoCtl.LESSONS.count)"
        case "day": return dayName() + ", " + t("dt", tier - 1).lowercased()
        case "tsu": return t("m", 2) + ": " + t("dt", tier - 1).lowercased()
        case "net": return "\(n)×\(n), " + app.t("netTitle").lowercased()
        default: return "\(n)×\(n)" + (mode == "ai" ? ", " + t("d", level - 1).lowercased() : "")
        }
    }
    func player(_ c: Int) -> String { mode == "net" ? (c == me ? t("you") : app.net.opp) : mode == "ai" ? t(c == me ? "you" : "ai") : t(c == 1 ? "black" : "white") }
    func message() -> String {
        if mode == "tut" { return t("tut", lesson) }
        if isProblem { return phase == "end" ? t(kind == "c" ? "okC" : "okS") : phase == "fail" ? t(kind == "c" ? "failC" : "failS") : !note.isEmpty ? note : t(kind == "c" ? "taskC" : "taskS") }
        if phase == "count" && mode == "net" && dead != nil { return t("count") + (agreed ? " " + app.t("goWait") : oppAgreed ? " " + app.t("goAgreed") : "") }
        if phase == "count" { return t(dead != nil ? "count" : "counting") }
        if phase == "play" { return busy ? (mode == "net" ? app.t("oppTurn") : t("think")) : !note.isEmpty ? note : t(versus ? "turnY" : turn == 1 ? "turnB" : "turnW") }
        return ""
    }
}
