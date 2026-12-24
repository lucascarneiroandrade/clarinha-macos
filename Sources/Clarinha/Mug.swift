import AppKit

/// A caneca que a Clarinha derruba da janela. Fica em cima de uma janela (acompanhando se a
/// janela se mexer); empurrada, tomba, cai com gravidade e se espatifa no chão (ou numa janela
/// mais baixa); os cacos somem depois de alguns segundos.
final class Mug {
    enum Phase {
        case resting(platformID: Int)
        case tipping(until: Date)
        case falling
        case broken(until: Date)
        case gone
    }

    /// Para que lado ela vai cair quando for empurrada (+1 direita, -1 esquerda): para a beirada mais perto.
    let pushDir: CGFloat
    private(set) var phase: Phase
    private(set) var x: CGFloat
    private var y: CGFloat
    private var vx: CGFloat = 0
    private var vy: CGFloat = 0
    private var platformFrameX: CGFloat
    private var origin: Int?   // janela de onde caiu (não pousa nela de novo)

    private static let frames = [Art.mug0, Art.mug1, Art.mug2, Art.mug3]
    let view = CatView(scale: Settings.scale,
                       canvasWidth: Mug.frames.map { $0[0].count }.max()!,
                       canvasHeight: Mug.frames.map(\.count).max()!)
    private let window: NSPanel

    var isResting: Bool { if case .resting = phase { return true } else { return false } }
    var isGone: Bool { if case .gone = phase { return true } else { return false } }
    var platformID: Int? { if case .resting(let id) = phase { return id } else { return nil } }
    /// Largura da caneca em pé, em pontos.
    var width: CGFloat { CGFloat(Art.mug0[0].count) * view.scale }

    init(x: CGFloat, on platform: Platform, pushDir: CGFloat) {
        self.x = x
        self.y = platform.y
        self.pushDir = pushDir
        platformFrameX = platform.frame.minX
        phase = .resting(platformID: platform.id)
        view.sprite = Art.mug0
        window = makeOverlayPanel(for: view)
        place()
        window.orderFrontRegardless()
    }

    /// A pata encostou: tomba para o lado da beirada.
    func push() {
        guard let id = platformID else { return }
        origin = id
        view.facingLeft = pushDir < 0  // os desenhos tombam para a direita
        phase = .tipping(until: Date().addingTimeInterval(0.25))
    }

    /// Some/volta junto com a gata (tela cheia).
    func setHidden(_ hidden: Bool) {
        guard !isGone else { return }
        if hidden { window.orderOut(nil) } else { window.orderFrontRegardless() }
    }

    func remove() {
        phase = .gone
        window.orderOut(nil)
    }

    func tick(dt: CGFloat, platforms: [Platform], floorY: CGFloat, gravity: CGFloat) {
        let now = Date()
        switch phase {
        case .resting(let id):
            // acompanha a janela; se ela sumir ou cobrir o lugar da caneca, a caneca cai
            guard let p = platforms.first(where: { $0.id == id }) else { startFalling(vx: 0, from: nil); break }
            x += p.frame.minX - platformFrameX
            platformFrameX = p.frame.minX
            y = p.y
            if p.segment(containing: x) == nil { startFalling(vx: 0, from: id) }

        case .tipping(let until):
            view.sprite = Art.mug1
            x += pushDir * 70 * dt  // escorrega para a beirada enquanto tomba
            if now >= until {
                startFalling(vx: pushDir * 120, from: origin)
                vy = 140
            }

        case .falling:
            view.sprite = Art.mug2
            let prevY = y
            vy -= gravity * dt
            y += vy * dt
            x += vx * dt
            if vy <= 0, let landY = surface(from: prevY, to: y, platforms: platforms, floorY: floorY) {
                y = landY
                view.sprite = Art.mug3
                phase = .broken(until: now.addingTimeInterval(4))
            }

        case .broken(let until):
            // os cacos somem devagar
            let left = until.timeIntervalSince(now)
            window.alphaValue = CGFloat(max(0, min(1, left)))
            if left <= 0 { remove() }

        case .gone:
            return
        }
        place()
    }

    private func startFalling(vx: CGFloat, from id: Int?) {
        origin = id
        self.vx = vx
        vy = 0
        phase = .falling
    }

    /// Topo de janela (ou chão) atravessado nesta queda.
    private func surface(from prevY: CGFloat, to newY: CGFloat, platforms: [Platform], floorY: CGFloat) -> CGFloat? {
        var best: CGFloat?
        for p in platforms where p.id != origin && p.y <= prevY + 0.5 && p.y >= newY && p.segment(containing: x) != nil {
            best = max(best ?? p.y, p.y)
        }
        if best == nil && newY <= floorY { best = floorY }
        return best
    }

    private func place() {
        window.setFrameOrigin(NSPoint(x: (x - view.size.width / 2).rounded(), y: y.rounded()))
    }
}
