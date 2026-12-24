import AppKit

/// O pote de petisco ou de água no chão. Enquanto ela come, o próprio desenho dela comendo já traz o pote;
/// este pote aparece por cima dele quando a comida baixa (metade) e fica vazio no fim, até sumir.
final class Snack {
    enum Fill { case full, half, empty }
    enum Kind { case food, water }

    static let emptyStay: TimeInterval = 15  // pote vazio parado antes de sumir
    static let fadeTime: TimeInterval = 1.5  // fade out

    let kind: Kind
    let x: CGFloat
    private let y: CGFloat
    /// Desenhos do pote: cheio, pela metade, vazio.
    private let sprites: [[String]]
    private(set) var fill: Fill = .full
    private var fadeAt: Date?
    private(set) var isGone = false

    let view: CatView
    private let window: NSPanel

    init(kind: Kind, x: CGFloat, floorY: CGFloat) {
        self.kind = kind
        self.x = x
        y = floorY
        sprites = kind == .food ? [Art.bowl0, Art.bowl1, Art.bowl2] : [Art.waterBowl0, Art.waterBowl1, Art.waterBowl2]
        view = CatView(scale: Settings.scale, canvasWidth: sprites.map { $0[0].count }.max()!, canvasHeight: sprites.map(\.count).max()!)
        view.sprite = sprites[0]
        window = makeOverlayPanel(for: view)
        window.setFrameOrigin(NSPoint(x: (x - view.size.width / 2).rounded(), y: y.rounded()))
        window.orderFrontRegardless()
    }

    /// Esconde o pote (o desenho dela comendo já tem o pote cheio) ou mostra por cima dele.
    func setVisible(_ visible: Bool) {
        self.visible = visible
        if visible { window.orderFrontRegardless() } else { window.orderOut(nil) }
    }

    func setFill(_ f: Fill) {
        fill = f
        view.sprite = f == .full ? sprites[0] : (f == .half ? sprites[1] : sprites[2])
        if f == .empty { fadeAt = Date().addingTimeInterval(Self.emptyStay) }  // o pote vazio fica um pouco e some
    }

    private var visible = true

    /// Some/volta junto com a gata (tela cheia), respeitando se o pote estava escondido.
    func setHidden(_ hidden: Bool) {
        guard !isGone else { return }
        if hidden { window.orderOut(nil) } else if visible { window.orderFrontRegardless() }
    }

    func remove() {
        isGone = true
        window.orderOut(nil)
    }

    func tick() {
        guard let fadeAt, !isGone else { return }
        let fading = -fadeAt.timeIntervalSinceNow  // segundos desde que começou a sumir
        guard fading > 0 else { return }
        window.alphaValue = CGFloat(max(0, 1 - fading / Self.fadeTime))
        if fading >= Self.fadeTime { remove() }
    }
}
