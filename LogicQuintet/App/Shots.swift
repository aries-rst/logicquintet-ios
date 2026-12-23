import Foundation

/// Opens a chosen screen for the pictures made by the GitHub build: launch with "-shot sudoku_ru". Debug builds only.
enum Shots {
    #if DEBUG
    static let active = UserDefaults.standard.string(forKey: "shot") != nil
    #else
    static let active = false
    #endif
    static func run(_ app: App) {
        #if DEBUG
        guard let s = UserDefaults.standard.string(forKey: "shot") else { return }
        let x = s.split(separator: "_").map(String.init); if x.count != 2 { return }
        app.setLanguage(x[1]); app.show(.menu); if app.audio.musicOn { app.audio.toggle(true) }
        func open(_ i: Int, _ size: Int, _ dif: Int) { app.openGame(app.games[i]); app.games[i].data.set("size", size); app.games[i].data.set("dif", dif) }
        func ready(_ f: @escaping (PuzzleCtl) -> Void) { app.later(2500) { if let g = app.game as? PuzzleCtl { f(g) } } }
        /// a part of the solution, so that the board looks like a game in progress
        func some(_ g: PuzzleCtl, _ part: Double) { let r = Rng(7), f = g.fixed, q = g.solution; g.commit(g.s.indices.filter { f[$0] == 0 && r.next() < part }.map { ($0, g is SudokuCtl ? q[$0] : q[$0] == 1 ? 1 : 2) }) }
        switch x[0] {
        case "langs": app.langList = true
        case "home": open(4, 9, 1)
        case "premium": app.show(.premium)
        case "calendar": open(3, 9, 1); app.show(.calendar)
        case "net": open(1, 8, 2); app.show(.net)
        case "settings": open(3, 9, 1); app.show(.settings)
        case "collection": open(2, 10, 1); for i in 0..<40 { app.game.data.put("done", "10:\(i * 7 % 96)", 1) }; app.show(.collection)
        case "wells": open(0, 7, 2); app.game.newFree(); ready { some($0, 0.55) }
        case "padishah": open(1, 8, 2); app.game.newFree(); ready { some($0, 0.5); $0.hint() }
        case "mosaic": open(2, 15, 1); (app.game as! MosaicCtl).openPic(12); ready { some($0, 0.6) }
        case "picture": open(2, 10, 1); (app.game as! MosaicCtl).openPic(5); ready { some($0, 1.1); app.later(2300) { app.dlg = nil; app.later(900) { app.dlg = nil } } }
        case "sudoku": open(3, 9, 2); app.game.newFree(); ready { some($0, 0.35); let g = $0 as! SudokuCtl; g.tap((0..<81).first { $0 > 20 && g.s[g.grid[$0]] == 0 }!) }
        case "samurai": open(3, 21, 1); app.game.newFree(); ready { some($0, 0.5) }
        case "go":
            open(4, 9, 3); let g = app.game as! GoCtl; g.data.set("gm", 1); g.newFree()
            let mv = [(2, 6), (6, 2), (6, 6), (2, 2), (4, 2), (5, 3), (3, 3), (2, 3), (3, 4), (4, 3), (4, 4), (5, 4), (5, 5), (6, 5), (6, 4), (7, 5), (7, 4), (6, 3), (7, 6), (3, 2), (5, 2), (5, 1)]
            app.later(1500) { for (r, c) in mv { g.aim(g.b.point(r, c)); g.release(true) } }
        case "problem": open(4, 9, 2); app.game.data.set("gm", 2); app.game.newFree()
        case "rules": open(0, 7, 1); app.game.showRules()
        case "tut": open(0, 7, 1); app.game.tutorial()
        default: break
        }
        #endif
    }
}
