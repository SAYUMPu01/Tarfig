import SwiftUI

let yel = Color(red: 1, green: 0.80, blue: 0.12), sign = Color(red: 0, green: 0.40, blue: 0.29)
let red = Color(red: 0.83, green: 0.15, blue: 0.11), panel = Color(red: 0.16, green: 0.18, blue: 0.17), road = Color(red: 0.05, green: 0.06, blue: 0.05)

@main struct NoDozeApp: App {
    @StateObject private var m = Model()
    var body: some Scene {
        WindowGroup {
            Group {
                if let t = m.trip { if t.mode == .drive { DriveView(t: t) } else { RestView(t: t) } } else { SetupView() }
            }
            .environmentObject(m).preferredColorScheme(.dark).tint(yel)
            .onAppear {
                #if DEBUG
                if CommandLine.arguments.contains("-demo") { m.start(every: 5, rest: 120, distance: 750) }
                #endif
            }
        }
    }
}

struct Big: ButtonStyle {
    var bg: Color, fg = Color.white, h: CGFloat = 60
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.title3.bold()).multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: h).padding(.horizontal, 8)
            .background(bg.opacity(c.isPressed ? 0.7 : 1)).foregroundColor(fg).clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

struct SetupView: View {
    @EnvironmentObject var m: Model
    @AppStorage("sleep") var sleep = 2
    @AppStorage("every") var every = 5.0
    @AppStorage("rest") var rest = 120.0
    @AppStorage("dist") var dist = 750.0
    @AppStorage("mix") var mix = false
    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("ชลบุรี ไป น่าน").font(.largeTitle.bold())
                    Text("เพื่อนขับที่คอยเช็กว่าคุณยังตื่น")
                }.padding(.vertical, 8).listRowBackground(sign)
                Text("แอปนี้ป้องกันหลับในไม่ได้ ถ้าเริ่มง่วง ให้จอดในที่ปลอดภัยแล้วงีบทันที").bold().listRowBackground(red)
            }
            Section("เมื่อคืนนอนมากี่ชั่วโมง") {
                Picker("ชั่วโมงนอน", selection: $sleep) { Text("ต่ำกว่า 6").tag(1); Text("6 ถึง 7").tag(2); Text("7 ขึ้นไป").tag(3) }.pickerStyle(.segmented)
                if sleep == 1 { Text("นอนน้อยเกินไปสำหรับทางไกล ควรนอนก่อนแล้วค่อยออก แอปจะเช็กทุกประมาณ 3 นาที").foregroundColor(yel) }
            }
            Section("เช็กว่ายังตื่นทุก") {
                Picker("ช่วงเช็ก", selection: $every) { Text("3 นาที").tag(3.0); Text("5 นาที").tag(5.0); Text("10 นาที").tag(10.0) }.pickerStyle(.segmented)
            }
            Section("เตือนจอดพักทุก") {
                Picker("ช่วงพัก", selection: $rest) { Text("1 ชม.").tag(60.0); Text("1.5 ชม.").tag(90.0); Text("2 ชม.").tag(120.0) }.pickerStyle(.segmented)
            }
            Section {
                Stepper("ระยะทางรวม \(Int(dist)) กม.", value: $dist, in: 10...2000, step: 10)
                Toggle("เปิดเพลงจากแอปอื่นไปด้วย", isOn: $mix)
            } footer: { Text(mix ? "ปุ่มเล่นบนพวงมาลัยและหน้าจอล็อกจะใช้ตอบไม่ได้" : "ตอนล็อกจอ กดปุ่มเล่นหรือหยุดบนพวงมาลัย หูฟัง หรือหน้าจอล็อก เพื่อตอบว่ายังตื่น") }
            Section("ทดสอบก่อนออกรถ") {
                Button("ลองเสียงปลุกดังสุด") { m.testSiren() }
                Button("ทดสอบ GPS") { m.testGPS() }
                Text(m.gps).foregroundColor(.secondary)
            }
            Button("เริ่มขับ") { m.start(every: sleep == 1 ? 3 : every, rest: rest, distance: dist) }
                .buttonStyle(Big(bg: yel, fg: .black)).listRowInsets(EdgeInsets())
        }
    }
}

func dur(_ s: TimeInterval) -> String { let m = max(0, Int(s) / 60); return m >= 60 ? "\(m / 60) ชม. \(m % 60) น." : "\(m) น." }

struct Stats: View {
    let v: [(String, String)]
    var body: some View {
        HStack { ForEach(v, id: \.1) { x in VStack { Text(x.0).font(.system(size: 36, weight: .bold)).foregroundColor(yel).minimumScaleFactor(0.5).lineLimit(1); Text(x.1).font(.footnote) }.frame(maxWidth: .infinity) } }
    }
}

struct DriveView: View {
    @EnvironmentObject var m: Model
    let t: Trip
    var body: some View {
        let l = t.level(m.now), left = t.restLeft(m.now), d = t.drivenNow(m.now), flash = l == 2 && Int(m.now.timeIntervalSince1970) % 2 == 0
        let bg = l == nil ? panel : l == 2 ? (flash ? Color.white : red) : yel
        let fg = l == nil ? Color.white : l == 2 && !flash ? Color.white : Color.black
        VStack(spacing: 10) {
            HStack { Text("ขับแล้ว " + dur(d)); Spacer(); Text(left > 0 ? "พักในอีก " + dur(left) : "ถึงเวลาพักแล้ว") }.foregroundColor(.secondary)
            Stats(v: [(m.speed.map { "\(Int($0.rounded()))" } ?? "--", "กม./ชม."), (String(format: "%.1f", t.km), "ไปแล้ว กม."), ("\(Int(max(0, t.distance - t.km)))", "เหลือ กม.")])
            if let w = warning(d) { Text(w).bold().frame(maxWidth: .infinity).padding(8).background(red).clipShape(RoundedRectangle(cornerRadius: 10)) }
            Button { m.answer() } label: {
                VStack(spacing: 12) {
                    Text(l != nil ? (l == 2 ? "ตื่น!" : "แตะจอ") : t.must ? "หาที่จอด" : left <= 0 ? "แวะพัก" : "กำลังขับ").font(.system(size: 68, weight: .semibold)).minimumScaleFactor(0.4).lineLimit(1)
                    Text(l != nil ? "แตะตรงไหนก็ได้ในช่องนี้" : t.must ? "จอดที่จุดพักที่ใกล้ที่สุด แล้วงีบ" : left <= 0 ? "จอดที่จุดพักถัดไป" : "ได้ยินเสียงแล้วค่อยแตะ").font(.title3)
                }.frame(maxWidth: .infinity, maxHeight: .infinity).background(bg).foregroundColor(fg).clipShape(RoundedRectangle(cornerRadius: 20)).contentShape(Rectangle())
            }.buttonStyle(.plain)
            HStack(spacing: 10) {
                Button("ฉันง่วง") { m.sleepy() }.buttonStyle(Big(bg: red, h: 80))
                Button("จอดรถแล้ว") { m.park() }.buttonStyle(Big(bg: sign, h: 80))
            }
        }.padding(10).background((t.must ? red : road).ignoresSafeArea())
    }
    func warning(_ d: TimeInterval) -> String? {
        if m.sound.failed { return "เสียงไม่ทำงาน จอดแล้วเปิดแอปใหม่" }
        if let n = m.note { return n }
        if d >= 8 * 3600 { return "ขับเกิน 8 ชั่วโมงแล้ว ควรเปลี่ยนคนขับหรือค้างคืน" }
        return m.speed == nil ? m.gps : nil
    }
}

struct RestView: View {
    @EnvironmentObject var m: Model
    let t: Trip
    var body: some View {
        let l = (t.until ?? m.now).timeIntervalSince(m.now), done = l <= 0
        let canGo = t.mode == .brk || (t.mode == .wake && done) || (t.mode == .pick && !t.wasSleepy)
        ScrollView {
            VStack(spacing: 14) {
                Text(title(done)).font(.largeTitle.bold())
                Text(info(done)).font(.title3)
                if !done { Text(String(format: "%d:%02d", Int(l.rounded(.up)) / 60, Int(l.rounded(.up)) % 60)).font(.system(size: 84, weight: .bold)).monospacedDigit() }
                if t.mode != .nap {
                    let h = t.driven / 3600, v = h > 1.0 / 12 ? t.km / h : 0
                    Stats(v: [("\(Int(t.km))", "ไปแล้ว กม."), ("\(Int(max(0, t.distance - t.km)))", "เหลือ กม."), (v > 0 ? "\(Int(v))" : "--", "เฉลี่ย กม./ชม.")]).padding(12).background(panel).clipShape(RoundedRectangle(cornerRadius: 14))
                    Button(t.mode == .wake ? "ยังง่วง งีบต่อ 20 นาที" : "งีบ 20 นาที") { m.nap() }.buttonStyle(Big(bg: yel, fg: .black))
                } else {
                    Button(done ? "ตื่นแล้ว ปิดเสียง" : "ตื่นก่อนเวลา") { m.wakeUp() }.buttonStyle(Big(bg: yel, fg: .black, h: 100))
                }
                if t.mode == .pick { Button("พักยืดเส้น 15 นาที") { m.brk() }.buttonStyle(Big(bg: panel)) }
                if canGo { Button("ตื่นเต็มที่แล้ว ขับต่อ") { m.resume(newDriver: false) }.buttonStyle(Big(bg: sign)) }
                if t.mode != .nap {
                    Button("เปลี่ยนคนขับแล้ว ขับต่อ") { m.resume(newDriver: true) }.buttonStyle(Big(bg: panel))
                    Button("จบการเดินทาง") { m.end() }.buttonStyle(Big(bg: panel))
                }
            }.multilineTextAlignment(.center).padding(16)
        }.background(road.ignoresSafeArea())
    }
    func title(_ done: Bool) -> String {
        switch t.mode {
        case .pick: return t.wasSleepy ? "จอดแล้ว งีบก่อนนะ" : "จอดแล้ว พักสักหน่อย"
        case .nap: return done ? "ครบเวลา ตื่นได้แล้ว" : "นอนได้เลย เดี๋ยวปลุก"
        case .wake: return done ? "พร้อมขับหรือยัง" : "รอให้ตื่นเต็มที่ก่อน"
        default: return done ? "ครบเวลาพักแล้ว" : "ลงไปเดินยืดเส้น"
        }
    }
    func info(_ done: Bool) -> String {
        switch t.mode {
        case .pick: return "จอดในที่สว่างและมีคน ล็อกประตูรถ และให้อากาศถ่ายเท"
        case .nap: return "ไม่ควรติดเครื่องนอนในรถที่ปิดสนิท และตั้งนาฬิกาปลุก iPhone สำรองไว้ด้วย"
        case .wake where !done: return "เพิ่งตื่นจะยังมึนอยู่ ลุกเดิน ล้างหน้า ดื่มน้ำ"
        default: return "ถ้ายังง่วงอยู่ ให้งีบต่อ อย่าเพิ่งขับ"
        }
    }
}
