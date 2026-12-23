import AVFoundation
import Foundation

/// Music and sound effects with separate switches and volumes 0..10, shared by all games.
final class Audio {
    private(set) var music = 4, sound = 8, musicOn = true, soundOn = true
    private unowned let app: App
    private let store: Store
    /// a few players per sound, so that quick taps do not cut each other
    private var pool = [String: [AVAudioPlayer]]()
    private var player: AVAudioPlayer?
    private var track = "", wanted = "wells", front = false, lastMark = 0
    private let queue = DispatchQueue(label: "sfx", qos: .userInteractive)

    init(_ app: App, _ store: Store) {
        self.app = app; self.store = store
        if let x = store.get("audio")?.split(separator: ",").compactMap({ Int($0) }), x.count == 4 { music = x[0]; sound = x[1]; musicOn = x[2] == 1; soundOn = x[3] == 1 }
        queue.async {
            // ambient: respects the silent switch and mixes with the player's own music
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers]); try? AVAudioSession.sharedInstance().setActive(true)
            let fs = (try? FileManager.default.contentsOfDirectory(atPath: Files.dir.path)) ?? []
            for f in fs where f.hasPrefix("sfx_") && f.hasSuffix(".wav") {
                let d = Files.data(f), a = (0..<(f.contains("_s.") || f.contains("_w") ? 3 : 2)).compactMap { _ in try? AVAudioPlayer(data: d) }
                for p in a { p.prepareToPlay() }
                self.pool[String(f.dropFirst(4).prefix { $0 != "." })] = a
            }
        }
    }
    private func curve(_ v: Int) -> Float { powf(Float(v) / 10, 1.7) }

    /// k: w figure, s mark, r remove, l finished line, v win, c capture, p pass, x2 defeat; common: x mistake, h hint, b button, u undo
    func play(_ game: String, _ k: String) {
        if !soundOn || sound == 0 { return }
        if k == "s" { let now = nowMs(); if now - lastMark < 30 { return }; lastMark = now }
        let v = curve(sound), i = Int.random(in: 0..<3)
        queue.async {
            let common = ["x": "err", "h": "hint", "b": "ui", "u": "undo"][k]
            guard let a = common != nil ? self.pool[common!] : self.pool["\(game)_\(k)"] ?? self.pool["\(game)_\(k)\(i)"], let p = a.first(where: { !$0.isPlaying }) ?? a.first else { return }
            p.volume = v; p.currentTime = 0; p.play()
        }
    }
    func setTrack(_ game: String) { wanted = game; update() }
    func onFront(_ v: Bool) { front = v; update() }
    private func update() {
        if !(front && musicOn && music > 0) { player?.pause(); return }
        if track != wanted || player == nil {
            player?.stop(); track = wanted
            player = try? AVAudioPlayer(contentsOf: Files.dir.appendingPathComponent("music_\(wanted).m4a")); player?.numberOfLoops = -1
        }
        player?.volume = curve(music) * 0.9
        if player?.isPlaying == false { player?.play() }
    }
    private func save() { store.put("audio", "\(music),\(sound),\(musicOn ? 1 : 0),\(soundOn ? 1 : 0)"); update(); app.changed() }
    func toggle(_ isMusic: Bool) {
        if isMusic { musicOn.toggle(); if musicOn && music == 0 { music = 4 } } else { soundOn.toggle(); if soundOn && sound == 0 { sound = 4 } }
        save()
    }
    func step(_ isMusic: Bool, _ d: Int) {
        let on = isMusic ? musicOn : soundOn; var v = isMusic ? music : sound
        if d > 0 && !on { if v == 0 { v = 1 } } else { v = min(max(v + d, 0), 10) }
        if isMusic { music = v; musicOn = v > 0 && (on || d > 0) } else { sound = v; soundOn = v > 0 && (on || d > 0) }
        save()
    }
}
