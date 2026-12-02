import Foundation
import NovaCore

// Uso:
//   novaeq-cli status                         stato e impostazioni lette dalla base
//   novaeq-cli dump                           byte grezzi delle risposte di lettura
//   novaeq-cli eq 0 0 2 0 0 0 0 0 0 0 [--save]
//   novaeq-cli set <cmd hex> <valore>         es. set 39 2  (sidetone medio), salva in flash

let args = Array(CommandLine.arguments.dropFirst())
guard let command = args.first else {
    print("uso: novaeq-cli status | dump | eq <10 valori dB> [--save] | set <cmd hex> <valore>")
    exit(2)
}

let dev = NovaDevice()
var settings = NovaSettings()
var pending: Set<UInt8> = [0x20, 0x80, 0xB0]

dev.onReport = { r in
    guard r.count > 2, r[0] == 0x06 else { return }
    if command == "dump" {
        print(String(format: "%02X:", r[1]), r.prefix(32).map { String(format: "%02X", $0) }.joined(separator: " "))
    } else {
        settings.apply(report: r)
    }
    pending.remove(r[1])
    if pending.isEmpty {
        if command == "status" { print(settings.description) }
        exit(0)
    }
}

dev.onConnectionChange = { connected in
    guard connected else { return }
    switch command {
    case "status", "dump":
        dev.requestAllSettings()
    case "eq":
        let values = args.dropFirst().filter { $0 != "--save" }.compactMap(Double.init)
        guard values.count == NovaDevice.bandCount else { print("servono 10 valori"); exit(2) }
        let ok = dev.setEqualizer(values, persist: args.contains("--save"))
        print(ok ? "EQ applicato: \(values)" : "invio fallito")
        exit(ok ? 0 : 1)
    case "set":
        guard args.count >= 3, let c = UInt8(args[1], radix: 16), let cmd = NovaDevice.Command(rawValue: c),
              let v = UInt8(args[2]) else { print("uso: set <cmd hex> <valore> [--nosave]"); exit(2) }
        let ok = dev.set(cmd, v, persist: !args.contains("--nosave"))
        print(ok ? "ok: \(cmd) = \(v)" : "invio fallito")
        exit(ok ? 0 : 1)
    default:
        print("comando sconosciuto"); exit(2)
    }
}

dev.start()
DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
    print(dev.isConnected ? "timeout in attesa di risposta" : "base station non trovata")
    exit(1)
}
RunLoop.main.run()
