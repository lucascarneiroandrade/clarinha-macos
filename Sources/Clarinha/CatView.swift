import AppKit

/// Desenha o sprite atual e repassa os eventos de mouse para quem controla a gata.
final class CatView: NSView {
    /// Tamanho de cada "pixel" do sprite na tela (muda com o tamanho escolhido no menu).
    var scale: CGFloat { didSet { setFrameSize(size); needsDisplay = true } }
    /// Espaço acima do canvas para balões ("z z", "prrr").
    var textSpace: CGFloat { scale >= 3 ? 30 : 16 }

    var sprite: [String] = Art.stand { didSet { if sprite != oldValue { needsDisplay = true } } }
    var facingLeft = false { didSet { if facingLeft != oldValue { needsDisplay = true } } }
    var bubble: String? { didSet { if bubble != oldValue { needsDisplay = true } } }

    var onMouseDown: ((NSPoint) -> Void)?
    var onMouseDragged: ((NSPoint) -> Void)?
    var onMouseUp: ((NSPoint) -> Void)?

    /// Tamanho do canvas em pixels do sprite (sprites menores são alinhados pela base).
    let canvasWidth: Int
    let canvasHeight: Int

    init(scale: CGFloat, canvasWidth: Int, canvasHeight: Int) {
        self.scale = scale
        self.canvasWidth = canvasWidth
        self.canvasHeight = canvasHeight
        super.init(frame: .zero)
        setFrameSize(size)
    }

    required init?(coder: NSCoder) { fatalError("não usado") }

    var size: NSSize {
        NSSize(width: CGFloat(canvasWidth) * scale,
               height: CGFloat(canvasHeight) * scale + textSpace)
    }

    override var isFlipped: Bool { true }

    /// Linha (em pontos) onde começa o desenho do sprite atual.
    private var spriteTop: CGFloat {
        textSpace + CGFloat(canvasHeight - sprite.count) * scale
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.set()
        dirtyRect.fill()

        let top = spriteTop
        let width = sprite.first?.count ?? canvasWidth
        let left = CGFloat((canvasWidth - width) / 2) * scale  // centraliza sprites mais estreitos
        for (y, row) in sprite.enumerated() {
            for (x, ch) in row.enumerated() {
                guard let color = Palette.color(for: ch) else { continue }
                let drawX = facingLeft ? (width - 1 - x) : x
                color.set()
                NSRect(x: left + CGFloat(drawX) * scale, y: top + CGFloat(y) * scale,
                       width: scale, height: scale).fill()
            }
        }

        if let bubble {
            let fontSize: CGFloat = scale >= 3 ? 18 : 13
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.boldSystemFont(ofSize: fontSize),
                .foregroundColor: NSColor.white,
                .strokeColor: NSColor.black,
                .strokeWidth: -3.0,
            ]
            let text = bubble as NSString
            let w = text.size(withAttributes: attrs).width
            let x: CGFloat
            x = facingLeft ? 2 : bounds.width - w - 2
            text.draw(at: NSPoint(x: max(0, x), y: max(0, top - fontSize - 8)), withAttributes: attrs)
        }
    }

    /// Há um pixel da gata neste ponto (coordenadas da view)?
    func isCat(at p: NSPoint) -> Bool {
        let width = sprite.first?.count ?? canvasWidth
        let left = CGFloat((canvasWidth - width) / 2) * scale
        guard p.y >= spriteTop, p.x >= left else { return false }
        let row = Int((p.y - spriteTop) / scale)
        var col = Int((p.x - left) / scale)
        if facingLeft { col = width - 1 - col }
        guard row < sprite.count, col >= 0, col < width else { return false }
        let line = sprite[row]
        return Palette.color(for: line[line.index(line.startIndex, offsetBy: col)]) != nil
    }

    // Recebe o clique mesmo sem a janela estar ativa.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) { onMouseDown?(NSEvent.mouseLocation) }
    override func mouseDragged(with event: NSEvent) { onMouseDragged?(NSEvent.mouseLocation) }
    override func mouseUp(with event: NSEvent) { onMouseUp?(NSEvent.mouseLocation) }
}

/// Janela transparente, sem borda, sempre por cima, que só captura cliques sobre a gata.
func makeOverlayPanel(for view: CatView) -> NSPanel {
    let panel = NSPanel(contentRect: NSRect(origin: .zero, size: view.size),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.level = .floating
    panel.ignoresMouseEvents = true
    panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
    panel.contentView = view
    return panel
}

/// Atualiza `ignoresMouseEvents` conforme o cursor está ou não sobre um pixel da gata.
func updateMouseCapture(panel: NSPanel, view: CatView, forceCapture: Bool) {
    if forceCapture { panel.ignoresMouseEvents = false; return }
    let inWindow = panel.convertPoint(fromScreen: NSEvent.mouseLocation)
    panel.ignoresMouseEvents = !view.isCat(at: view.convert(inWindow, from: nil))
}
