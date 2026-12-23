import Foundation

func nowMs() -> Int { Int(ProcessInfo.processInfo.systemUptime * 1000) }
typealias Dict = [String: Any]

/// Files of the app: texts, puzzle banks, sounds and pictures lie flat in the bundle.
enum Files {
    static var dir: URL = Bundle.main.resourceURL ?? URL(fileURLWithPath: ".")
    static func data(_ f: String) -> Data { (try? Data(contentsOf: dir.appendingPathComponent(f))) ?? Data() }
    static func text(_ f: String) -> String { String(decoding: data(f), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) }
    static func json(_ f: String) -> Any? { try? JSONSerialization.jsonObject(with: data(f)) }
}

/// All saved data: one JSON text per game plus a few common values.
final class Store {
    private let prefs = UserDefaults.standard
    func get(_ k: String) -> String? { prefs.string(forKey: "lq." + k) }
    func put(_ k: String, _ v: String?) { if let v = v { prefs.set(v, forKey: "lq." + k) } else { prefs.removeObject(forKey: "lq." + k) } }
}

extension Dictionary where Key == String, Value == Any {
    func int(_ k: String, _ def: Int = 0) -> Int { (self[k] as? NSNumber)?.intValue ?? def }
    func str(_ k: String) -> String { self[k] as? String ?? "" }
    func ints(_ k: String) -> [Int] { (self[k] as? [Any])?.compactMap { ($0 as? NSNumber)?.intValue } ?? [] }
}

final class GameData {
    private let store: Store, id: String
    private(set) var j: Dict
    init(_ store: Store, _ id: String) {
        self.store = store; self.id = id
        j = (store.get("game." + id)?.data(using: .utf8)).flatMap { try? JSONSerialization.jsonObject(with: $0) } as? Dict ?? [:]
    }
    func save() { if let d = try? JSONSerialization.data(withJSONObject: j) { store.put("game." + id, String(decoding: d, as: UTF8.self)) } }
    func int(_ k: String, _ def: Int) -> Int { j.int(k, def) }
    func bool(_ k: String, _ def: Bool) -> Bool { j[k] == nil ? def : j.int(k) != 0 }
    /// changes a value and writes the file
    func set(_ k: String, _ v: Any?) { if let b = v as? Bool { j[k] = b ? 1 : 0 } else { j[k] = v }; save() }
    func obj(_ k: String) -> Dict { j[k] as? Dict ?? [:] }
    func objOrNull(_ k: String) -> Dict? { j[k] as? Dict }
    /// a value inside of an object, written by the next `save`
    func put(_ k: String, _ key: String, _ v: Any) { var o = obj(k); o[key] = v; j[k] = o }
}

/// The languages of the game. The order is also the order of the picture names in mosaic.json.
enum Langs {
    static let all: [(String, String)] = [
        ("ru", "Русский"), ("uz", "Özbekça"), ("en", "English"), ("kk", "Қазақша"), ("tr", "Türkçe"), ("de", "Deutsch"), ("es", "Español"), ("fr", "Français"), ("pt", "Português"),
        ("id", "Bahasa Indonesia"), ("hi", "हिन्दी"), ("ar", "العربية"), ("fa", "فارسی"), ("ja", "日本語"), ("ko", "한국어"), ("zh-CN", "简体中文"), ("zh-TW", "繁體中文")
    ]
    /// names of the links to the privacy policy and the terms of use
    static let legal: [String: (String, String)] = [
        "ru": ("Конфиденциальность", "Условия использования"),
        "uz": ("Maxfiylik siyosati", "Foydalanış şartlari"),
        "en": ("Privacy Policy", "Terms of Use"),
        "kk": ("Құпиялық саясаты", "Пайдалану шарттары"),
        "tr": ("Gizlilik politikası", "Kullanım koşulları"),
        "de": ("Datenschutz", "Nutzungsbedingungen"),
        "es": ("Privacidad", "Condiciones de uso"),
        "fr": ("Confidentialité", "Conditions d’utilisation"),
        "pt": ("Privacidade", "Termos de uso"),
        "id": ("Kebijakan privasi", "Ketentuan penggunaan"),
        "hi": ("गोपनीयता नीति", "उपयोग की शर्तें"),
        "ar": ("سياسة الخصوصية", "شروط الاستخدام"),
        "fa": ("حریم خصوصی", "شرایط استفاده"),
        "ja": ("プライバシーポリシー", "利用規約"),
        "ko": ("개인정보 처리방침", "이용약관"),
        "zh-CN": ("隐私政策", "使用条款"),
        "zh-TW": ("隱私權政策", "使用條款")
    ]
    static func index(_ code: String) -> Int { all.firstIndex { $0.0 == code } ?? 0 }
    static func known(_ code: String?) -> String? { code.flatMap { x in all.contains { $0.0 == x } ? x : nil } }
    /// what the small button on top shows
    static func short(_ code: String) -> String { ["ru": "РУ", "kk": "ҚЗ", "zh-CN": "简", "zh-TW": "繁"][code] ?? code.uppercased() }
    /// the language of the phone, English when the game does not know it
    static func ofPhone(_ tag: String = Locale.preferredLanguages.first ?? "en") -> String {
        let l = tag.replacingOccurrences(of: "_", with: "-"), p = l.split(separator: "-").map(String.init)
        if p.first == "zh" { return l.contains("Hant") || (!l.contains("Hans") && ["TW", "HK", "MO"].contains(p.last ?? "")) ? "zh-TW" : "zh-CN" }
        return known(p.first) ?? "en"
    }
}

/// Texts of all games: ru, uz and en are in texts.json, every other language has its own texts_xx.json.
final class Texts {
    private let base = Files.json("texts.json") as? Dict ?? [:]
    private var root: Dict
    var lang = "ru" { didSet { if lang != oldValue { root = ["ru", "uz", "en"].contains(lang) ? base : Files.json("texts_\(lang).json") as? Dict ?? base } } }
    init() { root = base }

    private func find(_ game: String, _ path: String) -> Any? {
        var o: Any? = (root[game] as? Dict)?[lang]
        for k in path.split(separator: ".") { o = (o as? Dict)?[String(k)] }
        return o
    }
    /// path "h.fill" with an index when the text has row / column / region forms
    func get(_ game: String, _ path: String, _ i: Int = 0) -> String {
        switch find(game, path) {
        case let a as [Any]: return i < a.count ? "\(a[i])" : ""
        case let s as String: return s
        case let x?: return "\(x)"
        default: return path
        }
    }
    func list(_ game: String, _ path: String) -> [String] { (find(game, path) as? [Any])?.map { "\($0)" } ?? [] }
}

/// Puzzle banks: read once, on a background thread.
final class Banks {
    private let lock = NSLock()
    private func once<T>(_ x: inout T?, _ f: () -> T) -> T { lock.lock(); defer { lock.unlock() }; if let v = x { return v }; let v = f(); x = v; return v }
    private var pad: [String: [String]]?, sud = [String: [String]](), pic: [Pic]?, picFile: Data?, tasks: [[GoTask]]?

    func padishah(_ n: Int, _ d: Int) -> [String] {
        once(&pad) { var o = [String: [String]](); for l in Files.text("padishah.txt").split(separator: "\n") { let x = l.split(separator: " ").map(String.init); o[x[0]] = Array(x[1...]) }; return o }["\(n)\(d)"] ?? []
    }
    func sudoku(_ n: Int, _ d: Int) -> [String] {
        lock.lock(); defer { lock.unlock() }; let k = "\(n)\(d)"
        if let x = sud[k] { return x }
        let x = Files.text("sud_\(k).txt").split(whereSeparator: { $0 == " " || $0.isNewline }).map(String.init); sud[k] = x; return x
    }
    struct Pic { let name: [String]; let rows10: [String]; let rows15: [String] }
    var pics: [Pic] {
        once(&pic) { (Files.json("mosaic.json") as? [Dict] ?? []).map { Pic(name: $0["t"] as? [String] ?? [], rows10: $0.str("10").split(separator: " ").map(String.init), rows15: $0.str("15").split(separator: " ").map(String.init)) } }
    }
    /// colour pictures of Mosaic in one file: count, sizes, then the webp data
    func picData(_ i: Int) -> Data {
        let b = once(&picFile) { Files.data("pics.bin") }
        func num(_ at: Int) -> Int { b[at..<at + 4].reduce(0) { $0 << 8 | Int($1) } }
        if b.count < 4 || i >= num(0) { return Data() }
        var at = 4 + 4 * num(0); for k in 0..<i { at += num(4 + 4 * k) }
        return b.subdata(in: at..<at + num(4 + 4 * i))
    }
    /// kind: c = capture the white group, s = save the black one; target and answer are cell numbers
    struct GoTask { let kind: Character; let board: String; let target: Int; let answer: Int }
    var go: [[GoTask]] {
        once(&tasks) {
            var o = [[GoTask]](repeating: [], count: 4)
            for l in Files.text("go.txt").split(separator: "\n") { let x = l.split(separator: " ").map(String.init); o[Int(x[0])!].append(GoTask(kind: x[1].first!, board: x[2], target: Int(x[3])!, answer: Int(x[4])!)) }
            return o
        }
    }
}
