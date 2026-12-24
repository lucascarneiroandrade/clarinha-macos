import AppKit

/// O "cérebro" da gata: estados, movimento, física, janelas e interação com o mouse.
final class Cat {
    /// Para onde ela quer pular.
    struct JumpPlan {
        let platformID: Int
        let landX: CGFloat
        let y: CGFloat
        /// Pulo em duas etapas: primeiro na parede (borda da tela), depois na janela.
        var wall: WallPlan? = nil
    }

    /// Onde ela agarra a parede: a borda da tela (`side` = +1 direita, -1 esquerda) e a altura.
    struct WallPlan {
        let edgeX: CGFloat
        let side: CGFloat
        let y: CGFloat
    }

    indirect enum State {
        case standing(until: Date)
        case sitting(until: Date)
        case walking(targetX: CGFloat)
        case licking(until: Date)
        case stretching(until: Date)
        case sleeping(until: Date)
        case bellyUp(until: Date)                       // de barriga pra cima
        case purring(until: Date)
        case crouching(until: Date)                     // caça: se prepara, balançando o rabo
        case chasing(until: Date)                       // caça: corre até o mouse
        case heading(JumpPlan, takeoffX: CGFloat)       // anda até o ponto de onde vai pular
        case preparing(JumpPlan, until: Date)           // agacha antes de pular
        case held                                       // sendo arrastada
        case toWall(JumpPlan)                           // voando até a parede
        case clinging(JumpPlan, until: Date)            // agarrada na parede, antes do impulso
        case airborne                                   // pulando ou caindo
        case landing(until: Date)                       // aterrissando
        case toMug(targetX: CGFloat)                    // andando até o lado da caneca
        case eyeing(until: Date)                        // olha para você antes de derrubar ("vou fazer, hein")
        case swiping(until: Date)                       // pata na caneca
        case toBowl(targetX: CGFloat, Snack.Kind)       // correndo até o pote de petisco ou de água
        case eating(since: Date, Snack.Kind)            // comendo ou bebendo (até esvaziar o pote)
        case transition([[String]], every: Double, then: State)  // quadros de passagem (deitar, levantar)
    }

    // Ajustes de comportamento
    // velocidades no tamanho médio; acompanham o tamanho, para as patas não escorregarem
    var walkSpeed: CGFloat { 90 * view.scale / 2 }   // px/s (combina com a passada de assets/gemini/andando_passada_longa.jpeg)
    var runSpeed: CGFloat { 230 * view.scale / 2 }   // px/s (caçando, indo ao petisco)
    let gravity: CGFloat = 2200     // px/s²
    let maxJumpUp: CGFloat = 1200   // qualquer janela da tela (com o Dock escondido, o chão é a borda de baixo)
    let wallJumpFrom: CGFloat = 380 // acima disso, prefere subir pela parede
    let wallMaxReach: CGFloat = 650 // distância máxima da parede até onde vai pousar
    let dragThreshold: CGFloat = 4  // px de movimento até virar "arrastar"
    let maxPurr: TimeInterval = 10  // ronrono máximo seguido, por mais que você clique
    let mugEveryMinutes = 45.0      // caneca aparecendo sozinha: em média uma vez a cada 45 min (raro)
    let snackEveryMinutes = 90.0    // petisco aparecendo sozinho: em média uma vez a cada 90 min (mais raro)
    let waterEveryMinutes = 45.0    // água aparecendo sozinha: como a caneca
    let eatSeconds: TimeInterval = 60    // tempo comendo até o pote de petisco esvaziar
    let drinkSeconds: TimeInterval = 20  // gato não bebe tanta água: no máximo 20 s

    // Animações (sprites do Gemini, em Art)
    private static let walkCycle = [Art.walk0, Art.walk1, Art.walk2, Art.walk3, Art.walk4, Art.walk5, Art.walk6, Art.walk7]
    private static let runCycle = [Art.run0, Art.run1, Art.run2, Art.run3]
    private static let sleepCycle = [Art.sleep0, Art.sleep1, Art.sleep2, Art.sleep1]  // respirando
    private static let lickCycle = [Art.lick0, Art.lick1]
    // Deitar e levantar (assets/gemini/deitando.jpeg): sentada → abaixando → de bruços → se ajeitando
    private static let lieDownToSleep = [Art.lie1, Art.lie2, Art.lie3]
    // Rolar (assets/gemini/rolando.jpeg): de bruços → tombando de lado → de lado → barriga pra cima (roll3)
    private static let lieDownToRoll = [Art.lie1, Art.lie2, Art.roll1, Art.roll2]
    private static let getUpFromSleep = [Art.lie3, Art.lie2, Art.lie1]
    private static let getUpFromBelly = [Art.roll2, Art.roll1, Art.lie2, Art.lie1]
    /// Gestos ao comer: cada um com seus quadros, a troca entre eles e a duração sorteada.
    private enum EatMove { case down, rising, chewing, lickingLips, glancing, lowering }
    private var eatMove: EatMove = .down
    private var eatMoveStart = Date()
    private var eatMoveUntil = Date()
    private static let hangCycle = [Art.hang0, Art.hang1, Art.hang2, Art.hang3, Art.hang2, Art.hang1]

    /// Canvas grande o bastante para todos os sprites.
    private static let smallSprites = Art.all.map { $0.1 }
    let view = CatView(scale: Settings.scale,
                       canvasWidth: Cat.smallSprites.map { $0[0].count }.max()!,
                       canvasHeight: Cat.smallSprites.map(\.count).max()!)
    let window: NSPanel
    let purr = Purr()
    private let ownPID = ProcessInfo.processInfo.processIdentifier

    private(set) var state: State = .sitting(until: Date().addingTimeInterval(2))
    private var x: CGFloat = 0   // centro horizontal (coordenadas de tela)
    private var y: CGFloat = 0   // altura dos pés (base da janela)
    private var vx: CGFloat = 0
    private var vy: CGFloat = 0

    /// Onde ela está pisando: `nil` = chão; senão, o número da janela.
    private var support: Int?
    private var supportFrameX: CGFloat = 0
    private var platforms: [Platform] = []
    private var lastScan = Date.distantPast

    private var lastTick = Date()
    private var stateTime: TimeInterval = 0
    private var nextBlink = Date().addingTimeInterval(3)
    private var mouseDownAt: NSPoint?
    private var forceWall = false  // "Subir numa janela agora": sempre pela parede, se der
    private var stuckTime: TimeInterval = 0  // há quanto tempo ela "anda" sem sair do lugar
    private var purrStart = Date()           // quando começou o ronrono atual
    private var afterSit: State?             // o que fazer quando terminar de sentar (deitar, se lamber)
    private var resumeAfterPurr: State?      // carinho dormindo/deitada: volta para isso depois do ronrono
    private(set) var mug: Mug?               // caneca em cima de uma janela, esperando ser derrubada
    private var mugTries = 0                 // tentativas de chegar até a caneca
    private(set) var snack: Snack?           // pote de petisco no chão
    private(set) var water: Snack?           // pote de água no chão                // sentada: quando vira para o outro lado
    private var swatting = false             // este pulo é no cursor (usa as poses de alcançar)
    private var droppingThrough: Int?        // janela de onde ela pulou para baixo (não pousa nela de novo)
    private var idleSleep = false  // você está longe do Mac: ela dorme até você voltar
    private var size: NSSize { view.size }

    init() {
        window = makeOverlayPanel(for: view)
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        x = screen.midX
        y = screen.minY
        place()
        window.orderFrontRegardless()

        view.onMouseDown = { [weak self] p in self?.mouseDown(p) }
        view.onMouseDragged = { [weak self] p in self?.mouseDragged(p) }
        view.onMouseUp = { [weak self] p in self?.mouseUp(p) }

        Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        // de vez em quando aparece uma caneca ou um petisco sozinho (sorteio a cada minuto)
        Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            guard let self, !self.idleSleep, self.canNap else { return }
            if self.snack == nil, Double.random(in: 0..<1) < 1 / self.snackEveryMinutes {
                self.giveSnack()
            } else if self.water == nil, Double.random(in: 0..<1) < 1 / self.waterEveryMinutes {
                self.giveWater()
            } else if self.mug == nil, Double.random(in: 0..<1) < 1 / self.mugEveryMinutes {
                self.placeMug()
            }
        }
    }

    // MARK: - Menu: tamanho, chamar

    /// Muda o tamanho da gata (e das canecas/potes que aparecerem depois).
    func setScale(_ s: CGFloat) {
        Settings.scale = s
        view.scale = s
        window.setContentSize(view.size)
        place()
    }

    /// Pelo menu: a gata aparece no cursor e cai até o chão (ou uma janela). Útil se ela sumiu de vista.
    func callHere() {
        guard !isHeld, !hiddenForFullscreen else { return }
        let mouse = NSEvent.mouseLocation
        x = mouse.x
        y = mouse.y - size.height / 2
        vx = 0; vy = 0
        support = nil
        droppingThrough = nil
        set(.airborne)
        place()
    }

    // MARK: - Tela cheia: some enquanto um app/jogo estiver em tela cheia

    private(set) var hiddenForFullscreen = false
    private var lastFullscreenCheck = Date.distantPast

    private func checkFullscreen(_ now: Date) {
        guard now.timeIntervalSince(lastFullscreenCheck) >= 1 else { return }
        lastFullscreenCheck = now
        let full = WindowScanner.frontAppIsFullscreen(excluding: ownPID)
        guard full != hiddenForFullscreen else { return }
        hiddenForFullscreen = full
        if full {
            purr.stop()
            window.orderOut(nil)
            mug?.setHidden(true)
            snack?.setHidden(true)
            water?.setHidden(true)
        } else {
            lastTick = now
            window.orderFrontRegardless()
            mug?.setHidden(false)
            snack?.setHidden(false)
            water?.setHidden(false)
        }
    }

    // MARK: - Ociosidade

    /// Você ficou longe do Mac (true) ou voltou (false).
    func setIdle(_ idle: Bool) {
        idleSleep = idle
        if !idle, case .sleeping(let until) = state, until == .distantFuture {
            set(gettingUp(from: state, then: .stretching(until: after(1.5...2.5))))  // você voltou: acorda e se espreguiça
        }
    }

    /// Pode deitar para dormir agora? (não no meio de um pulo, sendo segurada ou na parede)
    private var canNap: Bool {
        switch state {
        case .heading, .preparing, .toWall, .clinging, .airborne, .held, .sleeping, .eyeing, .swiping, .eating,
             .transition:
            return false
        default: return true
        }
    }

    /// Pelo menu: deita de barriga pra cima agora (se não estiver no ar ou sendo segurada).
    func flop() {
        guard !isHeld, !isAirborne else { return }
        fromSitting(.bellyUp(until: after(15...30)))
    }

    /// Pelo menu: põe uma caneca perto da beirada de uma janela; ela vai lá e derruba.
    /// Retorna false se não houver janela com espaço.
    @discardableResult
    func placeMug() -> Bool {
        mug?.remove()
        mug = nil
        let screenFrame = screen.frame.insetBy(dx: 40, dy: 0)
        var spots: [(Platform, CGFloat, CGFloat)] = []  // janela, x da caneca, lado da queda
        for p in platforms {
            for seg in p.segments where seg.upperBound - seg.lowerBound >= 160 {
                for (edge, side) in [(seg.lowerBound, CGFloat(-1)), (seg.upperBound, CGFloat(1))]
                where screenFrame.minX < edge && edge < screenFrame.maxX {
                    spots.append((p, edge - side * 24, side))
                }
            }
        }
        // de preferência na janela em que ela já está
        let mine = spots.filter { $0.0.id == support }
        guard let (p, mx, side) = (mine.isEmpty ? spots : mine).randomElement() else { return false }
        mug = Mug(x: mx, on: p, pushDir: side)
        mugTries = 0
        if canNap && !idleSleep { _ = goToMug() }
        return true
    }

    /// Pelo menu: põe um pote de petisco no chão, perto dela; ela corre e come até esvaziar.
    func giveSnack() { putBowl(.food) }

    /// Pelo menu: põe um pote de água no chão, perto dela; ela vai e bebe até esvaziar.
    func giveWater() { putBowl(.water) }

    private func bowl(_ kind: Snack.Kind) -> Snack? { kind == .food ? snack : water }

    private func putBowl(_ kind: Snack.Kind) {
        bowl(kind)?.remove()
        let reach = reachableX
        let other = bowl(kind == .food ? .water : .food)
        var bx: CGFloat = x
        for _ in 0..<8 {  // longe dela e do outro pote
            let side: CGFloat = Bool.random() ? 1 : -1
            bx = min(max(x + side * CGFloat.random(in: 140...260), reach.lowerBound + 40), reach.upperBound - 40)
            if other.map({ abs($0.x - bx) > 160 }) ?? true { break }
        }
        let b = Snack(kind: kind, x: bx, floorY: floorY)
        if kind == .food { snack = b } else { water = b }
        if canNap && !idleSleep { _ = goToBowl(kind) }
    }

    /// Vai comer/beber: se estiver numa janela, desce primeiro; no chão, vai até o lado do pote.
    private func goToBowl(_ kind: Snack.Kind) -> Bool {
        guard let b = bowl(kind), b.fill == .full else { return false }
        if support != nil {
            hopDown()
            return true
        }
        // fica de frente para o pote, na posição em que o pote do desenho dela coincide com ele
        let dir: CGFloat = b.x >= x ? 1 : -1
        set(.toBowl(targetX: b.x - dir * bowlOffset(kind), kind))
        return true
    }

    /// Distância do centro dela ao centro do pote, no desenho comendo/bebendo (o pote fica à direita).
    private func bowlOffset(_ kind: Snack.Kind) -> CGFloat {
        kind == .food
            ? (CGFloat(Art.eatBowlCenterX) - CGFloat(Art.eat0[0].count) / 2) * view.scale
            : (CGFloat(Art.drinkBowlCenterX) - CGFloat(Art.drink0[0].count) / 2) * view.scale
    }

    // MARK: - Comendo

    private func startEatMove(_ m: EatMove) {
        eatMove = m
        eatMoveStart = Date()
        let length: ClosedRange<Double> = {
            switch m {
            case .down: return 2...6            // cabeça no pote, comendo
            case .rising, .lowering: return 0.3...0.3
            case .chewing: return 1...3         // cabeça erguida, mastigando
            case .lickingLips: return 0.8...1.3
            case .glancing: return 1...2
            }
        }()
        eatMoveUntil = after(length)
    }

    /// Próximo gesto: no pote → sobe → mastiga → (lambe os beiços / olha / mais mastigação) → desce → no pote.
    private func nextEatMove() -> EatMove {
        let r = Double.random(in: 0..<1)
        switch eatMove {
        case .down: return .rising
        case .rising: return .chewing
        case .chewing: return r < 0.25 ? .lickingLips : (r < 0.45 ? .glancing : .lowering)
        case .lickingLips, .glancing: return r < 0.4 ? .chewing : .lowering
        case .lowering: return .down
        }
    }

    private func eatSprite(_ now: Date) -> [String] {
        let t = now.timeIntervalSince(eatMoveStart)
        switch eatMove {
        case .down: return Int(t / 0.32) % 2 == 0 ? Art.eat0 : Art.eat1      // mordendo
        case .rising: return Art.eat2
        case .chewing: return Int(t / 0.3) % 2 == 0 ? Art.eat3 : Art.eat4    // mastigando
        case .lickingLips: return Art.eat5
        case .glancing: return Art.eat6
        case .lowering: return Art.eat7
        }
    }

    // MARK: - Bebendo (cabeça sempre baixa)

    /// Lambidas em rajada (língua na água, puxa, fecha), pausas para engolir, orelha mexendo, piscada.
    private enum DrinkMove { case lapping, swallowing, earFlick, blink }
    private var drinkMove: DrinkMove = .lapping
    private var drinkMoveStart = Date()
    private var drinkMoveUntil = Date()

    private func startDrinkMove(_ m: DrinkMove) {
        drinkMove = m
        drinkMoveStart = Date()
        let length: ClosedRange<Double> = {
            switch m {
            case .lapping: return 1.5...4
            case .swallowing: return 0.6...1.2
            case .earFlick: return 0.5...0.9
            case .blink: return 0.4...0.7
            }
        }()
        drinkMoveUntil = after(length)
    }

    private func nextDrinkMove() -> DrinkMove {
        guard drinkMove == .lapping else { return .lapping }
        let r = Double.random(in: 0..<1)
        return r < 0.6 ? .swallowing : (r < 0.8 ? .earFlick : .blink)
    }

    private func drinkSprite(_ now: Date) -> [String] {
        let t = now.timeIntervalSince(drinkMoveStart)
        switch drinkMove {
        case .lapping:
            // cada lambida: língua na água → puxa → fecha (0,33 s); as lambidas variam a ondinha,
            // e só de vez em quando puxa a coluna mais alta (quadro 5), para a cabeça quase não subir
            let lap = Int(t / 0.33)
            let step = Int(t / 0.11) % 3
            let variant = lap % 3 == 1
            let tall = lap % 7 == 5
            switch step {
            case 0: return variant ? Art.drink3 : Art.drink0
            case 1: return tall ? Art.drink4 : Art.drink1
            default: return Art.drink2
            }
        case .swallowing: return Art.drink5
        case .earFlick: return Int(t / 0.12) % 2 == 0 ? Art.drink6 : Art.drink0  // orelha mexendo
        case .blink: return Art.drink7
        }
    }

    /// Vai até a caneca: anda, se estiver na mesma janela; senão, pula para a janela dela.
    private func goToMug() -> Bool {
        guard let m = mug, let pid = m.platformID, mugTries < 6,
              let p = platforms.first(where: { $0.id == pid }) else { return false }
        mugTries += 1
        let approachX = m.x - m.pushDir * (m.width / 2 + 30)
        if support == pid {
            set(.toMug(targetX: approachX))
        } else {
            planJump(to: p, landX: approachX)
        }
        return true
    }

    /// Pelo menu: entra no modo caça agora (agacha, mira o cursor, corre e pula nele).
    func huntNow() {
        guard !isHeld, !isAirborne, !isAtWall else { return }
        set(.crouching(until: after(1.2...2)))
    }

    /// Pelo menu: sobe agora numa janela (pela parede, se for alta), se estiver no chão e livre.
    func climbNow() {
        guard !isHeld, !isAirborne, !isAtWall else { return }
        forceWall = true
        defer { forceWall = false }
        if !planJump() { set(.sitting(until: after(1...2))) }
    }

    // MARK: - Tela e janelas

    private var screen: NSScreen {
        NSScreen.screens.first { $0.frame.minX <= x && x < $0.frame.maxX } ?? NSScreen.main ?? NSScreen.screens[0]
    }
    private var floorY: CGFloat { screen.visibleFrame.minY }

    /// Até onde o centro da gata pode ir sem sair da tela.
    private var reachableX: ClosedRange<CGFloat> {
        let f = screen.frame
        return (f.minX + size.width / 2)...max(f.minX + size.width / 2, f.maxX - size.width / 2)
    }

    private func place(jitter: CGFloat = 0) {
        let frame = screen.frame
        // na parede o sprite encosta na borda da tela (a janela, transparente, passa um pouco da borda)
        if !isAtWall { x = min(max(x, frame.minX + size.width / 2), frame.maxX - size.width / 2) }
        window.setFrameOrigin(NSPoint(x: (x - size.width / 2 + jitter).rounded(), y: y.rounded()))
    }

    /// Lê as janelas 10x por segundo e acompanha a janela em que ela está, se ela se mexer.
    private func scanWindows(_ now: Date) {
        guard now.timeIntervalSince(lastScan) >= 0.1 else { return }
        lastScan = now
        platforms = WindowScanner.platforms(from: WindowScanner.windows(excluding: ownPID),
                                            minWidth: 50, headroom: 70)

        guard let id = support, !isHeld, !isAirborne else { return }
        guard let p = platforms.first(where: { $0.id == id }) else { fall(); return }  // janela sumiu/coberta
        x += p.frame.minX - supportFrameX  // a janela foi arrastada: vai junto
        supportFrameX = p.frame.minX
        y = p.y
        if p.segment(containing: x, tolerance: 8) == nil { fall() }
    }

    /// Trecho em que ela pode andar agora (no chão: a tela toda).
    private var walkableSpan: ClosedRange<CGFloat> {
        let margin = size.width / 2
        if let id = support, let p = platforms.first(where: { $0.id == id }),
           let seg = p.segment(containing: x, tolerance: 8) {
            return seg
        }
        let f = screen.visibleFrame
        return (f.minX + margin)...(f.maxX - margin)
    }

    private func fall() {
        support = nil
        vx = 0; vy = 0
        set(.airborne)
    }

    private func land(on id: Int?, at landY: CGFloat) {
        droppingThrough = nil
        swatting = false
        y = landY
        vx = 0; vy = 0
        support = id
        if let id, let p = platforms.first(where: { $0.id == id }) { supportFrameX = p.frame.minX }
        set(.landing(until: Date().addingTimeInterval(0.25)))
    }

    /// Depois de andar, confere se ainda tem algo embaixo das patas.
    private func checkFooting() {
        guard let id = support else { return }
        if platforms.first(where: { $0.id == id })?.segment(containing: x, tolerance: 8) == nil { fall() }
    }

    // MARK: - Decisões

    private func set(_ new: State) {
        if case .sitting = new {} else if case .purring = new {} else { afterSit = nil }
        if case .airborne = new {} else if case .landing = new {} else { swatting = false }
        state = new
        stateTime = 0
    }

    private func after(_ seconds: ClosedRange<Double>) -> Date {
        Date().addingTimeInterval(.random(in: seconds))
    }

    /// Escolhe o próximo comportamento quando o atual termina.
    private func chooseNext() {
        if idleSleep { set(.sitting(until: after(1...2))); return }  // você saiu: senta e logo deita para dormir
        if snack?.fill == .full, goToBowl(.food) { return }
        if water?.fill == .full, goToBowl(.water) { return }
        if mug?.isResting == true, goToMug() { return }
        // depois de espreguiçar (ela está em pé, com a pata levantada) não volta a deitar
        let justStretched: Bool = { if case .standing = state { return true } else { return false } }()
        switch Double.random(in: 0..<1) {
        case ..<0.24: if !planJump() { walkSomewhere() }
        case ..<0.52: walkSomewhere()
        case ..<0.72: set(.sitting(until: after(4...12)))
        case ..<0.82: fromSitting(.licking(until: after(5...10)))
        case ..<0.87: set(.stretching(until: after(1.5...2.5)))
        case ..<0.89: justStretched ? walkSomewhere() : fromSitting(.sleeping(until: after(180...300)))  // soneca longa (raro)
        case ..<0.93: justStretched ? walkSomewhere() : fromSitting(.bellyUp(until: after(15...30)))
        default:      set(.crouching(until: after(1.2...2)))
        }
    }

    /// Poses sentadas/deitadas só começam de sentada: se ela não estiver sentada, senta antes.
    private func fromSitting(_ next: State) {
        if case .sitting = state {
            set(lyingDown(into: next))
        } else {
            afterSit = next
            set(.sitting(until: after(1.5...3)))
        }
    }

    /// Para dormir ou deitar de barriga pra cima, passa pelos quadros de deitar.
    private func lyingDown(into next: State) -> State {
        switch next {
        case .sleeping: return .transition(Self.lieDownToSleep, every: 0.32, then: next)
        case .bellyUp: return .transition(Self.lieDownToRoll, every: 0.32, then: next)
        default: return next
        }
    }

    /// Levantar: de dormindo ou de barriga pra cima, pelos quadros de deitar ao contrário.
    private func gettingUp(from lying: State, then next: State) -> State {
        switch lying {
        case .sleeping: return .transition(Self.getUpFromSleep, every: 0.3, then: next)
        case .bellyUp: return .transition(Self.getUpFromBelly, every: 0.3, then: next)
        default: return next
        }
    }

    private func walkSomewhere() {
        let span = walkableSpan
        let reach = reachableX
        if support != nil && Double.random(in: 0..<1) < 0.25 {
            // anda até a beirada e desce; beirada colada na lateral da tela não serve
            let edges = [span.lowerBound - 30, span.upperBound + 30].filter { reach.contains($0) }
            if let offEdge = edges.randomElement() {
                set(.walking(targetX: offEdge))
            } else {
                hopDown()
            }
            return
        }
        let lo = max(span.lowerBound + 15, reach.lowerBound)
        let hi = max(lo, min(span.upperBound - 15, reach.upperBound))
        set(.walking(targetX: .random(in: lo...hi)))
    }

    /// Pula para baixo pela frente da janela em que está (quando não dá para sair pela beirada).
    private func hopDown() {
        guard let id = support else { set(.sitting(until: after(1...3))); return }
        droppingThrough = id
        support = nil
        vy = 260
        vx = (x < screen.frame.midX ? 1 : -1) * 60
        set(.airborne)
    }

    /// Andando, mas sem sair do lugar (destino fora do alcance): desiste em vez de ficar marchando.
    private func checkStuck(movedFrom startX: CGFloat, dt: CGFloat) {
        let walkingNow: Bool
        switch state {
        case .walking, .heading, .chasing, .toMug, .toBowl: walkingNow = true
        default: walkingNow = false
        }
        guard walkingNow, abs(x - startX) < 0.3 else { stuckTime = 0; return }
        stuckTime += Double(dt)
        guard stuckTime > 0.3 else { return }
        stuckTime = 0
        if case .walking = state, support != nil {
            hopDown()  // queria descer, mas a beirada está colada na lateral da tela
        } else {
            set(.sitting(until: after(1...3)))
        }
    }

    /// Escolhe uma janela ao alcance e planeja o pulo. Retorna false se não houver nenhuma.
    private func planJump() -> Bool {
        let candidates = platforms.filter { p in
            p.id != support && p.y - y < maxJumpUp && p.y - y > -900 && abs(p.y - y) > 25
        }
        guard let target = candidates.randomElement(),
              let seg = target.segments.randomElement() else { return false }
        let inner = (seg.lowerBound + 20)...max(seg.lowerBound + 20, seg.upperBound - 20)
        planJump(to: target, landX: .random(in: inner))
        return true
    }

    /// Pula para uma janela escolhida (pela parede, se for alta e der).
    private func planJump(to target: Platform, landX: CGFloat) {
        if support == nil, target.y - y > wallJumpFrom, forceWall || Double.random(in: 0..<1) < 0.85,
           let route = wallRoute(to: target) {
            set(.heading(route.plan, takeoffX: route.takeoffX))
            return
        }

        // pula de um pouco antes do ponto de pouso, sem sair de onde está pisando
        let span = walkableSpan
        let dir: CGFloat = landX >= x ? 1 : -1
        let reach = reachableX
        let takeoffX = min(max(landX - dir * 90, span.lowerBound + 5, reach.lowerBound), span.upperBound - 5, reach.upperBound)
        set(.heading(JumpPlan(platformID: target.id, landX: landX, y: target.y), takeoffX: takeoffX))
    }

    /// Rota pela parede: a borda da tela mais perto da janela, se ela não estiver longe demais.
    private func wallRoute(to target: Platform) -> (plan: JumpPlan, takeoffX: CGFloat)? {
        guard let first = target.segments.min(by: { $0.lowerBound < $1.lowerBound }),
              let last = target.segments.max(by: { $0.upperBound < $1.upperBound }) else { return nil }
        let frame = (NSScreen.screens.first { $0.frame.contains(NSPoint(x: target.frame.midX, y: target.y - 1)) }
                     ?? screen).frame
        let left = (side: CGFloat(-1), edge: frame.minX, landX: first.lowerBound + 30, dist: first.lowerBound + 30 - frame.minX)
        let right = (side: CGFloat(1), edge: frame.maxX, landX: last.upperBound - 30, dist: frame.maxX - last.upperBound + 30)
        let pick = left.dist <= right.dist ? left : right
        guard pick.dist <= wallMaxReach else { return nil }

        // agarra a parede um pouco acima da metade do caminho
        let wallY = min(y + (target.y - y) * 0.55, target.y - 80)
        let wall = WallPlan(edgeX: pick.edge, side: pick.side, y: wallY)
        let span = walkableSpan
        let reach = reachableX
        let takeoffX = min(max(pick.edge - pick.side * 170, span.lowerBound + 5, reach.lowerBound), span.upperBound - 5, reach.upperBound)
        return (JumpPlan(platformID: target.id, landX: pick.landX, y: target.y, wall: wall), takeoffX)
    }

    /// Centro da gata agarrada na parede: as patas do sprite encostam na borda da tela.
    private func wallX(_ wall: WallPlan, sprite: [String]) -> CGFloat {
        let paw = sprite.map { row in row.lastIndex(where: { $0 != "." }).map { row.distance(from: row.startIndex, to: $0) } ?? 0 }.max() ?? 0
        let contact = (CGFloat(paw + 1) - CGFloat(sprite[0].count) / 2) * view.scale  // da linha do centro até a pata
        return wall.edgeX - wall.side * contact
    }

    /// Pula do chão até a parede, chegando lá logo depois do ponto mais alto.
    private func launchToWall(_ plan: JumpPlan, _ wall: WallPlan) {
        let targetX = wallX(wall, sprite: Art.wall0)
        let h = wall.y - y
        vy = sqrt(2 * gravity * (max(h, 0) + 60))
        let t = (vy + sqrt(max(0, vy * vy - 2 * gravity * h))) / gravity
        vx = (targetX - x) / t
        support = nil
        set(.toWall(plan))
    }

    /// Calcula a parábola para cair exatamente no ponto planejado.
    private func launch(_ plan: JumpPlan) {
        let h = plan.y - y
        let apex = max(h, 0) + 50
        vy = sqrt(2 * gravity * apex)
        let t = (vy + sqrt(max(0, vy * vy - 2 * gravity * h))) / gravity
        vx = min(max((plan.landX - x) / t, -900), 900)
        support = nil
        set(.airborne)
    }

    // MARK: - Mouse

    private func mouseDown(_ p: NSPoint) {
        mouseDownAt = p
    }

    private func mouseDragged(_ p: NSPoint) {
        guard let start = mouseDownAt else { return }
        if !isHeld {
            guard hypot(p.x - start.x, p.y - start.y) > dragThreshold else { return }
            support = nil
            set(.held)
        }
        // segura pelo cangote: topo da cabeça logo acima do cursor
        let hangTop = view.textSpace + CGFloat(view.canvasHeight - Art.hang0.count) * view.scale
        x = p.x
        y = p.y + 4 - size.height + hangTop
    }

    private func mouseUp(_ p: NSPoint) {
        defer { mouseDownAt = nil }
        if isHeld {
            vx = 0; vy = 0
            set(.airborne)
        } else {
            // foi só um clique: carinho! Cada clique ronrona mais, até no máximo `maxPurr` seguidos.
            let more: TimeInterval = .random(in: 4...6)
            switch state {
            case .sleeping, .bellyUp: resumeAfterPurr = state  // deitada: ronrona sem levantar
            case .purring: break
            default: resumeAfterPurr = nil
            }
            if case .purring(let until) = state {
                let limit = purrStart.addingTimeInterval(maxPurr)
                state = .purring(until: min(until.addingTimeInterval(more), limit))  // sem reiniciar a animação
            } else {
                purrStart = Date()
                set(.purring(until: Date().addingTimeInterval(more)))
            }
        }
    }

    // MARK: - Loop principal (30x por segundo)

    private func tick() {
        let now = Date()
        checkFullscreen(now)
        if hiddenForFullscreen { lastTick = now; return }  // pausada enquanto some
        let dt = CGFloat(min(now.timeIntervalSince(lastTick), 0.1))
        lastTick = now
        stateTime += Double(dt)
        scanWindows(now)


        let mouse = NSEvent.mouseLocation
        let startX = x
        var jitter: CGFloat = 0
        view.bubble = nil

        switch state {
        case .standing(let until):
            view.sprite = blinking(now) ? Art.standBlink : Art.stand
            if now >= until { chooseNext() }

        case .sitting(let until):
            view.sprite = blinking(now) ? Art.sitBlink : Art.sit
            if idleSleep && stateTime > 1 {
                set(lyingDown(into: .sleeping(until: .distantFuture)))  // você saiu: deita e dorme até você voltar
            } else if now >= until {
                if let next = afterSit { afterSit = nil; set(lyingDown(into: next)) } else { chooseNext() }
            }

        case .walking(let targetX):
            if walk(toward: targetX, speed: walkSpeed, dt: dt) {
                set(.sitting(until: after(1...3)))  // terminou de andar: senta
            }
            view.sprite = cycle(Self.walkCycle, every: 0.14)
            checkFooting()

        case .licking(let until):
            view.sprite = cycle(Self.lickCycle, every: 0.35)
            if now >= until { set(.sitting(until: after(1...3))) }

        case .stretching(let until):
            view.sprite = Art.stretch
            if now >= until { set(.standing(until: after(1...2))) }  // pata levantada: só depois de espreguiçar

        case .sleeping(let until):
            view.sprite = cycle(Self.sleepCycle, every: 0.7)
            view.bubble = ["z", "z z", "z z z"][Int(stateTime / 0.6) % 3]  // os "z" vão crescendo
            if now >= until && !idleSleep {  // (com você longe, continua dormindo)
                set(gettingUp(from: state, then: .stretching(until: after(1.5...2.5))))
            }

        case .bellyUp(let until):
            view.sprite = Art.roll3
            if now >= until { set(gettingUp(from: state, then: .stretching(until: after(1.5...2.5)))) }

        case .purring(let until):
            switch resumeAfterPurr {
            case .sleeping: view.sprite = cycle(Self.sleepCycle, every: 0.7)
            case .bellyUp: view.sprite = Art.roll3
            default: view.sprite = Art.purr
            }
            view.bubble = Int(stateTime / 0.5) % 2 == 0 ? "prrr" : "♥"
            jitter = Int(stateTime * 30) % 2 == 0 ? 0 : 1
            if now >= until {
                if let back = resumeAfterPurr { resumeAfterPurr = nil; set(back) }  // volta a dormir/ficar deitada
                else { set(.sitting(until: after(2...4))) }
            }

        case .crouching(let until):
            view.facingLeft = mouse.x < x
            view.sprite = Art.crouch0
            if now >= until { set(.chasing(until: after(3...5))) }

        case .chasing(let until):
            view.sprite = cycle(Self.runCycle, every: 0.08)
            if support != nil && mouse.y < y && abs(mouse.x - x) < 220 {
                // cursor mais baixo que a janela em que ela está: bote para baixo, saindo da janela
                view.facingLeft = mouse.x < x
                let feetY = mouse.y - CGFloat(Art.jump1.count) * view.scale * 0.4  // o corpo passa pelo cursor
                let h = feetY - y
                vy = sqrt(2 * gravity * 60)  // pulinho antes de mergulhar
                let t = (vy + sqrt(max(0, vy * vy - 2 * gravity * h))) / gravity
                vx = (mouse.x - x) / t
                droppingThrough = support
                support = nil
                set(.airborne)
            } else if abs(mouse.x - x) < 25 {
                // pula no cursor, onde quer que ele esteja: o ponto mais alto do pulo põe as patas
                // da frente (perto do topo do sprite) no cursor
                view.facingLeft = mouse.x < x
                let reach = CGFloat(Art.reach1.count) * view.scale * 0.95  // até a ponta das patas esticadas
                let height = max(40, mouse.y - y - reach)
                vy = sqrt(2 * gravity * height)
                vx = (mouse.x - x) / (vy / gravity)  // chega embaixo do cursor no topo do pulo
                swatting = true
                support = nil
                set(.airborne)
            } else if now >= until {
                set(.sitting(until: after(1...2)))  // desistiu
            } else {
                _ = walk(toward: mouse.x, speed: runSpeed, dt: dt)
                checkFooting()
            }

        case .heading(let plan, let takeoffX):
            view.sprite = cycle(Self.walkCycle, every: 0.10)
            if walk(toward: takeoffX, speed: walkSpeed * 1.4, dt: dt) {
                view.facingLeft = plan.wall.map { $0.side < 0 } ?? (plan.landX < x)
                // pulo grande: agacha mais tempo, se preparando
                let extra = max(0, Double(plan.y - y - 300) / 600)
                set(.preparing(plan, until: after((0.5 + extra)...(0.9 + extra))))
            }
            checkFooting()

        case .preparing(let plan, let until):
            view.facingLeft = plan.wall.map { $0.side < 0 } ?? (plan.landX < x)
            view.sprite = Art.crouch0  // agachada antes do bote
            if now >= until, let wall = plan.wall {
                launchToWall(plan, wall)
            } else if now >= until {
                // a janela pode ter mudado de lugar enquanto ela se preparava
                if let p = platforms.first(where: { $0.id == plan.platformID }),
                   let seg = p.segment(containing: plan.landX) ?? p.segments.first {
                    let landX = min(max(plan.landX, seg.lowerBound + 10), seg.upperBound - 10)
                    launch(JumpPlan(platformID: p.id, landX: landX, y: p.y))
                } else {
                    set(.sitting(until: after(1...2)))  // a janela sumiu: desiste
                }
            }

        case .held:
            view.sprite = cycle(Self.hangCycle, every: 0.2)

        case .toWall(let plan):
            guard let wall = plan.wall else { fall(); break }
            vy -= gravity * dt
            y += vy * dt
            x += vx * dt
            view.facingLeft = wall.side < 0
            view.sprite = vy > 350 ? Art.jump0 : Art.jump1
            let targetX = wallX(wall, sprite: Art.wall0)
            if (wall.side > 0 && x >= targetX) || (wall.side < 0 && x <= targetX) {
                x = targetX
                vx = 0; vy = 0
                set(.clinging(plan, until: after(0.35...0.5)))
            } else if vy < 0 && y <= floorY {
                land(on: nil, at: floorY)  // não alcançou a parede
            }

        case .clinging(let plan, let until):
            guard let wall = plan.wall else { fall(); break }
            view.facingLeft = wall.side < 0
            view.sprite = until.timeIntervalSince(now) < 0.18 ? Art.wall1 : Art.wall0  // agarra, depois encolhe para o impulso
            x = wallX(wall, sprite: view.sprite)
            y -= 20 * dt  // escorrega um pouquinho
            if now >= until {
                if let p = platforms.first(where: { $0.id == plan.platformID }),
                   let seg = p.segment(containing: plan.landX) ?? p.segments.first {
                    let landX = min(max(plan.landX, seg.lowerBound + 10), seg.upperBound - 10)
                    launch(JumpPlan(platformID: p.id, landX: landX, y: p.y))
                } else {
                    vx = -wall.side * 120; vy = 0  // a janela sumiu: solta da parede
                    support = nil
                    set(.airborne)
                }
            }

        case .airborne:
            let prevY = y
            vy -= gravity * dt
            y += vy * dt
            x += vx * dt
            if vx != 0 { view.facingLeft = vx < 0 }
            if swatting {
                // pulo no cursor: decola, estica as patas no topo, dá o tapa, e cai
                view.sprite = vy > 450 ? Art.reach0 : (vy > 60 ? Art.reach1 : (vy > -250 ? Art.reach2 : Art.jump2))
            } else {
                view.sprite = vy > 350 ? Art.jump0 : (vy > 0 ? Art.jump1 : Art.jump2)  // impulso / voando / descendo
            }
            if vy <= 0, let surface = landingSurface(from: prevY, to: y) {
                land(on: surface.id, at: surface.y)
            }

        case .landing(let until):
            view.sprite = Art.jump3
            if now >= until { set(.sitting(until: after(1...2.5))) }

        case .toMug(let targetX):
            guard let m = mug, let pid = m.platformID, support == pid else { set(.sitting(until: after(1...2))); break }
            view.sprite = cycle(Self.walkCycle, every: 0.14)
            if walk(toward: targetX, speed: walkSpeed, dt: dt) {
                view.facingLeft = m.pushDir < 0
                set(.eyeing(until: after(1.2...2.0)))
            }
            checkFooting()

        case .eyeing(let until):
            // sentada ao lado da caneca, olhando para você
            view.sprite = blinking(now) ? Art.sitBlink : Art.sit
            if let m = mug { view.facingLeft = m.pushDir < 0 }
            if mug?.isResting != true { set(.sitting(until: after(1...2))) }
            else if now >= until {
                mug?.push()
                set(.swiping(until: now.addingTimeInterval(0.7)))
            }

        case .swiping(let until):
            view.sprite = Art.stand  // a pata levantada da pose parada
            if now >= until { set(.sitting(until: after(3...5))) }  // fica olhando o estrago

        case .transition(let frames, let every, let next):
            view.sprite = frames[min(Int(stateTime / every), frames.count - 1)]
            if stateTime >= every * Double(frames.count) { set(next) }

        case .toBowl(let targetX, let kind):
            guard let s = bowl(kind), s.fill == .full, support == nil else { set(.sitting(until: after(1...2))); break }
            // petisco: corre; água: vai andando
            view.sprite = kind == .food ? cycle(Self.runCycle, every: 0.08) : cycle(Self.walkCycle, every: 0.14)
            if walk(toward: targetX, speed: kind == .food ? runSpeed : walkSpeed, dt: dt) {
                view.facingLeft = s.x < x
                s.setVisible(false)  // o desenho dela comendo/bebendo já traz o pote cheio
                set(.eating(since: now, kind))
            }

        case .eating(let since, let kind):
            guard let s = bowl(kind) else { set(.sitting(until: after(1...2))); break }
            if kind == .food {
                if stateTime < 0.05 { startEatMove(.down) }
                if now >= eatMoveUntil { startEatMove(nextEatMove()) }
                view.sprite = eatSprite(now)
            } else {
                if stateTime < 0.05 { startDrinkMove(.lapping) }
                if now >= drinkMoveUntil { startDrinkMove(nextDrinkMove()) }
                view.sprite = drinkSprite(now)
            }
            let eaten = now.timeIntervalSince(since)
            let total = kind == .food ? eatSeconds : drinkSeconds
            if eaten >= total {
                // pote vazio: para de comer e se lambe; o pote fica vazio por 15 s e some
                s.setFill(.empty)
                s.setVisible(true)
                set(.licking(until: after(4...6)))
            } else if eaten >= total / 2 && s.fill == .full {
                s.setFill(.half)       // a comida baixou: o pote pela metade aparece por cima
                s.setVisible(true)
            }
        }

        if let m = mug {
            m.tick(dt: dt, platforms: platforms, floorY: floorY, gravity: gravity)
            if m.isGone { mug = nil }
        }
        if let s = snack {
            s.tick()
            if s.isGone { snack = nil }
        }
        if let w = water {
            w.tick()
            if w.isGone { water = nil }
        }

        // No chão, fica sempre colada no chão (ex.: solta em cima do Dock, tela mudou).
        if support == nil && !isHeld && !isAirborne && !isAtWall { y = floorY }

        let purrSound = isPurring && Settings.purrSound
        if purr.isPlaying != purrSound { purrSound ? purr.start() : purr.stop() }
        place(jitter: jitter)
        checkStuck(movedFrom: startX, dt: dt)
        updateMouseCapture(panel: window, view: view, forceCapture: mouseDownAt != nil)
    }

    /// Superfície mais alta atravessada nesta queda (topo de janela ou chão).
    private func landingSurface(from prevY: CGFloat, to newY: CGFloat) -> (id: Int?, y: CGFloat)? {
        var best: (id: Int?, y: CGFloat)?
        for p in platforms where p.id != droppingThrough && p.y <= prevY + 0.5 && p.y >= newY
            && p.segment(containing: x) != nil {
            if best == nil || p.y > best!.y { best = (p.id, p.y) }
        }
        if best == nil && newY <= floorY { best = (nil, floorY) }
        return best
    }

    /// Anda em direção a `targetX`. Retorna true quando chega.
    private func walk(toward targetX: CGFloat, speed: CGFloat, dt: CGFloat) -> Bool {
        let dx = targetX - x
        view.facingLeft = dx < 0
        let step = speed * dt
        if abs(dx) <= step { x = targetX; return true }
        x += dx > 0 ? step : -step
        return false
    }

    // MARK: - Utilitários

    private var isHeld: Bool { if case .held = state { return true } else { return false } }
    private var isAirborne: Bool { if case .airborne = state { return true } else { return false } }
    private var isPurring: Bool { if case .purring = state { return true } else { return false } }
    /// Voando até a parede ou agarrada nela.
    private var isAtWall: Bool {
        switch state {
        case .toWall, .clinging: return true
        default: return false
        }
    }

    /// Quadro atual de uma animação, trocando a cada `seconds`.
    private func cycle(_ frames: [[String]], every seconds: Double) -> [String] {
        frames[Int(stateTime / seconds) % frames.count]
    }

    private func blinking(_ now: Date) -> Bool {
        guard now >= nextBlink else { return false }
        if now >= nextBlink.addingTimeInterval(0.15) {
            nextBlink = now.addingTimeInterval(.random(in: 2...5))
            return false
        }
        return true
    }
}
