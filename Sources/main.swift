// Teste de hardware da DDJ-FLX4: mostra na tela cada controle que responde e aponta defeitos.
import AppKit

/// Onde ficam o relatório e o registro MIDI do último teste.
let pasta = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("flx4-check")

final class App: NSObject, NSApplicationDelegate {
    let flx = Controladora(), som = Som(), tela = Tela(frame: NSRect(x: 0, y: 0, width: 1240, height: 828))
    var janela: NSWindow!, principal: BotaoBarra!, botoes: [BotaoBarra] = []
    var acesas = false, salvos = 0, fim = 0.0, relogio: Timer?, tons = Set<String>()
    let inicio = agora()

    func rekordbox() -> NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first { $0.bundleURL?.lastPathComponent.lowercased() == "rekordbox.app" }
    }

    func montar() {
        func novo(_ t: String, _ s: Selector) -> BotaoBarra {
            let b = BotaoBarra(); b.title = t; b.target = self; b.action = s; b.frame.size = b.intrinsicContentSize; tela.addSubview(b); return b
        }
        botoes = [#selector(alternarLuzes), #selector(tocar(_:)), #selector(tocar(_:)), #selector(tocar(_:)), #selector(tocar(_:)), #selector(maosFora), #selector(doZero)].map { novo("", $0) }
        for i in 1...4 { botoes[i].tag = i - 1 }
        principal = novo(tr("Começar", "Start"), #selector(avancar)); principal.keyEquivalent = "\r"; principal.destaque = true
        tela.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(arrumar), name: NSView.frameDidChangeNotification, object: tela)
        tela.aoClicar = { [unowned self] c in refazer(c); flx.luz(c.leds, acesas); atualizar() }
        quandoPassou = { [unowned self] c in
            flx.luz(c.leds, false)
            tela.pulsar(c, todos: aprovados == ctls.count && ctls.allSatisfy(\.alertas.isEmpty)); tela.mudouMedidores()
        }
        atualizar()
    }
    @objc func arrumar() {
        let e = tela.escala, o = tela.origem, y = o.y + (Tela.quadro.height - 40) * e
        var x = o.x + 20 * e
        for b in botoes { b.setFrameOrigin(NSPoint(x: x, y: y - b.frame.height / 2)); x += b.frame.width + 6 }
        principal.frame.size = principal.intrinsicContentSize
        principal.setFrameOrigin(NSPoint(x: o.x + (Tela.quadro.width - 20) * e - principal.frame.width, y: y - principal.frame.height / 2))
    }
    func menu() -> NSMenu {
        let barra = NSMenu()
        func grupo(_ titulo: String, _ itens: [(String, Selector, String)]) {
            let m = NSMenu(title: titulo), i = NSMenuItem(); i.submenu = m; barra.addItem(i)
            for (t, s, k) in itens { m.addItem(withTitle: t, action: s, keyEquivalent: k) }
        }
        grupo("FLX4 Check", [(tr("Sobre o FLX4 Check", "About FLX4 Check"), #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""), (tr("Ocultar", "Hide"), #selector(NSApplication.hide(_:)), "h"), (tr("Encerrar", "Quit"), #selector(NSApplication.terminate(_:)), "q")])
        grupo(tr("Janela", "Window"), [(tr("Minimizar", "Minimize"), #selector(NSWindow.performMiniaturize(_:)), "m"), (tr("Tela cheia", "Full screen"), #selector(NSWindow.toggleFullScreen(_:)), "f"), (tr("Fechar", "Close"), #selector(NSWindow.performClose(_:)), "w")])
        let idioma = NSMenu(title: tr("Idioma", "Language")), i = NSMenuItem(); i.submenu = idioma; barra.addItem(i)
        for (n, (t, en)) in [("Português", false), ("English", true)].enumerated() {
            let k = idioma.addItem(withTitle: t, action: #selector(mudarIdioma(_:)), keyEquivalent: ""); k.target = self; k.tag = n; k.state = en == ingles ? .on : .off
        }
        return barra
    }
    @objc func mudarIdioma(_ m: NSMenuItem) {
        UserDefaults.standard.set(m.tag == 1 ? "en" : "pt", forKey: "lang")
        usarIdioma(m.tag == 1); NSApp.mainMenu = menu(); atualizar()
    }
    func atualizar() {
        let titulos = [tr("Acender/apagar luzes", "Lights on/off"), tr("Som: master esq.", "Sound: master L"), tr("Som: master dir.", "Sound: master R"), tr("Som: fone esq.", "Sound: phones L"),
                       tr("Som: fone dir.", "Sound: phones R"), tr("Repetir “mãos fora”", "Redo “hands off”"), tr("Recomeçar do zero", "Start over")]
        for (b, t) in zip(botoes, titulos) { b.title = t; b.frame.size = b.intrinsicContentSize }
        for b in botoes { b.isHidden = fase != .livre; b.isEnabled = flx.conectada }
        switch fase {
        case .rekordbox: principal.title = tr("Fechar rekordbox", "Quit rekordbox")
        case .centralizar: principal.title = paraCentralizar.isEmpty ? tr("Começar", "Start") : tr("Começar mesmo assim", "Start anyway")
        case .maosFora: principal.title = tr("Aguarde…", "Wait…")
        case .livre: principal.title = tr("Terminei", "Finish")
        }
        principal.destaque = fase != .centralizar || paraCentralizar.isEmpty
        principal.isEnabled = fase == .rekordbox || fase == .livre || (fase == .centralizar && flx.conectada)
        arrumar(); tela.conectada = flx.conectada; tela.needsDisplay = true
    }

    @objc func avancar() {
        switch fase {
        case .rekordbox: rekordbox()?.terminate()
        case .centralizar: maosFora()
        case .maosFora: break
        case .livre:
            salvar(); NSWorkspace.shared.open(pasta.appendingPathComponent("relatorio.txt"))
            NSApp.terminate(nil)
        }
    }
    @objc func maosFora() {
        guard flx.conectada else { return }
        for c in ctls { c.zerarFantasma() }
        fase = .maosFora; fim = agora() + tela.duracao; tela.restante = tela.duracao; atualizar()
        relogio = Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [unowned self] t in
            tela.restante = fim - agora(); tela.mudouContagem()
            guard tela.restante <= 0 || !flx.conectada else { return }
            t.invalidate()
            if flx.conectada { fezMaosFora = true; comecarLivre(); luzes(true); NSSound.beep() } else { fase = fezMaosFora ? .livre : .centralizar }
            atualizar()
        }
    }
    @objc func doZero() { recomecar(); luzes(false); tons = []; fase = .centralizar; atualizar() }
    /// Acende só o que falta testar.
    func luzes(_ on: Bool) { acesas = on; for c in ctls { flx.luz(c.leds, on && !jaPassou(c)) }; flx.medidores(on) }
    @objc func alternarLuzes() { acesas.toggle(); for c in ctls { flx.luz(c.leds, acesas) }; flx.medidores(acesas) }
    @objc func tocar(_ b: NSButton) {
        if let erro = som.tom(b.tag) { tela.aviso = tr("Som: ", "Sound: ") + erro } else { tons.insert(b.title); tela.aviso = "" }
        tela.needsDisplay = true
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        montar(); NSApp.mainMenu = menu()
        janela = NSWindow(contentRect: tela.frame, styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        janela.title = "FLX4 Check"; janela.titlebarAppearsTransparent = true; janela.backgroundColor = rgb(0x17191D); NSApp.applicationIconImage = icone(); janela.appearance = NSAppearance(named: .darkAqua)
        janela.contentView = tela; janela.collectionBehavior = .fullScreenPrimary; janela.contentMinSize = NSSize(width: 1080, height: 722)
        janela.center(); janela.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        flx.aoMudarConexao = { [unowned self] on in
            if on { if fase == .livre { luzes(true) } } else if fase == .livre || fase == .maosFora { desconexoes += 1 }
            atualizar()
        }
        flx.aoReceber = { [unowned self] ms in
            let antes = paraCentralizar.isEmpty
            for (m, t) in ms { registro.append(String(format: "%.4f ", t - inicio) + hex(m)); mensagem(m, t); if let c = atual { tela.mudou(c) } }
            tela.aviso = ""
            if fase == .centralizar && antes != paraCentralizar.isEmpty { atualizar() }
        }
        // --retomar registro.log: aproveita a última posição conhecida dos knobs depois de reabrir o app
        if let i = CommandLine.arguments.firstIndex(of: "--retomar"), i + 1 < CommandLine.arguments.count,
           let log = try? String(contentsOfFile: CommandLine.arguments[i + 1], encoding: .utf8) {
            fase = .centralizar
            for l in log.split(separator: "\n") {
                let p = l.split(separator: " ").dropFirst().compactMap { UInt8($0, radix: 16) }
                if p.count == 3 && p[0] & 0xF0 == 0xB0 { mensagem(p, 0) }
            }
            for c in ctls { c.angulo = 0 }; atual = nil; fase = .rekordbox
        }
        flx.iniciar()
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [unowned self] _ in tique() }
        tique(); atualizar()
    }
    func tique() {
        if fase == .rekordbox && rekordbox() == nil { fase = .centralizar; atualizar() }
        let t = agora()
        for c in ctls where c.tipo == .botao { for (_, t0) in c.ligados where t - t0 > 8 && !c.preso { c.preso = true; tela.mudou(c) } }
        if registro.count != salvos { salvos = registro.count; salvar() }
    }
    func salvar() {
        try? FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        try? relatorio(tons: tons).write(to: pasta.appendingPathComponent("relatorio.txt"), atomically: true, encoding: .utf8)
        try? registro.joined(separator: "\n").write(to: pasta.appendingPathComponent("eventos.log"), atomically: true, encoding: .utf8)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ n: Notification) {
        luzes(false); flx.esperarLuzes()
        if !registro.isEmpty { salvar() }
        print(relatorio(tons: tons))
    }
}

montarControles()
let app = NSApplication.shared
app.setActivationPolicy(.regular)
if CommandLine.arguments.contains("--autoteste") { autoteste() }
if CommandLine.arguments.contains("--filme") { filme() }
if CommandLine.arguments.contains("--icone") { gravarIcones() }
let delegado = App()
app.delegate = delegado
app.run()
