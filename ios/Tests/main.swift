import Foundation
func check(_ c: Bool, _ s: String) { if !c { print("FAIL", s); exit(1) }; print("ok", s) }
var c = DateComponents(); c.year = 2026; c.month = 12; c.day = 26; c.hour = 9
let t0 = Calendar.current.date(from: c)!
func at(_ d: Date, _ s: Double) -> Date { d.addingTimeInterval(s) }
var t = Trip(every: 5, rest: 120, distance: 750, now: t0)
t.plan(t0, jitter: 1)
check(t.next == at(t0, 300), "next check in 5 min by day")
check(t.tick(at(t0, 299)) == .none, "quiet before")
let a = at(t0, 300)
check(t.tick(a) == .chime, "chime"); check(t.tick(at(a, 1)) == .none, "chime once")
check(t.tick(at(a, 7)) == .loud, "loud at 7s"); check(t.tick(at(a, 15)) == .siren, "siren at 15s")
t.answer(at(a, 3)); check(!t.must && t.ask == nil, "fast answer is fine")
t.ask = a; t.answer(at(a, 8)); check(!t.must, "one slow answer")
t.ask = at(a, 100); t.answer(at(a, 108)); check(t.must, "two slow answers force a stop")
var u = Trip(every: 5, rest: 120, distance: 750, now: t0); u.ask = t0; u.answer(at(t0, 16)); check(u.must, "very slow answer forces a stop")
var r = Trip(every: 5, rest: 60, distance: 750, now: t0); r.next = at(t0, 9999)
check(r.tick(at(t0, 3600)) == .rest && r.tick(at(t0, 3601)) == .none && r.tick(at(t0, 3901)) == .rest, "rest reminder repeats every 5 min")
r.park(at(t0, 4000)); check(r.driven == 4000 && r.mode == .pick, "park")
r.phase(.nap, minutes: 20, at(t0, 4000)); check(r.tick(at(t0, 5199)) == .none && r.tick(at(t0, 5200)) == .loud && r.tick(at(t0, 5216)) == .siren, "nap alarm")
r.phase(.wake, minutes: 15, at(t0, 5300)); r.resume(at(t0, 6200), newDriver: false)
check(r.mode == .drive && r.drivenNow(at(t0, 6300)) == 4100, "breaks are not driving time")
c.hour = 2; var n = Trip(every: 5, rest: 120, distance: 750, now: t0); let nt = Calendar.current.date(from: c)!; n.plan(nt, jitter: 1)
check(n.next == at(nt, 150), "twice as often at night")
