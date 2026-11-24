import Foundation

/// A place the user can track. `local` is a pseudo-city that follows the device time zone.
struct City: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let nameEN: String
    let nameZH: String
    /// ISO region code used to show a localized country name; nil for UTC / Local.
    let region: String?
    /// 3-letter label for tight layouts (lock screen, small widget).
    let code: String
    /// IANA time zone identifier; ignored for the `local` pseudo-city.
    let tzID: String

    static let localID = "local"

    var isLocal: Bool { id == City.localID }

    var timeZone: TimeZone {
        if isLocal { return .current }
        return TimeZone(identifier: tzID) ?? .current
    }

    var name: String { L10n.isChinese ? nameZH : nameEN }

    /// Shortest label that still reads naturally: Chinese names up to 4 characters, otherwise the code.
    var shortName: String {
        if L10n.isChinese, nameZH.count <= 4 { return nameZH }
        if isLocal { return L10n.isChinese ? "本地" : "Local" }
        return code
    }

    var countryName: String? {
        guard let region else { return nil }
        return Locale.current.localizedString(forRegionCode: region)
    }

    /// Text used for search: both languages, code, country, time zone id.
    var searchText: String {
        [nameEN, nameZH, code, region ?? "", countryName ?? "", tzID]
            .joined(separator: " ")
            .lowercased()
    }
}

enum L10n {
    static var isChinese: Bool {
        (Bundle.main.preferredLocalizations.first ?? Locale.preferredLanguages.first ?? "en").hasPrefix("zh")
    }
}

enum CityCatalog {
    static let local = City(id: City.localID, nameEN: "Local Time", nameZH: "本地时间", region: nil, code: "LOC", tzID: "")

    static let all: [City] = [local] + raw.compactMap { row in
        // Drop any entry whose time zone the OS does not know, rather than mislabel it.
        guard TimeZone(identifier: row.5) != nil else { return nil }
        return City(id: row.0, nameEN: row.1, nameZH: row.2, region: row.3, code: row.4, tzID: row.5)
    }

    static let byID: [String: City] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    static func city(id: String) -> City? { byID[id] }

    static func search(_ query: String) -> [City] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return sorted }
        return sorted.filter { $0.searchText.contains(q) }
    }

    /// Local first, then by localized name.
    static var sorted: [City] {
        let rest = all.dropFirst().sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        return [local] + rest
    }

    static let defaultIDs = ["local", "new_york", "london", "tokyo"]

    // id, English, Chinese, region, code, time zone
    private static let raw: [(String, String, String, String?, String, String)] = [
        ("utc", "UTC", "协调世界时", nil, "UTC", "UTC"),
        ("honolulu", "Honolulu", "檀香山", "US", "HNL", "Pacific/Honolulu"),
        ("anchorage", "Anchorage", "安克雷奇", "US", "ANC", "America/Anchorage"),
        ("los_angeles", "Los Angeles", "洛杉矶", "US", "LAX", "America/Los_Angeles"),
        ("san_francisco", "San Francisco", "旧金山", "US", "SFO", "America/Los_Angeles"),
        ("seattle", "Seattle", "西雅图", "US", "SEA", "America/Los_Angeles"),
        ("las_vegas", "Las Vegas", "拉斯维加斯", "US", "LAS", "America/Los_Angeles"),
        ("vancouver", "Vancouver", "温哥华", "CA", "YVR", "America/Vancouver"),
        ("phoenix", "Phoenix", "菲尼克斯", "US", "PHX", "America/Phoenix"),
        ("denver", "Denver", "丹佛", "US", "DEN", "America/Denver"),
        ("mexico_city", "Mexico City", "墨西哥城", "MX", "MEX", "America/Mexico_City"),
        ("chicago", "Chicago", "芝加哥", "US", "CHI", "America/Chicago"),
        ("dallas", "Dallas", "达拉斯", "US", "DFW", "America/Chicago"),
        ("houston", "Houston", "休斯敦", "US", "HOU", "America/Chicago"),
        ("austin", "Austin", "奥斯汀", "US", "AUS", "America/Chicago"),
        ("toronto", "Toronto", "多伦多", "CA", "YYZ", "America/Toronto"),
        ("montreal", "Montreal", "蒙特利尔", "CA", "YUL", "America/Toronto"),
        ("new_york", "New York", "纽约", "US", "NYC", "America/New_York"),
        ("boston", "Boston", "波士顿", "US", "BOS", "America/New_York"),
        ("washington", "Washington, D.C.", "华盛顿", "US", "WAS", "America/New_York"),
        ("atlanta", "Atlanta", "亚特兰大", "US", "ATL", "America/New_York"),
        ("miami", "Miami", "迈阿密", "US", "MIA", "America/New_York"),
        ("halifax", "Halifax", "哈利法克斯", "CA", "YHZ", "America/Halifax"),
        ("st_johns", "St. John's", "圣约翰斯", "CA", "YYT", "America/St_Johns"),
        ("bogota", "Bogotá", "波哥大", "CO", "BOG", "America/Bogota"),
        ("lima", "Lima", "利马", "PE", "LIM", "America/Lima"),
        ("santiago", "Santiago", "圣地亚哥", "CL", "SCL", "America/Santiago"),
        ("buenos_aires", "Buenos Aires", "布宜诺斯艾利斯", "AR", "BUE", "America/Argentina/Buenos_Aires"),
        ("sao_paulo", "São Paulo", "圣保罗", "BR", "SAO", "America/Sao_Paulo"),
        ("rio", "Rio de Janeiro", "里约热内卢", "BR", "RIO", "America/Sao_Paulo"),
        ("reykjavik", "Reykjavik", "雷克雅未克", "IS", "REK", "Atlantic/Reykjavik"),
        ("london", "London", "伦敦", "GB", "LON", "Europe/London"),
        ("dublin", "Dublin", "都柏林", "IE", "DUB", "Europe/Dublin"),
        ("lisbon", "Lisbon", "里斯本", "PT", "LIS", "Europe/Lisbon"),
        ("madrid", "Madrid", "马德里", "ES", "MAD", "Europe/Madrid"),
        ("barcelona", "Barcelona", "巴塞罗那", "ES", "BCN", "Europe/Madrid"),
        ("paris", "Paris", "巴黎", "FR", "PAR", "Europe/Paris"),
        ("brussels", "Brussels", "布鲁塞尔", "BE", "BRU", "Europe/Brussels"),
        ("amsterdam", "Amsterdam", "阿姆斯特丹", "NL", "AMS", "Europe/Amsterdam"),
        ("berlin", "Berlin", "柏林", "DE", "BER", "Europe/Berlin"),
        ("munich", "Munich", "慕尼黑", "DE", "MUC", "Europe/Berlin"),
        ("frankfurt", "Frankfurt", "法兰克福", "DE", "FRA", "Europe/Berlin"),
        ("zurich", "Zurich", "苏黎世", "CH", "ZRH", "Europe/Zurich"),
        ("geneva", "Geneva", "日内瓦", "CH", "GVA", "Europe/Zurich"),
        ("rome", "Rome", "罗马", "IT", "ROM", "Europe/Rome"),
        ("milan", "Milan", "米兰", "IT", "MIL", "Europe/Rome"),
        ("vienna", "Vienna", "维也纳", "AT", "VIE", "Europe/Vienna"),
        ("prague", "Prague", "布拉格", "CZ", "PRG", "Europe/Prague"),
        ("warsaw", "Warsaw", "华沙", "PL", "WAW", "Europe/Warsaw"),
        ("stockholm", "Stockholm", "斯德哥尔摩", "SE", "STO", "Europe/Stockholm"),
        ("oslo", "Oslo", "奥斯陆", "NO", "OSL", "Europe/Oslo"),
        ("copenhagen", "Copenhagen", "哥本哈根", "DK", "CPH", "Europe/Copenhagen"),
        ("helsinki", "Helsinki", "赫尔辛基", "FI", "HEL", "Europe/Helsinki"),
        ("athens", "Athens", "雅典", "GR", "ATH", "Europe/Athens"),
        ("istanbul", "Istanbul", "伊斯坦布尔", "TR", "IST", "Europe/Istanbul"),
        ("kyiv", "Kyiv", "基辅", "UA", "KBP", "Europe/Kiev"),
        ("moscow", "Moscow", "莫斯科", "RU", "MOW", "Europe/Moscow"),
        ("cairo", "Cairo", "开罗", "EG", "CAI", "Africa/Cairo"),
        ("casablanca", "Casablanca", "卡萨布兰卡", "MA", "CAS", "Africa/Casablanca"),
        ("lagos", "Lagos", "拉各斯", "NG", "LOS", "Africa/Lagos"),
        ("johannesburg", "Johannesburg", "约翰内斯堡", "ZA", "JNB", "Africa/Johannesburg"),
        ("cape_town", "Cape Town", "开普敦", "ZA", "CPT", "Africa/Johannesburg"),
        ("nairobi", "Nairobi", "内罗毕", "KE", "NBO", "Africa/Nairobi"),
        ("addis_ababa", "Addis Ababa", "亚的斯亚贝巴", "ET", "ADD", "Africa/Addis_Ababa"),
        ("tel_aviv", "Tel Aviv", "特拉维夫", "IL", "TLV", "Asia/Jerusalem"),
        ("riyadh", "Riyadh", "利雅得", "SA", "RUH", "Asia/Riyadh"),
        ("doha", "Doha", "多哈", "QA", "DOH", "Asia/Qatar"),
        ("dubai", "Dubai", "迪拜", "AE", "DXB", "Asia/Dubai"),
        ("abu_dhabi", "Abu Dhabi", "阿布扎比", "AE", "AUH", "Asia/Dubai"),
        ("tehran", "Tehran", "德黑兰", "IR", "THR", "Asia/Tehran"),
        ("karachi", "Karachi", "卡拉奇", "PK", "KHI", "Asia/Karachi"),
        ("tashkent", "Tashkent", "塔什干", "UZ", "TAS", "Asia/Tashkent"),
        ("almaty", "Almaty", "阿拉木图", "KZ", "ALA", "Asia/Almaty"),
        ("delhi", "Delhi", "德里", "IN", "DEL", "Asia/Kolkata"),
        ("mumbai", "Mumbai", "孟买", "IN", "BOM", "Asia/Kolkata"),
        ("bengaluru", "Bengaluru", "班加罗尔", "IN", "BLR", "Asia/Kolkata"),
        ("kathmandu", "Kathmandu", "加德满都", "NP", "KTM", "Asia/Kathmandu"),
        ("dhaka", "Dhaka", "达卡", "BD", "DAC", "Asia/Dhaka"),
        ("yangon", "Yangon", "仰光", "MM", "RGN", "Asia/Yangon"),
        ("bangkok", "Bangkok", "曼谷", "TH", "BKK", "Asia/Bangkok"),
        ("hanoi", "Hanoi", "河内", "VN", "HAN", "Asia/Ho_Chi_Minh"),
        ("ho_chi_minh", "Ho Chi Minh City", "胡志明市", "VN", "SGN", "Asia/Ho_Chi_Minh"),
        ("jakarta", "Jakarta", "雅加达", "ID", "JKT", "Asia/Jakarta"),
        ("kuala_lumpur", "Kuala Lumpur", "吉隆坡", "MY", "KUL", "Asia/Kuala_Lumpur"),
        ("singapore", "Singapore", "新加坡", "SG", "SIN", "Asia/Singapore"),
        ("manila", "Manila", "马尼拉", "PH", "MNL", "Asia/Manila"),
        ("beijing", "Beijing", "北京", "CN", "BJS", "Asia/Shanghai"),
        ("shanghai", "Shanghai", "上海", "CN", "SHA", "Asia/Shanghai"),
        ("shenzhen", "Shenzhen", "深圳", "CN", "SZX", "Asia/Shanghai"),
        ("guangzhou", "Guangzhou", "广州", "CN", "CAN", "Asia/Shanghai"),
        ("hangzhou", "Hangzhou", "杭州", "CN", "HGH", "Asia/Shanghai"),
        ("chengdu", "Chengdu", "成都", "CN", "CTU", "Asia/Shanghai"),
        ("hong_kong", "Hong Kong", "香港", "HK", "HKG", "Asia/Hong_Kong"),
        ("macau", "Macau", "澳门", "MO", "MFM", "Asia/Macau"),
        ("taipei", "Taipei", "台北", "TW", "TPE", "Asia/Taipei"),
        ("ulaanbaatar", "Ulaanbaatar", "乌兰巴托", "MN", "ULN", "Asia/Ulaanbaatar"),
        ("seoul", "Seoul", "首尔", "KR", "SEL", "Asia/Seoul"),
        ("tokyo", "Tokyo", "东京", "JP", "TYO", "Asia/Tokyo"),
        ("osaka", "Osaka", "大阪", "JP", "OSA", "Asia/Tokyo"),
        ("guam", "Guam", "关岛", "GU", "GUM", "Pacific/Guam"),
        ("perth", "Perth", "珀斯", "AU", "PER", "Australia/Perth"),
        ("darwin", "Darwin", "达尔文", "AU", "DRW", "Australia/Darwin"),
        ("adelaide", "Adelaide", "阿德莱德", "AU", "ADL", "Australia/Adelaide"),
        ("brisbane", "Brisbane", "布里斯班", "AU", "BNE", "Australia/Brisbane"),
        ("sydney", "Sydney", "悉尼", "AU", "SYD", "Australia/Sydney"),
        ("melbourne", "Melbourne", "墨尔本", "AU", "MEL", "Australia/Melbourne"),
        ("auckland", "Auckland", "奥克兰", "NZ", "AKL", "Pacific/Auckland"),
        ("suva", "Suva", "苏瓦", "FJ", "SUV", "Pacific/Fiji"),
    ]
}
