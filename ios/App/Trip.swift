import Foundation

/// ตรรกะของทริป ไม่ผูกกับหน้าจอหรือเสียง จึงทดสอบแยกได้
struct Trip: Codable, Equatable {
    enum Mode: String, Codable { case drive, pick, nap, brk, wake }
    enum Cue: Equatable { case none, chime, rest, loud, siren }

    var mode: Mode = .drive
    var every: Double          // นาที
    var rest: Double           // นาที
    var distance: Double       // กม.
    var km: Double = 0
    var driven: TimeInterval = 0
    var leg: Date
    var next: Date
    var ask: Date?
    var slow: [Date] = []
    var must = false
    var wasSleepy = false
    var restRing: Date?
    var until: Date?
    var rang = false

    init(every: Double, rest: Double, distance: Double, now: Date) {
        self.every = every; self.rest = rest; self.distance = distance
        leg = now; next = now
        plan(now)
    }

    static func risky(_ d: Date) -> Bool {
        let h = Calendar.current.component(.hour, from: d)
        return h < 6 || (14..<16).contains(h)
    }

    mutating func plan(_ now: Date, jitter: Double = .random(in: 0.8...1.2)) {
        var m = must ? 1 : every
        if !must && Trip.risky(now) { m /= 2 }
        next = now.addingTimeInterval(m * 60 * jitter)
        ask = nil; rang = false
    }

    func drivenNow(_ now: Date) -> TimeInterval { driven + (mode == .drive ? now.timeIntervalSince(leg) : 0) }
    func restLeft(_ now: Date) -> TimeInterval { rest * 60 - now.timeIntervalSince(leg) }
    func level(_ now: Date) -> Int? {
        guard let a = ask else { return nil }
        let t = now.timeIntervalSince(a)
        return t >= 15 ? 2 : t >= 7 ? 1 : 0
    }

    /// loud และ siren เล่นวนจนกว่าจะตอบ ส่วน chime และ rest เล่นครั้งเดียว
    mutating func tick(_ now: Date) -> Cue {
        switch mode {
        case .drive:
            if ask == nil, now >= next { ask = now; rang = false }
            if let l = level(now) {
                if l == 0 { if rang { return .none }; rang = true; return .chime }
                return l == 1 ? .loud : .siren
            }
            if restLeft(now) <= 0, now.timeIntervalSince(restRing ?? .distantPast) > 300 { restRing = now; return .rest }
            return .none
        case .nap:
            guard let u = until, now >= u else { return .none }
            return now.timeIntervalSince(u) > 15 ? .siren : .loud
        case .brk, .wake:
            if let u = until, now >= u, !rang { rang = true; return .rest }
            return .none
        case .pick: return .none
        }
    }

    mutating func answer(_ now: Date) {
        guard mode == .drive, let a = ask else { return }
        let t = now.timeIntervalSince(a)
        slow.removeAll { now.timeIntervalSince($0) > 1800 }
        if t >= 7 { slow.append(now) }
        if t >= 15 || slow.count > 1 { must = true }
        plan(now)
    }
    mutating func sleepy(_ now: Date) { must = true; plan(now) }
    mutating func park(_ now: Date) {
        driven = drivenNow(now); wasSleepy = must; mode = .pick; ask = nil; until = nil
    }
    mutating func phase(_ m: Mode, minutes: Double, _ now: Date) {
        mode = m; until = now.addingTimeInterval(minutes * 60); rang = false
    }
    mutating func resume(_ now: Date, newDriver: Bool) {
        if newDriver { driven = 0 }
        mode = .drive; leg = now; must = false; wasSleepy = false; slow = []; restRing = nil; until = nil
        plan(now)
    }
}
