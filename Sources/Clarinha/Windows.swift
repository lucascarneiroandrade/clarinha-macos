import AppKit

/// Uma janela de outro app, em coordenadas do AppKit (origem embaixo à esquerda).
struct WindowInfo {
    let id: Int
    let pid: pid_t
    let frame: NSRect
}

/// O topo visível de uma janela, onde a gata pode ficar em pé.
struct Platform {
    let id: Int
    let frame: NSRect
    var y: CGFloat { frame.maxY }
    /// Trechos horizontais do topo que não estão cobertos por janelas da frente.
    let segments: [ClosedRange<CGFloat>]

    func segment(containing x: CGFloat, tolerance: CGFloat = 0) -> ClosedRange<CGFloat>? {
        segments.first { $0.lowerBound - tolerance <= x && x <= $0.upperBound + tolerance }
    }
}

enum WindowScanner {
    /// Janelas normais visíveis, da mais da frente para a mais de trás.
    /// A posição das janelas não exige permissão de Gravação de Tela (só o título exigiria).
    static func windows(excluding ownPID: pid_t) -> [WindowInfo] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]],
              let primary = NSScreen.screens.first else { return [] }
        let primaryHeight = primary.frame.height

        return list.compactMap { info in
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != ownPID,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0.1,
                  let id = info[kCGWindowNumber as String] as? Int,
                  let dict = info[kCGWindowBounds as String] as? NSDictionary,
                  let cg = CGRect(dictionaryRepresentation: dict as CFDictionary),
                  cg.width >= 120, cg.height >= 60 else { return nil }
            // CoreGraphics usa origem em cima à esquerda; o AppKit, embaixo à esquerda.
            let frame = NSRect(x: cg.minX, y: primaryHeight - cg.maxY, width: cg.width, height: cg.height)
            return WindowInfo(id: id, pid: pid, frame: frame)
        }
    }

    /// Calcula as plataformas: topo de cada janela menos o que estiver coberto por janelas da frente.
    static func platforms(from windows: [WindowInfo], minWidth: CGFloat, headroom: CGFloat) -> [Platform] {
        var result: [Platform] = []
        for (i, w) in windows.enumerated() {
            let edgeY = w.frame.maxY
            // Precisa caber a gata acima do topo (não pode ficar embaixo da barra de menu).
            guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSPoint(x: w.frame.midX, y: edgeY - 1)) }),
                  edgeY <= screen.visibleFrame.maxY - headroom,
                  edgeY > screen.visibleFrame.minY + 40 else { continue }

            var segments: [ClosedRange<CGFloat>] = [w.frame.minX...w.frame.maxX]
            for front in windows[..<i] where front.frame.minY <= edgeY && edgeY <= front.frame.maxY {
                segments = segments.flatMap { subtract(front.frame.minX...front.frame.maxX, from: $0) }
            }
            segments = segments.filter { $0.upperBound - $0.lowerBound >= minWidth }
            if !segments.isEmpty { result.append(Platform(id: w.id, frame: w.frame, segments: segments)) }
        }
        return result
    }

    private static func subtract(_ cut: ClosedRange<CGFloat>, from r: ClosedRange<CGFloat>) -> [ClosedRange<CGFloat>] {
        guard cut.overlaps(r) else { return [r] }
        var parts: [ClosedRange<CGFloat>] = []
        if cut.lowerBound > r.lowerBound { parts.append(r.lowerBound...cut.lowerBound) }
        if cut.upperBound < r.upperBound { parts.append(cut.upperBound...r.upperBound) }
        return parts
    }

    /// O app da frente tem uma janela ocupando a tela inteira (tela cheia, jogos)?
    static func frontAppIsFullscreen(excluding ownPID: pid_t) -> Bool {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier, pid != ownPID else { return false }
        return windows(excluding: ownPID).contains { w in
            w.pid == pid && NSScreen.screens.contains { s in
                abs(w.frame.minX - s.frame.minX) < 2 && abs(w.frame.minY - s.frame.minY) < 2 &&
                abs(w.frame.width - s.frame.width) < 2 && abs(w.frame.height - s.frame.height) < 2
            }
        }
    }
}
