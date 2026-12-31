import SwiftUI
import AppKit
import Combine

let installedBuild=Int(Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "0") ?? 0
let installedVersion=Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? ""
let updateKey=URL(fileURLWithPath:assets+"/release.pub")

final class Updater:ObservableObject {
    @Published var showing=false
    @Published var working=false
    @Published var message=""
    @Published var available:Release?
    @Published var staged:URL?
    @Published var dismissed=false
    var verifiedSource:SourceConfig?
    var directory:URL?
    var last=Date.distantPast
    var source:SourceConfig{Self.savedSource}
    static var savedSource:SourceConfig{
        let saved=config.string(forKey:"updateRepo") ?? SourceConfig.origin
        let prior=["0xWarrenRex/OrbitPlay","https://github.com/0xWarrenRex/OrbitPlay"]
        let official=prior.contains{saved==$0 || saved==$0+"/" || saved==$0+".git"}
        return SourceConfig(repo:official ? SourceConfig.origin:saved,
                     prefix:config.string(forKey:"updatePrefix") ?? "",
                     proxy:config.string(forKey:"updateProxy") ?? "",
                     direct:config.bool(forKey:"updateDirect"))
    }
    func schedule(){
        if !working && !showing && staged==nil && config.object(forKey:"updateAutomatic") as? Bool != false && Date().timeIntervalSince(last)>21600 {check()}
    }
    func discard(){
        if let folder=directory {try? FileManager.default.removeItem(at:folder)}
        directory=nil;staged=nil;available=nil;verifiedSource=nil;dismissed=false
    }
    func check(){
        guard !working else{return}
        let options=source
        discard();last=Date();working=true;message="正在检查发布清单…"
        DispatchQueue.global(qos:.utility).async{
            do {
                let release=try options.check(Release.publicKey(updateKey))
                DispatchQueue.main.async{
                    self.working=false
                    self.verifiedSource=options
                    if release.build>installedBuild && release.version.compare(installedVersion,options:.numeric) == .orderedDescending {
                        self.available=release
                        self.message="发现新版本 "+release.version
                    }else{self.message="已是最新版本 · 签名验证通过"}
                    config.set(Date(),forKey:"lastChecked")
                }
            }catch{DispatchQueue.main.async{self.working=false;self.message=error.localizedDescription}}
        }
    }
    func download(){
        guard let m=available,let options=verifiedSource,options==source,!working else{return}
        working=true;message="正在下载安装包并验证签名…"
        DispatchQueue.global(qos:.userInitiated).async{
            var cleanup:URL?
            do {
                let manager=FileManager.default
                let folder=try manager.url(for:.itemReplacementDirectory,in:.userDomainMask,appropriateFor:Bundle.main.bundleURL,create:true)
                cleanup=folder
                let zip=folder.appendingPathComponent("package.zip")
                try options.get("download/v"+m.version+"/OrbitPlay-arm64.zip",to:zip,small:false)
                let app=try m.verify(zip,folder:folder,pub:Release.publicKey(updateKey))
                try manager.removeItem(at:zip)
                DispatchQueue.main.async{
                    self.directory=folder;self.staged=app;self.working=false
                    self.message="更新已验证。请保存进度，关闭安卓后安装。"
                }
            }catch{
                if let path=cleanup {try? FileManager.default.removeItem(at:path)}
                DispatchQueue.main.async{self.working=false;self.message=error.localizedDescription}
            }
        }
    }
    func installNow(_ vm:Player){
        guard vm.canStart,!vm.busy,!working,let app=staged,available != nil else{return}
        let live=Bundle.main.bundleURL
        do{
            let helper=Process()
            helper.executableURL=URL(fileURLWithPath:"/bin/bash")
            helper.arguments=["-c",#"""
            for i in {1..200}; do
                if ! kill -0 "$1" 2>/dev/null; then
                    /usr/bin/open -n "$2" && exit 0
                    /usr/bin/open -n "$3"
                    exit 1
                fi
                sleep 0.1
            done
            """#,"restart",String(ProcessInfo.processInfo.processIdentifier),live.path,app.path]
            try external("/usr/bin/codesign",["--verify","--deep","--strict",app.path])
            try swapApps(live,app)
            do {try helper.run()}catch{try swapApps(live,app);throw error}
            directory=nil;staged=nil;showing=false
            NSApplication.shared.terminate(nil)
        }catch{message=error.localizedDescription}
    }
}
struct UpdatePanel:View {
    @ObservedObject var updater:Updater
    @ObservedObject var vm:Player
    @AppStorage("updateAutomatic") var automatic=true
    @State var repo=""
    @State var prefix=""
    @State var proxy=""
    @State var direct=false
    @State var android=""
    @State var warning=""
    @State var confirming=false
    func trimmed(_ s:String)->String{s.trimmingCharacters(in:.whitespacesAndNewlines)}
    func save()->Bool{
        let values=SourceConfig(repo:trimmed(repo),prefix:trimmed(prefix),proxy:trimmed(proxy),direct:direct)
        do {
            _=try values.base()
            if !trimmed(android).isEmpty {_=try secureURL(trimmed(android),proxy:true,httpOnly:true)}
        }catch{warning=error.localizedDescription;return false}
        if updater.source != values {
            updater.discard();updater.message="更新源已更改，请重新检查";updater.last = .distantPast
        }
        config.set(values.repo,forKey:"updateRepo")
        config.set(values.prefix,forKey:"updatePrefix")
        config.set(values.proxy,forKey:"updateProxy")
        config.set(values.direct,forKey:"updateDirect")
        config.set(trimmed(android),forKey:"androidHTTPProxy")
        warning=""
        return true
    }
    var body:some View {
        VStack(alignment:.leading,spacing:15){
            HStack{
                Text("更新与代理").font(.title2.bold())
                Spacer()
                Text("安卓模拟器 for M系列 Mac  "+installedVersion).foregroundStyle(mint)
            }
            Toggle("启动时和每 6 小时检查一次新版本",isOn:$automatic)
            Divider()
            Grid(alignment:.leading,horizontalSpacing:16,verticalSpacing:12){
                GridRow{Text("GitHub 仓库");TextField("用户名/仓库名",text:$repo)}
                GridRow{Text("加速前缀");TextField("可选，例如 https://mirror.example/",text:$prefix)}
                GridRow{Text("更新代理");TextField("http://127.0.0.1:7890 或 socks5h://127.0.0.1:1080",text:$proxy).disabled(direct)}
                GridRow{Text("");Toggle("强制直连，不使用网络代理",isOn:$direct)}
                GridRow{Text("安卓代理");TextField("可选，http://主机:端口，重启安卓生效",text:$android)}
            }.textFieldStyle(.roundedBorder).disabled(updater.working)
            Text("软件更新和扩容下载共用更新代理，留空跟随系统或环境变量。加速前缀仅用于 GitHub。安卓代理单独生效，仅支持 HTTP。请勿输入密码或令牌。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Divider()
            HStack{
                if updater.working{ProgressView().controlSize(.small)}
                Text(warning.isEmpty ? (updater.message.isEmpty ? "可检查更新以测试当前线路":updater.message):warning)
                    .foregroundStyle(warning.isEmpty ? mint:.orange).lineLimit(3)
            }
            if let info=updater.available {
                ScrollView{Text(info.notes).frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled)}.frame(height:80)
            }
            HStack{
                Button("恢复默认"){repo=SourceConfig.origin;prefix="";proxy="";direct=false;android=""}
                Button("保存并检查"){if save(){updater.check()}}
                Spacer()
                if updater.staged != nil {
                    if vm.canStart {
                        Button("安装并重启"){if save() && updater.staged != nil {confirming=true}}
                    }else{Button("关闭安卓"){confirming=true}.disabled(!vm.ready || vm.busy)}
                }else if updater.available != nil {
                    Button("下载更新"){if save(){updater.download()}}.buttonStyle(.borderedProminent)
                }
                Button("完成"){if save(){updater.showing=false}}.keyboardShortcut(.defaultAction)
            }.disabled(updater.working)
        }.padding(24).frame(width:570).preferredColorScheme(.dark)
        .onAppear{let s=updater.source;repo=s.repo;prefix=s.prefix;proxy=s.proxy;direct=s.direct;android=config.string(forKey:"androidHTTPProxy") ?? ""}
        .alert(vm.canStart ? "安装已验证的更新并重新打开应用？":"关闭安卓？请先保存进度。",isPresented:$confirming){
            Button("取消",role:.cancel){}
            Button("继续"){if vm.canStart {updater.installNow(vm)}else if vm.ready && !vm.busy {vm.shutdown()}}
        }
    }
}
