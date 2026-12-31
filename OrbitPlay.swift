import SwiftUI
import Combine
import AppKit
let mint=Color(red:0.37,green:0.94,blue:0.81)
let ink=Color(red:0.048,green:0.064,blue:0.105)
let rail=Color(red:0.077,green:0.097,blue:0.15)
let violet=Color(red:0.57,green:0.53,blue:1)
struct Tool:View {
    var symbol:String,label:String,on:Bool,action:()->Void
    @State var hover=false
    init(_ symbol:String,_ label:String,_ on:Bool=false,action:@escaping ()->Void){
        self.symbol=symbol;self.label=label;self.on=on;self.action=action
    }
    var body:some View {
        Button(action:action){
            Image(systemName:symbol).font(.system(size:16,weight:.medium))
                .frame(width:34,height:34).contentShape(Rectangle())
                .foregroundStyle(on ? mint:.white.opacity(hover ? 1:0.72))
                .background(on ? mint.opacity(0.13):.white.opacity(hover ? 0.09:0),in:RoundedRectangle(cornerRadius:9))
        }.buttonStyle(.plain).help(label).accessibilityLabel(label).onHover{hover=$0}
    }
}
struct Screen:View {
    @ObservedObject var vm:Player
    @ObservedObject var video:Stream
    var body:some View {
        GeometryReader { g in
            if let im=video.image {
                let turn=vm.rotation%2==1
                let ratio=CGFloat(im.width)/CGFloat(im.height)
                let w=min(g.size.width,g.size.height*(turn ? 1/ratio:ratio))
                let h=w*(turn ? ratio:1/ratio)
                ZStack {
                    Image(decorative:im,scale:1).resizable().interpolation(.medium)
                        .frame(width:turn ? h:w,height:turn ? w:h)
                        .rotationEffect(.degrees(-90*Double(vm.rotation)))
                        .frame(width:w,height:h)
                    if vm.editing {Color.black.opacity(0.24)}
                    if vm.editing || (!vm.locked && vm.showKeys && vm.layout.enabled) {
                        ForEach(vm.layout.points.keys.sorted(),id:\.self){k in
                            if let pt=vm.layout.points[k] {
                                let d=2*min(w,h)*vm.layout.radius
                                ZStack {
                                    if k==stick {Circle().stroke(mint.opacity(0.65),lineWidth:2).frame(width:d,height:d)}
                                    Text(k).font(.system(size:12,weight:.bold,design:.rounded)).padding(.horizontal,9).frame(height:27)
                                        .background(.black.opacity(0.68),in:Capsule()).overlay(Capsule().stroke(mint.opacity(0.8)))
                                }.position(x:pt.x*w,y:pt.y*h)
                            }
                        }
                    }
                    if vm.asleep {
                        ZStack {
                            Color.black.opacity(0.65)
                            VStack(spacing:12){
                                Image(systemName:"lock.fill").font(.system(size:32)).foregroundStyle(mint)
                                Text("屏幕已休眠，点击唤醒").font(.headline)
                            }
                        }
                    }
                }.frame(width:w,height:h).clipped().contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance:0).onChanged{v in
                    if vm.asleep {return}
                    let pt=CGPoint(x:min(1,max(0,v.location.x/w)),y:min(1,max(0,v.location.y/h)))
                    if vm.editing {vm.place(pt)}else{vm.pointerDown=true;vm.touch(0,pt,true)}
                }.onEnded{_ in
                    if vm.asleep {vm.wake();return}
                    if vm.pointerDown,let pt=vm.fingers[0]{vm.touch(0,pt,false)}
                    vm.pointerDown=false
                }).position(x:g.size.width/2,y:g.size.height/2)
            }else{
                VStack(spacing:16){ProgressView();Text("正在连接安卓画面").foregroundStyle(.secondary)
                    Button("重新连接"){video.disconnect();video.connect()}}
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            }
        }.background(Color.black)
    }
}
struct Pad:View {
    @ObservedObject var vm:Player
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {Text("键位编辑").font(.headline);Spacer();Button("完成"){vm.editing=false}.buttonStyle(.borderedProminent).tint(mint).foregroundStyle(.black)}
            Text(vm.title+" · "+(vm.rotation%2==0 ? "竖屏":"横屏")).foregroundStyle(mint)
            Toggle("启用映射",isOn:$vm.layout.enabled).onChange(of:vm.layout.enabled){vm.save()}
            Toggle("显示键位",isOn:$vm.showKeys)
            Divider()
            Text("选择按键，在游戏画面上点击或拖动定位。配置自动保存。").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Button("WASD  摇杆"){vm.selection=stick}.tint(vm.selection==stick ? mint:Color.gray).buttonStyle(.bordered)
            HStack {Text("半径");Slider(value:$vm.layout.radius,in:0.04...0.24).onChange(of:vm.layout.radius){vm.save()}}
            LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:4)){
                ForEach(buttonNames,id:\.self){k in
                    Button{vm.selection=k}label:{
                        Text(k).frame(maxWidth:.infinity,minHeight:30)
                            .foregroundStyle(vm.selection==k ? .black:vm.layout.points[k]==nil ? .white:mint)
                            .background(vm.selection==k ? mint:.white.opacity(0.09),in:RoundedRectangle(cornerRadius:6))
                    }.buttonStyle(.plain)
                }
            }
            Button("移除所选键位"){vm.layout.points[vm.selection]=nil;vm.save()}
            Spacer()
        }.padding(17).frame(width:222).background(rail)
    }
}
struct Shelf:View {
    @ObservedObject var vm:Player
    @State var hover=""
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:22){
                HStack {
                    VStack(alignment:.leading,spacing:6){
                        Text("应用库").font(.system(size:30,weight:.bold))
                        Text("ANDROID 15    /    ARM64    /    API 35").font(.system(size:11,weight:.medium,design:.monospaced)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if vm.ready {
                        Tool("arrow.clockwise","刷新应用库"){vm.refresh()}
                        Button {vm.loadApk()}label:{Label(vm.busy ? "安装中…":"安装 APK",systemImage:"plus").padding(.vertical,5)}.disabled(vm.busy)
                    }
                    Button {
                        if vm.ready {vm.library=false;vm.android(3)}else{vm.start()}
                    }label:{
                        Label(vm.ready ? "安卓桌面":vm.canStart ? "启动安卓":vm.state,systemImage:vm.ready ? "square.grid.3x3.fill":"power").padding(.vertical,5)
                    }.buttonStyle(.borderedProminent).tint(mint).foregroundStyle(.black).disabled(!vm.ready && !vm.canStart)
                }
                if !vm.ready && !vm.runtimeOK {
                    Text("首次使用需要 Android SDK。请按仓库说明运行 setup.sh 安装引擎与系统镜像。")
                    Link("打开安装说明",destination:URL(string:"https://github.com/0xWarrenRex/Android-Emulator-for-M-Series-Mac#setup")!)
                }
                if !vm.ready {
                    HStack(spacing:14){
                        if vm.state=="启动中" {ProgressView().controlSize(.small)}
                        Text(vm.canStart ? "启动 Android 15，或点选游戏直接启动。":"当前状态 · "+vm.state)
                        Spacer()
                        Button("启动日志"){NSWorkspace.shared.open(logURL)}.buttonStyle(.link)
                    }.padding(16).background(rail,in:RoundedRectangle(cornerRadius:12))
                }
                if vm.games.isEmpty {
                    VStack(spacing:16){
                        Image(systemName:"gamecontroller.fill").font(.system(size:66)).foregroundStyle(mint)
                        Text(vm.ready ? "正在加载应用库":"安卓模拟器 for M系列 Mac").font(.title.bold())
                        Text("安卓启动后可安装 APK，或试玩两款内置游戏。").foregroundStyle(.secondary)
                    }.frame(maxWidth:.infinity,minHeight:250).background(rail,in:RoundedRectangle(cornerRadius:18))
                }else{
                    LazyVGrid(columns:[GridItem(.flexible(),spacing:16),GridItem(.flexible())],spacing:16){
                        ForEach(vm.games.filter{$0.package.hasPrefix("local.orbit.")}){game in
                            let pulse=game.package=="local.orbit.pulse"
                            let tint=pulse ? mint:Color(red:0.75,green:0.68,blue:1)
                            Button{vm.launch(game.id)}label:{
                                ZStack(alignment:.leading){
                                    LinearGradient(colors:pulse ? [Color(red:0.07,green:0.24,blue:0.27),rail]:[Color(red:0.21,green:0.15,blue:0.39),rail],startPoint:.topLeading,endPoint:.bottomTrailing)
                                    GeometryReader{geo in
                                        ForEach(0..<4,id:\.self){i in
                                            Circle().stroke(tint.opacity(0.13),lineWidth:1).frame(width:CGFloat(113+i*40),height:CGFloat(113+i*40)).position(x:geo.size.width*0.8,y:98)
                                        }
                                        Image(systemName:pulse ? "scope":"paperplane.fill").font(.system(size:66,weight:.light)).foregroundStyle(tint).rotationEffect(.degrees(pulse ? 0:-16)).position(x:geo.size.width*0.8,y:98)
                                    }
                                    VStack(alignment:.leading,spacing:9){
                                        Text(pulse ? "01   /   PULSE":"02   /   DASH").font(.system(size:11,weight:.semibold,design:.monospaced)).foregroundStyle(tint)
                                        Text(game.title).font(.system(size:24,weight:.bold))
                                        Text(pulse ? "WASD 移动  ·  J 开火":"A / D 换道").foregroundStyle(.white.opacity(0.75))
                                        Spacer()
                                        Label("开始游戏",systemImage:"play.fill").font(.callout.bold()).foregroundStyle(tint)
                                    }.padding(21)
                                }.frame(height:190).clipShape(RoundedRectangle(cornerRadius:17))
                                .overlay(RoundedRectangle(cornerRadius:17).stroke(tint.opacity(hover==game.id ? 0.9:0.2)))
                            }.buttonStyle(.plain).onHover{hover=$0 ? game.id:""}
                        }
                    }
                    Text("已安装应用").font(.headline)
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:104),spacing:12)],spacing:14){
                        ForEach(vm.games.filter{!$0.package.hasPrefix("local.orbit.")}){game in
                            Button{vm.launch(game.id)}label:{
                                VStack(spacing:11){
                                    if let pic=game.picture {Image(nsImage:pic).resizable().frame(width:57,height:57)}
                                    Text(game.title).lineLimit(1)
                                }.frame(maxWidth:.infinity,minHeight:114).background(hover==game.id ? Color.white.opacity(0.12):rail,in:RoundedRectangle(cornerRadius:15))
                            }.buttonStyle(.plain).onHover{hover=$0 ? game.id:""}.help(game.title)
                        }
                    }
                }
                Text("可拖入 APK 文件安装   ·   同一应用的拆分 APK 请一起拖入").font(.caption).foregroundStyle(.secondary)
            }.padding(30)
        }.background(ink)
    }
}
struct Options:View {
    @ObservedObject var vm:Player
    @AppStorage("form") var form="tablet"
    @AppStorage("quality") var quality="720"
    @AppStorage("renderer") var renderer="angle"
    @AppStorage("memory") var memory="4096"
    @AppStorage("cores") var cores="4"
    @State var requested=""
    @State var confirming=false
    @State var restoring=false
    var capacity:Int {vm.engine.capacity}
    var target:Int {Int(requested) ?? 0}
    var volumes:[String] {
        let root=home+"/avd/"
        let keys=(try? FileManager.default.contentsOfDirectory(atPath:root)) ?? []
        var result=keys.filter{key in
            key==String(storageCapGB(key))+"G" && FileManager.default.fileExists(atPath:root+key+"/OrbitPlay.avd/userdata-qemu.img")
        }.sorted()
        if FileManager.default.fileExists(atPath:root+"OrbitPlay.avd") {result.insert("original",at:0)}
        if !result.contains(vm.volume) {result.append(vm.volume)}
        return result
    }
    var diskPanel:some View {
        VStack(alignment:.leading,spacing:10){
            if volumes.count>1 {
                Picker("已有设备",selection:Binding(get:{vm.volume},set:{vm.selectVolume($0);requested=""})){
                    ForEach(volumes,id:\.self){key in Text(key=="original" ? "原设备":"设备 "+key).tag(key)}
                }.pickerStyle(.menu).disabled(!vm.canSwitch)
            }
            HStack {
                Text("当前数据盘").font(.headline)
                if capacity>0 {Text(String(capacity)+" GB").foregroundStyle(mint).bold()}
                Spacer()
                if vm.engine.recovery != nil {
                    Button("切换恢复点"){restoring=true;confirming=true}.disabled(!vm.canSwitch)
                }
            }
            if !vm.storageSummary.isEmpty {Text(vm.storageSummary).foregroundStyle(.secondary).font(.callout)}
            if let progress=vm.transferProgress {
                VStack(alignment:.leading,spacing:9){
                    HStack {
                        Text("维护镜像").bold()
                        Text(progress.route).font(.caption).foregroundStyle(mint)
                        if progress.attempt>0 {Text("重试 "+String(progress.attempt)+"/2").font(.caption)}
                        Spacer()
                        Button(progress.paused ? "继续":"暂停"){vm.toggleDownload()}
                        Button("取消下载"){vm.cancelDownload()}
                    }
                    ProgressView(value:progress.fraction).progressViewStyle(.linear).tint(mint)
                    Text(progress.detail).monospacedDigit().font(.callout)
                    Text("取消后保留进度，下次扩容自动续传。").font(.caption).foregroundStyle(.secondary)
                }.padding(12).background(Color.white.opacity(0.045),in:RoundedRectangle(cornerRadius:10))
            } else if vm.maintaining {
                ProgressView().progressViewStyle(.linear)
            } else if vm.canSwitch && capacity>0 {
                HStack {
                    Text("扩容至")
                    TextField("目标容量",text:$requested).textFieldStyle(.roundedBorder).frame(width:86)
                    Text("GB")
                    Menu("常用容量"){
                        ForEach([32,64,128,256,512,1024].filter{$0>capacity},id:\.self){n in
                            Button(String(n)+" GB"){requested=String(n)}
                        }
                    }.frame(width:105)
                    Spacer()
                    Button{restoring=false;confirming=true}label:{
                        Text("扩容").bold().padding(.horizontal,16).padding(.vertical,6)
                            .foregroundStyle(.black).background(mint,in:RoundedRectangle(cornerRadius:7))
                    }.buttonStyle(.plain)
                        .opacity(target<=capacity || target>1024 ? 0.4:1)
                        .disabled(target<=capacity || target>1024)
                }
                Text("仅支持增大至 1024 GB 以内。验证副本后再切换，保留原盘。首次下载约 1.78 GB 的 Google 维护镜像，沿用更新代理，支持断点续传。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Link("Android SDK 许可协议",destination:URL(string:"https://developer.android.com/studio/terms")!).font(.caption)
            } else {
                Text("先保存进度并关闭安卓，再调整当前设备容量。").font(.callout).foregroundStyle(.secondary)
            }
            if vm.transferProgress==nil && !vm.diskMessage.isEmpty {Text(vm.diskMessage).font(.callout).fixedSize(horizontal:false,vertical:true)}
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:16){
            Text("设备与性能").font(.title2.bold())
            Picker("设备",selection:Binding(get:{form},set:{form=$0;vm.setLayout($0)})){
                Text("平板 · 横屏").tag("tablet");Text("手机 · 竖屏").tag("phone")
            }
            Picker("分辨率",selection:$quality){Text("720p").tag("720");Text("1080p").tag("1080")}
            Picker("渲染",selection:$renderer){
                Text("硬件 ANGLE").tag("angle")
                Text("硬件原生").tag("host")
                Text("关 Vulkan").tag("gles")
                Text("软件兼容").tag("software")
            }
            Picker("处理器",selection:$cores){ForEach(["2","4","6"],id:\.self){Text($0+" 核").tag($0)}}
            Picker("内存",selection:$memory){Text("3 GB").tag("3072");Text("4 GB").tag("4096");Text("6 GB").tag("6144");Text("8 GB").tag("8192")}
            Text("推荐「硬件 ANGLE」（支持 GLES 3.1/3.2 与 Vulkan）；若大型手游闪退可切「软件兼容」或调高内存至 6–8 GB，重启安卓生效。").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Divider()
            diskPanel
            Divider()
            HStack{
                Button("数据目录"){NSWorkspace.shared.open(URL(fileURLWithPath:home))}
                Button("日志"){NSWorkspace.shared.open(logURL)}
                Spacer()
                Button("完成"){vm.settings=false}.disabled(vm.maintaining).keyboardShortcut(.defaultAction)
            }
        }.pickerStyle(.segmented).padding(24).frame(width:490).preferredColorScheme(.dark)
        .interactiveDismissDisabled(vm.maintaining)
        .onAppear{vm.refreshStorage();if capacity>0 && capacity<1024 {requested=String(min(1024,capacity*2))}}
        .onChange(of:vm.maintaining){if !vm.maintaining {requested=capacity<1024 ? String(min(1024,capacity*2)):""}}
        .alert(restoring ? "切换到上一个恢复点？":"将当前设备扩至 "+String(target)+" GB？",isPresented:$confirming){
            Button("取消",role:.cancel){}
            Button(restoring ? "切换":"同意许可并扩容"){vm.maintain(restoring ? nil:target)}
        }message:{
            Text(restoring ? "当前盘将成为新的恢复点。两份存档分别保留，不会合并。":"请先备份重要存档。将使用 Google 官方 Android SDK 调试镜像，在本机副本上以管理员权限扩展文件系统，再切回 Play 系统核验。需接受 Android SDK 许可。部分游戏可能要求重新登录，过程中请勿关机。")
        }
    }
}
struct MainWindow:View {
    @ObservedObject var updates:Updater
    @ObservedObject var vm:Player
    @State var confirm=false
    let timer=Timer.publish(every:1,on:.main,in:.common).autoconnect()
    var body:some View {
        VStack(spacing:0){
            if !vm.immersive || vm.library {
                HStack(spacing:11){
                    Image(systemName:"gamecontroller.fill").font(.title2).foregroundStyle(mint)
                    Text("安卓模拟器 for M系列 Mac").font(.system(size:16,weight:.bold,design:.rounded)).lineLimit(1).minimumScaleFactor(0.75)
                    if !installedVersion.isEmpty {
                        Text("v"+installedVersion).font(.system(size:11,weight:.semibold,design:.monospaced)).padding(.horizontal,6).padding(.vertical,2).foregroundStyle(mint).background(mint.opacity(0.14),in:Capsule())
                    }
                    Divider().frame(height:20)
                    if vm.ready {
                        Button("桌面"){vm.library=false;vm.android(3)}.disabled(vm.busy).buttonStyle(.plain)
                        Button{vm.refresh();vm.choosing=true}label:{Label("多窗口",systemImage:"rectangle.split.2x1")}.disabled(vm.busy)
                        if vm.floating,let app=vm.games.first(where:{$0.package==vm.package}) {
                            Button("单独打开"){vm.launch(app.id)}
                        }
                    }
                    Button("应用库"){vm.library=true}.buttonStyle(.plain).foregroundStyle(vm.library ? mint:.secondary)
                    if vm.ready {
                        Button(vm.title){vm.library=false}.buttonStyle(.plain).foregroundStyle(!vm.library ? mint:.secondary).lineLimit(1)
                    }
                    Spacer()
                    if vm.busy {ProgressView().controlSize(.small)}
                    if !vm.library && !vm.floating {
                        Text(vm.fps>0 ? "\(vm.fps) FPS":"静态画面").font(.system(size:11,design:.monospaced)).foregroundStyle(mint)
                    }
                    Circle().fill(vm.ready ? mint:.gray).frame(width:7,height:7)
                    Text(vm.state).font(.caption).foregroundStyle(.secondary)
                    Tool("touchid","生物识别与隐私",vm.bio.enabled){vm.bio.open()}
                    Tool(updates.available==nil ? "arrow.down.circle":"arrow.down.circle.fill","更新与代理",updates.available != nil){updates.showing=true}
                    Tool("slider.horizontal.3","设备与性能"){vm.settings=true}
                    Tool("power","关闭安卓"){confirm=true}.disabled(!vm.ready || vm.busy)
                }.padding(.horizontal,16).frame(height:52).background(rail)
            }
            if let next=updates.available,!updates.dismissed,!vm.immersive {
                HStack{
                    Image(systemName:"arrow.down.circle.fill").foregroundStyle(mint)
                    Text("安卓模拟器 for M系列 Mac "+next.version+" 可用")
                    Spacer()
                    Button("查看更新"){updates.showing=true}
                    Button("稍后"){updates.dismissed=true}
                }.padding(.horizontal,18).frame(height:40).background(ink)
            }
            if vm.library {Shelf(vm:vm)}
            else {
                HStack(spacing:0){
                    Screen(vm:vm,video:vm.stream)
                    if vm.editing {Pad(vm:vm)}
                    if !vm.immersive {
                        VStack(spacing:9){
                            if vm.bio.bridge {
                                Tool("touchid","用 Touch ID 确认安卓指纹",vm.bio.fingerprint != nil){
                                    if let request=vm.bio.fingerprint {vm.bio.sendFinger(request)}
                                    else{vm.alert("请等待安卓指纹录入或验证提示")}
                                }
                            }
                            Tool("keyboard","键位编辑",vm.editing){vm.editing.toggle()}
                            Tool("square.and.arrow.down","安装 APK"){vm.loadApk()}.disabled(vm.busy)
                            Tool("doc.on.clipboard","粘贴 Mac 文字  ⌘V"){vm.pasteFromMac()}.disabled(!vm.pasteAvailable)
                            Tool("camera","截图"){vm.capture()}
                            Tool("rotate.right","切换横竖屏"){vm.rotate()}
                            Tool(vm.asleep ? "sun.max.fill":"lock",vm.asleep ? "唤醒屏幕":"锁屏 / 唤醒",vm.asleep){vm.toggleScreen()}
                            Tool("arrow.up.left.and.arrow.down.right","隐藏工具栏，Esc 恢复"){vm.editing=false;vm.immersive=true}
                            Spacer()
                            Tool("chevron.left","返回"){vm.android(4)}
                            Tool("circle","主页"){vm.android(3)}
                            Tool("square","最近任务"){vm.android(187)}
                            Tool("square.grid.2x2","应用库"){vm.library=true;vm.refresh()}
                        }.padding(.vertical,12).frame(width:50).background(rail)
                    }
                }
            }
        }.frame(minWidth:820,minHeight:570).background(ink).preferredColorScheme(.dark)
        .disabled(vm.bio.locked).accessibilityHidden(vm.bio.locked)
        .overlay{if vm.bio.locked {LockScreen(bio:vm.bio)}}
        .onChange(of:vm.bio.locked){if vm.bio.locked {updates.showing=false;confirm=false}}
        .sheet(isPresented:Binding(get:{vm.bio.panel},set:{vm.bio.panel=$0})){BioPanel(bio:vm.bio,vm:vm)}
        .overlay(alignment:.bottom){if !vm.bio.locked && !vm.notice.isEmpty{Text(vm.notice).padding(12).background(.regularMaterial,in:RoundedRectangle(cornerRadius:10)).padding(16).allowsHitTesting(false)}}
        .onAppear{vm.setup();updates.schedule()}.onReceive(timer){_ in vm.poll();updates.schedule()}
        .onChange(of:vm.library){if vm.library{vm.immersive=false;vm.refresh()}}
        .overlay{
            if vm.dropActive && !vm.bio.locked {
                ZStack{
                    ink.opacity(0.89)
                    RoundedRectangle(cornerRadius:20).strokeBorder(mint,style:StrokeStyle(lineWidth:2,dash:[9,6])).padding(18)
                    VStack(spacing:14){
                        Image(systemName:"square.and.arrow.down").font(.system(size:48))
                        Text("松开以安装 APK").font(.title2.bold())
                        Text(vm.ready ? "安装后会自动回到安卓桌面":"安卓启动后自动安装").foregroundStyle(.secondary)
                    }.foregroundStyle(mint)
                }.allowsHitTesting(false)
            }
        }
        .onDrop(of:["public.file-url"],isTargeted:$vm.dropActive){items in vm.drop(items)}
        .sheet(isPresented:$vm.choosing){WorkspacePicker(vm:vm)}
        .sheet(isPresented:$updates.showing){UpdatePanel(updater:updates,vm:vm)}
        .onChange(of:updates.showing){vm.updating=updates.showing;vm.releaseAll()}
        .sheet(isPresented:$vm.settings){Options(vm:vm)}
        .alert("关闭 Android 15？",isPresented:$confirm){
            Button("取消",role:.cancel){}
            Button("关机",role:.destructive){vm.shutdown()}
        }message:{Text("请先保存游戏进度。")}
    }
}
class AppDelegate:NSObject,NSApplicationDelegate {
    weak var player:Player?
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
        if player?.maintaining==true {return .terminateCancel}
        guard let p=player,p.ready || p.state=="启动中" else{return .terminateNow}
        let alert=NSAlert()
        alert.messageText="退出 安卓模拟器 for M系列 Mac 并关闭安卓？"
        alert.informativeText=p.busy ? "APK 正在安装，建议安装完成后再退出。" : "未保存的游戏进度可能丢失。"
        alert.addButton(withTitle:"取消")
        alert.addButton(withTitle:"退出并关机")
        if alert.runModal() != .alertSecondButtonReturn {
            sender.windows.first{$0.identifier?.rawValue=="main"}?.makeKeyAndOrderFront(nil)
            return .terminateCancel
        }
        return .terminateNow
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{true}
}
@main struct OrbitPlay:App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject var model=Player()
    @StateObject var updates=Updater()
    var body:some Scene {
        Window(installedVersion.isEmpty ? "安卓模拟器 for M系列 Mac":"安卓模拟器 for M系列 Mac v\(installedVersion)",id:"main"){MainWindow(updates:updates,vm:model)
            .onAppear{delegate.player=model}
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.willTerminateNotification)){_ in
                model.releaseAll()
                model.stream.disconnect()
                updates.discard()
                if model.ready || model.state=="启动中" {
                    if owned(){_=device("emu","kill")}else if model.boot?.isRunning==true {model.boot?.terminate()}
                }
            }
        }.defaultSize(width:1080,height:680)
        .commands {
            CommandGroup(after:.appInfo){
                Button("生物识别与隐私…"){model.bio.open()}.disabled(model.bio.locked)
                Button("锁定 安卓模拟器 for M系列 Mac"){model.bio.lock("手动锁定")}.keyboardShortcut("l",modifiers:[.command,.shift]).disabled(model.bio.locked)
                Button("更新与代理…"){updates.showing=true}.disabled(model.bio.locked).keyboardShortcut("u",modifiers:[.command,.shift])
            }
            CommandGroup(after:.pasteboard){
                Divider()
                Button("粘贴到安卓"){model.pasteFromMac()}.disabled(!model.pasteAvailable)
                Button("仅复制到安卓剪贴板"){model.pasteFromMac(clipboardOnly:true)}.disabled(!model.pasteAvailable)
            }
        }
    }
}
