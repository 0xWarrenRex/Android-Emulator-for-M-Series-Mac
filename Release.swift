import Foundation
import CryptoKit
import CFNetwork

struct UpdateError: LocalizedError {
    let errorDescription:String?
    init(_ message:String){errorDescription=message}
}
func external(_ tool:String,_ args:[String])throws {
    let p=Process()
    p.executableURL=URL(fileURLWithPath:tool)
    p.arguments=args
    p.standardOutput=FileHandle.nullDevice
    p.standardError=FileHandle.nullDevice
    try p.run()
    p.waitUntilExit()
    guard p.terminationStatus==0 else{
        if tool=="/usr/bin/curl" {
            let reasons:[Int32:String]=[5:"无法解析代理地址",6:"域名解析失败",7:"无法建立连接",22:"仓库或发布附件不可用",28:"连接超时",35:"TLS 连接失败",60:"证书验证失败",63:"文件过大"]
            throw UpdateError((reasons[p.terminationStatus] ?? "下载失败")+"（curl \(p.terminationStatus)）")
        }
        throw UpdateError("更新包处理失败，请检查签名、磁盘空间和写入权限")
    }
}
func secureURL(_ text:String,proxy:Bool=false,httpOnly:Bool=false)throws->String {
    let allowed=proxy ? (httpOnly ? ["http"]:["http","https","socks5","socks5h"]):["https"]
    guard let c=URLComponents(string:text),let scheme=c.scheme,allowed.contains(scheme),
          c.host?.isEmpty==false,c.user==nil,c.password==nil,c.query==nil,c.fragment==nil,
          c.url != nil,!text.contains("\\"),!text.contains(" "),
          (1...65535).contains(c.port ?? 443) else{throw UpdateError("地址无效，请填写完整地址，不含账号、密码或查询参数")}
    if proxy {
        guard c.port != nil,c.path=="" || c.path=="/" else{throw UpdateError("代理需要主机和端口，例如 http://127.0.0.1:7890")}
    }
    return text
}
struct SourceConfig:Equatable {
    static let origin="0xWarrenRex/Android-Emulator-for-M-Series-Mac"
    var repo=origin
    var prefix=""
    var proxy=""
    var direct=false
    func base()throws->String {
        var name=repo
        if name.hasPrefix("https://github.com/"){name=String(name.dropFirst(19))}
        if name.hasSuffix("/"){name.removeLast()}
        if name.hasSuffix(".git"){name.removeLast(4)}
        guard name.range(of:"^[A-Za-z0-9-]+/[A-Za-z0-9_.-]+$",options:.regularExpression) != nil,
              ![".",".."].contains(String(name.split(separator:"/").last ?? "")) else{throw UpdateError("请填写 GitHub 用户名/仓库名或仓库链接")}
        var head=prefix
        if !head.isEmpty {
            _=try secureURL(head)
            if !head.hasSuffix("/"){head+="/"}
        }
        if !proxy.isEmpty && !direct {_=try secureURL(proxy,proxy:true)}
        return head+"https://github.com/"+name+"/releases/"
    }
    func proxyArguments()throws->[String]{
        var args=[String]()
        if direct {args+=["--noproxy","*"]}
        else if !proxy.isEmpty {
            _=try secureURL(proxy,proxy:true)
            args+=["--noproxy","","--proxy",proxy]
        }
        else if let dict=CFNetworkCopySystemProxySettings()?.takeRetainedValue() as? [String:Any] {
            for (kind,scheme) in [("HTTPS","http"),("SOCKS","socks5h"),("HTTP","http")] {
                if dict[kind+"Enable"] as? Int==1,let host=dict[kind+"Proxy"] as? String,let port=dict[kind+"Port"] as? Int {
                    args+=["--proxy","\(scheme)://\(host):\(port)"];break
                }
            }
        }
        return args
    }
    func get(_ path:String,to url:URL,small:Bool)throws{
        let endpoint=try base()+path
        var args=["-q","-fsSL","--globoff","--proto","=https","--proto-redir","=https","--max-redirs","6","--connect-timeout","10","--max-time",small ? "25":"240","--max-filesize",small ? "65536":"268435456","--output",url.path]
        args+=try proxyArguments()
        try external("/usr/bin/curl",args+[endpoint])
    }
    func check(_ pub:Data)throws->Release {
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer{try? FileManager.default.removeItem(at:file)}
        try get("latest/download/orbit.json",to:file,small:true)
        return try Release.parse(Data(contentsOf:file),pub)
    }
}
struct Release:Codable {
    let version:String
    let build:Int
    let sha256:String
    let notes:String
    var signature:Data
    var payload:Data {Data("OrbitPlay-macOS-arm64-v1\n\(version)\n\(build)\n\(sha256)\n\(notes)".utf8)}
    static func hash(_ url:URL)throws->String{
        SHA256.hash(data:try Data(contentsOf:url,options:.mappedIfSafe)).map{String(format:"%02x",$0)}.joined()
    }
    static func publicKey(_ url:URL)throws->Data{
        guard let bytes=Data(base64Encoded:try String(contentsOf:url,encoding:.utf8).trimmingCharacters(in:.whitespacesAndNewlines)) else{throw UpdateError("发布公钥不可用")}
        return bytes
    }
    static func parse(_ data:Data,_ pub:Data)throws->Release{
        guard data.count<=65536,let m=try? JSONDecoder().decode(Self.self,from:data),
              m.version.range(of:"^[0-9]+[.][0-9]+[.][0-9]+$",options:.regularExpression) != nil,
              m.build>0,m.sha256.count==64,
              try Curve25519.Signing.PublicKey(rawRepresentation:pub).isValidSignature(m.signature,for:m.payload)
        else{throw UpdateError("清单格式或发布签名无效，已拒绝更新")}
        return m
    }
    func verify(_ zip:URL,folder:URL,pub:Data)throws->URL {
        guard try Self.hash(zip)==sha256 else{throw UpdateError("安装包校验失败，已取消更新")}
        try external("/usr/bin/ditto",["-x","-k",zip.path,folder.path])
        let app=folder.appendingPathComponent("Orbit Play.app")
        try external("/usr/bin/codesign",["--verify","--deep","--strict",app.path])
        guard let bundle=Bundle(url:app),bundle.bundleIdentifier=="local.orbit.play15",
              bundle.object(forInfoDictionaryKey:"CFBundleVersion") as? String==String(build),
              bundle.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String==version,
              try Self.publicKey(app.appendingPathComponent("Contents/Resources/release.pub"))==pub
        else{throw UpdateError("安装包标识、版本或公钥不匹配")}
        return app
    }
}

func swapApps(_ a:URL,_ b:URL)throws{
    guard renamex_np(a.path,b.path,UInt32(RENAME_SWAP))==0 else{
        throw UpdateError("无法替换应用。请从当前用户的应用程序目录启动后再试。")
    }
}
