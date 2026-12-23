// Desenho da controladora. Tudo é feito em um quadro virtual de 1464 × 978 e escalado para a janela.
// O que não muda (corpo, relevos, rótulos) fica em uma imagem pronta; a cada sinal só se redesenha o controle mexido.
import AppKit

func rgb(_ h: Int, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a)
}
enum Cor {
    static let mesa = rgb(0x0B0C0E), texto = rgb(0xF3F4F6), fraco = rgb(0x9AA0AB), impresso = rgb(0xB4B9C2)
    static let preto = rgb(0x08090A), sulco = rgb(0x0D0E10), trilho = rgb(0x30333A), risco = rgb(0x565B65)
    static let verde = rgb(0x27C46F), azul = rgb(0x3D8BFF), laranja = rgb(0xFF9A1F), vermelho = rgb(0xE0453F), branco = rgb(0xFFFFFF)
}

final class Tela: NSView {
    static let quadro = CGSize(width: 1464, height: 978)
    private let ox: CGFloat = 20, oy: CGFloat = 112, u: CGFloat = 10      // 1 mm = 10 pontos virtuais
    var conectada = false, restante = 0.0, duracao = 10.0, aviso = ""
    var aoClicar: (Ctl) -> Void = { _ in }
    private var sob: Ctl?
    private var px: CGFloat = 2                                            // pixels por ponto virtual
    private var fundo: CGImage?, chaveFundo = "", prontos: [String: CGImage] = [:]
    private var pulsos: [String: Double] = [:], relogio: Timer?, girando = Set<String>()
    /// O quadro cabe inteiro em qualquer janela, inclusive em tela cheia, sempre centralizado.
    var escala: CGFloat { min(bounds.width / Tela.quadro.width, bounds.height / Tela.quadro.height) }
    var origem: CGPoint { CGPoint(x: ((bounds.width - Tela.quadro.width * escala) / 2).rounded(), y: ((bounds.height - Tela.quadro.height * escala) / 2).rounded()) }
    private var naTela: CGAffineTransform { CGAffineTransform(translationX: origem.x, y: origem.y).scaledBy(x: escala, y: escala) }

    override var isFlipped: Bool { true }

    // MARK: Mouse

    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    private func controle(em e: NSEvent) -> Ctl? {
        let v = convert(e.locationInWindow, from: nil).applying(naTela.inverted())
        return ctls.last { ret($0).insetBy(dx: -3, dy: -3).contains(v) }     // os menores vêm por último
    }
    override func mouseMoved(with e: NSEvent) { let c = controle(em: e); if c !== sob { sob = c; mudouTopo() } }
    override func mouseExited(with e: NSEvent) { sob = nil; mudouTopo() }
    override func mouseDown(with e: NSEvent) { if fase == .livre, let c = controle(em: e) { aoClicar(c) } }

    // MARK: O que redesenhar

    func areaNaTela(_ c: Ctl) -> CGRect { area(c).applying(naTela) }
    private func area(_ c: Ctl) -> CGRect { ret(c).insetBy(dx: -32, dy: -32) }
    private func pedir(_ r: CGRect) { setNeedsDisplay(r.applying(naTela).insetBy(dx: -2, dy: -2)) }
    func mudouTopo() { pedir(CGRect(x: 0, y: 0, width: Tela.quadro.width, height: oy)) }
    /// O jog manda centenas de sinais por segundo: 30 quadros bastam.
    func mudou(_ c: Ctl) {
        guard c.tipo == .jog else { pedir(area(c)); return mudouTopo() }
        girando.insert(c.id)
        guard girando.count == 1 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1 / 30) { [weak self] in
            guard let self else { return }
            for id in self.girando { self.pedir(self.area(porId[id]!)) }
            self.girando = []; self.mudouTopo()
        }
    }
    func mudouContagem() { mudouTopo(); pedir(CGRect(x: 580, y: oy + 180, width: 304, height: 300)) }
    func mudouMedidores() { pedir(CGRect(x: pt(69, 0).x, y: pt(0, 20).y, width: 45, height: 145)) }
    /// Onda de luz quando um controle passa; `todos` percorre a controladora inteira no fim do teste.
    func pulsar(_ c: Ctl, todos: Bool = false) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        if todos { for k in ctls { pulsos[k.id] = agora() + 0.15 + Double(k.c.x) * 0.007 } } else { pulsos[c.id] = agora() }
        guard relogio == nil else { return }
        relogio = Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) { [weak self] r in
            guard let self else { return r.invalidate() }
            let t = agora()
            for (id, t0) in self.pulsos where t >= t0 { self.pedir(self.area(porId[id]!)); if t - t0 > 0.55 { self.pulsos[id] = nil } }
            if self.pulsos.isEmpty { r.invalidate(); self.relogio = nil }
        }
    }

    func semOnda() { pulsos = [:] }

    // MARK: Geometria

    private func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * u, y: oy + y * u) }
    private func ret(_ c: Ctl) -> CGRect {
        let p = pt(c.c.x, c.c.y)
        return CGRect(x: p.x - c.t.width * u / 2, y: p.y - c.t.height * u / 2, width: c.t.width * u, height: c.t.height * u)
    }
    private func polar(_ p: CGPoint, _ r: CGFloat, _ graus: CGFloat) -> CGPoint { CGPoint(x: p.x + cos(graus * .pi / 180) * r, y: p.y + sin(graus * .pi / 180) * r) }
    /// Ângulo do ponteiro: mínimo embaixo à esquerda, centro em cima, máximo embaixo à direita.
    private func ang(_ f: CGFloat) -> CGFloat { 270 + 135 * f }
    private let faixa = CGFloat(folgaCentro) / 64

    // MARK: Pincéis

    private var g: CGContext { NSGraphicsContext.current!.cgContext }
    private func circulo(_ p: CGPoint, _ r: CGFloat) -> NSBezierPath { NSBezierPath(ovalIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)) }
    private func placa(_ r: CGRect, _ raio: CGFloat) -> NSBezierPath { NSBezierPath(roundedRect: r, xRadius: raio, yRadius: raio) }
    private func pintar(_ k: NSBezierPath, _ c: NSColor) { c.setFill(); k.fill() }
    private func contornar(_ k: NSBezierPath, _ c: NSColor, _ l: CGFloat) { c.setStroke(); k.lineWidth = l; k.stroke() }
    /// Degradê de cima para baixo.
    private func relevo(_ k: NSBezierPath, _ cima: Int, _ baixo: Int) { NSGradient(starting: rgb(cima), ending: rgb(baixo))!.draw(in: k, angle: 90) }
    private func sombra(_ dy: CGFloat, _ borrao: CGFloat, _ c: NSColor, _ f: () -> Void) {
        g.saveGState(); g.setShadow(offset: CGSize(width: 0, height: -dy * px), blur: borrao * px, color: c.cgColor); f(); g.restoreGState()
    }
    private func reta(_ a: CGPoint, _ b: CGPoint, _ c: NSColor, _ l: CGFloat, redonda: Bool = false) {
        let k = NSBezierPath(); k.move(to: a); k.line(to: b); k.lineCapStyle = redonda ? .round : .butt; contornar(k, c, l)
    }
    private func arco(_ p: CGPoint, _ r: CGFloat, _ a: CGFloat, _ b: CGFloat, _ c: NSColor, _ l: CGFloat) {
        guard abs(b - a) > 0.5 else { return }
        let k = NSBezierPath(); k.appendArc(withCenter: p, radius: r, startAngle: min(a, b), endAngle: max(a, b), clockwise: false)
        k.lineCapStyle = .round; contornar(k, c, l)
    }
    /// Traço aceso: a mesma linha três vezes, cada vez mais fina e mais forte.
    private func neon(_ c: NSColor, _ l: CGFloat, _ f: (NSColor, CGFloat) -> Void) { f(c.withAlphaComponent(0.13), l + 9); f(c.withAlphaComponent(0.25), l + 4); f(c, l) }
    private func fonte(_ tam: CGFloat, _ peso: NSFont.Weight, redonda: Bool) -> NSFont {
        let f = NSFont.monospacedDigitSystemFont(ofSize: tam, weight: peso)
        return redonda ? f.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: tam) } ?? f : f
    }
    private func texto(_ s: String, _ p: CGPoint, _ tam: CGFloat, _ cor: NSColor = Cor.texto, _ peso: NSFont.Weight = .semibold, lado: NSTextAlignment = .center, largura: CGFloat = 600, redonda: Bool = false) {
        let ps = NSMutableParagraphStyle(); ps.alignment = lado; ps.lineBreakMode = .byTruncatingTail
        let a = NSAttributedString(string: s, attributes: [.font: fonte(tam, peso, redonda: redonda), .foregroundColor: cor, .paragraphStyle: ps])
        let h = a.boundingRect(with: CGSize(width: largura, height: 500), options: .usesLineFragmentOrigin).height
        let x = lado == .center ? p.x - largura / 2 : lado == .left ? p.x : p.x - largura
        a.draw(with: CGRect(x: x, y: p.y - h / 2, width: largura, height: h + 2), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }
    /// Rótulo impresso no corpo.
    private func impresso(_ s: String, _ x: CGFloat, _ y: CGFloat, _ tam: CGFloat = 10.5) { texto(s, CGPoint(x: x, y: y), tam, Cor.impresso, .semibold, largura: 140) }
    private func seta(_ p: CGPoint, _ graus: CGFloat, _ c: NSColor) {
        let k = NSBezierPath(); k.move(to: polar(p, 6, graus)); k.line(to: polar(p, 6, graus + 126)); k.line(to: polar(p, 6, graus - 126)); k.close(); pintar(k, c)
    }

    /// Desenha em uma imagem do tamanho exato dos pixels da tela.
    private func imagem(_ t: CGSize, _ f: () -> Void) -> CGImage {
        let w = Int((t.width * px).rounded(.up)), h = Int((t.height * px).rounded(.up))
        let k = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        k.translateBy(x: 0, y: CGFloat(h)); k.scaleBy(x: px, y: -px)
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: k, flipped: true)
        f(); NSGraphicsContext.restoreGraphicsState()
        return k.makeImage()!
    }
    private func carimbar(_ i: CGImage, _ o: CGPoint) {
        let x = (o.x * px).rounded() / px, y = (o.y * px).rounded() / px, w = CGFloat(i.width) / px, h = CGFloat(i.height) / px
        g.saveGState(); g.translateBy(x: x, y: y + h); g.scaleBy(x: 1, y: -1); g.interpolationQuality = .none; g.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h)); g.restoreGState()
    }
    /// Peça com brilho, desenhada uma vez e reaproveitada.
    private func peca(_ chave: String, _ r: CGRect, _ f: () -> Void) {
        let m: CGFloat = 26, o = CGPoint(x: r.minX - m, y: r.minY - m)
        let i = prontos[chave] ?? imagem(CGSize(width: r.width + 2 * m, height: r.height + 2 * m)) { g.translateBy(x: -o.x, y: -o.y); f() }
        prontos[chave] = i; carimbar(i, o)
    }

    // MARK: Estado

    private func cor(_ c: Ctl) -> NSColor? {
        if fase == .centralizar { return !c.temCentro || c.pos < 0 ? nil : c.centrado ? Cor.verde : Cor.laranja }
        guard fase == .livre else { return nil }
        return !c.alertas.isEmpty ? Cor.laranja : c.ok ? Cor.verde : c.tocado ? Cor.azul : nil
    }
    private func rumo(_ c: Ctl) -> String {
        if c.id.hasPrefix("tempo") { return c.pos < 64 ? tr("↓ desça até o meio", "↓ move down to the middle") : tr("↑ suba até o meio", "↑ move up to the middle") }
        return c.pos < 64 ? tr("leve para a direita →", "turn it right →") : tr("← leve para a esquerda", "← turn it left")
    }
    private func desvio(_ c: Ctl, _ menos: String, _ mais: String) -> String {
        guard c.pos >= 0 else { return "?" }
        let d = c.fracaoAtual, n = Int((abs(d) * 100).rounded())
        return n == 0 ? "0" : (d < 0 ? menos : mais) + "\(n)"
    }
    private func porcento(_ c: Ctl) -> String { c.pos < 0 ? "?" : "\(Int((Double(c.pos) / 1.27).rounded()))%" }

    // MARK: Knobs

    private func baseKnob(_ c: Ctl) {
        let p = pt(c.c.x, c.c.y), r = c.t.width * u / 2, ra = r + 7
        arco(p, ra, 135, 405, Cor.sulco, 7); arco(p, ra, 135, 405, Cor.trilho, 3.5)
        sombra(5, 9, rgb(0, 0.8)) { pintar(circulo(p, r), Cor.preto) }
        relevo(circulo(p, r), 0x4A4E57, 0x15161A)
        for i in 0..<30 { let a = CGFloat(i) * 12; reta(polar(p, r - 3.5, a), polar(p, r - 0.5, a), rgb(0, 0.55), 1.2) }
        relevo(circulo(p, r - 4), 0x1E2025, 0x34373E); contornar(circulo(p, r - 4), rgb(0xFFFFFF, 0.07), 1)
        impresso(c.rotulo, p.x, p.y - ra - 11)
    }
    private func knob(_ c: Ctl) {
        let p = pt(c.c.x, c.c.y), r = c.t.width * u / 2, ra = r + 7
        func aceso(_ a: CGFloat, _ b: CGFloat, _ k: NSColor) { neon(k, 3.5) { arco(p, ra, a, b, $0, $1) } }
        if fase == .centralizar {
            if c.pos >= 0 && !c.centrado { aceso(270, ang(c.fracaoAtual), Cor.laranja) }
            if c.centrado { aceso(ang(-faixa), ang(faixa), Cor.verde) } else { arco(p, ra, ang(-faixa), ang(faixa), Cor.verde, 3.5) }
        } else if fase == .livre, c.maximo >= 0 {
            let ruim = !c.alertas.isEmpty
            if c.minimo < c.centro { aceso(ang(c.fracao(c.minimo)), 269, ruim ? Cor.laranja : c.minimo <= 2 ? Cor.verde : Cor.azul) }
            if c.maximo > c.centro { aceso(271, ang(c.fracao(c.maximo)), ruim ? Cor.laranja : c.maximo >= 125 ? Cor.verde : Cor.azul) }
        }
        if c.pos >= 0 {
            let a = ang(c.fracaoAtual)
            reta(polar(p, r * 0.64, a), polar(p, r - 1, a), Cor.branco, 3, redonda: true)
            pintar(circulo(polar(p, ra, a), 3.4), Cor.branco)
        }
        texto(desvio(c, "←", "→"), p, c.pos < 0 ? 15 : r < 19 ? 9 : 10.5, c.pos < 0 ? Cor.fraco : Cor.texto, .bold, largura: 60, redonda: true)
    }

    // MARK: Sliders

    private func formato(_ c: Ctl) -> (deitado: Bool, volume: Bool, curso: CGFloat, em: (CGFloat) -> CGPoint) {
        let r = ret(c), deitado = c.id == "xf", volume = c.id.hasPrefix("fader"), curso: CGFloat = deitado || volume ? 116 : 178
        let ini = (deitado ? r.midX : r.midY) - curso / 2
        return (deitado, volume, curso, { v in                               // v vai de -1 a 1
            let f = (1 + (volume ? -v : v)) / 2
            return deitado ? CGPoint(x: ini + f * curso, y: r.midY) : CGPoint(x: r.midX, y: ini + f * curso)
        })
    }
    private func baseSlider(_ c: Ctl) {
        let r = ret(c), f = formato(c), lado: CGFloat = f.volume ? 29 : 26
        for i in 0...10 where !f.deitado || i % 5 == 0 {
            let q = f.em(CGFloat(i - 5) / 5), meio = i == 5 && !f.volume, l: CGFloat = i % 5 == 0 ? lado : lado - 6
            let d = f.deitado ? CGPoint(x: 0, y: l) : CGPoint(x: l, y: 0)
            reta(CGPoint(x: q.x - d.x, y: q.y - d.y), CGPoint(x: q.x + d.x, y: q.y + d.y), meio ? Cor.impresso : Cor.risco, meio ? 2.4 : 1.3)
        }
        let a = f.em(-1), b = f.em(1), s = placa(CGRect(x: min(a.x, b.x) - 6, y: min(a.y, b.y) - 6, width: abs(a.x - b.x) + 12, height: abs(a.y - b.y) + 12), 6)
        pintar(s, Cor.preto); contornar(s, rgb(0x3C4048), 1.2)
        if c.id.hasPrefix("tempo") { impresso("TEMPO", r.midX, r.maxY + 17); impresso("−", r.midX - 40, r.minY + 13, 14); impresso("+", r.midX - 40, r.maxY - 13, 14) }
        if f.volume { texto(c.rotulo, CGPoint(x: r.midX, y: r.minY - 15), 16, Cor.impresso, .bold) }
    }
    private func slider(_ c: Ctl) {
        let f = formato(c), ruim = !c.alertas.isEmpty
        func aceso(_ a: CGFloat, _ b: CGFloat, _ k: NSColor) { neon(k, 4) { reta(f.em(a), f.em(b), $0, $1, redonda: true) } }
        if fase == .centralizar, c.temCentro {
            if c.pos >= 0 && !c.centrado { aceso(0, c.fracaoAtual, Cor.laranja) }
            aceso(-faixa, faixa, Cor.verde)
        } else if fase == .livre, c.maximo >= 0 {
            if f.volume { if c.maximo > c.minimo { aceso(c.fracao(c.minimo), c.fracao(c.maximo), ruim ? Cor.laranja : c.ok ? Cor.verde : Cor.azul) } } else {
                if c.minimo < c.centro { aceso(c.fracao(c.minimo), 0, ruim ? Cor.laranja : c.minimo <= 2 ? Cor.verde : Cor.azul) }
                if c.maximo > c.centro { aceso(0, c.fracao(c.maximo), ruim ? Cor.laranja : c.maximo >= 125 ? Cor.verde : Cor.azul) }
            }
        }
        let q = f.em(c.pos >= 0 ? c.fracaoAtual : f.volume ? -1 : 0), k = cor(c)
        let t = f.deitado ? CGSize(width: 36, height: 56) : f.volume ? CGSize(width: 60, height: 28) : CGSize(width: 50, height: 42)
        let r = CGRect(x: q.x - t.width / 2, y: q.y - t.height / 2, width: t.width, height: t.height)
        peca("capa\(t)\(k?.description ?? "")", r) {
            sombra(6, 9, rgb(0, 0.85)) { pintar(placa(r, 5), Cor.preto) }
            relevo(placa(r, 5), 0x5A5F69, 0x1C1E22)
            relevo(placa(r.insetBy(dx: f.deitado ? 4 : 2, dy: f.deitado ? 2 : 4), 4), 0x25272C, 0x3A3D45)
            for s: CGFloat in [-1, 1] {                                        // frisos nas bordas da capa
                let a = f.deitado ? CGPoint(x: r.midX + s * 12.5, y: r.minY + 7) : CGPoint(x: r.minX + 7, y: r.midY + s * (t.height / 2 - 6))
                let b = f.deitado ? CGPoint(x: a.x, y: r.maxY - 7) : CGPoint(x: r.maxX - 7, y: a.y)
                if let k { neon(k, 1.8) { reta(a, b, $0, min($1, 6), redonda: true) } } else { reta(a, b, rgb(0x8A909B), 1.4) }
            }
        }
        texto(f.volume ? porcento(c) : f.deitado ? desvio(c, "←", "→") : desvio(c, "↑", "↓"), q, c.pos < 0 ? 15 : 10.5, c.pos < 0 ? Cor.fraco : Cor.texto, .bold, largura: 60, redonda: true)
    }

    // MARK: Jogs

    private func baseJog(_ c: Ctl) {
        let p = pt(c.c.x, c.c.y)
        sombra(8, 16, rgb(0, 0.9)) { pintar(circulo(p, 210), Cor.preto) }
        relevo(circulo(p, 210), 0x3E4149, 0x101114); contornar(circulo(p, 209), rgb(0xFFFFFF, 0.10), 1)
        pintar(circulo(p, 207), Cor.sulco)
        for s: CGFloat in [-1, 1] { arco(p, 203, 270 + s * 3, 270 + s * 177, Cor.trilho, 4) }
        relevo(circulo(p, 197), 0x4A4E57, 0x202226)
        sombra(3, 7, rgb(0, 0.9)) { pintar(circulo(p, 168), Cor.preto) }
        for i in 0..<360 {                                                     // reflexo de prato torneado
            let a = CGFloat(i), b = 0.115 + 0.20 * pow(abs(cos((a - 60) * .pi / 180)), 10) + 0.07 * pow(abs(cos((a - 150) * .pi / 180)), 14)
            let k = NSBezierPath(); k.move(to: p); k.appendArc(withCenter: p, radius: 167, startAngle: a - 0.3, endAngle: a + 1.3, clockwise: false); k.close()
            pintar(k, NSColor(srgbRed: b, green: b * 1.02, blue: b * 1.08, alpha: 1))
        }
        for r in stride(from: CGFloat(98), to: 152, by: 3.5) { contornar(circulo(p, r), rgb(0, 0.22), 1) }
        pintar(circulo(p, 164.5), .clear); contornar(circulo(p, 160), Cor.sulco, 8)
        for s: CGFloat in [-1, 1] { arco(p, 160, 270 + s * 3, 270 + s * 177, Cor.trilho, 4) }
        sombra(2, 8, rgb(0, 0.9)) { pintar(circulo(p, 92), Cor.preto) }
        relevo(circulo(p, 91), 0x202227, 0x0C0D0F); contornar(circulo(p, 91), rgb(0xFFFFFF, 0.10), 1.2)
    }
    /// Marcas de dedo na borda do jog.
    private static let dedos: NSBezierPath = {
        let k = NSBezierPath()
        for i in 0..<20 {
            let d = NSBezierPath(ovalIn: CGRect(x: 173, y: -19, width: 19, height: 38)); d.transform(using: AffineTransform(rotationByDegrees: CGFloat(i) * 18)); k.append(d)
        }
        return k
    }()
    private func jog(_ c: Ctl) {
        let p = pt(c.c.x, c.c.y), giro = CGFloat(c.angulo) / CGFloat(voltaJog) * 360
        g.saveGState(); g.translateBy(x: p.x, y: p.y); g.rotate(by: giro * .pi / 180)
        pintar(Tela.dedos, rgb(0x101114)); contornar(Tela.dedos, rgb(0xFFFFFF, 0.10), 1.2); g.restoreGState()
        if !c.ligados.isEmpty { neon(Cor.branco, 3) { contornar(circulo(p, 169), $0, $1) } }
        // anéis completos e o aro do meio ficam prontos em uma peça; só o que ainda cresce é traçado a cada giro
        let k = cor(c), aneis: [(CGFloat, Int, Int, CGFloat)] = [(203, c.ladoF, voltaJog / 2, 1), (203, c.ladoT, voltaJog / 2, -1), (160, c.frente, voltaJog, 1), (160, c.tras, voltaJog, -1)]
        func anel(_ a: (CGFloat, Int, Int, CGFloat), _ tinta: NSColor) {
            let f = min(1, CGFloat(a.1) / CGFloat(a.2)); neon(tinta, 4) { arco(p, a.0, 270 + a.3 * 3, 270 + a.3 * (3 + 174 * f), $0, $1) }
        }
        if fase == .livre {
            peca("\(c.id)\(aneis.map { $0.1 >= $0.2 })\(k?.description ?? "")", ret(c)) {
                for a in aneis where a.1 >= a.2 { anel(a, Cor.verde) }
                if let k { neon(k, 4) { contornar(circulo(p, 86), $0, $1) } }
            }
            for a in aneis where a.1 > 0 && a.1 < a.2 { anel(a, Cor.azul) }
        }
        reta(polar(p, 122, 270 + giro), polar(p, 148, 270 + giro), Cor.branco, 5, redonda: true)
        if fase == .livre, !c.alertas.isEmpty { texto(tr("Suspeito", "Suspect"), p, 22, Cor.laranja, .bold, redonda: true) }
        else if fase == .livre, c.ok {
            let v = NSBezierPath(); v.move(to: CGPoint(x: p.x - 24, y: p.y + 1)); v.line(to: CGPoint(x: p.x - 7, y: p.y + 19)); v.line(to: CGPoint(x: p.x + 27, y: p.y - 19))
            v.lineCapStyle = .round; v.lineJoinStyle = .round; neon(Cor.verde, 8) { contornar(v, $0, $1) }
        } else if fase == .livre {
            let n = CGFloat(c.falta.count)
            texto(tr("Falta", "To do"), CGPoint(x: p.x, y: p.y - 7.5 * n - 7), 12, Cor.fraco, .semibold); texto(c.falta.joined(separator: "\n"), CGPoint(x: p.x, y: p.y + 8), 12.5, Cor.texto, .bold, largura: 158, redonda: true)
            texto(tr("anel de fora: lateral  ·  de dentro: por cima", "outer ring: side  ·  inner ring: top"), CGPoint(x: p.x, y: p.y + 107), 10, Cor.impresso, .medium, largura: 250)
        } else { texto("JOG", p, 24, Cor.fraco, .bold, redonda: true) }
    }

    // MARK: Browse e chave

    private func baseGiro(_ c: Ctl) {
        let p = pt(c.c.x, c.c.y), r = c.t.width * u / 2
        for s: CGFloat in [-1, 1] { arco(p, r + 5, 270 + s * 6, 270 + s * 174, Cor.sulco, 6); arco(p, r + 5, 270 + s * 6, 270 + s * 174, Cor.trilho, 3) }
        sombra(5, 9, rgb(0, 0.8)) { pintar(circulo(p, r), Cor.preto) }
        relevo(circulo(p, r), 0x50545E, 0x17181C)
        for i in 0..<40 { let a = CGFloat(i) * 9; reta(polar(p, r - 4, a), polar(p, r - 0.5, a), rgb(0, 0.55), 1.2) }
        impresso(c.rotulo, p.x, p.y + r + 17)
    }
    private func giro(_ c: Ctl) {
        let p = pt(c.c.x, c.c.y), r = c.t.width * u / 2
        for (v, s) in [(c.frente, CGFloat(1)), (c.tras, -1)] where fase == .livre && v > 0 {
            neon(v >= 3 ? Cor.verde : Cor.azul, 3) { arco(p, r + 5, 270 + s * 6, 270 + s * (6 + 168 * min(1, CGFloat(v) / 3)), $0, $1) }
        }
        let a = 270 + CGFloat(c.angulo) * 15
        reta(polar(p, 18, a), polar(p, 22, a), Cor.branco, 3, redonda: true)
    }
    private func baseChave(_ c: Ctl) {
        let r = ret(c), w = r.width / 3
        pintar(placa(r, 5), Cor.preto); contornar(placa(r, 5), rgb(0x3C4048), 1.2)
        for (i, n) in ["1", "2", "1&2"].enumerated() { impresso(n, r.minX + (CGFloat(i) + 0.5) * w + CGFloat(i - 1) * 3, r.minY - 9) }
        impresso(c.rotulo, r.midX, r.minY - 25)
    }
    private func chave(_ c: Ctl) {
        let r = ret(c), w = r.width / 3
        for (i, n) in ["1", "2", "1&2"].enumerated() {
            let q = CGRect(x: r.minX + CGFloat(i) * w, y: r.minY, width: w, height: r.height).insetBy(dx: 2, dy: 3)
            if fase == .livre && c.posicoes.contains(n) { pintar(placa(q, 3), Cor.verde) }
            if c.posicao == n { relevo(placa(q.insetBy(dx: 2, dy: 1), 3), 0xF2F3F5, 0x9298A3) }
        }
    }

    // MARK: Botões

    /// `luz` nil = apagado. É a mesma função para o fundo e para o botão aceso.
    private func tecla(_ c: Ctl, _ luz: NSColor?) {
        let r = ret(c), p = CGPoint(x: r.midX, y: r.midY), base = String(c.id.prefix { !$0.isNumber }), grande = base == "cue" || base == "play"
        func forma(_ d: CGFloat) -> NSBezierPath { c.redondo ? NSBezierPath(ovalIn: r.insetBy(dx: d, dy: d)) : placa(r.insetBy(dx: d, dy: d), base == "pad" ? 7 : 5) }
        sombra(2, 5, rgb(0, 0.7)) { pintar(forma(-2.5), Cor.preto) }
        if grande { relevo(forma(0), 0xA2A8B2, 0x33363C); pintar(forma(3.5), Cor.preto) } else { contornar(forma(-2.5), rgb(0xFFFFFF, 0.08), 1) }
        let d: CGFloat = grande ? 5 : 0, k = forma(d)
        var tinta = Cor.impresso
        if let luz {
            sombra(0, 15, luz.withAlphaComponent(0.9)) { pintar(k, luz) }
            let branco = luz == Cor.branco
            NSGradient(starting: luz.blended(withFraction: 0.18, of: .white)!, ending: luz.blended(withFraction: branco ? 0.12 : 0.38, of: .black)!)!.draw(in: k, relativeCenterPosition: .zero)
            contornar(k, rgb(0xFFFFFF, 0.35), 1); tinta = branco ? rgb(0x17181B) : Cor.branco
        } else { relevo(k, 0x4C515B, 0x30333A); contornar(k, rgb(0xFFFFFF, 0.13), 1) }
        switch base {
        case "pad": texto(c.rotulo, p, 20, tinta, .bold, redonda: true)
        case "cue": texto("CUE", p, 17, tinta, .bold)
        case "play":
            let s = NSBezierPath(); s.move(to: CGPoint(x: p.x - 16, y: p.y - 9)); s.line(to: CGPoint(x: p.x, y: p.y)); s.line(to: CGPoint(x: p.x - 16, y: p.y + 9)); s.close(); pintar(s, tinta)
            for x: CGFloat in [5, 12] { pintar(placa(CGRect(x: p.x + x, y: p.y - 9, width: 4, height: 18), 1), tinta) }
        case "cl", "fxl": seta(p, 180, tinta)
        case "cr", "fxr": seta(p, 0, tinta)
        case "fxsel": seta(p, 90, tinta)
        case "sync", "scfx", "sfader": texto(c.rotulo.replacingOccurrences(of: " ", with: "\n"), p, 9, tinta, .bold, largura: 60)
        case "hot", "pfx", "bj", "smp": texto(c.rotulo, p, 8.8, tinta, .bold, largura: 80)
        case "hp", "mcue": texto("CUE", p, 10.5, tinta, .bold, largura: 80)
        default: break
        }
    }
    private func baseBotao(_ c: Ctl) {
        tecla(c, nil)
        let r = ret(c), base = String(c.id.prefix { !$0.isNumber })
        if ["in", "out", ""].contains(base) { impresso(c.rotulo, r.midX, oy + 57) }
        if base == "play" { impresso(c.rotulo, r.midX, r.maxY + 13) }
        if ["load", "shift", "fxsel", "fxon"].contains(base) { impresso(c.rotulo, r.midX, r.minY - 12) }
    }
    private func botao(_ c: Ctl) {
        guard let k = c.ligados.isEmpty ? cor(c) : Cor.branco else { return }
        let nome = String(c.id.prefix { !$0.isNumber })
        peca("\(nome)|\(nome == "pad" ? c.rotulo : "")|\(c.t)|\(k)", ret(c)) { tecla(c, k) }
    }

    // MARK: Corpo

    private func desenharFundo() {
        Cor.mesa.setFill(); CGRect(origin: .zero, size: Tela.quadro).fill()
        NSGradient(starting: rgb(0x23262D), ending: Cor.mesa)!.draw(fromCenter: CGPoint(x: 732, y: 60), radius: 0, toCenter: CGPoint(x: 732, y: 60), radius: 725, options: [])
        for (x, w) in [(34.9, 17), (39.2, 32), (49.3, 26), (53.4, 26), (80.5, 10)] as [(CGFloat, CGFloat)] {      // conectores de trás
            relevo(placa(CGRect(x: pt(x, 0).x - w / 2, y: oy + 3, width: w, height: 18), 2), 0x6A6F79, 0x2A2C31)
        }
        let r = CGRect(x: ox + 2, y: oy + 16, width: 1420, height: 786), k = placa(r, 32)
        sombra(10, 22, rgb(0, 0.9)) { pintar(k, Cor.preto) }
        relevo(k, 0x434750, 0x24262B)
        g.saveGState(); k.addClip()
        var s: UInt64 = 88172645463325252                                      // grão do plástico fosco
        for _ in 0..<26000 {
            s ^= s << 13; s ^= s >> 7; s ^= s << 17
            (s & 1 == 0 ? rgb(0xFFFFFF, 0.035) : rgb(0, 0.10)).setFill()
            CGRect(x: r.minX + CGFloat(s >> 8 % 14200) / 10, y: r.minY + CGFloat(s >> 32 % 7860) / 10, width: 1.2, height: 1.2).fill()
        }
        relevo(NSBezierPath(rect: CGRect(x: pt(48.5, 0).x, y: r.minY, width: 453, height: r.height)), 0x33363D, 0x1C1E22)
        g.restoreGState()
        contornar(placa(r.insetBy(dx: 1, dy: 1), 31), rgb(0xFFFFFF, 0.13), 1.2)
        func friso(_ x: CGFloat, _ a: CGFloat, _ b: CGFloat) { reta(pt(x, a), pt(x, b), rgb(0, 0.8), 2); let q = pt(x, a), w = pt(x, b); reta(CGPoint(x: q.x + 1.6, y: q.y), CGPoint(x: w.x + 1.6, y: w.y), rgb(0xFFFFFF, 0.09), 1) }
        for x: CGFloat in [48.5, 93.8] { friso(x, 1.7, 80.1) }
        for x: CGFloat in [59.8, 82.5] { friso(x, 10.8, 70.2) }

        let foco = fase == .centralizar                                        // ao centralizar, o resto fica apagado
        func apagado(_ sim: Bool, _ f: () -> Void) {
            g.saveGState(); if sim { g.setAlpha(0.3) }; g.beginTransparencyLayer(auxiliaryInfo: nil); f(); g.endTransparencyLayer(); g.restoreGState()
        }
        apagado(foco) {
            for x: CGFloat in [0, 92.9] {
                reta(pt(x + 6.8, 9.5), pt(x + 21.8, 9.5), Cor.risco, 1.5); reta(pt(x + 29.3, 9.5), pt(x + 35.5, 9.5), Cor.risco, 1.5)
                impresso("CUE/LOOP CALL", pt(x + 32.4, 0).x, oy + 57)
            }
            for x: CGFloat in [69.9, 72.5] { for i in 0..<5 { pintar(medidor(x, i), Cor.preto); contornar(medidor(x, i), rgb(0x3C4048), 1) } }
            texto("BEAT FX", pt(88, 27.2), 15, Cor.impresso, .bold); impresso("BEAT", pt(88, 0).x, pt(0, 46.7).y)
            texto("FLX4", pt(54.4, 10.2), 17, Cor.impresso, .heavy); impresso(tr("teste de hardware", "hardware test"), pt(54.4, 0).x, pt(0, 12.3).y, 9)
            let m = pt(54.4, 27.2), t = circulo(m, 21)
            t.setLineDash([4, 4], count: 2, phase: 0); contornar(t, Cor.risco, 1.3); texto(tr("não\ntesta", "not\ntested"), m, 9.5, Cor.impresso, .medium); impresso("MIC LEVEL", m.x, m.y - 32)
        }
        for c in ctls {
            apagado(foco && !c.temCentro) {
                switch c.tipo {
                case .knob: baseKnob(c); case .slider: baseSlider(c); case .jog: baseJog(c); case .giro: baseGiro(c); case .chave: baseChave(c); case .botao: baseBotao(c)
                }
            }
        }
        let v = CGRect(x: 934, y: 8, width: 510, height: 86)                   // visor
        pintar(placa(v.insetBy(dx: -2, dy: -2), 12), Cor.preto); relevo(placa(v, 10), 0x15171B, 0x1E2127); contornar(placa(v, 10), rgb(0xFFFFFF, 0.10), 1)
        pintar(placa(CGRect(x: 20, y: 102, width: 1424, height: 6), 3), Cor.trilho)
    }
    private func medidor(_ x: CGFloat, _ i: Int) -> NSBezierPath { let q = pt(x, 22.2 + CGFloat(i) * 2.5); return placa(CGRect(x: q.x - 4.5, y: q.y - 10, width: 9, height: 20), 2.5) }

    // MARK: Quadro

    override func draw(_ sujo: NSRect) {
        let novo = escala * (window?.backingScaleFactor ?? 2)
        if novo != px { px = novo; prontos = [:]; chaveFundo = "" }
        let versao = "\(fase == .centralizar) \(ingles)"
        if chaveFundo != versao { chaveFundo = versao; fundo = imagem(Tela.quadro, desenharFundo) }
        Cor.mesa.setFill(); sujo.fill()
        g.saveGState(); g.concatenate(naTela)
        let v = sujo.applying(naTela.inverted())
        let f = v.applying(CGAffineTransform(scaleX: px, y: px)).integral.intersection(CGRect(x: 0, y: 0, width: fundo!.width, height: fundo!.height))
        if !f.isEmpty, let i = fundo!.cropping(to: f) { carimbar(i, CGPoint(x: f.minX / px, y: f.minY / px)) }
        for c in ctls where area(c).intersects(v) && !(fase == .centralizar && !c.temCentro) {
            switch c.tipo {
            case .knob: knob(c); case .slider: slider(c); case .jog: jog(c); case .giro: giro(c); case .chave: chave(c); case .botao: botao(c)
            }
        }
        if fase == .livre {                                                    // os medidores mostram o avanço de cada deck
            for (x, d) in [(CGFloat(69.9), "1"), (72.5, "2")] {
                let meus = ctls.filter { $0.id.hasSuffix(d) || $0.id.hasPrefix("pad\(d)") }, n = meus.filter(\.ok).count * 5 / max(1, meus.count)
                for i in 0..<5 where 4 - i < n { let k = medidor(x, i); neon(Cor.verde, 0.5) { contornar(k, $0, $1) }; pintar(k, Cor.verde) }
            }
        }
        let t = agora()
        for (id, t0) in pulsos where t >= t0 {
            let f = CGFloat(min(1, (t - t0) / 0.55)), c = porId[id]!, r = ret(c).insetBy(dx: -4 - 24 * f, dy: -4 - 24 * f)
            contornar(c.redondo ? NSBezierPath(ovalIn: r) : placa(r, 8 + 12 * f), Cor.verde.withAlphaComponent(0.8 * (1 - f)), 3.5 * (1 - f) + 0.5)
        }
        cobertura()
        if v.minY < oy { cabecalho() }
        g.restoreGState()
    }

    private func cobertura() {
        var t = "", s = ""
        if !conectada { t = tr("Controladora desconectada", "Controller disconnected"); s = tr("Encaixe o cabo USB nas duas pontas. O teste continua sozinho quando ela voltar.", "Plug the USB cable in at both ends. The test resumes by itself when it is back.") }
        else if fase == .rekordbox { t = tr("Feche o rekordbox antes de testar", "Quit rekordbox before testing"); s = tr("Com ele aberto, apertar os pads pode criar ou apagar hot cues das suas músicas.", "While it is open, pressing pads can create or delete hot cues in your tracks.") }
        else if fase == .maosFora { t = tr("Não encoste em nada", "Don't touch anything"); s = tr("Estou vendo se algum controle dispara sozinho.", "Checking whether any control fires by itself.") }
        guard !t.isEmpty else { return }
        let k = placa(CGRect(x: ox + 2, y: oy + 16, width: 1420, height: 786), 32)
        pintar(k, rgb(0x08090B, 0.84)); if !conectada { neon(Cor.vermelho, 3) { contornar(k, $0, $1) } }
        let p = CGPoint(x: Tela.quadro.width / 2, y: oy + 330)
        if conectada && fase == .maosFora {
            contornar(circulo(p, 110), Cor.trilho, 10)
            neon(Cor.verde, 10) { arco(p, 110, 270, 270 + 360 * CGFloat(min(1, max(0, 1 - restante / duracao))), $0, $1) }
            texto("\(max(0, Int(restante.rounded(.up))))", p, 100, Cor.texto, .bold, redonda: true)
        }
        texto(t, CGPoint(x: p.x, y: oy + 505), 38, Cor.texto, .bold, largura: 1300)
        texto(s, CGPoint(x: p.x, y: oy + 552), 19, Cor.impresso, .regular, largura: 1300)
    }

    // MARK: Topo

    private func cabecalho() {
        let total = ctls.filter(\.temCentro).count, faltam = paraCentralizar.count
        let ruins = fase == .livre ? ctls.filter { !$0.alertas.isEmpty } : []
        var t = "", s = "", feito = 0.0, conta = ""
        switch fase {
        case .rekordbox: t = tr("Teste da DDJ-FLX4", "DDJ-FLX4 hardware test"); s = tr("Antes de começar, o rekordbox precisa estar fechado.", "rekordbox has to be closed before we start.")
        case .centralizar:
            t = faltam == 0 ? tr("Tudo no centro. Clique em “Começar” e tire as mãos", "All centered. Click “Start” and take your hands off") : tr("Deixe todos os ponteiros no meio", "Set every pointer to the middle")
            s = faltam == 0 ? tr("Vão ser 10 segundos sem encostar em nada.", "It takes 10 seconds without touching anything.") : tr("O “?” vira ponteiro quando você mexe no controle. Leve cada um até a faixa verde.", "“?” becomes a pointer once you move the control. Bring each one to the green zone.")
            feito = Double(total - faltam) / Double(total); conta = "\(total - faltam)/\(total)"
        case .maosFora: t = tr("Mãos fora da controladora", "Hands off the controller"); s = tr("Se encostar sem querer, clique depois em “Repetir mãos fora”.", "If you touch it by accident, click “Redo hands off” afterwards."); feito = min(1, max(0, 1 - restante / duracao))
        case .livre:
            let ok = aprovados, tudo = ok == ctls.count
            t = !tudo ? tr("Agora mexa em tudo", "Now use every control") : ruins.isEmpty ? tr("Tudo funcionando!", "Everything works!") : tr("Todos responderam, mas há suspeitos", "Everything responded, but some look suspect")
            s = tudo ? tr("Clique em “Terminei” para fechar e gerar o relatório.", "Click “Finish” to close and open the report.") : tr("Aperte cada botão e leve cada knob e slider, devagar, de uma ponta à outra.", "Press every button and slowly move every knob and slider from end to end.")
            feito = Double(ok) / Double(ctls.count); conta = "\(ok)/\(ctls.count)"
        }
        texto(t, CGPoint(x: 22, y: 26), 26, Cor.texto, .bold, lado: .left, largura: 760)
        texto(s, CGPoint(x: 22, y: 55), 14.5, Cor.impresso, .regular, lado: .left, largura: 760)
        texto(conta, CGPoint(x: 912, y: 36), 36, feito >= 1 ? Cor.verde : Cor.texto, .bold, lado: .right, largura: 140, redonda: true)
        if let c = ruins.first {
            texto("⚠ \(c.nome): \(c.alertas[0])\(ruins.count > 1 ? "  (+\(ruins.count - 1))" : "")", CGPoint(x: 22, y: 82), 14, Cor.laranja, .semibold, lado: .left, largura: 880)
        } else if fase == .livre {
            var x: CGFloat = 28
            for (k, n) in [(Cor.risco, tr("sem sinal", "no signal")), (Cor.azul, tr("falta uma parte", "partly done")), (Cor.verde, "ok"), (Cor.laranja, tr("suspeito", "suspect"))] {
                pintar(circulo(CGPoint(x: x, y: 82), 5.5), k); texto(n, CGPoint(x: x + 12, y: 82), 13, Cor.fraco, .regular, lado: .left, largura: 120); x += CGFloat(n.count) * 7 + 40
            }
            texto(tr("clique em um controle aqui na tela para refazer o teste dele", "click a control on this screen to test it again"), CGPoint(x: x + 6, y: 82), 13, Cor.fraco, .regular, lado: .left, largura: 460)
        }
        if feito > 0 { neon(Cor.verde, 6) { reta(CGPoint(x: 23, y: 105), CGPoint(x: 23 + 1418 * CGFloat(feito), y: 105), $0, min($1, 11), redonda: true) } }
        visor(CGRect(x: 934, y: 8, width: 510, height: 86))
    }

    /// Mostrador grande do controle em uso (ou do que está sob o mouse).
    private func visor(_ r: CGRect) {
        guard aviso.isEmpty else { return texto(aviso, CGPoint(x: r.midX, y: r.midY), 14, Cor.laranja, largura: 480) }
        guard let c = sob ?? atual, fase == .centralizar || fase == .livre else {
            return texto(fase == .maosFora ? tr("Aguarde a contagem terminar", "Wait for the countdown") : tr("O controle em que você mexer aparece aqui", "The control you move shows up here"), CGPoint(x: r.midX, y: r.midY), 14, Cor.fraco, .regular)
        }
        texto(c.nome, CGPoint(x: r.minX + 16, y: r.minY + 17), 15, Cor.texto, .bold, lado: .left, largura: 300)
        let e: (String, NSColor)
        if fase == .centralizar { e = !c.temCentro ? (tr("ainda não", "not yet"), Cor.fraco) : c.pos < 0 ? (tr("mexa nele", "move it"), Cor.fraco) : c.centrado ? (tr("no centro ✓", "centered ✓"), Cor.verde) : (rumo(c), Cor.laranja) }
        else { e = !c.alertas.isEmpty ? (tr("suspeito", "suspect"), Cor.laranja) : c.ok ? ("ok ✓", Cor.verde) : (tr("falta", "to do"), Cor.azul) }
        texto(e.0, CGPoint(x: r.maxX - 16, y: r.minY + 17), 14, e.1, .bold, lado: .right, largura: 180)
        guard c.pot else {
            var s = c.falta.joined(separator: ", ")
            if fase == .centralizar { s = tr("Este controle entra na próxima etapa.", "This control is part of the next step.") }
            else if !c.alertas.isEmpty { s = c.alertas.joined(separator: "; ") }
            else if c.ok { s = c.tipo == .botao ? tr("\(c.apertos) \(c.apertos == 1 ? "aperto" : "apertos"), sem falha", "\(c.apertos) \(c.apertos == 1 ? "press" : "presses"), no faults") : tr("respondeu em todas as posições", "responded in every position") }
            return texto(s, CGPoint(x: r.minX + 16, y: r.minY + 54), 14, Cor.impresso, .regular, lado: .left, largura: 478)
        }
        let x0 = r.minX + 24, w = r.width - 48, y = r.minY + 47, volume = c.id.hasPrefix("fader"), tempo = c.id.hasPrefix("tempo")
        func em(_ f: CGFloat) -> CGPoint { CGPoint(x: x0 + w * (1 + f) / 2, y: y) }
        for i in 0...20 { let q = x0 + w * CGFloat(i) / 20, l: CGFloat = i % 10 == 0 ? 12 : 8; reta(CGPoint(x: q, y: y - l), CGPoint(x: q, y: y + l), Cor.risco, 1.2) }
        reta(em(-1), em(1), Cor.trilho, 7, redonda: true)
        if fase == .centralizar { neon(Cor.verde, 7) { reta(em(-faixa), em(faixa), $0, min($1, 12)) } }
        else if c.maximo > c.minimo { neon(!c.alertas.isEmpty ? Cor.laranja : c.ok ? Cor.verde : Cor.azul, 7) { reta(em(c.fracao(c.minimo)), em(c.fracao(c.maximo)), $0, min($1, 12), redonda: true) } }
        if c.pos >= 0 {
            let q = em(c.fracaoAtual), k = NSBezierPath()
            k.move(to: CGPoint(x: q.x, y: y + 8)); k.line(to: CGPoint(x: q.x - 7.5, y: y - 14)); k.line(to: CGPoint(x: q.x + 7.5, y: y - 14)); k.close()
            pintar(k, Cor.branco)
        }
        let a = fase == .livre && c.maximo >= 0 && c.minimo <= 2, b = fase == .livre && c.maximo >= 125
        texto((tempo ? tr("em cima", "top") : tr("mínimo", "minimum")) + (a ? " ✓" : ""), CGPoint(x: r.minX + 16, y: r.maxY - 12), 12, a ? Cor.verde : Cor.fraco, lado: .left)
        texto(volume ? porcento(c) : desvio(c, tempo ? "↑ " : "← ", tempo ? "↓ " : "→ "), CGPoint(x: r.midX, y: r.maxY - 12), 13, Cor.texto, .bold, redonda: true)
        texto((b ? "✓ " : "") + (tempo ? tr("embaixo", "bottom") : tr("máximo", "maximum")), CGPoint(x: r.maxX - 16, y: r.maxY - 12), 12, b ? Cor.verde : Cor.fraco, lado: .right)
    }
}

/// Botão da barra de baixo.
final class BotaoBarra: NSButton {
    var destaque = false { didSet { needsDisplay = true } }
    private var sobre = false { didSet { needsDisplay = true } }
    override var intrinsicContentSize: NSSize { let t = rotulo.size(); return NSSize(width: ceil(t.width) + (destaque ? 44 : 24), height: destaque ? 34 : 28) }
    override var title: String { didSet { invalidateIntrinsicContentSize(); needsDisplay = true } }
    private var rotulo: NSAttributedString {
        NSAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: destaque ? 14 : 12, weight: destaque ? .bold : .medium), .foregroundColor: destaque && isEnabled ? rgb(0x06170D) : isEnabled ? Cor.texto : Cor.risco])
    }
    override func updateTrackingAreas() { trackingAreas.forEach(removeTrackingArea); addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)) }
    override func mouseEntered(with e: NSEvent) { sobre = true }
    override func mouseExited(with e: NSEvent) { sobre = false }
    override func draw(_ r: NSRect) {
        let k = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 8, yRadius: 8), aceso = destaque && isEnabled
        (aceso ? Cor.verde : rgb(0x26292F)).blended(withFraction: isHighlighted ? 0.25 : 0, of: .black)!.blended(withFraction: sobre && isEnabled && !isHighlighted ? 0.13 : 0, of: .white)!.setFill()
        k.fill(); rgb(0xFFFFFF, aceso ? 0.30 : 0.10).setStroke(); k.stroke()
        let t = rotulo, s = t.size(); t.draw(at: NSPoint(x: (bounds.width - s.width) / 2, y: (bounds.height - s.height) / 2))
    }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill() }
}

/// Ícone do aplicativo: um jog com o anel aceso.
func icone(_ lado: CGFloat = 512) -> NSImage {
    NSImage(size: NSSize(width: lado, height: lado), flipped: true) { _ in
        let e = lado / 512, p = CGPoint(x: 256 * e, y: 256 * e)
        func c(_ r: CGFloat) -> NSBezierPath { NSBezierPath(ovalIn: CGRect(x: p.x - r * e, y: p.y - r * e, width: 2 * r * e, height: 2 * r * e)) }
        NSGradient(starting: rgb(0x3A3E46), ending: rgb(0x131417))!.draw(in: NSBezierPath(roundedRect: CGRect(x: 50 * e, y: 50 * e, width: 412 * e, height: 412 * e), xRadius: 92 * e, yRadius: 92 * e), angle: 90)
        Cor.preto.setFill(); c(166).fill(); NSGradient(starting: rgb(0x3B3F47), ending: rgb(0x1A1B1F))!.draw(in: c(128), angle: 90)
        for (a, l) in [(0.16, 40.0), (0.3, 28), (1, 17)] as [(CGFloat, CGFloat)] {
            let k = NSBezierPath(); k.appendArc(withCenter: p, radius: 147 * e, startAngle: 270, endAngle: 540, clockwise: false)
            k.lineWidth = l * e; k.lineCapStyle = .round; Cor.verde.withAlphaComponent(a).setStroke(); k.stroke()
        }
        let v = NSBezierPath(); v.move(to: CGPoint(x: 200 * e, y: 258 * e)); v.line(to: CGPoint(x: 240 * e, y: 300 * e)); v.line(to: CGPoint(x: 316 * e, y: 214 * e))
        v.lineWidth = 24 * e; v.lineCapStyle = .round; v.lineJoinStyle = .round; Cor.branco.setStroke(); v.stroke()
        return true
    }
}
