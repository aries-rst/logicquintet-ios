import Foundation
#if canImport(UIKit)
import SwiftUI
import UIKit
#endif

enum Page { case splash, menu, home, game, calendar, settings, collection, net, premium }

struct DlgBtn {
    var text: String; var primary = false; var stay = false; var run: () -> Void = {}
    init(_ text: String, _ primary: Bool = false, stay: Bool = false, _ run: @escaping () -> Void = {}) { self.text = text; self.primary = primary; self.stay = stay; self.run = run }
}
struct Dlg {
    var title: String; var body = ""; var items: [String] = []; var pic: UIImage?; var score: [(String, String)] = []; var buttons: [DlgBtn]; var cancelable = false
}

/// The whole application state; the screens only read it and call its functions. Any change redraws the screen.
final class App: ObservableObject {
    let store = Store(), texts = Texts(), banks = Banks()
    private(set) var audio: Audio!, premium: Premium!, net: Net!
    private(set) var games: [GameCtl] = []
    private(set) var game: GameCtl!

    private(set) var lang = "en"
    private(set) var screen = Page.splash
    var dlg: Dlg? { didSet { changed() } }
    /// the music and sound panel is open
    var panel = false { didSet { changed() } }
    /// the list of languages is open
    var langList = false { didSet { changed() } }
    /// a board is being prepared
    private(set) var busy = false
    /// start time of the festive particles, 0 = none
    private(set) var fx = 0
    private(set) var toastText: String?
    private var front = false
    /// the name other phones see
    var phone = "iPhone"
    /// hosting is a part of Premium; while the ads are off (testing) it is open to everyone
    var canHost: Bool { premium.active || !AdManager.ADS_ENABLED }

    init(radio: ((App, RadioEvents) -> Radio)? = nil) {
        lang = Langs.known(store.get("lang")) ?? Langs.ofPhone(); texts.lang = lang
        audio = Audio(self, store); premium = Premium(self)
        games = [WellsCtl(self), PadishahCtl(self), MosaicCtl(self), SudokuCtl(self), GoCtl(self)]; game = games[0]
        net = Net(self, radio ?? { NearbyRadio($0, $1) })
        phone = String(deviceName().replacingOccurrences(of: "|", with: " ").prefix(24))
    }
    func changed() { objectWillChange.send() }

    func t(_ k: String) -> String { texts.get("app", k) }
    func setLanguage(_ l: String) {
        langList = false
        if l == lang { return }
        texts.lang = l; lang = l; store.put("lang", l); for g in games { g.relabel() }; changed()
    }
    func snd(_ k: String) { audio.play(game.id, k) }

    func show(_ s: Page) {
        if screen == .game && s != .game {
            if net.on { dlg = Dlg(title: t("netLeaveQ"), buttons: [DlgBtn(t("netStay"), true), DlgBtn(t("netExit")) { self.quitNet(s) }], cancelable: true); return }
            game.leave()
        }
        screen = s; panel = false; langList = false
    }
    func openGame(_ g: GameCtl) { game = g; audio.setTrack(g.id); snd("b"); show(.home) }

    /// leaves the match with the other phone
    func quitNet(_ to: Page = .home) { net.leave(); dlg = nil; show(to) }
    /// the host may play another game than the one opened here
    func enterNet(_ id: String) { if let g = games.first(where: { $0.id == id }), g !== game { game = g; audio.setTrack(id) } }

    func back() {
        if let d = dlg { if d.cancelable { dlg = nil }; return }
        if langList { langList = false; return }
        if panel { panel = false; return }
        switch screen {
        case .game, .calendar, .settings, .collection: show(.home)
        case .net: net.leave(); show(.home)
        case .home, .premium: show(.menu)
        default: break
        }
    }

    /// heavy work off the main thread, then `done` on it
    func work<T>(_ job: @escaping () -> T, _ done: @escaping (T) -> Void) {
        if busy { return }
        busy = true; changed()
        DispatchQueue.global(qos: .userInitiated).async { let r = job(); DispatchQueue.main.async { self.busy = false; self.changed(); done(r) } }
    }
    func later(_ ms: Int, _ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(ms), execute: f) }
    func celebrate() { let t = nowMs(); fx = t; changed(); later(4300) { if self.fx == t { self.fx = 0; self.changed() } } }
    func toast(_ s: String) { toastText = s; changed(); later(2500) { if self.toastText == s { self.toastText = nil; self.changed() } } }

    /// the first hint in a game is free, the next ones are for a rewarded ad (while ads are off all are free)
    func hintGate(_ used: Int, _ f: @escaping () -> Void) { if used == 0 { f() } else { AdManager.showRewarded(f) } }
    /// leaving a finished game: the only place for an interstitial
    func afterGame(_ f: @escaping () -> Void) { AdManager.showInterstitial(f) }

    func onFront(_ v: Bool) { front = v; audio.onFront(v); if !v { save() } }
    func save() { if screen == .game { game.keep() } }
    func tick() { if front && screen == .game { if dlg == nil { game.tick() }; changed() } }
}
