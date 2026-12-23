//
//  LiturgicalCalendar.swift
//  GospelForIpad
//
//  Computes the Catholic liturgical position (season / week / Sunday cycle) and
//  the Korean liturgical day name for a date. Ported from the
//  ListenToGospel-Android model (LiturgicalCalendar.kt).
//

import Foundation

enum SundayCycle { case a, b, c }
enum WeekdayCycle { case i, ii }

enum LiturgicalSeason {
    case advent
    case christmas
    case ordinaryBeforeLent
    case lent
    case easter
    case ordinaryAfterPentecost
}

struct LiturgicalPosition {
    let season: LiturgicalSeason
    let week: Int
    /// Java-style day of week: Monday = 1 … Sunday = 7.
    let dayOfWeek: Int
    let sundayCycle: SundayCycle
    let weekdayCycle: WeekdayCycle
}

/// Date helpers operating on UTC-midnight dates, mirroring java.time.LocalDate.
enum LDate {
    static let sunday = 7
    static let monday = 1

    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    static func make(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? Date(timeIntervalSince1970: 0)
    }

    /// Today's calendar date (in the device's local time zone), as a UTC-midnight date.
    static func today() -> Date {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = .current
        let c = local.dateComponents([.year, .month, .day], from: Date())
        return make(c.year ?? 2000, c.month ?? 1, c.day ?? 1)
    }

    static func year(_ d: Date) -> Int { calendar.component(.year, from: d) }
    static func month(_ d: Date) -> Int { calendar.component(.month, from: d) }
    static func day(_ d: Date) -> Int { calendar.component(.day, from: d) }

    /// Monday = 1 … Sunday = 7.
    static func dayOfWeek(_ d: Date) -> Int {
        let w = calendar.component(.weekday, from: d) // Sun = 1 … Sat = 7
        return ((w + 5) % 7) + 1
    }

    static func addDays(_ d: Date, _ n: Int) -> Date {
        calendar.date(byAdding: .day, value: n, to: d) ?? d
    }

    static func addWeeks(_ d: Date, _ n: Int) -> Date { addDays(d, n * 7) }

    static func epochDay(_ d: Date) -> Int { Int((d.timeIntervalSince1970 / 86_400).rounded()) }

    static func previousOrSame(_ d: Date, weekday target: Int) -> Date {
        var x = d
        while dayOfWeek(x) != target { x = addDays(x, -1) }
        return x
    }

    static func next(_ d: Date, weekday target: Int) -> Date {
        var x = addDays(d, 1)
        while dayOfWeek(x) != target { x = addDays(x, 1) }
        return x
    }
}

enum LiturgicalCalendar {

    // Anonymous Gregorian algorithm (Meeus/Jones/Butcher)
    static func easterDate(_ year: Int) -> Date {
        let a = year % 19
        let b = year / 100
        let c = year % 100
        let d = b / 4
        let e = b % 4
        let f = (b + 8) / 25
        let g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4
        let k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let month = (h + l - 7 * m + 114) / 31
        let day = (h + l - 7 * m + 114) % 31 + 1
        return LDate.make(year, month, day)
    }

    // First Sunday of Advent = 4th Sunday before Christmas (incl. Christmas itself)
    /// The 4th Sunday of Advent is the last Sunday *strictly before* Christmas: when
    /// Dec 25 itself falls on a Sunday it is Christmas, not Advent, so the Sunday a
    /// week earlier is meant. Measuring from Dec 24 keeps that case right.
    static func firstSundayOfAdvent(_ year: Int) -> Date {
        let christmasEve = LDate.addDays(LDate.make(year, 12, 25), -1)
        let fourthSundayOfAdvent = LDate.previousOrSame(christmasEve, weekday: LDate.sunday)
        return LDate.addWeeks(fourthSundayOfAdvent, -3)
    }

    // Sunday after January 6 (Epiphany fixed on Jan 6 per Korean Catholic practice)
    private static func baptismOfLord(_ year: Int) -> Date {
        let jan6 = LDate.make(year, 1, 6)
        return LDate.next(jan6, weekday: LDate.sunday)
    }

    private static func liturgicalYear(_ date: Date) -> Int {
        let advent = firstSundayOfAdvent(LDate.year(date))
        return date >= advent ? LDate.year(date) + 1 : LDate.year(date)
    }

    // Sunday cycle: Year A = Matthew, B = Mark, C = Luke (Liturgical Year 2026 = A)
    static func sundayCycle(_ date: Date) -> SundayCycle {
        let ly = liturgicalYear(date)
        switch (((ly - 2026) % 3) + 3) % 3 {
        case 0:  return .a
        case 1:  return .b
        default: return .c
        }
    }

    static func weekdayCycle(_ date: Date) -> WeekdayCycle {
        let ly = liturgicalYear(date)
        return ly % 2 != 0 ? .i : .ii
    }

    static func liturgicalPosition(_ date: Date) -> LiturgicalPosition {
        let year = LDate.year(date)
        let sc = sundayCycle(date)
        let wc = weekdayCycle(date)
        let dow = LDate.dayOfWeek(date)

        let advent = firstSundayOfAdvent(year)
        let inCurrentAdvent = date >= advent

        let christmasYear = inCurrentAdvent ? year : year - 1
        let easter = easterDate(inCurrentAdvent ? year + 1 : year)
        let baptism = baptismOfLord(christmasYear + 1)
        let christmas = LDate.make(christmasYear, 12, 25)
        let lYearStart = inCurrentAdvent ? advent : firstSundayOfAdvent(year - 1)

        let ashWednesday = LDate.addDays(easter, -46)
        let pentecost = LDate.addDays(easter, 49)

        let nextAdvent = inCurrentAdvent ? firstSundayOfAdvent(year + 1) : advent
        let christTheKing = LDate.addWeeks(nextAdvent, -1)

        let season: LiturgicalSeason
        if date >= lYearStart && date < christmas {
            season = .advent
        } else if date >= christmas && date < baptism {
            season = .christmas
        } else if date >= baptism && date < ashWednesday {
            season = .ordinaryBeforeLent
        } else if date >= ashWednesday && date < easter {
            season = .lent
        } else if date >= easter && date < pentecost {
            season = .easter
        } else {
            season = .ordinaryAfterPentecost
        }

        let week: Int
        switch season {
        case .advent:
            let days = LDate.epochDay(date) - LDate.epochDay(lYearStart)
            week = min(max(days / 7 + 1, 1), 4)
        case .christmas:
            let days = LDate.epochDay(date) - LDate.epochDay(christmas)
            week = min(max(days / 7 + 1, 1), 3)
        case .ordinaryBeforeLent:
            let mondayWeek2 = LDate.addDays(baptism, 1)
            let days = LDate.epochDay(date) - LDate.epochDay(mondayWeek2)
            week = min(max(days / 7 + 2, 2), 9)
        case .lent:
            let days = LDate.epochDay(date) - LDate.epochDay(ashWednesday)
            week = min(max(days / 7 + 1, 1), 6)
        case .easter:
            let days = LDate.epochDay(date) - LDate.epochDay(easter)
            week = min(max(days / 7 + 1, 1), 7)
        case .ordinaryAfterPentecost:
            let sundayOfWeek = LDate.previousOrSame(date, weekday: LDate.sunday)
            let days = LDate.epochDay(christTheKing) - LDate.epochDay(sundayOfWeek)
            week = min(max(34 - days / 7, 10), 34)
        }

        return LiturgicalPosition(season: season, week: week, dayOfWeek: dow, sundayCycle: sc, weekdayCycle: wc)
    }

    /// Memorials only. Solemnities and feasts are answered earlier by
    /// `Lectionary.feastDayName`, so entries for those dates never reach here.
    /// Dates and ranks follow the General Roman Calendar; the table is partial —
    /// a date with no entry falls through to `liturgicalDayName`.
    static func commemorationName(_ date: Date = LDate.today()) -> String? {
        let md = LDate.month(date) * 100 + LDate.day(date)
        switch md {
        case 113:  return "성 힐라리오 주교 학자 기념일"
        case 117:  return "성 안토니오 아빠스 기념일"
        case 122:  return "성 빈첸시오 부제 순교자 기념일"
        case 124:  return "성 프란치스코 살레시오 주교 학자 기념일"
        case 307:  return "성녀 페르페투아와 성녀 펠리치타 순교자 기념일"
        case 323:  return "성 토리비오 데 모그로베호 주교 기념일"
        case 405:  return "성 빈첸시오 페레르 사제 기념일"
        case 527:  return "성 아우구스티노 캔터베리 주교 기념일"
        case 602:  return "성 마르첼리노와 성 베드로 순교자 기념일"
        case 609:  return "성 에프렘 부제 학자 기념일"
        case 611:  return "성 바르나바 사도 기념일"
        case 619:  return "성 로무알도 아빠스 기념일"
        case 628:  return "성 이레네오 주교 순교자 학자 기념일"
        case 704:  return "성녀 엘리사벳 포르투갈 기념일"
        case 706:  return "성녀 마리아 고레티 동정 순교자 기념일"
        case 709:  return "성 아우구스티노 자오룽 사제와 동료 순교자 기념일"
        case 711:  return "성 베네딕토 아빠스 기념일"
        case 720:  return "성 아폴리나리스 주교 순교자 기념일"
        case 723:  return "성녀 비르지타 수도자 기념일"
        case 724:  return "성 샤르벨 마클루프 사제 기념일"
        case 726:  return "성 요아킴과 성녀 안나 기념일"
        case 808:  return "성 도미니코 사제 기념일"
        case 811:  return "성녀 클라라 동정 기념일"
        case 813:  return "성 폰시아노 교황과 성 히폴리토 사제 순교자 기념일"
        case 819:  return "성 요한 에우데스 사제 기념일"
        case 820:  return "성 베르나르도 아빠스 학자 기념일"
        case 821:  return "성 비오 10세 교황 기념일"
        case 822:  return "복되신 동정 마리아 모후 기념일"
        case 823:  return "성녀 로사 리마 동정 기념일"
        case 827:  return "성녀 모니카 기념일"
        case 828:  return "성 아우구스티노 주교 학자 기념일"
        case 829:  return "성 요한 세례자의 수난 기념일"
        case 915:  return "고통의 성모 마리아 기념일"
        case 916:  return "성 고르넬리오 교황과 성 치프리아노 주교 순교자 기념일"
        case 926:  return "성 코스마와 성 다미아노 순교자 기념일"
        case 1001: return "아기 예수의 성녀 데레사 동정 학자 기념일"
        case 1002: return "수호천사 기념일"
        case 1004: return "아시시의 성 프란치스코 기념일"
        case 1006: return "성 브루노 사제 기념일"
        case 1007: return "묵주 기도의 복되신 동정 마리아 기념일"
        case 1015: return "예수의 성녀 데레사 동정 학자 기념일"
        case 1019: return "성 요한 드 브레뵈프와 성 이사악 조그 사제와 동료 순교자 기념일"
        case 1103: return "성 마르티노 데 포레스 수도자 기념일"
        case 1110: return "성 대 레오 교황 학자 기념일"
        case 1111: return "투르의 성 마르티노 주교 기념일"
        case 1115: return "성 대 알베르토 주교 학자 기념일"
        case 1116: return "성녀 마르가리타 스코틀랜드 기념일"
        case 1117: return "성녀 엘리사벳 헝가리 수도자 기념일"
        case 1121: return "복되신 동정 마리아의 자헌 기념일"
        case 1122: return "성녀 체칠리아 동정 순교자 기념일"
        case 1123: return "성 클레멘스 1세 교황 순교자 기념일"
        case 1124: return "성 안드레아 둥락 사제와 동료 순교자 기념일"
        case 1125: return "성녀 가타리나 알렉산드리아 동정 순교자 기념일"
        case 1203: return "성 프란치스코 하비에르 사제 기념일"
        case 1206: return "성 니콜라오 주교 기념일"
        case 1214: return "십자가의 성 요한 사제 학자 기념일"
        // Dec 17-24 carries no memorial here: the late-Advent weekday outranks the
        // optional memorials on Dec 21 and Dec 23, so `liturgicalDayName` names the day.
        case 1229: return "성 토마스 베켓 주교 순교자 기념일"
        case 1231: return "성 실베스테르 1세 교황 기념일"
        default: return nil
        }
    }

    static func liturgicalDayName(_ date: Date = LDate.today()) -> String {
        let md = LDate.month(date) * 100 + LDate.day(date)
        switch md {
        case 101:  return "천주의 성모 마리아 대축일"
        case 202:  return "주님 봉헌 축일"
        case 319:  return "복되신 동정 마리아의 배필 성 요셉 대축일"
        case 325:  return "주님 탄생 예고 대축일"
        case 624:  return "성 요한 세례자 탄생 대축일"
        case 629:  return "성 베드로와 성 바오로 사도 대축일"
        case 806:  return "주님의 거룩한 변모 축일"
        case 815:  return "성모 승천 대축일"
        case 1101: return "모든 성인 대축일"
        case 1102: return "죽은 모든 이를 기억하는 위령의 날"
        case 1208: return "한국 교회의 수호자 원죄 없이 잉태되신 복되신 동정 마리아 대축일"
        case 1225: return "주님 성탄 대축일"
        case 1226: return "성 스테파노 첫 순교자 축일"
        case 1228: return "죄 없는 아기 순교자들 축일"
        default: break
        }

        // Dec 17-24 are named by date, except a Sunday, which is the 4th Sunday of Advent.
        if LDate.month(date) == 12, (17...24).contains(LDate.day(date)),
           LDate.dayOfWeek(date) != LDate.sunday {
            return "12월 \(LDate.day(date))일 대림"
        }

        // Korea: Epiphany on the Sunday between Jan 2–8
        if LDate.month(date) == 1 && (2...8).contains(LDate.day(date)) && LDate.dayOfWeek(date) == LDate.sunday {
            return "주님 공현 대축일"
        }

        let year = LDate.year(date)
        let easter = easterDate(year)
        let ashWed = LDate.addDays(easter, -46)
        let pentecost = LDate.addDays(easter, 49)
        let baptism = baptismOfLord(year)
        let dec25 = LDate.make(year, 12, 25)
        let holyFamily = LDate.dayOfWeek(dec25) == LDate.sunday
            ? LDate.make(year, 12, 30)
            : LDate.next(dec25, weekday: LDate.sunday)
        let christTheKing = LDate.addWeeks(firstSundayOfAdvent(year), -1)

        let movable: [(Date, String)] = [
            (baptism, "주님 세례 축일"),
            (ashWed, "재의 수요일"),
            (LDate.addDays(ashWed, 1), "재의 예식 다음 목요일"),
            (LDate.addDays(ashWed, 2), "재의 예식 다음 금요일"),
            (LDate.addDays(ashWed, 3), "재의 예식 다음 토요일"),
            (LDate.addDays(easter, -7), "주님 수난 성지 주일"),
            (LDate.addDays(easter, -3), "주님 만찬 성목요일"),
            (LDate.addDays(easter, -2), "주님 수난 성금요일"),
            (LDate.addDays(easter, -1), "성토요일"),
            (easter, "주님 부활 대축일"),
            (LDate.addDays(easter, 1), "부활 팔일 축제 월요일"),
            (LDate.addDays(easter, 2), "부활 팔일 축제 화요일"),
            (LDate.addDays(easter, 3), "부활 팔일 축제 수요일"),
            (LDate.addDays(easter, 4), "부활 팔일 축제 목요일"),
            (LDate.addDays(easter, 5), "부활 팔일 축제 금요일"),
            (LDate.addDays(easter, 6), "부활 팔일 축제 토요일"),
            (LDate.addDays(easter, 42), "주님 승천 대축일"),
            (pentecost, "성령 강림 대축일"),
            (LDate.addDays(pentecost, 1), "교회의 어머니 복되신 동정 마리아 기념일"),
            (LDate.addDays(pentecost, 7), "지극히 거룩하신 삼위일체 대축일"),
            (LDate.addDays(pentecost, 14), "지극히 거룩하신 그리스도의 성체 성혈 대축일"),
            (LDate.addDays(pentecost, 19), "지극히 거룩하신 예수 성심 대축일"),
            (holyFamily, "예수, 마리아, 요셉의 성가정 축일"),
            (christTheKing, "온 누리의 임금이신 우리 주 예수 그리스도 왕 대축일"),
        ]
        for (d, name) in movable where d == date {
            return name
        }

        let pos = liturgicalPosition(date)
        let s: String
        switch pos.season {
        case .advent:    s = "대림"
        case .christmas: s = "성탄"
        case .ordinaryBeforeLent, .ordinaryAfterPentecost: s = "연중"
        case .lent:      s = "사순"
        case .easter:    s = "부활"
        }
        switch pos.dayOfWeek {
        case 7: return "\(s) 제\(pos.week)주일"
        case 1: return "\(s) 제\(pos.week)주간 월요일"
        case 2: return "\(s) 제\(pos.week)주간 화요일"
        case 3: return "\(s) 제\(pos.week)주간 수요일"
        case 4: return "\(s) 제\(pos.week)주간 목요일"
        case 5: return "\(s) 제\(pos.week)주간 금요일"
        case 6: return "\(s) 제\(pos.week)주간 토요일"
        default: return s
        }
    }
}
