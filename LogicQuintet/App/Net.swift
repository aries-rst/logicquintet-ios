import Foundation

/// What the connection must be able to do; NearbyRadio is the real one.
protocol Radio: AnyObject {
    func host(_ name: String)
    func search()
    func connect(_ id: String, _ name: String)
    func answer(_ id: String, _ accept: Bool)
    func send(_ data: Data)
    func stopLooking()
    func stop()
}
protocol RadioEvents: AnyObject {
    func onFound(_ id: String, _ name: String)
    func onGone(_ id: String)
    /// another phone wants to connect; both phones show the same code
    func onAsk(_ id: String, _ name: String, _ code: String)
    func onConnected()
    func onRefused()
    func onDisconnected()
    func onText(_ data: Data)
    func onFail()
}
enum Lobby { case idle, hosting, searching, connecting, connected }
struct FoundGame { let id: String; let uid: String; let game: String; let n: Int; let dif: Int; let name: String }

/// "Play nearby" for two iPhones. Puzzles are a race on the same board, Go is an ordinary game.
/// Every message carries the round number, so late messages of a finished round are dropped.
/// After a lost connection both phones look for each other again and send their whole state.
final class Net: RadioEvents {
    static let PROTO = 1
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    private static let TAG = "LQ1"
    private unowned let app: App
    private let radioOf: (App, RadioEvents) -> Radio
    private lazy var radio: Radio = radioOf(app, self)
    init(_ app: App, _ radioOf: @escaping (App, RadioEvents) -> Radio) { self.app = app; self.radioOf = radioOf }

    private(set) var lobby = Lobby.idle { didSet { app.changed() } }
    private(set) var found = [FoundGame]() { didSet { app.changed() } }
    /// before a race: 4 = waiting for the other phone, 3..1 = countdown, 0 = playing
    private(set) var count = 0 { didSet { app.changed() } }
    private(set) var isHost = false, opp = "", started = false, reconnecting = false
    /// a repeated connection is being set up, other finds of the same phone are ignored
    private var linking = false
    private var uid = "", round = 0, mine = false, theirs = false
    /// round -> did I win it
    private var results = [Int: Bool]()
    /// a match is going on, also while the connection is being restored
    var on: Bool { lobby == .connected }

    // ---------- lobby ----------
    private func reset() { reconnecting = false; linking = false; started = false; mine = false; theirs = false; count = 0; round = 0; results = [:]; found = []; opp = "" }
    func host() { radio.stop(); reset(); isHost = true; uid = String(UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "").prefix(12)); lobby = .hosting; advertise() }
    private func advertise() { let g = app.game!; radio.host([Net.TAG, uid, g.id, "\(g.netSize)", "\(g.netLevel)", app.phone].joined(separator: "|")) }
    func search() { radio.stop(); reset(); isHost = false; uid = ""; lobby = .searching; radio.search() }
    func join(_ f: FoundGame) { uid = f.uid; opp = f.name; lobby = .connecting; radio.stopLooking(); radio.connect(f.id, app.phone) }

    /// tells the other phone and closes everything
    func leave() {
        if lobby == .idle { return }
        let was = lobby, id = uid; if was == .connected && !reconnecting { send("bye") }
        lobby = .idle; reset()
        if was == .connected { app.later(300) { if self.uid == id && self.lobby == .idle { self.radio.stop() } } } else { radio.stop() }
    }

    // ---------- connection ----------
    private func parse(_ id: String, _ name: String) -> FoundGame? {
        let p = name.split(separator: "|", maxSplits: 5, omittingEmptySubsequences: false).map(String.init)
        guard p.count == 6, p[0] == Net.TAG, app.games.contains(where: { $0.id == p[2] }), let n = Int(p[3]), let d = Int(p[4]) else { return nil }
        return FoundGame(id: id, uid: p[1], game: p[2], n: n, dif: d, name: p[5])
    }
    func onFound(_ id: String, _ name: String) {
        guard let f = parse(id, name) else { return }
        if reconnecting { if f.uid == uid && !linking { linking = true; radio.stopLooking(); radio.connect(id, app.phone) }; return }
        found = found.filter { $0.uid != f.uid && $0.id != id } + [f]
    }
    func onGone(_ id: String) { found = found.filter { $0.id != id } }
    func onAsk(_ id: String, _ name: String, _ code: String) {
        if reconnecting { radio.answer(id, true); return }
        let text = app.t("netCode").replacingOccurrences(of: "{c}", with: code)
        if !isHost { app.dlg = Dlg(title: text, buttons: [DlgBtn(app.t("ok"), true)], cancelable: true); return }
        if lobby != .hosting { radio.answer(id, false); return }
        app.snd("h")
        app.dlg = Dlg(title: app.t("netIncoming").replacingOccurrences(of: "{p}", with: name), body: text, buttons: [
            DlgBtn(app.t("netAccept"), true) { if self.lobby == .hosting { self.opp = name; self.lobby = .connecting; self.radio.answer(id, true) } },
            DlgBtn(app.t("netReject")) { self.radio.answer(id, false) }])
    }
    func onConnected() {
        radio.stopLooking(); linking = false
        lobby = .connected
        if !isHost { send("hello", ["proto": Net.PROTO, "ver": Net.version, "name": app.phone, "uid": reconnecting ? uid : ""]) }
    }
    func onRefused() {
        linking = false
        if reconnecting { retry(); return }
        if lobby != .connecting { return }
        if isHost { lobby = .hosting; advertise() } else { app.dlg = nil; app.toast(app.t("netFail")); search() }
    }
    func onFail() { linking = false; if reconnecting { retry(); return }; if lobby != .idle { app.toast(app.t("netFail")); radio.stop(); lobby = .idle; reset() } }
    func onDisconnected() {
        if lobby != .connected { return }
        if round == 0 { app.toast(app.t("netFail")); lobby = .idle; reset(); return }
        reconnecting = true
        app.dlg = Dlg(title: app.t("netLost"), buttons: [DlgBtn(app.t("netExit")) { self.app.quitNet() }])
        look()
    }
    private func look() { if isHost { advertise() } else { radio.search() } }
    private func retry() { app.later(1500) { if self.reconnecting { self.radio.stopLooking(); self.look() } } }

    // ---------- messages ----------
    func send(_ t: String, _ fill: Dict = [:]) { var j = fill; j["t"] = t; j["r"] = round; post(j) }
    private func post(_ j: Dict) { if let d = try? JSONSerialization.data(withJSONObject: j) { radio.send(d) } }

    func onText(_ data: Data) {
        guard let j = (try? JSONSerialization.jsonObject(with: data)) as? Dict, lobby == .connected else { return }
        let t = j.str("t")
        switch t {
        case "hello": hello(j)
        case "ver": app.toast(app.t("netVersion")); radio.stop(); lobby = .idle; reset(); app.dlg = nil
        case "bye": radio.stop(); lobby = .idle; reset(); app.game.netLeft()
        case "start": if !isHost { begin(j) }
        case "back": if !isHost { restored() }
        default:
            if j.int("r") != round { return }
            if t == "rdy" { if started { send("go"); app.game.netState() } else { theirs = true; tryGo() } }
            else if t == "go" { if !started { go() } }
            else { app.game.netMsg(t, j) }
        }
    }
    private func hello(_ j: Dict) {
        if !isHost { return }
        if j.int("proto") != Net.PROTO || j.str("ver") != Net.version {
            send("ver"); app.toast(app.t("netVersion")); lobby = .idle; reset(); app.later(600) { if self.lobby == .idle { self.radio.stop() } }; return
        }
        if reconnecting { if j.str("uid") == uid { send("back"); restored() } else { radio.stop(); look() }; return }
        opp = j.str("name"); next()
    }
    private func restored() {
        reconnecting = false; app.dlg = nil
        if started { app.game.netState() } else if mine { if isHost { tryGo() } else { send("rdy") } }
        app.game.netShow()
    }

    // ---------- rounds ----------
    /// host: a new board or game in the same connection
    func next() {
        if !isHost { return }
        app.game.netSetup(round) { s in
            if !self.on { return }
            let j: Dict = ["t": "start", "r": self.round + 1, "game": self.app.game.id, "s": s]
            self.begin(j); self.post(j)
        }
    }
    private func begin(_ j: Dict) {
        round = j.int("r"); started = false; mine = false; theirs = false; app.dlg = nil
        app.enterNet(j.str("game")); count = app.game is PuzzleCtl ? 4 : 0
        app.game.netStart(j["s"] as? Dict ?? [:], isHost)
    }
    /// the board is on the screen
    func loaded() { mine = true; if isHost { tryGo() } else { send("rdy") } }
    private func tryGo() { if isHost && mine && theirs && !started { send("go"); go() } }
    private func go() { started = true; if count > 0 { countDown(3, round) } else { app.game.netGo() } }
    private func countDown(_ k: Int, _ r: Int) {
        if r != round || !on { return }
        count = k
        if k == 0 { app.game.netGo() } else { app.snd("b"); app.later(1000) { self.countDown(k - 1, r) } }
    }
    func report(_ won: Bool) { results[round] = won }
    func score() -> String { app.t("netScore").replacingOccurrences(of: "{x}", with: "\(results.values.filter { $0 }.count) : \(results.values.filter { !$0 }.count)") }
    /// buttons under a result
    func resultButtons() -> [DlgBtn] { (on && isHost ? [DlgBtn(app.t("netAgain"), true) { self.next() }] : []) + [DlgBtn(app.t("netExit")) { self.app.quitNet() }] }
    func waitText() -> String { on && !isHost ? app.t("netWaitHost") : "" }
}
