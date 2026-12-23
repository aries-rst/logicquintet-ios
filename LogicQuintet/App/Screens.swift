import SwiftUI

@main
struct LogicQuintetApp: SwiftUI.App {
    @StateObject private var app = App()
    @Environment(\.scenePhase) private var phase
    private let second = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    var body: some Scene {
        WindowGroup {
            Root(app: app).environment(\.layoutDirection, .leftToRight).preferredColorScheme(.dark).statusBarHidden(false)
                .onReceive(second) { _ in app.tick() }
                .onAppear { app.premium.start(); app.onFront(true); AdManager.start(app); Shots.run(app) }
        }.onChange(of: phase) { p in if p == .active { app.onFront(true); AdManager.start(app) } else { app.onFront(false) } }
    }
}
extension App {
    func share(_ text: String) {
        guard let vc = AdManager.topVC() else { return }
        let a = UIActivityViewController(activityItems: [text + "\nhttps://arestilabs.com"], applicationActivities: nil)
        a.popoverPresentationController?.sourceView = vc.view; vc.present(a, animated: true)
    }
    func openSite(_ page: String = "") { UIApplication.shared.open(URL(string: "https://arestilabs.com" + page)!) }
}

struct Root: View {
    @ObservedObject var app: App
    var body: some View {
        let top = app.screen == .menu || app.screen == .splash || app.screen == .premium, p = Pal.of(top ? "wells" : app.game.id)
        ZStack {
            Backdrop(p: p)
            screen(p)
            if app.panel { Color.black.opacity(0.001).ignoresSafeArea().onTapGesture { app.panel = false }; VStack { SoundPanel(app: app, p: p).padding(.top, 60); Spacer() } }
            if app.busy { Txt(app.t("wait"), 16, p.ink).padding(20).card(p.night2) }
            if app.langList { LangList(app: app, p: p) }
            if app.fx != 0 { Particles(app: app).ignoresSafeArea().allowsHitTesting(false) }
            if let d = app.dlg { DialogView(app: app, d: d, p: p) }
            if let t = app.toastText { VStack { Spacer(); Txt(t, 15, .white, align: .center).padding(14).card(Color(0xEE000000), 12).padding(24) }.allowsHitTesting(false) }
        }
    }
    @ViewBuilder private func screen(_ p: Pal) -> some View {
        switch app.screen {
        case .splash: Splash(app: app, p: p)
        case .menu: MenuScreen(app: app, p: p)
        case .home: HomeScreen(app: app, g: app.game, p: p)
        case .game: GameScreen(app: app, g: app.game, p: p)
        case .calendar: CalendarScreen(app: app, g: app.game, p: p)
        case .settings: SettingsScreen(app: app, g: app.game, p: p)
        case .collection: CollectionScreen(app: app, g: app.games[2] as! MosaicCtl, p: p)
        case .net: NetScreen(app: app, g: app.game, p: p)
        case .premium: PremiumScreen(app: app, p: p)
        }
    }
}
private struct Splash: View {
    @ObservedObject var app: App; let p: Pal
    var body: some View {
        VStack(spacing: 0) { Txt(app.t("brand"), 38, p.ink, .heavy, align: .center); Gap(8); Txt(app.t("pick"), 17, p.mute, align: .center); Gap(40); Txt(app.t("by"), 16, p.gold, .bold) }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle()).onTapGesture { app.show(.menu) }.onAppear { app.later(1500) { if app.screen == .splash { app.show(.menu) } } }
    }
}
private struct LangBtn: View {
    @ObservedObject var app: App; let p: Pal
    var body: some View { Tap({ app.snd("b"); app.panel = false; app.langList = true }) { Txt(Langs.short(app.lang), 16, p.ink, .bold).frame(width: 46, height: 46) }.accessibilityLabel("Language") }
}
/// all languages in two columns; every name is written in its own language
private struct LangList: View {
    @ObservedObject var app: App; let p: Pal
    var body: some View {
        ZStack {
            Color(0xCC071A2A).ignoresSafeArea().onTapGesture { app.langList = false }
            Fit { VStack(spacing: 8) { ForEach(0..<(Langs.all.count + 1) / 2, id: \.self) { r in HStack(spacing: 8) { cell(r * 2); if r * 2 + 1 < Langs.all.count { cell(r * 2 + 1) } else { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) } } } }.padding(14) }.card(p.night2, 22).frame(maxWidth: 440).padding(16)
        }
    }
    private func cell(_ i: Int) -> some View { let (c, n) = Langs.all[i], on = c == app.lang; return Btn(n, p, on ? p.gold : p.line, on ? p.onSand : p.ink, min: 48) { app.snd("b"); app.setLanguage(c) } }
}
struct Hero: View {
    let name: String; let ratio: CGFloat
    var body: some View { Color.clear.aspectRatio(ratio, contentMode: .fit).overlay(Img.get(name).resizable().scaledToFill()).clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous)) }
}

private struct MenuScreen: View {
    @ObservedObject var app: App; let p: Pal
    var body: some View {
        Scroll {
            HStack(spacing: 0) { VStack(alignment: .leading, spacing: 2) { Txt(app.t("brand"), 24, p.ink, .heavy); Txt(app.t("pick"), 14, p.mute) }.start(app.t("brand")); LangBtn(app: app, p: p); SoundBtn(app: app, p: p) }
            Gap(10)
            ForEach(app.games, id: \.id) { g in card(g).padding(.bottom, 10) }
            AdBanner(app: app)
            Btn("⭐ " + app.t(app.premium.active ? "premActive" : "premBtn"), p, app.premium.active ? p.night2 : p.gold, app.premium.active ? p.ink : p.onSand) { app.snd("b"); app.show(.premium) }
            Gap(8)
            if AdManager.privacyRequired { Btn(app.t("privacy"), p, min: 46) { AdManager.showPrivacy() }; Gap(8) }
            Btn(app.t("all"), p) { app.snd("b"); app.openSite() }
            LegalLinks(app: app, p: p)
        }
    }
    private func card(_ g: GameCtl) -> some View {
        let done = g.solved(Dates.today()), k = g.streak()
        return Tap({ app.openGame(g) }) {
            ZStack(alignment: .leading) {
                Color.clear.overlay(Img.get(heroOf(g.id)).resizable().scaledToFill())
                LinearGradient(colors: [Color(0xE60B2438), Color(0x660B2438), Color(0x000B2438)], startPoint: .leading, endPoint: .trailing)
                VStack(alignment: .leading, spacing: 2) { Txt(g.t("title"), 26, .white, .heavy); Txt(g.t("daily") + ": " + (done ? g.t("done") + " ✓" : g.dayInfo(Dates.today())), 14, done ? p.turq : Color(0xFFE6F0F4)) }.padding(16)
                if k > 0 { VStack { HStack { Spacer(); Txt("\(k) \(g.t("streak"))", 13, p.onSand, .bold).padding(.horizontal, 10).padding(.vertical, 4).background(p.gold).clipShape(Capsule()) }; Spacer() }.padding(10) }
            }.frame(height: 108).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }
}

/// the store rules ask for these links inside the app
struct LegalLinks: View {
    @ObservedObject var app: App; let p: Pal
    var body: some View { let x = Langs.legal[app.lang] ?? Langs.legal["en"]!; HStack(spacing: 20) { link(x.0, "/privacy"); link(x.1, "/terms") }.frame(maxWidth: .infinity).padding(.top, 6) }
    private func link(_ s: String, _ page: String) -> some View { Tap({ app.openSite(page) }) { Txt(s, 13, p.mute, align: .center).underline().padding(.vertical, 10) } }
}

private struct HomeScreen: View {
    @ObservedObject var app: App; let g: GameCtl; let p: Pal
    var body: some View {
        let e = Dates.today()
        Scroll {
            TopBar("", p) { IconBtn(Ic.BACK, app.t("menu"), p) { app.back() } } right: { LangBtn(app: app, p: p); SoundBtn(app: app, p: p); IconBtn(Ic.SETS, g.t("sets"), p) { app.snd("b"); app.show(.settings) } }
            Hero(name: heroOf(g.id, g is SudokuCtl && g.netSize == 21), ratio: 2.15)
            Gap(14)
            Txt(g.t("title"), 38, p.ink, .heavy).start(g.t("title")); Txt(g.t("lead"), 15, p.mute).start(g.t("lead")).padding(.top, 4).padding(.bottom, 16)
            HStack(spacing: 8) {
                Tap({ app.snd("b"); g.openDay(e) }) { VStack(alignment: Txt.isRtl(g.t("daily")) ? .trailing : .leading, spacing: 2) { Txt(g.t("daily"), 17, p.onTurq, .bold, lines: 1); Txt(Dates.name(e, app.lang) + ", " + g.dayInfo(e), 14, p.onTurq, lines: 1).minimumScaleFactor(0.8) }.start(g.t("daily")).padding(.horizontal, 16).frame(height: 66).card(p.turq) }
                Tap({ app.snd("b"); app.show(.calendar) }) { VStack(spacing: 0) { Txt("\(g.streak())", 24, p.ink, .bold); Txt(g.t("streak"), 13, p.ink, lines: 1).minimumScaleFactor(0.7) }.frame(width: 80, height: 66).card(p.night2) }
            }
            Gap(18)
            Txt(g.t("free"), 15, p.mute).start(g.t("free")); Gap(8)
            options
            Btn(g.t("play"), p, p.sand, p.onSand) { app.snd("b"); g.newFree() }
            Gap(8)
            HStack(spacing: 8) { if g.hasSaved() { Btn(g.t("cont"), p) { app.snd("b"); g.resumeSaved() } }; Btn(g.t("learn"), p) { app.snd("b"); g.tutorial() } }
            Gap(8); Btn(app.t("netTitle"), p) { app.snd("b"); app.show(.net) }
            if let m = g as? MosaicCtl { Gap(8); Btn("\(g.t("coll")): \(m.openedCount(10) + m.openedCount(15)) / 192", p) { app.snd("b"); app.show(.collection) } }
            AdBanner(app: app).padding(.top, 6)
        }
    }
    private func set(_ k: String) -> (Int) -> Void { { v in app.snd("b"); g.data.set(k, v); g.bump() } }
    private func lv(_ k: String) -> [(Int, String)] { g.tl(k).enumerated().map { ($0.offset + 1, $0.element) } }
    @ViewBuilder private var options: some View {
        if let m = g as? MosaicCtl { Seg([(10, "10×10"), (15, "15×15")], m.size, p, set("size")) }
        else if let s = g as? SudokuCtl { Seg([(9, g.t("mode9")), (21, g.t("mode21"))], s.size, p, set("size")); Seg(Array(lv("d").prefix(s.size == 21 ? 3 : 4)), s.netLevel, p, set("dif")) }
        else if let q = g as? PuzzleCtl { Seg((q is WellsCtl ? 5...9 : 6...9).map { ($0, "\($0)×\($0)") }, q.size, p, set("size")); Seg(lv("d"), q.level, p, set("dif")) }
        else if let o = g as? GoCtl {
            Seg(g.tl("m").enumerated().map { ($0.offset, $0.element) }, o.gm, p, set("gm"))
            if o.gm != 2 { Seg([(9, "9×9"), (13, "13×13")], o.setSize, p, set("size")) }
            if o.gm != 1 { Seg(lv(o.gm == 2 ? "dt" : "d"), o.setLevel, p, set("dif")) }
            if o.gm == 0 { Seg(lv("cl"), o.setSide, p, set("me")) }
        }
    }
}

private struct CalendarScreen: View {
    @ObservedObject var app: App; let g: GameCtl; let p: Pal
    @State private var ym = { let c = Dates.civil(Dates.today()); return c.0 * 12 + c.1 - 1 }()
    var body: some View {
        let today = Dates.today(), y = ym / 12, m = ym % 12 + 1, first = Dates.of(y, m, 1), next = Dates.of(y + m / 12, m % 12 + 1, 1), start = first - Dates.dow(first)
        Scroll {
            TopBar(g.t("daily"), p) { IconBtn(Ic.BACK, g.t("back"), p) { app.back() } } right: { SoundBtn(app: app, p: p) }
            HStack(spacing: 8) { num(g.streak(), "streakl"); num(g.solvedCount(), "solved") }.padding(.vertical, 14)
            TopBar(Dates.month(y, m, app.lang), p) { IconBtn(Ic.BACK, g.t("prev"), p) { ym -= 1 } } right: { IconBtn(Ic.NEXT, g.t("next"), p, next <= today) { ym += 1 } }
            HStack(spacing: 6) { ForEach(Array(Dates.weekdays(app.lang).enumerated()), id: \.0) { _, x in Txt(x, 13, p.mute, align: .center, lines: 1).frame(maxWidth: .infinity) } }.padding(.vertical, 6)
            ForEach(Array(stride(from: start, to: next, by: 7)), id: \.self) { w in
                HStack(spacing: 6) { ForEach(w..<w + 7, id: \.self) { d in cell(d, d >= first && d < next, d - first + 1, today) } }.padding(.bottom, 6)
            }
        }
    }
    private func num(_ v: Int, _ k: String) -> some View { VStack(alignment: .leading, spacing: 2) { Txt("\(v)", 26, p.ink, .bold); Txt(g.t(k), 14, p.mute) }.start().padding(14).card(p.night2) }
    @ViewBuilder private func cell(_ d: Int, _ inside: Bool, _ n: Int, _ today: Int) -> some View {
        if inside {
            let done = g.solved(d)
            Tap(d <= today, low: 0.35, { app.snd("b"); g.openDay(d) }) { Color.clear.aspectRatio(1, contentMode: .fit).overlay(Txt("\(n)", 16, done ? p.onTurq : p.ink, .semibold)).card(done ? p.turq : p.night2, 12).edge(d == today ? p.gold : .clear, 12, 3) }
        } else { Color.clear.aspectRatio(1, contentMode: .fit) }
    }
}

private struct SettingsScreen: View {
    @ObservedObject var app: App; let g: GameCtl; let p: Pal
    var body: some View {
        Scroll {
            TopBar(g.t("sets"), p) { IconBtn(Ic.BACK, g.t("back"), p) { app.back() } } right: { SoundBtn(app: app, p: p) }
            ForEach(g.switches, id: \.0) { k, x in
                let on = g.on(k)
                Tap({ app.snd("b"); g.flip(k) }) { HStack(spacing: 12) { Txt(g.t(x), 16, p.ink).start(g.t(x)); ZStack(alignment: on ? .trailing : .leading) { Capsule().fill(on ? Color(0xFF189A94) : p.line); Circle().fill(.white).frame(width: 20, height: 20).padding(4) }.frame(width: 48, height: 28) }.padding(.vertical, 16) }
            }
            Gap(12); Btn(g.t("rules"), p) { app.snd("b"); g.showRules() }
        }
    }
}

private struct CollectionScreen: View {
    @ObservedObject var app: App; let g: MosaicCtl; let p: Pal
    var body: some View {
        let info = g.t("cinf") + "\(g.openedCount(g.size)) / 96"
        Scroll {
            TopBar(g.t("coll"), p) { IconBtn(Ic.BACK, g.t("back"), p) { app.back() } } right: { SoundBtn(app: app, p: p) }
            Gap(8)
            Seg([(10, "10×10"), (15, "15×15")], g.size, p) { app.snd("b"); g.data.set("size", $0); g.bump() }
            Txt(info, 15, p.mute).start(info); Gap(8)
            LazyVGrid(columns: [GridItem](repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) { ForEach(0..<96, id: \.self) { i in cell(i) } }
        }
    }
    private func cell(_ i: Int) -> some View {
        let pic = g.opened(g.size, i) ? g.pic(i) : nil
        return Tap({ app.snd("b"); g.openPic(i) }) {
            Color.clear.aspectRatio(1, contentMode: .fit).overlay(Group { if let x = pic { Image(uiImage: x).resizable().scaledToFit().padding(6) } else { Txt("\(i + 1)", 16, p.mute, .bold) } }).card(pic != nil ? Color(0xFFF7EFDC) : p.night2, 12)
        }.accessibilityLabel(pic != nil ? g.picName(i) : "\(i + 1)")
    }
}

/// festive particles after a win: splashes in Wells, petals in Go, confetti elsewhere
private struct Particles: View {
    @ObservedObject var app: App
    private struct Bit { let x, y, vx, vy, s, a, w, f: CGFloat; let c: Int }
    var body: some View {
        let id = app.game.id, start = app.fx, up = id == "wells"
        let colors = (id == "wells" ? [0xFF5CC4F5, 0xFFBFE9FF, 0xFF2F9FE8] : id == "padishah" ? [0xFFF4B73F, 0xFFFFE08A, 0xFFC8372D, 0xFF3CC6C0] : id == "mosaic" ? [0xFF2458B8, 0xFFF3E7CB, 0xFF3CC6C0, 0xFFF4B73F] : id == "go" ? [0xFFF9BCCB, 0xFFF4AEBD, 0xFFFDE3E9] : [0xFF3CC6C0, 0xFFF4B73F, 0xFFE8674F, 0xFFFBF1D9] as [UInt32]).map { Color($0) }
        let bits = make(start, up, colors.count)
        TimelineView(.animation) { _ in frame(CGFloat(nowMs() - start) / 1000, bits, up, id == "go", colors) }
    }
    private func frame(_ k: CGFloat, _ bits: [Bit], _ up: Bool, _ petal: Bool, _ colors: [Color]) -> some View {
        Canvas { g, z in
            if k > 4.2 { return }
            var q = g; q.opacity = k > 3.2 ? Double(min(max(4.2 - k, 0), 1)) : 1
            for b in bits { draw(q, z, b, k, up, petal, colors[b.c]) }
        }
    }
    private func make(_ seed: Int, _ up: Bool, _ n: Int) -> [Bit] {
        let r = Rng(Int64(seed)); func f() -> CGFloat { CGFloat(r.next()) }
        return (0..<80).map { _ in
            let x = up ? 0.15 + f() * 0.7 : f(), y = up ? 0.55 + f() * 0.05 : -0.5 * f() - 0.03, vx = (f() - 0.5) * (up ? 180 : 72), vy = up ? -(300 + f() * 480) : 96 + f() * 144
            return Bit(x: x, y: y, vx: vx, vy: vy, s: 5 + f() * 8, a: f() * 360, w: (f() - 0.5) * 550, f: f() * 6.3, c: r.int(n))
        }
    }
    private func draw(_ g: GraphicsContext, _ z: CGSize, _ b: Bit, _ k: CGFloat, _ up: Bool, _ petal: Bool, _ c: Color) {
        let x = b.x * z.width + b.vx * k + (up ? 0 : sin(k * 2 + b.f) * 24), y = b.y * z.height + b.vy * k + (up ? 396 * k * k : 0), s = b.s
        if up { g.fill(Path(ellipseIn: CGRect(x: x - s * 0.45, y: y - s * 0.45, width: s * 0.9, height: s * 0.9)), with: .color(c)); return }
        var q = g; q.translateBy(x: x, y: y); q.rotate(by: .degrees(Double(b.a + b.w * k))); let h = max(abs(cos(k * 4 + b.f)), 0.15)
        if petal { q.fill(Path(ellipseIn: CGRect(x: -s * 0.6, y: -s * h, width: s * 1.2, height: s * 2 * h)), with: .color(c)) } else { q.fill(Path(CGRect(x: -s * 0.7, y: -s * 0.7 * h, width: s * 1.4, height: s * 1.4 * h)), with: .color(c)) }
    }
}
