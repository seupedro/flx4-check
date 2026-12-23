// Controles da DDJ-FLX4, posição de cada um e a lógica que decide o que está bom.
// Mapa MIDI: rekordbox 7 / MidiMappings / DDJ-FLX4.midi.csv
import Foundation

/// Medidas em milímetros de desenho: a controladora tem 142,4 × 80,4.
let larguraFLX: CGFloat = 142.4, alturaFLX: CGFloat = 80.4
let voltaJog = 720          // passos do jog em uma volta
let folgaCentro = 10        // até quanto longe de 64 ainda conta como centralizado

/// Idioma da interface: `--lang en|pt`, depois o escolhido no menu, depois o do Mac (português ou, nos outros casos, inglês).
var ingles: Bool = {
    let a = CommandLine.arguments
    if let i = a.firstIndex(of: "--lang"), i + 1 < a.count { return a[i + 1] != "pt" }
    if let l = UserDefaults.standard.string(forKey: "lang") { return l != "pt" }
    return !(Locale.preferredLanguages.first ?? "en").hasPrefix("pt")
}()
func tr(_ pt: String, _ en: String) -> String { ingles ? en : pt }

enum Tipo { case botao, knob, slider, jog, giro, chave }
enum Fase { case rekordbox, centralizar, maosFora, livre }

final class Ctl {
    let id: String, tipo: Tipo
    fileprivate(set) var rotulo: String, nome: String
    let c: CGPoint, t: CGSize                 // centro e tamanho, em mm
    let redondo: Bool
    var temCentro = false                     // precisa ser centralizado antes do teste
    var semClique = false                     // sem trava no meio: a pessoa acerta no olho
    var centro = 64                           // valor que conta como meio
    var leds: [(UInt8, UInt8)] = []
    // botões e toque do jog
    var apertos = 0, duplos = 0, preso = false
    var ligados: [UInt16: Double] = [:], ultimoOff: [UInt16: Double] = [:]
    var ultimoOn = -1.0
    var cruzados: [String: Int] = [:]
    // knobs e sliders, de 0 a 127
    var pos = -1, msb = -1, minimo = 999, maximo = -1, saltos = 0, picos = 0, ultD = 0, ultT = -9.0
    // jog e giro
    var frente = 0, tras = 0, ladoF = 0, ladoT = 0, angulo = 0, sentido = 0
    // chave seletora
    var posicoes = Set<String>(), posicao = ""
    // sinais recebidos na fase "mãos fora"
    var fantasmas = 0, fMin = 99999, fMax = -1

    init(_ id: String, _ rotulo: String, _ nome: String, _ tipo: Tipo, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ redondo: Bool) {
        self.id = id; self.rotulo = rotulo; self.nome = nome; self.tipo = tipo
        c = CGPoint(x: x, y: y); t = CGSize(width: w, height: h); self.redondo = redondo
    }
    var pot: Bool { tipo == .knob || tipo == .slider }
    var centrado: Bool { pos >= 0 && abs(pos - 64) <= folgaCentro }
    /// De -1 (mínimo) a 1 (máximo), com 0 no centro.
    func fracao(_ v: Int) -> CGFloat { CGFloat(v - centro) / CGFloat(v < centro ? centro : 127 - centro) }
    /// Onde desenhar o ponteiro. Sem trava, qualquer ponto da faixa verde já é o meio; um passo de diferença é ruído normal.
    var fracaoAtual: CGFloat { fase == .centralizar && semClique && centrado || abs(pos - centro) <= 1 ? 0 : fracao(pos) }
    var tocado: Bool { apertos > 0 || (pot && maximo > minimo) || frente + tras + ladoF + ladoT > 0 || posicoes.count > 1 }
    var falta: [String] {
        var f: [String] = []
        switch tipo {
        case .botao: if apertos == 0 { f.append(tr("apertar", "press it")) }; if !ligados.isEmpty { f.append(tr("soltar", "release it")) }
        case .knob, .slider: if minimo > 2 { f.append(tr("ir até o mínimo", "go to minimum")) }; if maximo < 125 { f.append(tr("ir até o máximo", "go to maximum")) }
        case .jog:
            if apertos == 0 { f.append(tr("tocar em cima", "touch the top")) } else if !ligados.isEmpty { f.append(tr("soltar", "release it")) }
            if frente < voltaJog { f.append(tr("girar por cima ►", "turn from the top ►")) }; if tras < voltaJog { f.append(tr("girar por cima ◄", "turn from the top ◄")) }
            if ladoF < voltaJog / 2 { f.append(tr("girar pela lateral ►", "turn from the side ►")) }; if ladoT < voltaJog / 2 { f.append(tr("girar pela lateral ◄", "turn from the side ◄")) }
        case .giro: if frente < 3 { f.append(tr("girar ►", "turn ►")) }; if tras < 3 { f.append(tr("girar ◄", "turn ◄")) }
        case .chave: for p in ["1", "2", "1&2"] where !posicoes.contains(p) { f.append(tr("posição \(p)", "position \(p)")) }
        }
        return f
    }
    var alertas: [String] {
        var a: [String] = []
        if preso { a.append(tr("ficou preso ligado por mais de 8 s", "stayed on for more than 8 s")) }
        if tipo == .jog { if duplos >= 3 { a.append(tr("o sensor de toque piscou \(duplos)x; refaça com a mão firme", "touch sensor flickered \(duplos)x; retry with a firm hand")) } }
        else if duplos > 0 { a.append(tr("clique duplo involuntário \(duplos)x", "unwanted double click \(duplos)x")) }
        for (k, n) in cruzados.sorted(by: { $0.key < $1.key }) where n >= 2 { a.append(tr("dispara junto com \(k) (\(n)x)", "fires together with \(k) (\(n)x)")) }
        if saltos >= 2 { a.append(tr("\(saltos) saltos de valor", "\(saltos) value jumps")) }
        if picos >= 2 { a.append(tr("\(picos) picos (chiado)", "\(picos) spikes (noisy)")) }
        if fantasmas > 0 && (!pot || fMax - fMin > 128) { a.append(tr("deu sinal na hora do “mãos fora” (\(fantasmas)x)", "sent a signal during “hands off” (\(fantasmas)x)")) }
        return a
    }
    var ok: Bool { falta.isEmpty }

    func zerar() {
        apertos = 0; duplos = 0; preso = false; ligados = [:]; ultimoOff = [:]; ultimoOn = -1; cruzados = [:]
        saltos = 0; picos = 0; ultD = 0; frente = 0; tras = 0; ladoF = 0; ladoT = 0
        zerarFantasma(); comecarPercurso()
        posicoes = posicao.isEmpty ? [] : [posicao]
    }
    func zerarFantasma() { fantasmas = 0; fMin = 99999; fMax = -1 }
    /// O percurso do knob passa a contar a partir de onde ele está agora.
    func comecarPercurso() { if pos >= 0 { minimo = pos; maximo = pos } else { minimo = 999; maximo = -1 } }
}

var ctls: [Ctl] = []
var porId: [String: Ctl] = [:]
@discardableResult func add(_ id: String, _ rot: String, _ nome: String, _ t: Tipo, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, redondo: Bool = false) -> Ctl {
    let c = Ctl(id, rot, nome, t, x, y, w, h, redondo); ctls.append(c); porId[id] = c; return c
}

func montarControles() {
    for d in 0...1 {
        let x: CGFloat = d == 0 ? 0 : 92.9, D = d + 1, n = " (deck \(D))", s = UInt8(0x90 + d)
        let topo: [(String, String, String, CGFloat, CGFloat, [UInt8])] = [
            ("in", "IN", "Loop IN", 6.8, 4.9, [0x10]), ("out", "OUT", "Loop OUT", 14.3, 4.9, [0x11]),
            ("4b", "4 BEAT/EXIT", "4 Beat/Exit", 21.8, 3.5, [0x4D, 0x50]),
            ("cl", "◄", "Cue/Loop Call ◄", 29.3, 2.9, []), ("cr", "►", "Cue/Loop Call ►", 35.5, 2.9, []),
            ("sync", "BEAT SYNC", "Beat Sync", 42.7, 4.3, [0x58, 0x60])]
        for t in topo { add("\(t.0)\(D)", t.1, t.2 + n, .botao, x + t.3, 9.5, t.4, t.4, redondo: true).leds = t.5.map { (s, $0) } }
        add("jog\(D)", "JOG", "Jog" + n, .jog, x + 24.7, 34.6, 42, 42, redondo: true)
        add("shift\(D)", "SHIFT", "Shift" + n, .botao, x + 6.8, 55.2, 3.6, 2.9)
        add("cue\(D)", "CUE", "Cue" + n, .botao, x + 6.8, 63.1, 7.8, 7.8, redondo: true).leds = [(s, 0x0C), (s, 0x48)]
        add("play\(D)", "PLAY/PAUSE", "Play/Pause" + n, .botao, x + 6.8, 71.4, 7.8, 7.8, redondo: true).leds = [(s, 0x0B), (s, 0x0E)]
        add("tempo\(D)", "TEMPO", tr("Slider de tempo", "Tempo slider") + n, .slider, x + 42.6, 64.0, 5.4, 20.4).temCentro = true
        let modos: [(String, String, String, [UInt8])] = [
            ("hot", "HOT CUE", tr("Modo Hot Cue", "Hot Cue mode"), [0x1B, 0x69]), ("pfx", "PAD FX1", tr("Modo Pad FX", "Pad FX mode"), [0x1E, 0x6B]),
            ("bj", "BEAT JUMP", tr("Modo Beat Jump", "Beat Jump mode"), [0x20, 0x6D]), ("smp", "SAMPLER", tr("Modo Sampler", "Sampler mode"), [0x22, 0x6F])]
        let colunas: [CGFloat] = [14.9, 21.5, 28.0, 34.6]
        for (i, m) in modos.enumerated() { add("\(m.0)\(D)", m.1, m.2 + n, .botao, x + colunas[i], 59.6, 5.6, 2.2).leds = m.3.map { (s, $0) } }
        for p in 0..<8 {
            let c = add("pad\(D)\(p + 1)", "\(p + 1)", "Pad \(p + 1)" + n, .botao, x + colunas[p % 4], p < 4 ? 66.4 : 72.9, 5.9, 5.9)
            for modo in 0..<8 { c.leds.append((UInt8(0x97 + d * 2), UInt8(modo * 16 + p))) }
        }
        let mx: CGFloat = d == 0 ? 65.3 : 77.1, m = tr(" (canal \(D))", " (channel \(D))")
        for k: (String, String, CGFloat, CGFloat) in [("trim", "TRIM", 12.7, 3.4), ("hi", "HI", 19.9, 4.2), ("mid", "MID", 27.2, 4.2), ("low", "LOW", 34.4, 4.2), ("cfx", "CFX", 41.6, 4.2)] {
            add("\(k.0)\(D)", k.1, tr("Knob \(k.1)", "\(k.1) knob") + m, .knob, mx, k.2, k.3, k.3, redondo: true).temCentro = true
            porId["trim\(D)"]!.semClique = true
        }
        add("hp\(D)", "CUE", tr("Cue de fone", "Headphone cue") + m, .botao, mx, 49.0, 4.6, 2.3).leds = [(s, 0x54), (s, 0x68)]
        add("fader\(D)", "\(D)", tr("Fader de volume", "Channel fader") + m, .slider, mx, 61.2, 6.4, 14.4)
        add("load\(D)", "LOAD", "Load" + n, .botao, d == 0 ? 61.6 : 80.8, 6.6, 4.4, 2.1)
    }
    add("browse", "BROWSE", tr("Seletor Browse (girar)", "Browse knob (turn)"), .giro, 71.2, 5.6, 5.4, 5.4, redondo: true)
    add("bpress", "", tr("Seletor Browse (apertar)", "Browse knob (press)"), .botao, 71.2, 5.6, 2.9, 2.9, redondo: true)
    add("scfx", "SMART CFX", "Smart CFX", .botao, 54.4, 41.6, 4.3, 4.3, redondo: true).leds = [(0x96, 0x00)]
    add("hpmix", tr("FONE MIX", "PHONES MIX"), tr("Knob Headphones Mix", "Headphones Mix knob"), .knob, 54.4, 50.5, 4.2, 4.2, redondo: true).temCentro = true
    add("hpvol", tr("FONE LEVEL", "PHONES LEVEL"), tr("Knob Headphones Level", "Headphones Level knob"), .knob, 54.4, 58.1, 4.2, 4.2, redondo: true).temCentro = true
    add("sfader", "SMART FADER", "Smart Fader", .botao, 54.4, 66.7, 4.3, 4.3, redondo: true).leds = [(0x96, 0x01)]
    add("master", "MASTER LEVEL", tr("Knob Master Level", "Master Level knob"), .knob, 88.0, 12.7, 4.6, 4.6, redondo: true).temCentro = true
    add("mcue", "CUE", "Master Cue", .botao, 88.0, 20.0, 4.6, 2.3).leds = [(0x96, 0x63), (0x96, 0x78)]
    add("fxch", "CH SELECT", tr("Chave Beat FX Channel", "Beat FX channel switch"), .chave, 88.0, 34.4, 5.4, 2.4)
    add("fxsel", "FX SELECT", "Beat FX Select", .botao, 88.0, 41.6, 4.6, 2.3)
    add("fxl", "◄", "Beat FX ◄", .botao, 85.8, 49.0, 3.4, 2.3)
    add("fxr", "►", "Beat FX ►", .botao, 90.1, 49.0, 3.4, 2.3)
    add("fxlv", "LEVEL/DEPTH", tr("Knob Beat FX Level/Depth", "Beat FX Level/Depth knob"), .knob, 88.0, 58.1, 4.2, 4.2, redondo: true).temCentro = true
    add("fxon", "ON/OFF", "Beat FX On/Off", .botao, 88.0, 66.7, 4.9, 4.9, redondo: true).leds = [(0x94, 0x47), (0x95, 0x47), (0x94, 0x43), (0x95, 0x43)]
    add("xf", "", "Crossfader", .slider, 71.2, 74.9, 14.6, 6.2).temCentro = true
    for i in ["master", "fxlv", "xf"] { porId[i]!.semClique = true }
}

/// Troca o idioma sem perder o teste em andamento.
func usarIdioma(_ en: Bool) {
    let velhos = ctls, velhosPorId = porId
    ingles = en; ctls = []; porId = [:]; montarControles()
    for c in velhos { c.rotulo = porId[c.id]!.rotulo; c.nome = porId[c.id]!.nome }
    ctls = velhos; porId = velhosPorId
}

let notasDeck: [UInt8: String] = [
    0x0B: "play", 0x0E: "play", 0x0C: "cue", 0x48: "cue", 0x10: "in", 0x11: "out", 0x4D: "4b", 0x50: "4b",
    0x51: "cl", 0x12: "cl", 0x3E: "cl", 0x53: "cr", 0x13: "cr", 0x3D: "cr", 0x58: "sync", 0x5C: "sync", 0x60: "sync",
    0x3F: "shift", 0x54: "hp", 0x68: "hp", 0x36: "jog", 0x67: "jog", 0x1B: "hot", 0x69: "hot", 0x1E: "pfx", 0x6B: "pfx",
    0x20: "bj", 0x6D: "bj", 0x22: "smp", 0x6F: "smp"]
let notasMix: [UInt8: String] = [
    0x41: "bpress", 0x42: "bpress", 0x46: "load1", 0x68: "load1", 0x47: "load2", 0x7A: "load2", 0x00: "scfx", 0x08: "scfx",
    0x01: "sfader", 0x63: "mcue", 0x78: "mcue"]
let notasFx: [UInt8: String] = [0x4A: "fxl", 0x66: "fxl", 0x4B: "fxr", 0x6B: "fxr", 0x63: "fxsel", 0x64: "fxsel", 0x47: "fxon", 0x43: "fxon"]
let ccDeck: [UInt8: String] = [0x00: "tempo", 0x05: "tempo", 0x13: "fader", 0x04: "trim", 0x07: "hi", 0x0B: "mid", 0x0F: "low"]
let ccMix: [UInt8: String] = [0x1F: "xf", 0x17: "cfx1", 0x18: "cfx2", 0x0C: "hpmix", 0x0D: "hpvol", 0x08: "master"]

// MARK: - Estado do teste

var fase = Fase.rekordbox
var fezMaosFora = false, desconexoes = 0
var naoMapeados: [String: Int] = [:]
var registro: [String] = []
var atual: Ctl?                                  // último controle mexido
var quandoPassou: (Ctl) -> Void = { _ in }       // apaga a luz do botão
private var passou = Set<String>()
private var ultimoBotao: (id: String, t: Double) = ("", -1)
private var fxA = false, fxB = false

var paraCentralizar: [Ctl] { ctls.filter { $0.temCentro && !$0.centrado } }
var aprovados: Int { ctls.filter(\.ok).count }
func jaPassou(_ c: Ctl) -> Bool { passou.contains(c.id) }

func recomecar() { for c in ctls { c.centro = 64; c.zerar() }; passou = []; atual = nil; fezMaosFora = false; naoMapeados = [:] }
func refazer(_ c: Ctl) {
    for o in ctls { o.cruzados[c.nome] = nil }
    c.zerar(); passou.remove(c.id); atual = c
}
func comecarLivre() { for c in ctls where c.pot && c.maximo < 0 { if c.semClique && c.centrado { c.centro = c.pos }; c.comecarPercurso() }; fase = .livre }

func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02X", $0) }.joined(separator: " ") }

private func nota(_ c: Ctl, _ chave: UInt16, _ on: Bool, _ t: Double) {
    if on {
        if let off = c.ultimoOff[chave], t - off < 0.03 { c.duplos += 1 }
        if t - c.ultimoOn > 0.005 { c.apertos += 1 }
        if c.tipo == .botao, ultimoBotao.id != c.id, t - ultimoBotao.t < 0.004, let o = porId[ultimoBotao.id] {
            c.cruzados[o.nome, default: 0] += 1; o.cruzados[c.nome, default: 0] += 1
        }
        c.ultimoOn = t; c.ligados[chave] = t
        if c.tipo == .botao { ultimoBotao = (c.id, t) }
    } else {
        c.ligados[chave] = nil; c.ultimoOff[chave] = t
    }
}

private func mover(_ c: Ctl, _ v: Int, _ t: Double, contar: Bool) {
    let d = c.pos >= 0 ? v - c.pos : 0, dt = t - c.ultT
    if d != 0 { c.sentido = d > 0 ? 1 : -1 }
    c.pos = v; c.ultT = t
    guard contar else { return }
    c.minimo = min(c.minimo, v); c.maximo = max(c.maximo, v)
    if d != 0 {
        if abs(d) > 24 && dt < 0.010 { c.saltos += 1 }
        if abs(d) >= 3 && abs(c.ultD) >= 3 && (d > 0) != (c.ultD > 0) && dt < 0.03 { c.picos += 1 }
        c.ultD = d
    }
}

private func fantasma(_ c: Ctl, _ v14: Int? = nil) {
    c.fantasmas += 1
    if let v = v14 { c.fMin = min(c.fMin, v); c.fMax = max(c.fMax, v) }
}

func mensagem(_ m: [UInt8], _ t: Double) {
    guard m.count == 3 else { return }
    let tipo = m[0] & 0xF0, ch = Int(m[0] & 0x0F), k = m[1], v = Int(m[2])
    let mf = fase == .maosFora, vale = fase == .livre
    func desconhecida() { if vale { naoMapeados[hex([m[0], k]), default: 0] += 1 } }

    if tipo == 0x90 || tipo == 0x80 {
        let on = tipo == 0x90 && v > 0
        var id: String?
        switch ch {
        case 0, 1:
            if k == 0x66 || k == 0x52 { return }            // "fader start", emitido pelo próprio fader
            id = notasDeck[k].map { "\($0)\(ch + 1)" }
        case 4, 5:
            if k == 0x10 || k == 0x11 {                     // chave 1 / 2 / 1&2: dois sinais formam a posição
                if ch == 4 && k == 0x10 { fxA = on } else if ch == 5 && k == 0x11 { fxB = on } else { return }
                let c = porId["fxch"]!, p = fxA && fxB ? "1&2" : fxA ? "1" : fxB ? "2" : ""
                guard !p.isEmpty, p != c.posicao else { return }
                c.posicao = p
                if mf { fantasma(c) } else if vale { c.posicoes.insert(p) }
                depois(c); return
            }
            if k == 0x70 { return }                         // aviso da própria chave
            id = notasFx[k]
        case 6:
            if k == 0x6D { return }                         // aviso de estado, sem controle físico
            id = notasMix[k]
        case 7, 8: if k & 0x0F < 8 { id = "pad1\((k & 0x0F) + 1)" }
        case 9, 10: if k & 0x0F < 8 { id = "pad2\((k & 0x0F) + 1)" }
        default: break
        }
        guard let i = id, let c = porId[i] else { return desconhecida() }
        if mf { if on { fantasma(c) } } else if vale { nota(c, UInt16(ch) << 8 | UInt16(k), on, t) } else { return }
        depois(c)
    } else if tipo == 0xB0 {
        if ch < 2, [0x21, 0x22, 0x23, 0x26, 0x29].contains(k) {
            let c = porId["jog\(ch + 1)"]!, d = v - 64
            c.angulo += d; if d != 0 { c.sentido = d > 0 ? 1 : -1 }
            if mf { fantasma(c) } else if vale {
                if k == 0x21 { if d > 0 { c.ladoF += d } else { c.ladoT -= d } }
                else { if d > 0 { c.frente += d } else { c.tras -= d } }
            }
            depois(c); return
        }
        if ch == 6, k == 0x40 || k == 0x64 {
            let c = porId["browse"]!, d = v < 64 ? 1 : -1
            c.angulo += d; c.sentido = d
            if mf { fantasma(c) } else if vale { if d > 0 { c.frente += 1 } else { c.tras += 1 } }
            depois(c); return
        }
        let lsb = (0x20...0x3F).contains(k), base = lsb ? k - 0x20 : k
        var id: String?
        if ch < 2 { id = ccDeck[base].map { "\($0)\(ch + 1)" } }
        else if ch == 6 { id = ccMix[base] }
        else if ch == 4 || ch == 5, base == 0x02 { id = "fxlv" }
        guard let i = id, let c = porId[i] else { return desconhecida() }
        if !lsb { c.msb = v }
        if mf { fantasma(c, c.msb >= 0 ? c.msb << 7 | (lsb ? v : 0) : nil) }
        if !lsb { mover(c, v, t, contar: vale) }
        depois(c)
    } else { desconhecida() }
}

private func depois(_ c: Ctl) {
    atual = c
    if fase == .livre, c.ok, !passou.contains(c.id) { passou.insert(c.id); quandoPassou(c) }
}

// MARK: - Relatório

func relatorio(tons: Set<String>) -> String {
    let versao = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
    var s = tr("RELATÓRIO DDJ-FLX4", "DDJ-FLX4 REPORT") + " — \(Date().formatted(date: .numeric, time: .shortened)) — flx4-check \(versao)\n"
    s += tr("Funcionando", "Working") + ": \(aprovados)/\(ctls.count)   " + tr("Mãos fora", "Hands off") + ": \(fezMaosFora ? tr("feito", "done") : tr("NÃO FEITO", "NOT DONE"))   "
    s += tr("Quedas do USB", "USB drops") + ": \(desconexoes)\n" + tr("Tons tocados", "Tones played") + ": \(tons.isEmpty ? tr("nenhum", "none") : tons.sorted().joined(separator: ", "))\n"
    func lista(_ titulo: String, _ l: [Ctl], _ f: (Ctl) -> String) {
        s += "\n== \(titulo) ==\n" + (l.isEmpty ? tr("nenhum", "none") + "\n" : l.map { "- \($0.nome)\(f($0))\n" }.joined())
    }
    lista(tr("SUSPEITOS", "SUSPECT"), ctls.filter { !$0.alertas.isEmpty }) { ": " + $0.alertas.joined(separator: "; ") }
    lista(tr("SEM NENHUM SINAL", "NO SIGNAL AT ALL"), ctls.filter { !$0.tocado && !$0.ok }) { _ in "" }
    lista(tr("INCOMPLETOS", "INCOMPLETE"), ctls.filter { $0.tocado && !$0.ok }) {
        ": " + tr("falta ", "still to do: ") + $0.falta.joined(separator: ", ") + ($0.pot ? tr(" (foi de \($0.minimo) a \($0.maximo))", " (went from \($0.minimo) to \($0.maximo))") : "")
    }
    lista(tr("DETALHES", "DETAILS"), ctls) { c in
        var d = ": "
        switch c.tipo {
        case .botao: d += tr("apertos \(c.apertos)", "presses \(c.apertos)")
        case .knob, .slider: d += c.maximo < 0 ? "-" : "\(c.minimo)–\(c.maximo), " + tr("saltos \(c.saltos), picos \(c.picos)", "jumps \(c.saltos), spikes \(c.picos)")
        case .jog: d += tr("toques \(c.apertos), piscadas \(c.duplos), por cima ►\(c.frente) ◄\(c.tras), lateral ►\(c.ladoF) ◄\(c.ladoT)", "touches \(c.apertos), flickers \(c.duplos), top ►\(c.frente) ◄\(c.tras), side ►\(c.ladoF) ◄\(c.ladoT)")
        case .giro: d += "►\(c.frente) ◄\(c.tras)"
        case .chave: d += tr("posições ", "positions ") + c.posicoes.sorted().joined(separator: ", ")
        }
        if c.fantasmas > 0 { d += tr(" | mãos fora: \(c.fantasmas) sinais", " | hands off: \(c.fantasmas) signals") + (c.fMax >= 0 ? " (\(c.fMin)–\(c.fMax) / 16383)" : "") }
        if !c.cruzados.isEmpty { d += tr(" | junto com: ", " | together with: ") + c.cruzados.keys.sorted().joined(separator: ", ") }
        return d
    }
    return s + "\n" + tr("MIDI não reconhecido", "Unknown MIDI") + ": \(naoMapeados.isEmpty ? tr("nenhum", "none") : naoMapeados.keys.sorted().joined(separator: ", "))\n"
}
