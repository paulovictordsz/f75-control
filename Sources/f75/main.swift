import Foundation
import F75Kit

let usage = """
uso: f75 <comando>
  status              mostra o estado do teclado
  backup <arquivo>    salva tudo (iluminação, teclas, cores, paletas) em JSON
  restore <arquivo>   restaura um backup salvo com 'backup'
  effect <n>          ativa um efeito de firmware (ex.: 1 fixo, 32 por tecla)
  brightness <0-9>    brilho do efeito atual
"""

func fail(_ msg: String) -> Never {
    FileHandle.standardError.write((msg + "\n").data(using: .utf8)!)
    exit(1)
}

let args = Array(CommandLine.arguments.dropFirst())
guard let cmd = args.first else { print(usage); exit(0) }

do {
    let dev = try KeyboardMonitor.openFirst()
    defer { dev.close() }
    switch cmd {
    case "status":
        let l = try dev.readLighting()
        let name = Effect.named(l.effect)?.name ?? "desconhecido"
        print("Efeito: \(l.effect) (\(name))")
        print("Brilho: \(l.brightness(of: l.effect))/9  Velocidade: \(l.speed(of: l.effect))/4  Cor: \(LightingBlock.colorNames[min(7, l.colorIndex(of: l.effect))])")
        print("Sistema: \(l.os.label)  Trava Win: \(l.winLock ? "sim" : "não")  Knob: \(l.knob.label)")
        print("Luz lateral: \(l.sideLight.label)  Repouso: \(l.sleepSeconds == 0 ? "nunca" : "\(l.sleepSeconds / 60) min")")
    case "backup":
        guard args.count == 2 else { fail(usage) }
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        try enc.encode(try dev.backup()).write(to: URL(fileURLWithPath: args[1]))
        print("Backup salvo em \(args[1])")
    case "restore":
        guard args.count == 2 else { fail(usage) }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let b = try dec.decode(F75Device.Backup.self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
        try dev.restore(b)
        print("Backup restaurado.")
    case "effect":
        guard args.count == 2, let n = Int(args[1]), Effect.named(n) != nil else { fail("efeito inválido") }
        var l = try dev.readLighting()
        l.effect = n
        try dev.writeLighting(l)
        print("Efeito \(n) ativado.")
    case "brightness":
        guard args.count == 2, let n = Int(args[1]), (0...9).contains(n) else { fail("brilho 0-9") }
        var l = try dev.readLighting()
        l.setBrightness(n, of: l.effect)
        try dev.writeLighting(l)
        print("Brilho \(n).")
    default:
        print(usage)
    }
} catch {
    fail(error.localizedDescription)
}
