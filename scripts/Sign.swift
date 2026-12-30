import Foundation
import CryptoKit
@main struct Sign {
    static func main()throws{
        let root=URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
        let pub=try Release.publicKey(root.appendingPathComponent("release.pub"))
        let keyURL=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/OrbitPlayPublisher/release.key")
        let key=try Curve25519.Signing.PrivateKey(rawRepresentation:Data(contentsOf:keyURL))
        guard key.publicKey.rawRepresentation==pub else{throw UpdateError("发布私钥不匹配")}
        let values=try String(contentsOfFile:"VERSION",encoding:.utf8).split(separator:"\n")
        let zip=root.appendingPathComponent("dist/OrbitPlay-arm64.zip")
        var m=Release(version:String(values[0]),build:Int(values[1])!,sha256:try Release.hash(zip),notes:try String(contentsOfFile:"RELEASE.md",encoding:.utf8),signature:Data())
        m.signature=try key.signature(for:m.payload)
        let encoder=JSONEncoder()
        encoder.outputFormatting=[.prettyPrinted,.sortedKeys,.withoutEscapingSlashes]
        let data=try encoder.encode(m)
        let verified=try Release.parse(data,pub)
        let tmp=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer{try? FileManager.default.removeItem(at:tmp)}
        _=try verified.verify(zip,folder:tmp,pub:pub)
        try data.write(to:root.appendingPathComponent("dist/orbit.json"),options:.atomic)
        print("Verified",verified.version,verified.sha256)
    }
}
