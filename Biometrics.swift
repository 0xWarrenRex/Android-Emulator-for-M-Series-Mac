import SwiftUI
import Combine
import LocalAuthentication
import AVFoundation

struct FingerRequest:Equatable {
    let token:String
    let enrolling:Bool
    let owner:String
    init?(_ status:String) {
        guard let line=status.split(separator:"\n").first(where:{$0.contains("Current operation:") && $0.contains("Fingerprint")}),
              line.contains("FingerprintEnrollClient") || line.contains("FingerprintAuthenticationClient"),
              line.contains("userId=0"),let field=line.components(separatedBy:"owner=").dropFirst().first else{return nil}
        token=String(line.prefix{ $0 != "}" })
        owner=String(field.prefix{$0 != "," && $0 != "}"})
        enrolling=line.contains("FingerprintEnrollClient")
        if enrolling && owner != "com.android.settings" {return nil}
    }
}
func cameraNames(_ output:String)->[String:String] {
    var result=[String:String]()
    for row in output.components(separatedBy:.newlines) {
        guard let range=row.range(of:"webcam[0-9]+",options:.regularExpression) else{continue}
        let id=String(row[range])
        let name=row.components(separatedBy:"device '").dropFirst().first?.prefix{$0 != "'"}
        result[id]=name.map{String($0)} ?? id
    }
    return result
}
func webcamList()->[String:String]{
    let proc=Process(),pipe=Pipe()
    proc.executableURL=URL(fileURLWithPath:home+"/sdk/emulator/emulator")
    proc.arguments=["-webcam-list"];proc.standardOutput=pipe;proc.standardError=pipe
    do{try proc.run()}catch{return [:]}
    let data=pipe.fileHandleForReading.readDataToEndOfFile()
    proc.waitUntilExit()
    return cameraNames(String(decoding:data,as:UTF8.self))
}
func visibleApps(_ status:String)->Set<String>{
    var result=Set<String>()
    for line in status.split(separator:"\n") where line.contains("Task{") && line.contains("visible=true") {
        for field in line.split(separator:" ") {
            if field.hasPrefix("A="),let p=field.split(separator:":").last {result.insert(String(p))}
            if field.hasPrefix("I="),let p=field.dropFirst(2).split(separator:"/").first{result.insert(String(p))}
        }
    }
    return result
}
final class BioGuard:ObservableObject {
    @Published var locked=config.bool(forKey:"protectLaunch")
    @Published var panel=false
    @Published var message=""
    @Published var reason="启动验证"
    @Published var context:LAContext?
    @Published var scan:FaceScan?
    @Published var cameras=[String:String]()
    @Published var fingerprint:FingerRequest?
    @Published var bridge=config.bool(forKey:"fingerBridge") {didSet{config.set(bridge,forKey:"fingerBridge")}}
    @Published var launch=config.bool(forKey:"protectLaunch"){didSet{config.set(launch,forKey:"protectLaunch")}}
    @Published var timeout=config.integer(forKey:"lockAfter"){didSet{config.set(timeout,forKey:"lockAfter")}}
    @Published var face=config.bool(forKey:"faceUnlock"){didSet{config.set(face,forKey:"faceUnlock")}}
    @Published var protected=Set(config.stringArray(forKey:"lockedApps") ?? []){didSet{config.set(Array(protected),forKey:"lockedApps")}}
    @Published var camera=config.string(forKey:"guestCamera") ?? "none"{didSet{config.set(camera,forKey:"guestCamera")}}
    var active=Set<String>()
    var suppressUntil=Date.distantPast
    var allowed=Set<String>()
    var generation=0
    var prompted:FingerRequest?
    weak var player:Player?
    private var registered=false
    var busy:Bool {context != nil || scan != nil}
    var enabled:Bool {launch || timeout>0 || !protected.isEmpty || face || bridge || camera != "none"}
    var touchID:Bool {
        let c=LAContext()
        return c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,error:nil) && c.biometryType == .touchID
    }
    func configure(_ vm:Player){
        player=vm
        guard !registered else{return}
        registered=true
        let center=NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification,NSWorkspace.sessionDidResignActiveNotification,NSWorkspace.screensDidSleepNotification] {
            center.addObserver(forName:name,object:nil,queue:.main){[weak self] _ in
                if let self=self,self.enabled || self.busy {self.lock("Mac 已休眠或切换用户")}
            }
        }
        DistributedNotificationCenter.default().addObserver(forName:Notification.Name("com.apple.screenIsLocked"),object:nil,queue:.main){[weak self] _ in
            if let self=self,self.enabled || self.busy {self.lock("Mac 已锁屏")}
        }
    }
    func lock(_ text:String){
        cancel()
        reason=text;locked=true;message="";allowed=[];panel=false
        player?.releaseAll();player?.stream.disconnect()
        player?.editing=false;player?.settings=false;player?.choosing=false
    }
    func tick(){
        guard !locked,timeout>0,Date()>suppressUntil else{return}
        let seconds:Double=0
        let idle=[CGEventType.keyDown,.mouseMoved,.leftMouseDown,.scrollWheel,.rightMouseDown,.leftMouseDragged].map{CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:$0)}.min() ?? seconds
        if idle>=Double(timeout*60) {lock("闲置已超过 \(timeout) 分钟")}
    }
    func inspect(_ status:String,focus:String){
        active=visibleApps(status).union([focus]).intersection(protected)
        allowed.formIntersection(active)
        if !locked && !panel && !active.isSubset(of:allowed){lock("受保护的安卓应用")}
        let event=bridge ? FingerRequest(status):nil
        if event != fingerprint {fingerprint=event;prompted=nil}
        if let event=event,event != prompted,!locked,!busy,!panel,player?.library==false,player?.editing==false,
           NSApp.isActive,NSApp.keyWindow?.attachedSheet==nil,NSApp.keyWindow?.sheetParent==nil {
            prompted=event;sendFinger(event)
        }
    }
    func cancel(){
        generation+=1;context?.invalidate();context=nil;scan?.cancel();scan=nil;message=""
    }
    func authenticate(_ purpose:String,strict:Bool=false,done:@escaping()->Void){
        guard !busy else{return}
        let c=LAContext()
        let policy:LAPolicy=strict ? .deviceOwnerAuthenticationWithBiometrics:.deviceOwnerAuthentication
        c.touchIDAuthenticationAllowableReuseDuration=0
        if strict {c.localizedFallbackTitle=""}
        guard c.canEvaluatePolicy(policy,error:nil),!strict || c.biometryType == .touchID else{
            message="Mac 身份验证不可用，请检查系统设置";player?.alert(message);return
        }
        context=c;let id=generation
        c.evaluatePolicy(policy,localizedReason:purpose){[weak self] success,_ in
            DispatchQueue.main.async{
                guard let self=self,self.generation==id,self.context===c else{return}
                self.context=nil
                if success {self.message="";done()}
                else {self.message="未通过验证，可重新尝试";if !self.locked && !self.panel {self.player?.alert(self.message)}}
            }
        }
    }
    func unlock(){allowed=active;suppressUntil=Date().addingTimeInterval(5);locked=false;message="";player?.poll()}
    func macUnlock(strict:Bool){authenticate("解锁 安卓模拟器 for M系列 Mac",strict:strict){self.unlock()}}
    func sendFinger(_ request:FingerRequest){
        guard !locked,bridge,request==fingerprint,!busy else{return}
        let purpose=request.enrolling ? "向安卓设置发送一次虚拟指纹，用于录入" : "向安卓发送一次虚拟指纹，当前请求来自 "+request.owner
        authenticate(purpose,strict:true){
            guard self.bridge,!self.locked,self.fingerprint==request else{return}
            let id=self.generation
            tasks.async{
                guard owned(),FingerRequest(device("shell","dumpsys fingerprint | grep 'Current operation:'"))==request,
                      DispatchQueue.main.sync(execute:{self.generation==id && !self.locked && self.bridge && self.fingerprint==request}) else{return}
                let result=device("emu","finger","touch","1")
                Thread.sleep(forTimeInterval:0.22)
                let removed=device("emu","finger","remove")
                DispatchQueue.main.async{
                    self.player?.alert(result.contains("OK") && removed.contains("OK") ? "已发送一次虚拟指纹":"指纹传感器未响应")
                }
            }
        }
    }
    func faceCheck(enroll:Bool){
        guard !busy,(enroll ? panel:locked && face) else{return}
        let ref=enroll ? nil:FaceVault.read()
        guard enroll || ref != nil else{message="无法读取本机模板，请先使用 Mac 验证";return}
        let id=generation
        message="准备内置摄像头…"
        scan=FaceScan(reference:ref,progress:{[weak self] msg in
            DispatchQueue.main.async{if let self=self,self.generation==id,self.scan != nil{self.message=msg}}
        },completion:{[weak self] vector,msg in
            DispatchQueue.main.async{
                guard let self=self,self.generation==id else{return}
                self.scan=nil;self.message=msg
                guard let v=vector else{return}
                if enroll {
                    if FaceVault.store(v){self.face=true;self.message="已保存到本机钥匙串"}
                    else{self.message="保存模板失败，请检查钥匙串权限"}
                }else if self.locked && self.face {self.unlock()}
            }
        })
        scan?.start()
    }
    func findCameras(){
        message="正在读取摄像头列表…"
        AVCaptureDevice.requestAccess(for:.video){granted in
            let list=granted ? webcamList():[:]
            DispatchQueue.main.async{
                self.cameras=list
                self.message=granted ? (list.isEmpty ? "模拟器没有列出可用相机":"请选择安卓前置摄像头，重启安卓生效"):"未授权，请检查系统设置中的相机权限"
            }
        }
    }
    func open(){
        guard !locked,!busy else{return}
        if enabled {authenticate("修改 安卓模拟器 for M系列 Mac 生物识别与隐私设置"){self.panel=true}}
        else {panel=true}
    }
}

struct BioPanel:View {
    @ObservedObject var bio:BioGuard
    @ObservedObject var vm:Player
    @State var apps=false
    var body:some View {
        VStack(alignment:.leading,spacing:13){
            HStack{
                Label("生物识别与隐私",systemImage:"touchid").font(.title2.bold())
                Spacer()
                Text(bio.touchID ? "Touch ID 可用":"Touch ID 不可用").foregroundStyle(mint)
            }
            Divider()
            Group{
                Toggle("打开 安卓模拟器 for M系列 Mac 前验证身份",isOn:$bio.launch)
                HStack{
                    Picker("闲置自动锁定",selection:$bio.timeout){
                        Text("关闭").tag(0)
                        ForEach([1,3,5,10,30],id:\.self){i in Text("\(i) 分钟").tag(i)}
                    }.frame(width:220)
                    Spacer()
                    Button("应用锁  ·  \(bio.protected.count)"){apps.toggle()}
                }
                if apps {
                    ScrollView{
                        LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],alignment:.leading){
                            ForEach(vm.games){app in
                                Toggle(app.title,isOn:Binding(get:{bio.protected.contains(app.package)},set:{value in
                                    if value{bio.protected.insert(app.package)}else{bio.protected.remove(app.package)}
                                })).lineLimit(1)
                            }
                        }
                    }.frame(height:116)
                }
                Text("应用锁检测到受保护应用后遮住整个窗口，可能短暂露出画面。它不停止安卓后台活动，也不限制 ADB。")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Divider()
                HStack{
                    Toggle("用 Touch ID 确认安卓虚拟指纹",isOn:$bio.bridge)
                    Spacer()
                    Button("安卓指纹录入"){
                        bio.panel=false;vm.library=false
                        tasks.async{_=device("shell","am start -a android.settings.FINGERPRINT_ENROLL")}
                    }.disabled(!bio.bridge || !vm.ready || !bio.touchID)
                }
                Text("安卓提示触摸传感器时验证 Touch ID，每次发送一次虚拟指纹 1。录入时可多次点侧栏指纹图标。仅供模拟器测试，不用于支付。")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Divider()
                HStack{
                    Label("人脸解锁 · 实验性",systemImage:"person.crop.square")
                    Spacer()
                    if bio.face{
                        Button("删除模板",role:.destructive){
                            bio.authenticate("删除本地人脸模板"){
                                if FaceVault.remove(){bio.face=false;bio.message="已删除模板"}else{bio.message="删除失败，请检查钥匙串"}
                            }
                        }
                    }
                    Button(bio.face ? "重新录入":"录入人脸"){
                        bio.authenticate("确认录入本机人脸模板"){bio.faceCheck(enroll:true)}
                    }
                }
                Text("仅用于 安卓模拟器 for M系列 Mac 界面解锁。内置摄像头在本机比对，模板存入钥匙串，不保存照片。二维识别可能被照片或视频欺骗。")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Divider()
                HStack{
                    Picker("安卓前置相机",selection:$bio.camera){
                        Text("关闭").tag("none")
                        if bio.camera != "none" && bio.cameras[bio.camera]==nil {Text(bio.camera).tag(bio.camera)}
                        ForEach(bio.cameras.keys.sorted(),id:\.self){k in Text(k+" · "+(bio.cameras[k] ?? "")).tag(k)}
                    }
                    Button("查找摄像头"){bio.findCameras()}
                }
                Text("相机映射重启安卓后生效。授权的安卓应用可以使用相机，设备顺序变化后请重新选择。").font(.caption).foregroundStyle(.secondary)
            }.disabled(bio.busy)
            HStack{
                Text(bio.message).foregroundStyle(mint).lineLimit(2)
                Spacer()
                if bio.busy {Button("取消验证"){bio.cancel()}}
                else {
                    Button("立即锁定"){bio.lock("手动锁定")}
                    Button("完成"){bio.panel=false}.keyboardShortcut(.defaultAction)
                }
            }
        }.padding(23).frame(width:540).background(rail).preferredColorScheme(.dark).interactiveDismissDisabled(bio.busy)
    }
}
struct LockScreen:View {
    @ObservedObject var bio:BioGuard
    var body:some View{
        VStack(spacing:18){
            Image(systemName:"lock.fill").font(.system(size:42)).foregroundStyle(mint)
            Text("安卓模拟器 for M系列 Mac 已锁定").font(.title.bold())
            Text(bio.reason).foregroundStyle(.secondary)
            if bio.busy {ProgressView();Button("取消"){bio.cancel()}}
            else {
                HStack{
                    if bio.touchID {Button("Touch ID"){bio.macUnlock(strict:true)}.buttonStyle(.borderedProminent)}
                    if bio.face {Button("人脸解锁"){bio.faceCheck(enroll:false)}}
                    Button("Mac 系统验证"){bio.macUnlock(strict:false)}
                }.controlSize(.large)
            }
            Text(bio.message).foregroundStyle(mint)
        }.frame(maxWidth:.infinity,maxHeight:.infinity).background(ink).preferredColorScheme(.dark)
    }
}
