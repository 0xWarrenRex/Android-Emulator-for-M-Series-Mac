import Foundation
@main struct Verify {
    static func main()throws{
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        defer{try? FileManager.default.removeItem(at:dir)}
        var source=SourceConfig()
        let pub=try Release.publicKey(URL(fileURLWithPath:"release.pub"))
        var m:Release
        let zip:URL
        if CommandLine.arguments.contains("--remote") {
            if let proxy=ProcessInfo.processInfo.environment["ORBIT_TEST_PROXY"] {source.proxy=proxy}
            m=try source.check(pub)
            zip=dir.appendingPathComponent("download.zip")
            try source.get("download/v"+m.version+"/OrbitPlay-arm64.zip",to:zip,small:false)
        }else{
            m=try Release.parse(Data(contentsOf:URL(fileURLWithPath:"dist/orbit.json")),pub)
            zip=URL(fileURLWithPath:"dist/OrbitPlay-arm64.zip")
        }
        let app=try m.verify(zip,folder:dir,pub:pub)
        let current=dir.appendingPathComponent("installed.app")
        try FileManager.default.createDirectory(at:current,withIntermediateDirectories:false)
        try swapApps(current,app)
        try external("/usr/bin/codesign",["--verify","--deep","--strict",current.path])
        try swapApps(current,app)
        var changed=m
        changed.signature[0] ^= 1
        precondition((try? Release.parse(JSONEncoder().encode(changed),pub))==nil)
        let bad=dir.appendingPathComponent("invalid.zip")
        try Data("broken".utf8).write(to:bad)
        precondition((try? m.verify(bad,folder:dir,pub:pub))==nil)
        source.prefix="http://example.com/"
        precondition((try? source.base())==nil)
        source.prefix="https://mirror.example"
        source.repo="https://github.com/"+SourceConfig.origin
        let actual=try source.base()
        precondition(actual=="https://mirror.example/https://github.com/"+SourceConfig.origin+"/releases/")
        source.proxy="socks5h://localhost:1080"
        _=try source.base()
        source.proxy="http://example.com:99999"
        precondition((try? source.base())==nil)
        print("Verified",m.version,m.build,m.sha256)
    }
}
