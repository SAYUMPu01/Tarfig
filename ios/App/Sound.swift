import AVFoundation
import MediaPlayer

/// เล่นเสียงเงียบวนไว้ เพื่อให้แอปทำงานต่อตอนล็อกจอ
final class Sound: NSObject {
    private var players: [String: AVAudioPlayer] = [:]
    private var looping: String?
    private(set) var mixed = false     // true = มีแอปอื่นใช้เสียงอยู่ ปุ่มพวงมาลัยใช้ไม่ได้
    private(set) var failed = false
    private var running = false
    private var preferMix = false
    var onButton: (() -> Void)?

    override init() {
        super.init()
        let S: [(String, [(Double, Double)], Double, Bool)] = [
            ("silence", [(0, 2)], 0, false),
            ("chime", [(880, 0.18), (0, 0.06), (1175, 0.35)], 0.6, false),
            ("loud", [(1000, 0.2), (0, 0.1), (1000, 0.2), (0, 0.5)], 0.9, true),
            ("siren", [(900, 0.22), (1400, 0.22)], 1, true),
            ("rest", [(660, 0.3), (880, 0.3), (1100, 0.5), (0, 0.2), (660, 0.3), (880, 0.3), (1100, 0.5)], 0.8, false)]
        for (name, notes, amp, hard) in S {
            let p = try? AVAudioPlayer(data: Sound.wav(notes, amp, hard))
            p?.numberOfLoops = ["silence", "loud", "siren"].contains(name) ? -1 : 0
            p?.prepareToPlay(); players[name] = p
        }
        let nc = NotificationCenter.default
        nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            let raw = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            if raw == AVAudioSession.InterruptionType.began.rawValue { self?.preferMix = true } else { self?.keepAlive() }
        }
        let cc = MPRemoteCommandCenter.shared()
        for cmd in [cc.playCommand, cc.pauseCommand, cc.togglePlayPauseCommand] {
            cmd.addTarget { [weak self] _ in DispatchQueue.main.async { self?.onButton?() }; return .success }
        }
    }

    func start(mix: Bool) { running = true; preferMix = mix; keepAlive(force: true) }

    func keepAlive(force: Bool = false) {
        guard running, force || players["silence"]?.isPlaying != true || (looping != nil && players[looping!]?.isPlaying != true) else { return }
        let s = AVAudioSession.sharedInstance()
        func go(_ mix: Bool) -> Bool {
            do {
                try s.setCategory(.playback, mode: .default, options: mix ? [.mixWithOthers] : [])
                try s.setActive(true); mixed = mix
                return players["silence"]?.play() ?? false
            } catch { return false }
        }
        failed = !(go(preferMix) || go(true))
        if !failed, let l = looping { players[l]?.play() }
    }

    func once(_ n: String) { keepAlive(); players[n]?.currentTime = 0; if players[n]?.play() != true { failed = true } }
    func loop(_ n: String?) {
        if n == looping { keepAlive(); return }
        if let l = looping { players[l]?.stop(); players[l]?.currentTime = 0 }
        looping = n; keepAlive()
        if let n { if players[n]?.play() != true { failed = true } }
    }
    func stop() {
        running = false; loop(nil); players.values.forEach { $0.stop() }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    func title(_ t: String, _ sub: String) {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [MPMediaItemPropertyTitle: t, MPMediaItemPropertyArtist: sub, MPNowPlayingInfoPropertyIsLiveStream: true, MPNowPlayingInfoPropertyPlaybackRate: 1.0]
    }

    static func wav(_ notes: [(Double, Double)], _ amp: Double, _ hard: Bool) -> Data {
        let rate = 22050.0
        var pcm = Data()
        for (f, d) in notes {
            let c = Int(d * rate)
            for i in 0..<c {
                var v = sin(2 * Double.pi * f * Double(i) / rate)
                if hard { v = max(-1, min(1, v * 4)) }
                let edge = min(1, Double(min(i, c - i)) / 200)
                withUnsafeBytes(of: Int16(v * amp * edge * 32000).littleEndian) { pcm.append(contentsOf: $0) }
            }
        }
        var h = Data()
        func u32(_ x: Int) { withUnsafeBytes(of: UInt32(x).littleEndian) { h.append(contentsOf: $0) } }
        func u16(_ x: Int) { withUnsafeBytes(of: UInt16(x).littleEndian) { h.append(contentsOf: $0) } }
        h.append(Data("RIFF".utf8)); u32(36 + pcm.count); h.append(Data("WAVEfmt ".utf8)); u32(16); u16(1); u16(1)
        u32(22050); u32(44100); u16(2); u16(16); h.append(Data("data".utf8)); u32(pcm.count)
        return h + pcm
    }
}
