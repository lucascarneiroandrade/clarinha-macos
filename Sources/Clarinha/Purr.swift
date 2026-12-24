import AppKit

/// Som de ronrono sintetizado na hora (sem arquivo de áudio):
/// ruído grave pulsando ~26 vezes por segundo, com o ritmo da respiração.
final class Purr {
    private let sound: NSSound?
    private(set) var isPlaying = false

    init() {
        sound = NSSound(data: Purr.makeWav())
        sound?.loops = true
        sound?.volume = 0.7
    }

    func start() {
        guard !isPlaying else { return }
        isPlaying = true
        sound?.play()
    }

    func stop() {
        guard isPlaying else { return }
        isPlaying = false
        sound?.stop()
    }

    private static func makeWav() -> Data {
        let rate = 22050
        let duration = 2.0  // um ciclo de respiração (inspira + expira), em loop
        let count = Int(Double(rate) * duration)
        var samples = [Double](repeating: 0, count: count)

        var low = 0.0, low2 = 0.0
        for i in 0..<count {
            let t = Double(i) / Double(rate)
            // ruído filtrado duas vezes (fica grave e "abafado")
            let noise = Double.random(in: -1...1)
            low += 0.04 * (noise - low)
            low2 += 0.04 * (low - low2)
            // pulsos do ronrono
            let pulseFreq = t < 0.95 ? 24.0 : 27.0
            let pulse = pow(0.5 + 0.5 * sin(2 * .pi * pulseFreq * t), 3)
            // envelope da respiração: inspira (mais fraco), pausa, expira
            let env: Double
            switch t {
            case ..<0.9:  env = 0.55 * sin(.pi * t / 0.9)
            case ..<1.0:  env = 0
            case ..<1.95: env = sin(.pi * (t - 1.0) / 0.95)
            default:      env = 0
            }
            samples[i] = low2 * pulse * env
        }

        let peak = samples.map(abs).max() ?? 1
        let pcm: [Int16] = samples.map { Int16(max(-1, min(1, $0 / peak * 0.9)) * Double(Int16.max)) }

        var data = Data()
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        let byteCount = UInt32(pcm.count * 2)
        data.append(contentsOf: Array("RIFF".utf8)); u32(36 + byteCount)
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8)); u32(16); u16(1); u16(1)
        u32(UInt32(rate)); u32(UInt32(rate * 2)); u16(2); u16(16)
        data.append(contentsOf: Array("data".utf8)); u32(byteCount)
        pcm.forEach { u16(UInt16(bitPattern: $0)) }
        return data
    }
}
