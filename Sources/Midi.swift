// Conversa com a controladora: MIDI de entrada, luzes e tons de teste.
import CoreMIDI
import CoreAudio
import AVFoundation

/// Segundos do relógio do Mac; o filme de demonstração usa um relógio próprio.
var relogioFixo: Double?
func agora() -> Double { relogioFixo ?? Double(AudioConvertHostTimeToNanos(AudioGetCurrentHostTime())) / 1e9 }

final class Controladora {
    private(set) var conectada = false
    var aoReceber: ([([UInt8], Double)]) -> Void = { _ in }
    var aoMudarConexao: (Bool) -> Void = { _ in }
    private var cliente = MIDIClientRef(), entrada = MIDIPortRef(), saida = MIDIPortRef()
    private var fonte = MIDIEndpointRef(), destino = MIDIEndpointRef()
    private let fila = DispatchQueue(label: "luzes")

    func iniciar() {
        MIDIClientCreateWithBlock("flx4-check" as CFString, &cliente) { [weak self] p in
            if p.pointee.messageID == .msgSetupChanged { DispatchQueue.main.async { self?.procurar() } }
        }
        MIDIInputPortCreateWithBlock(cliente, "entrada" as CFString, &entrada) { [weak self] lista, _ in
            var ms: [([UInt8], Double)] = []
            for p in lista.unsafeSequence() {
                let ts = p.pointee.timeStamp
                let t = ts == 0 ? agora() : Double(AudioConvertHostTimeToNanos(ts)) / 1e9
                for m in Controladora.separar(Array(p.sequence())) { ms.append((m, t)) }
            }
            if !ms.isEmpty { DispatchQueue.main.async { self?.aoReceber(ms) } }
        }
        MIDIOutputPortCreate(cliente, "saida" as CFString, &saida)
        procurar()
    }

    private func procurar() {
        func achar(_ n: Int, _ f: (Int) -> MIDIEndpointRef) -> MIDIEndpointRef {
            (0..<n).map(f).first { o in
                var s: Unmanaged<CFString>?
                MIDIObjectGetStringProperty(o, kMIDIPropertyDisplayName, &s)
                return (s?.takeRetainedValue() as String? ?? "").contains("FLX4")
            } ?? 0
        }
        let f = achar(MIDIGetNumberOfSources(), MIDIGetSource)
        destino = achar(MIDIGetNumberOfDestinations(), MIDIGetDestination)
        if f != 0 && f != fonte { MIDIPortConnectSource(entrada, f, nil) }
        fonte = f
        if conectada != (f != 0) { conectada = f != 0; aoMudarConexao(conectada) }
    }

    /// Separa os bytes em mensagens, pulando sysex e mensagens de tempo real.
    static func separar(_ b: [UInt8]) -> [[UInt8]] {
        var r: [[UInt8]] = [], i = 0
        while i < b.count {
            let s = b[i]
            if s >= 0xF8 || s < 0x80 { i += 1; continue }
            if s == 0xF0 { while i < b.count && b[i] != 0xF7 { i += 1 }; i += 1; continue }
            let n = (s & 0xF0 == 0xC0 || s & 0xF0 == 0xD0) ? 2 : (s >= 0xF0 ? 1 : 3)
            if i + n <= b.count { r.append(Array(b[i..<i + n])) }
            i += n
        }
        return r
    }

    private func enviar(_ msgs: [[UInt8]]) {
        let d = destino, s = saida
        guard d != 0 else { return }
        fila.async {
            for m in msgs {
                var lista = MIDIPacketList()
                let p = MIDIPacketListInit(&lista)
                _ = MIDIPacketListAdd(&lista, MemoryLayout<MIDIPacketList>.size, p, 0, m.count, m)
                MIDISend(s, d, &lista)
                usleep(1500)
            }
        }
    }
    func luz(_ l: [(UInt8, UInt8)], _ acesa: Bool) { enviar(l.map { [$0.0, $0.1, acesa ? 0x7F : 0] }) }
    func medidores(_ acesos: Bool) { enviar([[0xB0, 0x02, acesos ? 0x7F : 0], [0xB1, 0x02, acesos ? 0x7F : 0]]) }
    func esperarLuzes() { fila.sync {} }
    func fingirConectada() { conectada = true }      // só para as fotos do autoteste
}

/// Toca um tom em uma saída só da placa: 0/1 = master esq./dir., 2/3 = fone esq./dir.
final class Som {
    private var motor: AVAudioEngine?
    var tocando: Bool { motor?.isRunning ?? false }

    private func placa() -> AudioDeviceID? {
        var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
        var tam: UInt32 = 0
        AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &tam)
        var ids = [AudioDeviceID](repeating: 0, count: Int(tam) / 4)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &tam, &ids)
        return ids.first {
            var n = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
            var s: Unmanaged<CFString>?; var t = UInt32(MemoryLayout<CFString?>.size)
            AudioObjectGetPropertyData($0, &n, 0, nil, &t, &s)
            return (s?.takeRetainedValue() as String? ?? "").contains("FLX4")
        }
    }

    /// Devolve nil se tocou, ou o motivo de não ter tocado.
    func tom(_ canal: Int, volume: Float = 0.12) -> String? {
        motor?.stop(); motor = nil
        guard var dev = placa() else { return tr("placa de som da FLX4 não encontrada", "FLX4 sound card not found") }
        let e = AVAudioEngine()
        guard let au = e.outputNode.audioUnit,
              AudioUnitSetProperty(au, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &dev, 4) == noErr
        else { return tr("não consegui usar a placa de som da FLX4", "could not use the FLX4 sound card") }
        let taxa = e.outputNode.outputFormat(forBus: 0).sampleRate
        let fmt = AVAudioFormat(standardFormatWithSampleRate: taxa > 0 ? taxa : 48000, channels: 1)!
        let total = fmt.sampleRate * 1.5
        var n = 0.0
        let fonte = AVAudioSourceNode(format: fmt) { _, _, q, lista in
            for b in UnsafeMutableAudioBufferListPointer(lista) {
                let p = b.mData!.assumingMemoryBound(to: Float.self)
                for i in 0..<Int(q) {
                    let j = n + Double(i), env = Float(max(0, min(1, min(j, total - j) / 1500)))
                    p[i] = Float(sin(2 * .pi * 440 * j / fmt.sampleRate)) * env * volume
                }
            }
            n += Double(q); return noErr
        }
        e.attach(fonte); e.connect(fonte, to: e.outputNode, format: fmt)
        e.outputNode.auAudioUnit.channelMap = (0..<4).map { NSNumber(value: $0 == canal ? 0 : -1) }
        do { try e.start() } catch { return error.localizedDescription }
        motor = e
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in if self?.motor === e { e.stop(); self?.motor = nil } }
        return nil
    }
}
