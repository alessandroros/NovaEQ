import Foundation
import NovaCore

// Usage:
//   novaeq-cli status                         state and settings read from the base
//   novaeq-cli dump                           raw bytes of the read responses
//   novaeq-cli eq 0 0 2 0 0 0 0 0 0 0 [--save]
//   novaeq-cli set <cmd hex> <value>          e.g. set 39 2  (medium sidetone), saves to flash
//   novaeq-cli listen [seconds]               print every report the base sends (default 30 s)

let args = Array(CommandLine.arguments.dropFirst())
guard let command = args.first else {
    print("usage: novaeq-cli status | dump | listen [seconds] | eq <10 dB values> [--save] | set <cmd hex> <value> [--nosave] | raw <hex bytes…>")
    exit(2)
}

let dev = NovaDevice()
var settings = NovaSettings()
var pending: Set<UInt8> = [0x20, 0x80, 0xB0]

dev.onReport = { r in
    guard r.count > 2 else { return }
    if command != "listen", r[0] != 0x06 { return }
    if command == "listen" {
        print(String(format: "%02X %02X:", r[0], r[1]), r.prefix(12).dropFirst(2).map { String(format: "%02X", $0) }.joined(separator: " "))
        return
    }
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
    case "listen":
        print("listening… (Ctrl-C to stop)")
    case "status", "dump":
        dev.requestAllSettings()
    case "eq":
        let values = args.dropFirst().filter { $0 != "--save" }.compactMap(Double.init)
        guard values.count == NovaDevice.bandCount else { print("10 values are required"); exit(2) }
        let ok = dev.setEqualizer(values, persist: args.contains("--save"))
        print(ok ? "EQ applied: \(values)" : "send failed")
        exit(ok ? 0 : 1)
    case "set":
        guard args.count >= 3, let c = UInt8(args[1], radix: 16), let cmd = NovaDevice.Command(rawValue: c),
              let v = UInt8(args[2]) else { print("usage: set <cmd hex> <value> [--nosave]"); exit(2) }
        let ok = dev.set(cmd, v, persist: !args.contains("--nosave"))
        print(ok ? "ok: \(cmd) = \(v)" : "send failed")
        exit(ok ? 0 : 1)
    case "raw":
        // experiments: sends `06 <bytes…>` as is, never saves to flash
        let bytes = args.dropFirst().compactMap { UInt8($0, radix: 16) }
        guard !bytes.isEmpty, bytes.count == args.count - 1 else { print("usage: raw <hex bytes…>"); exit(2) }
        let ok = dev.sendRaw(bytes)
        print(ok ? "sent: 06 " + bytes.map { String(format: "%02X", $0) }.joined(separator: " ") : "send failed")
        exit(ok ? 0 : 1)
    default:
        print("unknown command"); exit(2)
    }
}

dev.start()
let timeout = command == "listen" ? (args.count > 1 ? Double(args[1]) ?? 30 : 30) : 3
DispatchQueue.main.asyncAfter(deadline: .now() + timeout) {
    if command == "listen" { exit(0) }
    print(dev.isConnected ? "timed out waiting for a response" : "base station not found")
    exit(1)
}
RunLoop.main.run()
