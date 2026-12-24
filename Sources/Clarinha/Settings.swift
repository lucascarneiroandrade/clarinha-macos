import AppKit
import ServiceManagement

/// Preferências salvas (UserDefaults) e abrir ao iniciar o Mac.
enum Settings {
    private static let defaults = UserDefaults.standard

    /// Tamanhos da gata: tamanho de cada pixel do sprite, em pontos.
    static let sizes: [(name: String, scale: CGFloat)] = [("Pequena", 1.5), ("Média", 2), ("Grande", 3)]

    static var scale: CGFloat {
        get { defaults.object(forKey: "tamanho") as? CGFloat ?? 2 }
        set { defaults.set(newValue, forKey: "tamanho") }
    }

    static var purrSound: Bool {
        get { defaults.object(forKey: "somRonrono") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "somRonrono") }
    }

    /// Só funciona rodando como app (Clarinha.app), não pelo executável solto do `swift build`.
    static var canLaunchAtLogin: Bool { Bundle.main.bundleIdentifier != nil }

    static var launchAtLogin: Bool {
        get { canLaunchAtLogin && SMAppService.mainApp.status == .enabled }
        set {
            guard canLaunchAtLogin else { return }
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("Clarinha: não consegui mudar 'abrir ao iniciar': \(error)")
            }
        }
    }

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }
}
