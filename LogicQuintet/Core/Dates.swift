import Foundation

/// Calendar days as "days since 1970-01-01", the same numbers as in the Android version.
enum Dates {
    static func of(_ year: Int, _ m: Int, _ d: Int) -> Int {
        let y = m <= 2 ? year - 1 : year, era = floorDiv(y, 400), yoe = y - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        return era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719468
    }
    /// year, month 1..12, day
    static func civil(_ e: Int) -> (Int, Int, Int) {
        let z = e + 719468, era = floorDiv(z, 146097), doe = z - era * 146097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100), mp = (5 * doy + 2) / 153, m = mp < 10 ? mp + 3 : mp - 9
        return (yoe + era * 400 + (m <= 2 ? 1 : 0), m, doy - (153 * mp + 2) / 5 + 1)
    }
    static func two(_ x: Int) -> String { x < 10 ? "0\(x)" : "\(x)" }
    static func iso(_ e: Int) -> String { let (y, m, d) = civil(e); return "\(y)-\(two(m))-\(two(d))" }
    static func parse(_ s: String) -> Int { let x = s.split(separator: "-").compactMap { Int($0) }; return x.count == 3 ? of(x[0], x[1], x[2]) : today() }
    /// Monday = 0
    static func dow(_ e: Int) -> Int { floorMod(e + 3, 7) }
    static func week(_ e: Int) -> Int { floorDiv(e + 3, 7) }
    static func today() -> Int { var c = Calendar(identifier: .gregorian); c.timeZone = .current; let x = c.dateComponents([.year, .month, .day], from: Date()); return of(x.year!, x.month!, x.day!) }

    private static let RU = ["Январь", "Февраль", "Март", "Апрель", "Май", "Июнь", "Июль", "Август", "Сентябрь", "Октябрь", "Ноябрь", "Декабрь"]
    private static let RU2 = ["января", "февраля", "марта", "апреля", "мая", "июня", "июля", "августа", "сентября", "октября", "ноября", "декабря"]
    private static let UZ = ["Yanvar", "Fevral", "Mart", "Aprel", "May", "Iyun", "Iyul", "Avgust", "Sentabr", "Oktabr", "Noyabr", "Dekabr"]
    private static let EN = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    /// the other languages: twelve months, then seven weekdays from Monday
    private static let MORE: [String: [String]] = [
        "kk": "Қаңтар Ақпан Наурыз Сәуір Мамыр Маусым Шілде Тамыз Қыркүйек Қазан Қараша Желтоқсан Дс Сс Ср Бс Жм Сб Жс",
        "tr": "Ocak Şubat Mart Nisan Mayıs Haziran Temmuz Ağustos Eylül Ekim Kasım Aralık Pt Sa Ça Pe Cu Ct Pz",
        "de": "Januar Februar März April Mai Juni Juli August September Oktober November Dezember Mo Di Mi Do Fr Sa So",
        "es": "Enero Febrero Marzo Abril Mayo Junio Julio Agosto Septiembre Octubre Noviembre Diciembre Lu Ma Mi Ju Vi Sá Do",
        "fr": "Janvier Février Mars Avril Mai Juin Juillet Août Septembre Octobre Novembre Décembre Lu Ma Me Je Ve Sa Di",
        "pt": "Janeiro Fevereiro Março Abril Maio Junho Julho Agosto Setembro Outubro Novembro Dezembro Seg Ter Qua Qui Sex Sáb Dom",
        "id": "Januari Februari Maret April Mei Juni Juli Agustus September Oktober November Desember Sen Sel Rab Kam Jum Sab Min",
        "hi": "जनवरी फ़रवरी मार्च अप्रैल मई जून जुलाई अगस्त सितंबर अक्टूबर नवंबर दिसंबर सो मं बु गु शु श र",
        "ar": "يناير فبراير مارس أبريل مايو يونيو يوليو أغسطس سبتمبر أكتوبر نوفمبر ديسمبر ن ث ر خ ج س ح",
        "fa": "ژانویه فوریه مارس آوریل مه ژوئن ژوئیه اوت سپتامبر اکتبر نوامبر دسامبر د س چ پ ج ش ی",
        "ja": "1月 2月 3月 4月 5月 6月 7月 8月 9月 10月 11月 12月 月 火 水 木 金 土 日",
        "ko": "1월 2월 3월 4월 5월 6월 7월 8월 9월 10월 11월 12월 월 화 수 목 금 토 일",
        "zh-CN": "1月 2月 3月 4月 5月 6月 7月 8月 9月 10月 11月 12月 一 二 三 四 五 六 日",
        "zh-TW": "1月 2月 3月 4月 5月 6月 7月 8月 9月 10月 11月 12月 一 二 三 四 五 六 日",
    ].mapValues { (x: String) in x.split(separator: " ").map(String.init) }
    static func name(_ e: Int, _ lang: String) -> String {
        let (_, m, d) = civil(e), x = MORE[lang]?[m - 1] ?? EN[m - 1]
        switch lang {
        case "ru": return "\(d) \(RU2[m - 1])"
        case "uz": return "\(d)-\(UZ[m - 1].lowercased())"
        case "de": return "\(d). \(x)"
        case "es", "pt": return "\(d) de \(x.lowercased())"
        case "fr", "kk": return "\(d) \(x.lowercased())"
        case "ja", "zh-CN", "zh-TW": return "\(x)\(d)日"
        case "ko": return "\(x) \(d)일"
        default: return "\(d) \(x)"
        }
    }
    static func month(_ y: Int, _ m: Int, _ lang: String) -> String {
        let x = MORE[lang]?[m - 1] ?? EN[m - 1]
        switch lang {
        case "ru": return "\(RU[m - 1]) \(y)"
        case "uz": return "\(UZ[m - 1]) \(y)"
        case "ja", "zh-CN", "zh-TW": return "\(y)年\(x)"
        case "ko": return "\(y)년 \(x)"
        case "es", "pt": return "\(x) de \(y)"
        default: return "\(x) \(y)"
        }
    }
    static func weekdays(_ lang: String) -> [String] {
        if let x = MORE[lang] { return Array(x[12...]) }
        return (lang == "ru" ? "Пн Вт Ср Чт Пт Сб Вс" : lang == "uz" ? "Du Se Ço Pa Ju Şa Ya" : "Mo Tu We Th Fr Sa Su").split(separator: " ").map(String.init)
    }
}

func clock(_ s: Int) -> String {
    let m = (s % 3600) / 60
    return s >= 3600 ? "\(s / 3600):\(Dates.two(m)):\(Dates.two(s % 60))" : "\(m):\(Dates.two(s % 60))"
}
