import SwiftUI
import Combine

func component(_ id:String)->String? {
    guard id.range(of:"^[a-zA-Z0-9._]+/[a-zA-Z0-9._$]+$",options:.regularExpression) != nil else{return nil}
    return id.replacingOccurrences(of:"$",with:"\\$")
}
func arrange(_ apps:[Game],width:Int,height:Int)->String {
    guard owned(),(2...4).contains(apps.count) else{return "请先启动安卓并选择 2 到 4 个应用"}
    _=device("shell","input keyevent 3")
    Thread.sleep(forTimeInterval:0.32)
    let gap=max(6,width/150),top=height/18,floor=height-height/14
    let half=width/2,mid=(top+floor)/2
    var failed=[String]()
    for (i,app) in apps.enumerated(){
        guard let c=component(app.id) else{failed.append(app.title);continue}
        let right=apps.count==3 ? i>0:i%2==1
        let split=apps.count==4 || (apps.count==3 && i>0)
        let bottom=split && i>=2
        let x1=right ? half+gap/2:gap,x2=right ? width-gap:half-gap/2
        let y1=bottom ? mid+gap/2:top,y2=split && !bottom ? mid-gap/2:floor
        let result=device("shell","am start --windowingMode 5 -f 0x10200000 -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -n "+c)
        if result.contains("Error"){failed.append(app.title);continue}
        var found=false
        for _ in 0..<10 {
            Thread.sleep(forTimeInterval:0.12)
            let listing=device("shell","am stack list | grep 'taskId='")
            guard let row=listing.split(separator:"\n").first(where:{$0.contains("visible=true") && ($0.contains(": "+app.package+"/") || $0.contains("{"+app.package+"/"))}),
                  let token=row.split(separator:" ").first,let id=Int(token.dropFirst(7).prefix(while:{$0.isNumber})) else{continue}
            let msg=device("shell","am task resize \(id) \(x1) \(y1) \(x2) \(y2)")
            found = !msg.contains("Exception") && !msg.contains("Error")
            break
        }
        if !found{failed.append(app.title)}
    }
    Thread.sleep(forTimeInterval:0.35)
    let visible=device("shell","am stack list | grep 'taskId=' | grep 'visible=true'")
    for app in apps where !visible.contains(app.package+"/") && !failed.contains(app.title) {failed.append(app.title)}
    return failed.isEmpty ? "已并排打开 \(apps.count) 个应用，点击窗口切换输入焦点":"以下应用可能不支持多窗口  "+failed.joined(separator:"、")
}
extension Player {
    func tile(_ apps:[Game]){
        guard ready,!busy else{alert("请等待安卓画面加载");return}
        let image=stream.image
        let h=image.map{min($0.width,$0.height)} ?? (config.string(forKey:"quality")=="1080" ? 1080:720)
        let w=h*16/9
        busy=true;releaseAll();editing=false;library=false
        config.set(apps.map{$0.id},forKey:"windowGroup")
        let needTurn=rotation != 1
        tasks.async {
            if needTurn || config.string(forKey:"form")=="phone" {
                config.set("tablet",forKey:"form")
                configureDisplay("tablet")
                Thread.sleep(forTimeInterval:0.65)
            }
            let message=arrange(apps,width:w,height:h)
            DispatchQueue.main.async{self.busy=false;self.alert(message);self.poll()}
        }
    }
    func setLayout(_ style:String){
        config.set(style,forKey:"form")
        guard ready else{return}
        releaseAll()
        tasks.async{
            configureDisplay(style)
            _=device("shell","input keyevent 3")
            DispatchQueue.main.async{self.library=false;self.poll()}
        }
    }
}
func configureDisplay(_ style:String){
    let size=device("shell","wm","size")
    let tablet=style != "phone"
    let dpi=tablet ? (size.contains("1080") ? "270":"180"):"reset"
    _=device("shell","settings put global enable_freeform_support 1; settings put secure show_ime_with_hard_keyboard 1; wm density "+dpi+"; wm user-rotation lock "+(tablet ? "1":"0"))
}
struct WorkspacePicker:View {
    @ObservedObject var vm:Player
    @State var chosen=[String]()
    @Environment(\.dismiss) var dismiss
    var body:some View {
        VStack(alignment:.leading,spacing:15){
            HStack{
                Text("多窗口").font(.title2.bold())
                Spacer()
                Text("\(chosen.count) / 4").monospacedDigit().foregroundStyle(mint)
            }
            Text("按顺序选择 2 到 4 个应用。并排时切换到横屏，部分应用只支持全屏。").foregroundStyle(.secondary)
            ScrollView{
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:10),count:5),spacing:10){
                    ForEach(vm.games){app in
                        let number=chosen.firstIndex(of:app.id)
                        Button{
                            if let i=number{chosen.remove(at:i)}
                            else if chosen.count<4{
                                chosen.removeAll{$0.hasPrefix(app.package+"/")}
                                chosen.append(app.id)
                            }
                        } label:{
                            VStack(spacing:7){
                                if let pic=app.picture {Image(nsImage:pic).resizable().frame(width:42,height:42)}
                                Text(app.title).lineLimit(1).font(.callout)
                            }.frame(maxWidth:.infinity,minHeight:85)
                              .background(number==nil ? rail:mint.opacity(0.13),in:RoundedRectangle(cornerRadius:12))
                              .overlay(RoundedRectangle(cornerRadius:12).stroke(number==nil ? .clear:mint))
                              .overlay(alignment:.topTrailing){
                                if let i=number{Text(String(i+1)).bold().frame(width:19,height:19).foregroundStyle(.black).background(mint,in:Circle()).padding(4)}
                              }
                        }.buttonStyle(.plain)
                    }
                }.padding(2)
            }
            HStack {
                Button("清空"){chosen=[]}
                Spacer()
                Button("取消"){dismiss()}.keyboardShortcut(.cancelAction)
                Button("并排打开"){
                    let apps=chosen.compactMap{id in vm.games.first{$0.id==id}}
                    dismiss();vm.tile(apps)
                }.buttonStyle(.borderedProminent).tint(mint).foregroundStyle(.black).disabled(chosen.count<2)
            }
        }.padding(22).frame(width:600,height:505).background(ink).preferredColorScheme(.dark)
        .onAppear{
            chosen=(config.stringArray(forKey:"windowGroup") ?? []).filter{id in vm.games.contains{$0.id==id}}
        }
    }
}
extension Player {
    func drop(_ providers:[NSItemProvider])->Bool{
        guard !providers.isEmpty else{return false}
        let group=DispatchGroup()
        var files=[Int:URL]()
        for (index,item) in providers.enumerated(){
            group.enter()
            item.loadDataRepresentation(forTypeIdentifier:"public.file-url"){data,error in
                DispatchQueue.main.async{
                    if let bytes=data,let url=URL(dataRepresentation:bytes,relativeTo:nil),url.isFileURL {files[index]=url}
                    group.leave()
                }
            }
        }
        group.notify(queue:.main){
            guard files.count==providers.count else{self.alert("文件读取失败，请使用安装 APK 按钮");return}
            self.add(files.keys.sorted().compactMap{files[$0]})
        }
        return true
    }
}
