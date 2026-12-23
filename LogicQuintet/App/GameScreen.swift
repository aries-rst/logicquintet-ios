import SwiftUI

struct GameScreen: View {
    @ObservedObject var app: App; let g: GameCtl; let p: Pal
    var body: some View {
        GeometryReader { geo in
            ZStack {
                VStack(spacing: 0) {
                    TopBar(g.title(), p) { IconBtn(Ic.BACK, g.t("back"), p) { app.back() }; IconBtn(Ic.HOME, app.t("menu"), p) { app.show(.menu) } } right: { SoundBtn(app: app, p: p); IconBtn(Ic.RULES, g.t("rules"), p) { g.showRules() } }
                    info
                    if let q = g as? PuzzleCtl, g.mode == "race", app.net.on { RaceBar(app: app, g: q, p: p) }
                    board(geo.size).frame(maxWidth: .infinity, maxHeight: .infinity).zIndex(1)
                    Gap(8)
                    VStack(spacing: 0) { message }.frame(maxWidth: .infinity).frame(height: 136)
                    Gap(8)
                    HStack(spacing: 6) { tools }
                }.padding(.horizontal, 10).padding(.vertical, 6).frame(maxWidth: 640)
                if g.mode == "race" && app.net.count > 0 { CountDown(app: app, p: p) }
            }.frame(width: geo.size.width, height: geo.size.height).coordinateSpace(name: "game")
        }
    }
    @ViewBuilder private func board(_ full: CGSize) -> some View {
        if let q = g as? WellsCtl { WellsBoard(g: q, p: p, at: nowMs()) } else if let q = g as? PadishahCtl { PadishahBoard(g: q, p: p, at: nowMs()) } else if let q = g as? MosaicCtl { MosaicBoard(g: q, p: p, at: nowMs()) }
        else if let q = g as? SudokuCtl { SudokuBoard(g: q, p: p, at: nowMs(), full: full) } else if let q = g as? GoCtl { GoBoardView(g: q, p: p, at: nowMs()) }
    }
    @ViewBuilder private var tools: some View {
        let play = g.mode != "tut"
        if let q = g as? SudokuCtl {
            Tool(Ic.UNDO, g.t("undo"), p, q.canUndo) { q.undo() }; Tool(Ic.REDO, g.t("redo"), p, q.canRedo) { q.redo() }
            Tool(Ic.CLEAR, g.t("erase"), p, q.canErase) { q.erase() }; Tool(Ic.PEN, g.t("note"), p, play && !q.won, q.note && play) { q.flipNote() }
        } else if let q = g as? PuzzleCtl {
            Tool(Ic.UNDO, g.t("undo"), p, q.canUndo) { q.undo() }; Tool(Ic.REDO, g.t("redo"), p, q.canRedo) { q.redo() }; Tool(Ic.CLEAR, g.t("clear"), p, q.hasMarks) { q.clear() }
        } else if let q = g as? GoCtl {
            Tool(Ic.UNDO, g.t("undo"), p, q.canUndo) { q.undo() }
            if !q.isProblem && play {
                Tool(Ic.PASS, g.t("pass"), p, q.ready) { q.pass() }; if g.mode != "net" { Tool(Ic.EST, g.t("est"), p, q.ready, q.own != nil && q.phase == "play") { q.estimate() } }
                Tool(Ic.FLAG, g.t("resign"), p, q.phase == "play") { q.resign() }
            }
        }
        if g.mode != "race" && g.mode != "net" { Tool(Ic.HINT, g.t("hint"), p, play && ((g as? GoCtl)?.ready ?? !((g as? PuzzleCtl)?.won ?? false))) { g.hint() } }
    }
    @ViewBuilder private var info: some View {
        if let q = g as? GoCtl {
            HStack(spacing: 8) {
                ForEach([1, 2], id: \.self) { c in
                    HStack(spacing: 8) {
                        Img.get(c == 1 ? "bowl_black" : "bowl_white").resizable().scaledToFit().frame(width: 32, height: 32)
                        VStack(alignment: .leading, spacing: 0) { Txt(q.player(c), 15, p.ink, .bold, lines: 1); Txt(g.t("cap") + "\(q.b.cap[c])", 12, p.mute, lines: 1) }
                        Spacer(minLength: 0)
                    }.padding(.horizontal, 10).frame(height: 48).card(p.night2, 12).edge(q.phase == "play" && q.turn == c ? p.gold : .clear, 12)
                }
            }.padding(.vertical, 4)
        } else if let q = g as? PuzzleCtl {
            let sam = q is SudokuCtl && q.n == 21
            HStack(spacing: 6) {
                HStack(spacing: 6) {
                    if q is WellsCtl { Img.get("well").resizable().frame(width: 26, height: 26) } else if q is PadishahCtl { Img.get("shah").resizable().frame(width: 28, height: 28) } else if q is MosaicCtl { Color(0xFF2458B8).frame(width: 20, height: 20).cornerRadius(3) }
                    if let x = q as? GridCtl { Txt("\(x.placed) / \(x.total)", 16, p.ink, .bold) } else if let x = q as? SudokuCtl { Txt(g.t("left") + ": \(x.left)", 16, p.ink, .bold) }
                }.start()
                if sam { MiniMap(g: q as! SudokuCtl, p: p, at: nowMs()) }
                Txt(q.mode == "tut" ? "" : clock(q.sec), 16, p.ink, .bold).monospacedDigit().frame(maxWidth: .infinity, alignment: .trailing)
            }.padding(.horizontal, 4).frame(height: sam ? 62 : 34)
        }
    }
    @ViewBuilder private var message: some View {
        if let q = g as? GoCtl {
            let x = q.message()
            if !x.isEmpty { note(x) {
                if g.mode == "tut" { if q.lessonDone { small(g.t("nxt"), true) { g.snd("b"); q.nextLesson() } } }
                else if q.isProblem {
                    if q.phase == "fail" { small(g.t("retry"), true) { g.snd("b"); q.retry() } }
                    if q.phase == "end" { small(g.t("next"), true) { q.nextProblem() }; small(g.t("home"), false) { app.afterGame { app.show(.home) } } }
                } else if q.phase == "count" && q.dead != nil { if !q.hasAgreed { small(g.t("docount"), true) { q.endCount() } }; small(g.t("goon"), false) { q.playOn() } }
            } }
        } else if let q = g as? SudokuCtl {
            if let st = q.steps { note(q.text()) {
                if g.mode != "tut" {
                    if q.at < st.count - 1 { small("\(g.t("nxt")) (\(q.at + 1)/\(st.count))", true) { g.snd("b"); q.nextStep() } } else { small(g.t(q.isMistake ? "fix" : "put"), true) { q.applyHint() } }
                    small(g.t("hide"), false) { q.closeHint() }
                }
            } }
            if !q.won && (q.steps == nil || g.mode == "tut") {
                if g.mode == "tut" { Gap(6) }
                Pad(g: q, p: p, at: nowMs())
                if q.steps == nil { Gap(6); if q.note { small(g.t("fillN"), false) { q.fillNotes() } } else { how(g.t("how")) } }
            }
        } else if let q = g as? GridCtl {
            if let h = q.shown { note(h.text) { if g.mode != "tut" { small(g.t(h.err ? "fix" : "put"), true) { q.applyHint() }; small(g.t("hide"), false) { q.closeHint() } } } }
            else if !q.won {
                if let m = q as? MosaicCtl { Seg([(1, "■  " + g.t("bf")), (2, "✕  " + g.t("bx"))], m.brush, p) { g.snd("b"); m.brush = $0 } }
                how(g.t("how"))
            }
        }
    }
    private func how(_ x: String) -> some View { Txt(x, 14, p.mute, align: .center, lines: 3).minimumScaleFactor(0.8) }
    private func small(_ x: String, _ primary: Bool, _ f: @escaping () -> Void) -> some View { Btn(x, p, primary ? p.turq : p.line, primary ? p.onTurq : p.ink, min: 42, wide: false, f) }
    private func note<V: View>(_ x: String, @ViewBuilder _ buttons: () -> V) -> some View {
        VStack(spacing: 6) { Fit { Txt(x, 15, p.ink, align: .center).frame(maxWidth: .infinity) }; HStack(spacing: 8) { buttons() } }.padding(10).frame(maxWidth: .infinity).card(p.night2)
    }
}

/// the five boards of a samurai: tap to switch
private struct MiniMap: View {
    let g: SudokuCtl; let p: Pal; let at: Int
    var body: some View {
        ZStack(alignment: .topLeading) { ForEach([0, 1, 3, 4, 2], id: \.self) { i in cell(i) } }.frame(width: 62, height: 62, alignment: .topLeading)
    }
    @ViewBuilder private func cell(_ i: Int) -> some View {
        if let q = g.p {
            let at: [(CGFloat, CGFloat)] = [(0, 0), (0, 36), (18, 18), (36, 0), (36, 36)], on = g.view == i, done = q.t.grids[i].allSatisfy { Sudoku.dig(g.s[$0]) == q.sol[$0] }
            (on ? p.gold : done ? p.turq : Color(0xFFE6D5AB)).frame(width: 26, height: 26).card(.clear, 5).edge(on ? .white : p.night, 5).contentShape(Rectangle()).onTapGesture { g.snd("b"); g.showGrid(i) }.offset(x: at[i].1, y: at[i].0)
        }
    }
}

private let NOTE_BG = Color(0xFFCFD9DE), NOTE_FG = Color(0xFF24333D)
/// digits 1..9 with the number of missing ones
private struct Pad: View {
    let g: SudokuCtl; let p: Pal; let at: Int
    var body: some View {
        HStack(spacing: 4) { ForEach(1..<10) { d in
            let left = g.missing(d), fg = g.note ? NOTE_FG : p.onSand
            Tap(left > 0 || g.note, low: 0.28, { g.enter(d) }) { VStack(spacing: 0) { Txt("\(d)", g.note ? 19 : 24, fg, .heavy); Txt(left > 0 ? "\(left)" : " ", 11, fg) }.frame(maxWidth: .infinity).frame(height: 52).card(g.note ? NOTE_BG : p.sand, 10) }
        } }
    }
}
/// the square window with digits next to the chosen cell
struct DigitWindow: View {
    static let w: CGFloat = 182, h: CGFloat = 221
    let g: SudokuCtl; let p: Pal; let at: Int
    var body: some View {
        let v = g.s[g.sel], dg = Sudoku.dig(v)
        VStack(spacing: 5) {
            ForEach(0..<3) { r in HStack(spacing: 5) { ForEach(1..<4) { c in
                let d = r * 3 + c, has = g.note ? v > 9 && (v - 10) >> (d - 1) & 1 == 1 : dg == d, on = g.note ? dg == 0 : dg == d || g.missing(d) > 0
                key("\(d)", 48, has ? (g.note ? p.turq : p.gold) : g.note ? NOTE_BG : p.sand, g.note ? NOTE_FG : p.onSand, g.note ? 20 : 25, on) { g.enter(d) }
            } } }
            HStack(spacing: 5) { key(g.t("note"), 42, g.note ? NOTE_BG : p.night2, g.note ? NOTE_FG : p.ink, 13, true) { g.flipNote() }; key(g.t("erase"), 42, p.night2, p.ink, 13, g.canErase) { g.erase() } }
        }.padding(8).frame(width: DigitWindow.w, height: DigitWindow.h).card(Color(0xFF7A1F2D), 16).edge(p.gold, 16)
    }
    private func key(_ x: String, _ h: CGFloat, _ bg: Color, _ fg: Color, _ size: CGFloat, _ on: Bool, _ f: @escaping () -> Void) -> some View {
        Tap(on, low: 0.3, f) { Txt(x, size, fg, .heavy, align: .center, lines: 1).minimumScaleFactor(0.6).padding(.horizontal, 2).frame(maxWidth: .infinity).frame(height: h).card(bg, 10) }
    }
}

// ---------------- play nearby ----------------
struct NetScreen: View {
    @ObservedObject var app: App; let g: GameCtl; let p: Pal
    var body: some View {
        let net = app.net!, name = g.t("title") + ", " + g.netInfo(g.netSize, g.netLevel), text = app.t("netIntro") + " " + app.t(g is GoCtl ? "netGo" : "netRace")
        Scroll {
            TopBar(app.t("netTitle"), p) { IconBtn(Ic.BACK, g.t("back"), p) { app.back() } } right: { SoundBtn(app: app, p: p) }
            Hero(name: heroOf(g.id, g.netSize == 21), ratio: 2.8)
            Gap(12)
            Txt(name, 20, p.ink, .bold).start(name); Txt(text, 15, p.mute).start(text).padding(.vertical, 8)
            switch net.lobby {
            case .idle:
                Btn((app.canHost ? "" : "⭐ ") + app.t("netCreate"), p, p.turq, p.onTurq) { app.snd("b"); if app.canHost { net.host() } else { app.show(.premium) } }
                Gap(8); Btn(app.t("netFind"), p) { app.snd("b"); net.search() }
                let how = app.t(app.canHost ? "netHow" : "premNeedHost"); Txt(how, 14, p.mute).start(how).padding(.top, 10)
            case .hosting: state("netWaiting"); cancel
            case .searching:
                state("netSearching")
                if net.found.isEmpty { Txt(app.t("netNone"), 14, p.mute, align: .center).padding(.bottom, 12) }
                ForEach(net.found, id: \.id) { f in found(f) }
                cancel
            default: state("netConnecting"); cancel
            }
        }
    }
    private func state(_ k: String) -> some View { Txt(app.t(k), 18, p.ink, align: .center).frame(maxWidth: .infinity).padding(.vertical, 18) }
    private var cancel: some View { Btn(app.t("cancel"), p) { app.net.leave() } }
    private func found(_ f: FoundGame) -> some View {
        let q = app.games.first { $0.id == f.game }!
        return HStack { VStack(alignment: .leading, spacing: 2) { Txt(f.name, 16, p.ink, .bold); Txt(q.t("title") + ", " + q.netInfo(f.n, f.dif), 14, p.mute) }.start(); Btn(app.t("netJoin"), p, p.turq, p.onTurq, min: 46, wide: false) { app.snd("b"); app.net.join(f) } }.padding(12).card(p.night2).padding(.bottom, 8)
    }
}
/// hides the board until both phones are ready, then 3, 2, 1
struct CountDown: View {
    @ObservedObject var app: App; let p: Pal
    var body: some View { let k = app.net.count; ZStack { p.night.ignoresSafeArea(); VStack(spacing: 12) { Txt(app.net.opp, 18, p.mute); Txt(k > 3 ? app.t("netReady") : "\(k)", k > 3 ? 22 : 96, p.gold, .heavy, align: .center) }.padding(20) }.contentShape(Rectangle()).onTapGesture {} }
}
/// the opponent's progress in a race
struct RaceBar: View {
    @ObservedObject var app: App; let g: PuzzleCtl; let p: Pal
    var body: some View { HStack(spacing: 8) { Txt(app.net.opp, 13, p.mute, lines: 1).frame(maxWidth: 130).fixedSize(); GeometryReader { z in ZStack(alignment: .leading) { p.line; p.gold.frame(width: z.size.width * CGFloat(g.oppPart) / 100) } }.frame(height: 8).cornerRadius(4); Txt("\(g.oppPart)%", 13, p.ink, .bold) }.padding(4) }
}
struct PremiumScreen: View {
    @ObservedObject var app: App; let p: Pal
    var body: some View {
        let pr = app.premium!
        Scroll {
            TopBar("⭐ " + app.t("premBtn"), p) { IconBtn(Ic.BACK, app.t("menu"), p) { app.back() } } right: { Color.clear.frame(width: 46) }
            Gap(12); Txt(app.t("premBody"), 17, p.ink).lineSpacing(5).start(app.t("premBody")).padding(18).card(p.night2, 18); Gap(14)
            if pr.active { Txt("⭐ " + app.t("premActive"), 18, p.gold, .bold) } else {
                Btn(pr.price.map { app.t("premBuy").replacingOccurrences(of: "{p}", with: $0) } ?? app.t("premBuy0"), p, p.gold, p.onSand) { app.snd("b"); pr.buy() }
                    .opacity(pr.busy ? 0.45 : 1).overlay { if pr.busy { ProgressView().tint(p.ink) } }.allowsHitTesting(!pr.busy)
                Gap(8); Btn(app.t("premRestore"), p) { app.snd("b"); pr.restore() }.opacity(pr.busy ? 0.45 : 1).allowsHitTesting(!pr.busy)
            }
            LegalLinks(app: app, p: p)
        }
    }
}
