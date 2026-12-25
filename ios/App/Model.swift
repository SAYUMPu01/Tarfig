import Foundation
import CoreLocation
import UserNotifications
import UIKit

final class Model: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var trip: Trip?
    @Published var now = Date()
    @Published var speed: Double?
    @Published var gps = "ยังไม่ได้ทดสอบ GPS"
    @Published var note: String?
    let sound = Sound()
    private let loc = CLLocationManager()
    private var last: CLLocation?, seen: Date?, timer: Timer?, beat = Date(), saved = Date.distantPast
    private var testing = false
    private let key = "trip"
    var mix: Bool { UserDefaults.standard.bool(forKey: "mix") }

    override init() {
        super.init()
        loc.delegate = self; loc.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        loc.activityType = .automotiveNavigation; loc.pausesLocationUpdatesAutomatically = false
        sound.onButton = { [weak self] in self?.answer() }
        if let d = UserDefaults.standard.data(forKey: key), var t = try? JSONDecoder().decode(Trip.self, from: d),
           Date().timeIntervalSince(max(t.leg, t.until ?? t.leg)) < 6 * 3600 {
            if t.mode == .drive { t.ask = nil; t.next = Date(); note = "แอปเคยถูกปิดไป การเตือนหยุดช่วงนั้น" }
            trip = t; run()
        }
    }

    // MARK: ทริป
    func start(every: Double, rest: Double, distance: Double) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        testing = false; note = nil
        trip = Trip(every: every, rest: rest, distance: distance, now: Date())
        run(); sound.once("chime"); watchdog(); save()
    }
    private func run() {
        beat = Date(); sound.start(mix: mix); UIApplication.shared.isIdleTimerDisabled = true
        if trip?.mode == .drive { gpsOn() }
        timer?.invalidate()
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common); timer = t
    }
    private func tick() {
        now = Date()
        guard var t = trip else { return }
        if now.timeIntervalSince(beat) > 10 { note = "การเตือนหยุดไป \(Int(now.timeIntervalSince(beat))) วินาที" }
        beat = now
        let cue = t.tick(now)
        if t != trip { trip = t; save() }
        switch cue {
        case .none: sound.loop(nil)
        case .chime: sound.loop(nil); sound.once("chime")
        case .rest: sound.loop(nil); sound.once("rest")
        case .loud: sound.loop("loud")
        case .siren: sound.loop("siren")
        }
        if let s = seen, now.timeIntervalSince(s) > 10 { speed = nil; gps = "สัญญาณ GPS หาย" }
        sound.title(t.ask != nil ? "ตื่นอยู่ไหม กดเพื่อตอบ" : t.must ? "หาที่จอดพัก" : "เพื่อนขับกำลังทำงาน",
                    t.mode == .drive ? String(format: "ไปแล้ว %.0f กม.", t.km) : "กำลังพัก")
    }
    private func change(_ f: (inout Trip) -> Void) {
        guard var t = trip else { return }
        f(&t); trip = t; sound.loop(nil); watchdog(); save()
    }
    func answer() {
        note = nil
        if trip?.mode == .nap, let u = trip?.until, Date() >= u { wakeUp(); return }
        guard trip?.ask != nil else { return }
        let before = trip?.must ?? false
        change { $0.answer(Date()) }
        if !before, trip?.must == true { sound.once("rest") }
    }
    func sleepy() { change { $0.sleepy(Date()) }; sound.once("rest") }
    func park() { change { $0.park(Date()) }; gpsOff() }
    func nap() { change { $0.phase(.nap, minutes: 20, Date()) }; watchdog() }
    func brk() { change { $0.phase(.brk, minutes: 15, Date()) } }
    func wakeUp() { change { $0.phase(.wake, minutes: 15, Date()) } }
    func resume(newDriver: Bool) { change { $0.resume(Date(), newDriver: newDriver) }; gpsOn(); sound.once("chime") }
    func end() {
        trip = nil; timer?.invalidate(); sound.stop(); gpsOff(); save()
        UIApplication.shared.isIdleTimerDisabled = false
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
    func testSiren() {
        sound.start(mix: mix); sound.loop("siren")
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in if self?.trip == nil { self?.sound.stop() } }
    }
    private func save() {
        saved = Date()
        UserDefaults.standard.set(trip.flatMap { try? JSONEncoder().encode($0) }, forKey: key)
    }
    /// แจ้งเตือนสำรองจากระบบ ถ้าแอปถูกปิดกลางทาง
    private func watchdog() {
        let c = UNUserNotificationCenter.current(); c.removeAllPendingNotificationRequests()
        guard let t = trip, let fire = t.mode == .drive ? t.next.addingTimeInterval(60) : t.until?.addingTimeInterval(5) else { return }
        for i in 0..<5 {
            let n = UNMutableNotificationContent()
            n.title = t.mode == .drive ? "ยังตื่นอยู่ไหม" : "ครบเวลาพักแล้ว"
            n.body = t.mode == .drive ? "ยังไม่ได้ตอบ หรือแอปหยุดทำงาน หาที่จอดแล้วเปิดแอปอีกครั้ง" : "เปิดแอปเพื่อไปต่อ"
            n.sound = .default
            let s = max(1, fire.timeIntervalSinceNow + Double(i) * 20)
            c.add(UNNotificationRequest(identifier: "w\(i)", content: n, trigger: UNTimeIntervalNotificationTrigger(timeInterval: s, repeats: false)))
        }
    }

    // MARK: GPS
    func testGPS() { testing = true; gps = "กำลังหาสัญญาณ"; gpsOn() }
    private func gpsOn() {
        switch loc.authorizationStatus {
        case .notDetermined: loc.requestWhenInUseAuthorization()
        case .denied, .restricted: gps = "ยังไม่ได้อนุญาตตำแหน่ง เปิดในการตั้งค่า"
        default:
            last = nil
            loc.allowsBackgroundLocationUpdates = !testing; loc.showsBackgroundLocationIndicator = true
            loc.startUpdatingLocation(); if seen == nil { gps = "รอสัญญาณ GPS" }
        }
    }
    private func gpsOff() { loc.stopUpdatingLocation(); loc.allowsBackgroundLocationUpdates = false; last = nil; speed = nil; seen = nil }
    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        if testing || trip?.mode == .drive { gpsOn() }
    }
    func locationManager(_ m: CLLocationManager, didFailWithError e: Error) { if speed == nil { gps = "หาสัญญาณ GPS ไม่เจอ" } }
    func locationManager(_ m: CLLocationManager, didUpdateLocations ls: [CLLocation]) {
        for l in ls where abs(l.timestamp.timeIntervalSinceNow) < 10 {
            guard l.horizontalAccuracy >= 0, l.horizontalAccuracy <= 60 else { gps = "สัญญาณ GPS อ่อน"; continue }
            seen = Date(); speed = l.speed >= 0 ? l.speed * 3.6 : speed
            gps = "GPS ทำงาน คลาดเคลื่อนราว \(Int(l.horizontalAccuracy)) เมตร"
            if testing && trip == nil { testing = false; gpsOff(); return }
            guard trip?.mode == .drive else { continue }
            guard let p = last else { last = l; continue }
            let d = l.distance(from: p), s = l.timestamp.timeIntervalSince(p.timestamp)
            guard s > 0 else { continue }
            if d / s > 61 { last = l; continue }
            if d < max(15, l.horizontalAccuracy) { continue }
            trip?.km += d / 1000; last = l
            if Date().timeIntervalSince(saved) > 10 { save() }
        }
    }
}
