// Crypto compatibility check, compiled with Maalomati/Crypto.swift on the build machine.
import Foundation

func fail(_ message: String) -> Never { print("::error::Crypto check failed: \(message)"); exit(1) }

let args = CommandLine.arguments
guard args.count == 3, let data = FileManager.default.contents(atPath: args[1]),
      let vec = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { fail("no vectors") }

let settings = vec["settings"] as! String
guard let key = Crypto.keyFromSettings(vec["passphrase"] as! String, settingsJSON: settings) else { fail("key from passphrase") }
if key.map({ String(format: "%02x", $0) }).joined() != vec["key_hex"] as! String { fail("derived key differs") }
if Crypto.keyFromSettings("wrong", settingsJSON: settings) != nil { fail("wrong passphrase accepted") }

var written: [[String]] = []
for pair in vec["texts"] as! [[String]] {
    let plain = pair[0]
    guard let read = try? Crypto.decryptText(pair[1], key: key), read == plain else { fail("reading text \(plain.prefix(12))") }
    let mine = Crypto.encryptText(plain, key: key)
    guard (try? Crypto.decryptText(mine, key: key)) == plain else { fail("round trip \(plain.prefix(12))") }
    written.append([plain, mine])
}
let bytesPlain = Data(base64Encoded: vec["bytes_plain"] as! String)!
guard (try? Crypto.decryptBytes(Data(base64Encoded: vec["bytes_enc"] as! String)!, key: key)) == bytesPlain else { fail("reading bytes") }
var tampered = Data(base64Encoded: vec["bytes_enc"] as! String)!
tampered[20] ^= 1
if (try? Crypto.decryptBytes(tampered, key: key)) != nil { fail("changed value accepted") }
if !Crypto.verifyPassword(vec["password"] as! String, stored: vec["password_hash"] as! String) { fail("login password") }
if Crypto.verifyPassword("wrong", stored: vec["password_hash"] as! String) { fail("wrong login password accepted") }

let out: [String: Any] = [
    "texts": written,
    "bytes_enc": Crypto.encryptBytes(bytesPlain, key: key).base64EncodedString(),
    "password_hash": Crypto.hashPassword(vec["password"] as! String),
]
try JSONSerialization.data(withJSONObject: out).write(to: URL(fileURLWithPath: args[2]))
print("iPhone code reads everything Python wrote: OK")
