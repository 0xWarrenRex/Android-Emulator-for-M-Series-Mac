import SwiftUI
import AppKit
import Combine
import UniformTypeIdentifiers

struct Game:Identifiable,Codable {
    let id:String,name:String,icon:String
    var package:String {String(id.split(separator:"/").first ?? "")}
    var title:String { ["com.android.vending":"Play 商店","com.android.settings":"设置","com.google.android.deskclock":"时钟","com.google.android.documentsui":"文件","com.google.android.calendar":"日历","com.google.android.contacts":"联系人","com.google.android.apps.photos":"相册"][package] ?? name }
    var picture:NSImage? { Data(base64Encoded:icon).flatMap{NSImage(data:$0)} }
}
struct Layout:Codable {
    var points:[String:CGPoint]=[:]
    var radius:Double=0.115
    var enabled=true
}
let stick="WASD"
let buttonNames=["J","K","L","空格","Q","E","R","F","1","2","3","4","A","D","W","S"]
let directions:Set<String>=["W","A","S","D"]
let config=UserDefaults.standard
final class Player:ObservableObject {
    let stream=Stream()
    let bio=BioGuard()
    private var change:AnyCancellable?
    init(){change=bio.objectWillChange.sink{[weak self] _ in self?.objectWillChange.send()}}
    @Published var games=[Game]()
    @Published var state="检测中"
    @Published var notice=""
    @Published var rotation=0
    @Published var package=""
    @Published var library=true {didSet{releaseAll();editing=false;if library {stream.disconnect()}else if ready && !bio.locked {stream.connect()}}}
    @Published var editing=false {didSet{releaseAll()}}
    @Published var settings=false {didSet{releaseAll()}}
    @Published var showKeys=true
    @Published var selection=stick
    @Published var layout=Layout()
    @Published var fps=0
    @Published var busy=false
    @Published var pasting=false
    @Published var immersive=false
    var ready:Bool {state=="运行中"}
    var running=false
    var polling=false
    var boot:Process?
    var monitor:Any?
    var observer:Any?
    var lastCount=0
    var lastTime=Date()
    var held=[String:Int]()
    var keys=Set<String>()
    var hardware=Set<UInt16>()
    var fingers=[Int:CGPoint]()
    var profile:String {(floating ? "window.":"")+"pad.\(package).\(rotation%2)"}
    var title:String {games.first{$0.package==package}?.title ?? "Android 15"}
    var autoLaunch:String?
    var checkingLibrary=false
    var initial=true
    var updating=false
    var runtimeOK:Bool {FileManager.default.isExecutableFile(atPath:home+"/sdk/platform-tools/adb") && FileManager.default.isExecutableFile(atPath:home+"/sdk/emulator/emulator") && FileManager.default.fileExists(atPath:home+"/sdk/system-images/android-35/google_apis_playstore/arm64-v8a/system.img")}
    var autoStart=true
    @Published var choosing=false {didSet{releaseAll()}}
    @Published var floating=false
    @Published var pending=[URL]()
    @Published var dropActive=false
    var canStart:Bool {state=="已关机" || state=="启动失败"}
    var pointerDown=false
    var path:URL { URL(fileURLWithPath:home+"/apps.json") }
    func alert(_ value:String) {
        notice=value
        DispatchQueue.main.asyncAfter(deadline:.now()+5){if self.notice==value{self.notice=""}}
    }
    func setup(){
        guard monitor==nil else{return}
        bio.configure(self)
        if let data=try? Data(contentsOf:path),let list=try? JSONDecoder().decode([Game].self,from:data){games=list}
        monitor=NSEvent.addLocalMonitorForEvents(matching:[.keyDown,.keyUp]){ [weak self] e in
            guard let p=self,!p.bio.locked,!p.bio.panel,!p.bio.busy,!p.updating,!p.library,!p.settings,!p.choosing,!p.editing,p.ready,
                  NSApp.keyWindow?.sheetParent==nil,NSApp.keyWindow?.attachedSheet==nil else{return e}
            let mods=e.modifierFlags.intersection([.command,.control,.option,.shift])
            if e.keyCode==9 && (mods == .command || mods == [.command,.shift] || mods == .control) {
                if e.type == .keyDown && !e.isARepeat {p.pasteFromMac(clipboardOnly:mods.contains(.shift))}
                return nil
            }
            if mods.contains(.command){return e}
            if e.keyCode==53 {if e.type == .keyDown {if p.immersive {p.immersive=false}else{p.android(4)}};return nil}
            let name=e.keyCode==49 ? "空格" : (e.charactersIgnoringModifiers?.uppercased() ?? "")
            p.handle(e.keyCode,name,e.type == .keyDown,e.isARepeat)
            return nil
        }
        observer=NotificationCenter.default.addObserver(forName:NSWindow.didResignKeyNotification,object:nil,queue:.main){[weak self] _ in self?.releaseAll()}
        poll()
    }
    func poll(){
        bio.tick()
        if bio.locked{return}
        let elapsed=Date().timeIntervalSince(lastTime)
        if elapsed>=0.9 {
            fps=Int((Double(stream.count-lastCount)/elapsed).rounded());lastCount=stream.count;lastTime=Date()
        }
        if polling || (!running && !initial && canStart && boot?.isRunning != true){return}
        polling=true
        let checkFinger=bio.bridge
        initial=false
        DispatchQueue.global(qos:.utility).async {
            let live=owned()
            let booted=live && device("shell","getprop","sys.boot_completed")=="1"
            let status=booted ? device("shell","dumpsys window displays | grep -E 'mCurrentFocus=|^    mRotation=|Task.*visible=true'"+(checkFinger ? "; dumpsys fingerprint | grep 'Current operation:'":"")):""
            let lines=status.split(separator:"\n")
            let focus=lines.first{$0.contains("mCurrentFocus=")}?.split(separator:" ").first{$0.contains("/")}?.split(separator:"/").first.map(String.init)
            let angle=lines.first{$0.contains("mRotation=")}?.split(separator:"=").dropFirst().first?.prefix(1)
            let r=Int(String(angle ?? "")) ?? 0
            let conflict = !live && device("get-state")=="device"
            DispatchQueue.main.async { [self] in
                polling=false
                if bio.locked {return}
                if live {running=true}
                if state=="关机中" && (live || boot?.isRunning==true) {return}
                if booted {
                    let fresh = !ready
                    state="运行中"
                    bio.inspect(status,focus:focus ?? "")
                    if !stream.started && !library && !bio.locked {releaseAll();stream.connect()}
                    let pkg=focus ?? package
                    let isWindow=status.contains("mode=freeform")
                    if pkg != package || r != rotation || isWindow != floating {
                        floating=isWindow
                        releaseAll();rotation=r;package=pkg
                        layout=config.data(forKey:profile).flatMap{try? JSONDecoder().decode(Layout.self,from:$0)} ?? Layout()
                        if !floating && config.data(forKey:profile)==nil && pkg=="local.orbit.pulse" {
                            layout.points=[stick:CGPoint(x:0.17,y:0.73),"J":CGPoint(x:0.84,y:0.73)]
                        }
                    }
                    if fresh {autoStart=false;library=false;refresh(prepare:boot != nil)}
                }else if live || boot?.isRunning==true {
                    if state != "关机中" {state="启动中"}
                }else{
                    running=false
                    if stream.started {stream.disconnect()}
                    if !library {library=true}
                    if state != "启动失败" {state=conflict ? "端口占用":"已关机"}
                    if !bio.locked && autoStart && runtimeOK && canStart {autoStart=false;start()}
                }
            }
        }
    }
    func start(){
        guard !bio.locked,canStart else{return}
        guard runtimeOK else{alert("请先安装 Android SDK 运行环境");return}
        let p=Process()
        p.executableURL=URL(fileURLWithPath:"/bin/bash")
        let q=config.string(forKey:"quality") ?? "720",gpu=config.string(forKey:"renderer") ?? "host"
        let ram=config.string(forKey:"memory") ?? "4096",cores=config.string(forKey:"cores") ?? "4"
        let proxy=config.string(forKey:"androidHTTPProxy") ?? ""
        if !proxy.isEmpty && (try? secureURL(proxy,proxy:true,httpOnly:true))==nil {alert("安卓代理地址无效");return}
        p.arguments=[assets+"/launch.sh",q,gpu,ram,cores,proxy,bio.camera]
        do {
            try Data().write(to:logURL)
            let h=try FileHandle(forWritingTo:logURL)
            p.standardOutput=h;p.standardError=h
            p.terminationHandler={t in DispatchQueue.main.async{
                if t.terminationStatus != 0 && self.state != "关机中" {
                    self.state="启动失败";self.alert("请检查启动日志或选择兼容渲染")
                }
                self.boot=nil;self.running=false;self.initial=true;self.poll()
            }}
            try p.run();boot=p;state="启动中";running=true
        } catch {alert(error.localizedDescription)}
    }
    func shutdown(){
        releaseAll();stream.disconnect();library=true;state="关机中";autoLaunch=nil
        tasks.async {if owned(){_=device("emu","kill")}}
    }
    func refresh(prepare:Bool=false){
        guard ready,!checkingLibrary else{return}
        checkingLibrary=true
        tasks.async {
            if prepare {
                let version=device("shell","dumpsys package local.orbit.catalog | grep versionCode")
                if !version.contains("versionCode=3 ") {
                    let result=install([assets+"/Scan.apk"])
                    if !result.contains("Success"){DispatchQueue.main.async{self.alert("桌面组件更新失败 "+result)}}
                }
                configureDisplay(config.string(forKey:"form") ?? "tablet")
                _=device("shell","cmd package set-home-activity local.orbit.catalog/.Desk; input keyevent 3")
                _=device("shell","cmd overlay disable --user 0 com.android.internal.emulation.pixel_6; cmd overlay disable --user 0 com.android.systemui.emulation.pixel_6")
                for (pkg,file) in [("local.orbit.catalog","Scan"),("local.orbit.dash","Dash"),("local.orbit.pulse","Pulse")] {
                    if !device("shell","pm","path",pkg).contains("package:") { _=install([assets+"/"+file+".apk"]) }
                }
            }
            _=device("shell","am","broadcast","--include-stopped-packages","-n","local.orbit.catalog/.Scan")
            let data=Data(device("exec-out","run-as","local.orbit.catalog","cat","files/apps").utf8)
            let list=try? JSONDecoder().decode([Game].self,from:data)
            DispatchQueue.main.async { [self] in
                checkingLibrary=false
                if let list=list,!list.isEmpty {
                    games=list.sorted{a,b in
                        func rank(_ p:String)->Int {p=="local.orbit.pulse" ? 0 : p=="local.orbit.dash" ? 1 : p.hasPrefix("com.android.") ? 3 : 2}
                        return (rank(a.package),a.title)<(rank(b.package),b.title)
                    }
                    try? JSONEncoder().encode(games).write(to:path,options:.atomic)
                }else {alert("游戏库读取失败，请用安卓桌面打开游戏")}
                if !pending.isEmpty {let queued=pending;pending=[];add(queued)}
                else if let id=autoLaunch {autoLaunch=nil;launch(id)}
            }
        }
    }
    func launch(_ id:String){
        guard !bio.locked else{return}
        if !ready {autoLaunch=id;if canStart{start()};return}
        guard let safe=component(id) else{return}
        library=false
        tasks.async {
            let msg=device("shell","am","start","--windowingMode","1","-f","0x10200000","-a","android.intent.action.MAIN","-c","android.intent.category.LAUNCHER","-n",safe)
            DispatchQueue.main.async {if msg.contains("Error"){self.alert(msg)};self.poll()}
        }
    }
    func loadApk(){
        let panel=NSOpenPanel()
        panel.allowedContentTypes=[UTType(filenameExtension:"apk")!];panel.allowsMultipleSelection=true
        panel.message="选择一个或多个 APK，同一应用的拆分包请一起选择"
        if panel.runModal() == .OK {add(panel.urls)}
    }
    func add(_ urls:[URL]){
        guard !bio.locked else{return}
        guard !urls.isEmpty,urls.allSatisfy({$0.isFileURL && $0.pathExtension.lowercased()=="apk"}) else{alert("请选择 APK 文件");return}
        guard !busy,pending.isEmpty else{alert("请等待当前安装完成");return}
        if !ready {
            if canStart || state=="启动中" || state=="检测中" {
                pending=urls;alert("已加入安装队列，安卓就绪后将自动安装")
                if canStart {start()}
            }else{alert("安卓暂不可用")}
            return
        }
        busy=true
        tasks.async {
            let result=install(urls.map{$0.path})
            var failures=[String]()
            var count=urls.count
            if !result.contains("Success") {
                if urls.count>1 && (result.contains("inconsistent") || result.contains("multiple base") || result.contains("defined multiple times") || result.contains("Multiple base") || result.contains("different package")) {
                    for u in urls {
                        let msg=install([u.path])
                        if !msg.contains("Success"){failures.append(u.lastPathComponent+" "+String(msg.suffix(130)));count-=1}
                    }
                }else {count=0;failures.append(String(result.suffix(200)))}
            }
            if count>0 {_=device("shell","input keyevent 3")}
            let message=failures.isEmpty ? "安装完成，已更新桌面图标":failures.joined(separator:"  ")
            let success=count>0
            DispatchQueue.main.async {
                self.busy=false
                if success {self.library=false;self.refresh()}
                self.alert(message)
            }
        }
    }
    func android(_ code:Int){
        if ready && !bio.locked {tasks.async{_=device("shell","input","keyevent",String(code))}}
    }
    func rotate(){
        let r=rotation%2==0 ? "1":"0"
        tasks.async{_=device("shell","wm","user-rotation","lock",r)}
    }
    func capture(){
        let url=URL(fileURLWithPath:home+"/Play-\(Int(Date().timeIntervalSince1970)).png")
        tasks.async {
            let p=Process()
            p.executableURL=URL(fileURLWithPath:home+"/sdk/platform-tools/adb")
            p.arguments=["-s","emulator-5582","exec-out","screencap","-p"]
            do {
                try Data().write(to:url);let out=try FileHandle(forWritingTo:url)
                p.standardOutput=out;try p.run();p.waitUntilExit();try out.close()
                DispatchQueue.main.async {NSWorkspace.shared.activateFileViewerSelecting([url])}
            } catch {DispatchQueue.main.async{self.alert(error.localizedDescription)}}
        }
    }
}
