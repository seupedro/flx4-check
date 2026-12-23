// flx4-check --autoteste [pasta-das-fotos [registro.log]]
// Confere a lógica sem controladora; se pedir, desenha cada etapa em PNG e reproduz um registro real.
import AppKit

func autoteste() -> Never {
    var falhas = 0
    let lingua = ingles
    ingles = true; ctls = []; montarControles()                                 // nada em português pode sobrar no inglês
    for c in ctls { c.preso = true; c.saltos = 9; c.picos = 9; c.duplos = 9; c.fantasmas = 9; c.cruzados = ["x": 9] }
    let sobras = (ctls.flatMap { [$0.nome, $0.rotulo] + $0.falta + $0.alertas } + [relatorio(tons: [])]).filter { $0.range(of: "[ãõçáéíóúâêôà]", options: .regularExpression) != nil }
    if !sobras.isEmpty { falhas += 1; print("FALHA português no inglês:", sobras.prefix(5)) }
    ingles = false; ctls = []; montarControles()
    func confere(_ c: Bool, _ s: String) { if !c { falhas += 1; print("FALHA", s) } }
    var t = 100.0
    func m(_ b: [UInt8], _ dt: Double = 0.1) { t += dt; mensagem(b, t) }
    func c(_ id: String) -> Ctl { porId[id]! }

    confere(Controladora.separar([0x90, 0x0B, 0x7F, 0xF8, 0x90, 0x0B, 0, 0xF0, 1, 2, 0xF7, 0xB0, 0, 5]).count == 3, "separa mensagens")
    confere(ctls.count == 77 && Set(ctls.map(\.id)).count == 77, "77 controles únicos (\(ctls.count))")
    for i in ctls.indices { for j in ctls.indices where j > i {
        let a = ctls[i], b = ctls[j]
        if abs(a.c.x - b.c.x) < (a.t.width + b.t.width) / 2 && abs(a.c.y - b.c.y) < (a.t.height + b.t.height) / 2 {
            let jog = [a, b].first { $0.tipo == .jog }, o = a === jog ? b : a           // no canto do jog só conta a distância até o círculo
            if let g = jog, hypot(max(0, abs(g.c.x - o.c.x) - o.t.width / 2), max(0, abs(g.c.y - o.c.y) - o.t.height / 2)) >= g.t.width / 2 { continue }
            confere(a.id == "browse" && b.id == "bpress", "sobrepostos: \(a.nome) / \(b.nome)")
        }
    } }

    fase = .centralizar
    confere(paraCentralizar.count == 17, "17 para centralizar (\(paraCentralizar.count))")
    m([0xB0, 0x07, 20]); confere(!c("hi1").centrado && c("hi1").pos == 20, "fora do centro")
    m([0xB0, 0x07, 66]); confere(c("hi1").centrado && paraCentralizar.count == 16, "no centro")
    m([0x90, 0x0B, 0x7F]); m([0x90, 0x0B, 0]); confere(c("play1").apertos == 0, "botão não conta ao centralizar")
    m([0xB6, 0x0D, 63]); confere(c("hpvol").fracaoAtual == 0, "um passo do meio é zero")
    m([0xB4, 0x02, 60]); confere(c("fxlv").centrado && c("fxlv").fracaoAtual == 0, "sem clique: 60 já é o meio")
    m([0xB4, 0x02, 40]); confere(!c("fxlv").centrado && c("fxlv").fracaoAtual < -0.3, "sem clique: longe do meio aparece")
    m([0xB4, 0x02, 60]); m([0xB1, 0x0B, 60]); confere(c("mid2").fracaoAtual < 0, "com clique: desvio aparece")
    fase = .maosFora; m([0x90, 0x10, 0x7F]); m([0x90, 0x10, 0])
    comecarLivre()
    confere(!c("in1").alertas.isEmpty && c("in1").apertos == 0, "fantasma"); refazer(c("in1")); confere(c("in1").alertas.isEmpty, "refazer limpa")
    confere(c("hi1").minimo == 66 && !c("hi1").tocado, "percurso começa do centro")
    confere(c("fxlv").centro == 60 && c("fxlv").fracaoAtual == 0 && c("fxlv").fracao(0) == -1 && c("fxlv").fracao(127) == 1, "o meio é onde a pessoa deixou")
    confere(c("mid2").centro == 64, "com clique o meio é fixo")
    for v in stride(from: 66, through: 0, by: -2) { m([0xB0, 0x07, UInt8(v)], 0.01) }
    confere(c("hi1").falta == ["ir até o máximo"], "só foi para a esquerda")
    for v in 0...127 { m([0xB0, 0x07, UInt8(v)], 0.008); m([0xB0, 0x27, 0], 0.0005) }
    confere(c("hi1").ok && c("hi1").alertas.isEmpty, "knob suave passa")
    m([0x90, 0x0B, 0x7F]); confere(!c("play1").ok, "segurado não passa"); m([0x90, 0x0B, 0]); confere(c("play1").ok && c("play1").alertas.isEmpty, "botão passa")
    m([0x91, 0x0C, 0x7F]); m([0x91, 0x0C, 0]); m([0x91, 0x0C, 0x7F], 0.01); m([0x91, 0x0C, 0]); confere(c("cue2").duplos == 1, "clique duplo")
    for _ in 0..<3 { m([0x97, 0x02, 0x7F]); m([0x97, 0x03, 0x7F], 0.001); m([0x97, 0x02, 0]); m([0x97, 0x03, 0]) }
    confere(c("pad13").alertas.count == 1 && c("pad14").alertas.count == 1, "disparo cruzado")
    refazer(c("pad13")); confere(c("pad13").alertas.isEmpty && c("pad14").alertas.isEmpty, "refazer limpa o par")
    m([0x90, 0x51, 0x7F]); m([0x90, 0x12, 0x7F], 0.0005); m([0x90, 0x51, 0]); m([0x90, 0x12, 0]); confere(c("cl1").apertos == 1 && c("cl1").ok, "CALL com duas notas")
    for v in [10, 11, 60, 12, 70, 13] { m([0xB1, 0x07, UInt8(v)], 0.005) }; confere(!c("hi2").alertas.isEmpty, "knob chiando")
    m([0x90, 0x36, 0x7F]); for _ in 0..<voltaJog { m([0xB0, 0x22, 65], 0.001) }; m([0x90, 0x36, 0]); confere(c("jog1").falta.count == 3, "jog incompleto")
    for _ in 0..<voltaJog { m([0xB0, 0x22, 63], 0.001); m([0xB0, 0x21, 65], 0.001); m([0xB0, 0x21, 63], 0.001) }; confere(c("jog1").ok, "jog completo")
    for b: [UInt8] in [[0x94, 0x10, 0x7F], [0x94, 0x10, 0], [0x95, 0x11, 0x7F]] { m(b) }; confere(c("fxch").posicoes == ["1", "2"], "chave 1 e 2")
    m([0x94, 0x10, 0x7F]); confere(c("fxch").ok, "chave 1&2")
    for c in ctls { for (s, n) in c.leds { let a = c.apertos; m([s, n, 0x7F]); m([s, n, 0]); confere(c.apertos == a + 1, "luz \(hex([s, n])) de \(c.nome)") } }

    let antes = aprovados, play = c("play1")
    usarIdioma(true); confere(c("hi1").nome == "HI knob (channel 1)" && c("play1") === play && aprovados == antes, "trocar o idioma mantém o teste"); usarIdioma(false)
    ingles = lingua
    let args = CommandLine.arguments, k = args.firstIndex(of: "--autoteste")!
    if args.count > k + 1, !args[k + 1].hasPrefix("--") {
        let dir = URL(fileURLWithPath: args[k + 1]), a = App(); ctls = []; montarControles(); a.montar(); a.tela.conectada = true
        func foto(_ n: String) {
            a.tela.semOnda(); a.flx.fingirConectada(); a.atualizar(); a.tela.conectada = n != "0-desconectada"
            let r = a.tela.bitmapImageRepForCachingDisplay(in: a.tela.bounds)!; a.tela.cacheDisplay(in: a.tela.bounds, to: r)
            try! r.representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent(n + ".png"))
        }
        for c in ctls { c.pos = -1; c.posicao = "" }
        recomecar(); fase = .centralizar; foto("0-desconectada")
        for (i, c) in ctls.filter(\.temCentro).enumerated() { c.pos = i % 5 == 4 ? -1 : i % 3 == 0 ? [18, 101, 40][i / 3 % 3] : 63 + i % 3 }
        atual = c("cfx1"); foto("1-centralizar")
        fase = .maosFora; a.tela.restante = 6.4; foto("2-maos-fora")
        for c in ctls where c.temCentro { c.pos = 64 }
        recomecar(); comecarLivre()
        if args.count > k + 2, !args[k + 2].hasPrefix("--"), let log = try? String(contentsOfFile: args[k + 2], encoding: .utf8) {
            let l = log.split(separator: "\n").map { $0.split(separator: " ") }.filter { $0.count == 4 }
            var metade = false
            for p in l {
                mensagem(p[1...].map { UInt8($0, radix: 16)! }, Double(p[0])!)
                if !metade && c("jog1").frente > 300 { metade = true; foto("3-meio-do-teste") }
            }
            foto("4-fim")
            for (n, w, h) in [("6-tela-cheia", 1470.0, 923.0), ("7-alta", 1100.0, 900.0)] { a.tela.setFrameSize(NSSize(width: w, height: h)); foto(n) }
for (n, id) in [("knob", "hi1"), ("jog", "jog1"), ("pad", "pad11")] {
                let q = a.tela.areaNaTela(c(id)).integral, r = a.tela.bitmapImageRepForCachingDisplay(in: q)!, t0 = agora()
                for _ in 0..<50 { a.tela.cacheDisplay(in: q, to: r) }
                print(String(format: "redesenhar %@: %.1f ms", n, (agora() - t0) * 20))
            }
            print("registro real: \(aprovados)/\(ctls.count); suspeitos:", ctls.filter { !$0.alertas.isEmpty }.map { "\($0.nome): \($0.alertas)" }, "não mapeado:", naoMapeados)
            print("faltando:", ctls.filter { !$0.ok }.map { "\($0.nome): \($0.falta)" })
        }
    }
    print(falhas == 0 ? "TUDO OK" : "\(falhas) FALHAS"); exit(falhas == 0 ? 0 : 1)
}

/// --icone pasta.iconset: grava os tamanhos que o iconutil pede.
func gravarIcones() -> Never {
    let a = CommandLine.arguments, dir = URL(fileURLWithPath: a[a.firstIndex(of: "--icone")! + 1])
    try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    for l in [16, 32, 128, 256, 512] { for e in [1, 2] {
        let n = l * e, r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
        icone(CGFloat(n)).draw(in: NSRect(x: 0, y: 0, width: n, height: n))
        try! r.representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent("icon_\(l)x\(l)\(e == 2 ? "@2x" : "").png"))
    } }
    exit(0)
}

/// --filme registro.log pasta: transforma um teste gravado em quadros PNG (12,5 por segundo) para o vídeo do README.
func filme() -> Never {
    let a = CommandLine.arguments, k = a.firstIndex(of: "--filme")!, dir = URL(fileURLWithPath: a[k + 2]), qps = 12.5, duracao = 15.0
    var ev = try! String(contentsOfFile: a[k + 1], encoding: .utf8).split(separator: "\n").map { $0.split(separator: " ") }.filter { $0.count == 4 }.map { (Double($0[0])!, $0[1...].map { UInt8($0, radix: 16)! }) }
    let app = App(); app.montar(); app.flx.fingirConectada()
    app.tela.setFrameSize(NSSize(width: 960, height: 641)); relogioFixo = 0
    // posição de partida de cada knob = primeira que aparece no registro, no centro se tiver trava
    for c in ctls where c.pot { c.pos = c.temCentro ? 64 : 127 }
    if let i = ev.indices.dropFirst().filter({ ev[$0].0 - ev[$0 - 1].0 > 9 }).first { ev.removeFirst(i) }      // começa depois do "mãos fora"
    var n = 0
    func quadro() {
        let r = app.tela.bitmapImageRepForCachingDisplay(in: app.tela.bounds)!; app.tela.cacheDisplay(in: app.tela.bounds, to: r)
        try! r.representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent(String(format: "%04d.png", n))); n += 1; relogioFixo! += 1 / qps
    }
    fase = .maosFora; app.atualizar()
    for i in 0..<Int(1.6 * qps) { app.tela.restante = 10 - 10 * Double(i) / (1.6 * qps); quadro() }
    comecarLivre(); fezMaosFora = true; app.atualizar()
    var t = [0.0]; for i in ev.indices.dropFirst() { t.append(t[i - 1] + min(0.12, ev[i].0 - ev[i - 1].0)) }     // tira as pausas
    let total = Int(duracao * qps); var i = 0
    for q in 0..<total {
        while i < ev.count && t[i] <= t.last! * Double(q + 1) / Double(total) { mensagem(ev[i].1, ev[i].0); i += 1 }
        quadro()
    }
    for _ in 0..<Int(3 * qps) { quadro() }
    print("\(n) quadros; \(aprovados)/\(ctls.count)"); exit(0)
}
