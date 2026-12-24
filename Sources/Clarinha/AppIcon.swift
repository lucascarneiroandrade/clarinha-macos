import AppKit

/// Ícone do app: a Clarinha sentada num quadrado arredondado, em todos os tamanhos de um .iconset
/// (o script tools/make_app.sh transforma em .icns com o `iconutil`).
enum AppIcon {
    static func render(into dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for base in [16, 32, 128, 256, 512] {
            for mult in [1, 2] {
                let px = base * mult
                let name = mult == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
                if let png = image(px).representation(using: .png, properties: [:]) {
                    try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
                }
            }
        }
    }

    private static func image(_ px: Int) -> NSBitmapImageRep {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let size = CGFloat(px)
        // fundo: quadrado arredondado azul-claro (com margem, como os ícones do macOS)
        let inset = size * 0.09
        let bg = NSRect(x: inset, y: inset, width: size - 2 * inset, height: size - 2 * inset)
        NSColor(red: 0.62, green: 0.78, blue: 0.93, alpha: 1).setFill()
        NSBezierPath(roundedRect: bg, xRadius: bg.width * 0.22, yRadius: bg.width * 0.22).fill()
        // a gata sentada, centralizada, pixels inteiros quando dá
        let sprite = Art.sit
        let w = sprite[0].count, h = sprite.count
        let cell = max(1, floor(bg.height * 0.82 / CGFloat(max(w, h))))
        let left = (size - CGFloat(w) * cell) / 2
        let bottom = (size - CGFloat(h) * cell) / 2
        for (y, row) in sprite.enumerated() {
            for (x, ch) in row.enumerated() {
                guard let color = Palette.color(for: ch) else { continue }
                color.setFill()
                NSRect(x: left + CGFloat(x) * cell, y: bottom + CGFloat(h - 1 - y) * cell,
                       width: cell, height: cell).fill()
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }
}
