import AppKit

enum Palette {
    /// Cor de um pixel do sprite; `nil` = transparente. A paleta vem dos sprites importados (Art).
    static func color(for c: Character) -> NSColor? {
        Art.colors[c]
    }
}
