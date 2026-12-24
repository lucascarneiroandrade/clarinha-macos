import AppKit

/// Detecta quando você está longe do Mac: sem mexer no mouse/trackpad e sem digitar.
///
/// Teclas isoladas não contam como atividade. Assim, um script que aperta a barra de espaço a
/// cada 30 s (para o Teams não marcar "ausente") não impede a gata de dormir. Sem a permissão de
/// Acessibilidade o macOS diz quando uma tecla foi apertada, mas não qual; por isso a regra é
/// "digitação de verdade" = pelo menos `burstKeys` teclas dentro de `burstWindow` segundos.
final class IdleMonitor {
    /// Chamado quando muda: true = ficou ocioso, false = você voltou.
    var onChange: ((Bool) -> Void)?
    private(set) var isIdle = false

    let idleAfter: TimeInterval
    private let burstKeys = 3
    private let burstWindow: TimeInterval = 5

    private var lastPoll = Date()
    private var lastKeyAge: TimeInterval = .greatestFiniteMagnitude
    private var keyTimes: [Date] = []
    private var lastTyping = Date()

    private static let pointerEvents: [CGEventType] = [
        .mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown,
        .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .scrollWheel,
    ]

    init(idleAfter: TimeInterval = 180) {
        self.idleAfter = idleAfter
        Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.poll() }
    }

    /// Segundos desde a última atividade que conta (mouse/trackpad ou digitação de verdade).
    var idleSeconds: TimeInterval {
        let pointer = Self.pointerEvents
            .map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }
            .min() ?? .greatestFiniteMagnitude
        return min(pointer, Date().timeIntervalSince(lastTyping))
    }

    private func poll() {
        let now = Date()
        let elapsed = now.timeIntervalSince(lastPoll)
        lastPoll = now

        // tecla nova desde a última leitura? (a idade da última tecla "voltou" em vez de crescer)
        let keyAge = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
        if keyAge + 0.02 < lastKeyAge + elapsed {
            keyTimes.append(now.addingTimeInterval(-keyAge))
        }
        lastKeyAge = keyAge
        keyTimes.removeAll { now.timeIntervalSince($0) > burstWindow }
        if keyTimes.count >= burstKeys { lastTyping = now }

        let idle = idleSeconds >= idleAfter
        if idle != isIdle {
            isIdle = idle
            onChange?(idle)
        }
    }
}
