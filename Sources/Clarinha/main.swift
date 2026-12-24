import AppKit

// Modo de pré-visualização: gera uma imagem com todos os sprites e sai.
if let i = CommandLine.arguments.firstIndex(of: "--preview") {
    let path = CommandLine.arguments.count > i + 1 ? CommandLine.arguments[i + 1] : "preview.png"
    Preview.render(to: path)
    exit(0)
}

// Diagnóstico: lista telas, janelas e plataformas que a gata enxerga, e sai.
if CommandLine.arguments.contains("--janelas") {
    for s in NSScreen.screens { print("tela", s.frame, "área útil", s.visibleFrame) }
    let wins = WindowScanner.windows(excluding: getpid())
    for w in wins {
        let name = NSRunningApplication(processIdentifier: w.pid)?.localizedName ?? "?"
        print("janela", w.id, name, w.frame)
    }
    for p in WindowScanner.platforms(from: wins, minWidth: 50, headroom: 70) {
        print("plataforma", p.id, "y =", p.y, "trechos", p.segments)
    }
    exit(0)
}

// Ícone do app: `Clarinha --icone pasta.iconset` desenha a Clarinha sentada em todos os tamanhos.
if let i = CommandLine.arguments.firstIndex(of: "--icone"), CommandLine.arguments.count > i + 1 {
    AppIcon.render(into: CommandLine.arguments[i + 1])
    exit(0)
}

// Só uma Clarinha por vez, aberta como app ou pelo executável: quem abre primeiro segura uma trava
// num arquivo; uma segunda Clarinha não consegue a trava e fecha sem fazer nada.
// (O sistema solta a trava sozinho quando a Clarinha fecha, até se ela travar.)
let singleInstanceLock: Int32 = {
    let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Clarinha")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let fd = open(dir.appendingPathComponent("rodando.lock").path, O_CREAT | O_RDWR, 0o644)
    if fd < 0 || flock(fd, LOCK_EX | LOCK_NB) != 0 { exit(0) }  // já tem uma Clarinha na tela
    return fd  // fica aberto enquanto a Clarinha estiver rodando
}()

/// App sem ícone no Dock, com ícone na barra de menu.
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var cat: Cat!
    var idle: IdleMonitor!
    var statusItem: NSStatusItem!

    private let sizeMenu = NSMenu()
    private let soundItem = NSMenuItem(title: "Som do ronrono", action: #selector(toggleSound), keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "Abrir ao iniciar o Mac", action: #selector(toggleLogin), keyEquivalent: "")

    func applicationDidFinishLaunching(_ notification: Notification) {
        cat = Cat()
        idle = IdleMonitor(idleAfter: 180)  // 3 min longe do Mac: ela dorme
        idle.onChange = { [weak self] isIdle in self?.cat.setIdle(isIdle) }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "🐱"

        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        menu.addItem(withTitle: "Clarinha \(Settings.version)", action: nil, keyEquivalent: "").isEnabled = false
        menu.addItem(withTitle: "Dorme após 3 min sem você mexer", action: nil, keyEquivalent: "").isEnabled = false
        menu.addItem(.separator())

        menu.addItem(item("Chamar a Clarinha", #selector(callHere)))
        for (i, size) in Settings.sizes.enumerated() {
            let it = item(size.name, #selector(setSize(_:)))
            it.tag = i
            sizeMenu.addItem(it)
        }
        let sizeItem = NSMenuItem(title: "Tamanho", action: nil, keyEquivalent: "")
        sizeItem.submenu = sizeMenu
        menu.addItem(sizeItem)
        soundItem.target = self
        menu.addItem(soundItem)
        loginItem.target = self
        menu.addItem(loginItem)
        menu.addItem(.separator())

        let play = NSMenu()
        for (title, action) in [("Deitar de barriga pra cima", #selector(flop)),
                                ("Subir numa janela agora", #selector(climb)),
                                ("Caçar o cursor agora", #selector(hunt)),
                                ("Colocar uma caneca na janela", #selector(mug)),
                                ("Dar petisco", #selector(snack)),
                                ("Dar água", #selector(water))] {
            play.addItem(item(title, action))
        }
        let playItem = NSMenuItem(title: "Brincar", action: nil, keyEquivalent: "")
        playItem.submenu = play
        menu.addItem(playItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Sair", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: "")
        it.target = self
        return it
    }

    func menuWillOpen(_ menu: NSMenu) {
        sizeMenu.items.forEach { $0.state = Settings.sizes[$0.tag].scale == Settings.scale ? .on : .off }
        soundItem.state = Settings.purrSound ? .on : .off
        loginItem.isEnabled = Settings.canLaunchAtLogin
        loginItem.state = Settings.launchAtLogin ? .on : .off
        if !Settings.canLaunchAtLogin { loginItem.title = "Abrir ao iniciar o Mac (só no Clarinha.app)" }
    }

    @objc private func callHere() { cat.callHere() }
    @objc private func setSize(_ sender: NSMenuItem) { cat.setScale(Settings.sizes[sender.tag].scale) }
    @objc private func toggleSound() { Settings.purrSound.toggle() }
    @objc private func toggleLogin() { Settings.launchAtLogin.toggle() }
    @objc private func flop() { cat.flop() }
    @objc private func climb() { cat.climbNow() }
    @objc private func hunt() { cat.huntNow() }
    @objc private func snack() { cat.giveSnack() }
    @objc private func water() { cat.giveWater() }
    @objc private func mug() { if !cat.placeMug() { NSSound.beep() } }  // sem janela com espaço
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
