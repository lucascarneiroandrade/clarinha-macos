import AppKit

/// `Clarinha --preview arquivo.png` gera uma folha com todos os sprites (tamanho real x3).
enum Preview {
    static func render(to path: String) {
        let scale = 3
        let maxWidth = 1400
        // posiciona os sprites em linhas, da esquerda para a direita
        var placed: [(String, [String], Int, Int)] = []
        var x = 10, y = 10, rowHeight = 0
        for (name, sprite) in Art.all {
            let w = sprite[0].count * scale, h = sprite.count * scale + 22
            if x + w > maxWidth { x = 10; y += rowHeight + 10; rowHeight = 0 }
            placed.append((name, sprite, x, y))
            x += w + 14
            rowHeight = max(rowHeight, h)
        }
        let width = maxWidth, height = y + rowHeight + 10

        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor(red: 0.35, green: 0.55, blue: 0.78, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()

        for (name, sprite, px, py) in placed {
            let top = height - py  // o AppKit cresce para cima
            (name as NSString).draw(at: NSPoint(x: px, y: top - 16),
                                    withAttributes: [.font: NSFont.boldSystemFont(ofSize: 12),
                                                     .foregroundColor: NSColor.white])
            for (row, line) in sprite.enumerated() {
                for (col, ch) in line.enumerated() {
                    guard let color = Palette.color(for: ch) else { continue }
                    color.setFill()
                    NSRect(x: px + col * scale, y: top - 22 - (row + 1) * scale, width: scale, height: scale).fill()
                }
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
        print("Pré-visualização salva em \(path)")
    }
}
