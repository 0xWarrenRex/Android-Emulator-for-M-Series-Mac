import Foundation
import CryptoKit
let root=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/OrbitPlayPublisher")
let file=root.appendingPathComponent("release.key")
try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
umask(0o077)
let key:Curve25519.Signing.PrivateKey
if FileManager.default.fileExists(atPath:file.path) {
    key=try .init(rawRepresentation:Data(contentsOf:file))
} else {
    key = .init()
    try key.rawRepresentation.write(to:file,options:.withoutOverwriting)
}
print(key.publicKey.rawRepresentation.base64EncodedString())
