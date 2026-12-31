import Foundation

struct TransferProgress {
    let bytes:Int64
    let speed:Double
    let paused:Bool
    let route:String
    let attempt:Int
    var fraction:Double {min(1,Double(bytes)/Double(ImageTransfer.total))}
    var detail:String {
        let amount=String(format:"%.1f%% · %.2f / %.2f GB",fraction*100,Double(bytes)/1e9,Double(ImageTransfer.total)/1e9)
        if paused {return amount+" · 已暂停"}
        guard speed>0 else{return amount+" · 等待数据"}
        let seconds=Int(ceil(Double(max(0,ImageTransfer.total-bytes))/speed))
        let rate=speed>=1e6 ? String(format:"%.1f MB/s",speed/1e6):String(format:"%.0f KB/s",speed/1000)
        return amount+" · "+rate+" · 约 "+String(format:"%d:%02d",seconds/60,seconds%60)
    }
}

// Only the locked maintenance job writes this file. Staging cleanup cannot
// remove the partial download, including after a client restart.
final class ImageTransfer {
    static let total:Int64=1_778_933_980
    static let name="arm64-v8a-35_r09.zip"
    static let digest="d2e7c6076e5df54d3677605a324daf9edf813b2808c216bdb1687f6b2b6aed99"
    static let endpoint="https://dl.google.com/android/repository/sys-img/google_apis/"+name
    private let lock=NSLock()
    private var paused=false,cancelled=false
    func toggle(){lock.withLock{paused.toggle()}}
    func cancel(){lock.withLock{cancelled=true}}
    private var state:(paused:Bool,cancelled:Bool){lock.withLock{(paused,cancelled)}}
    private func check()throws{
        if state.cancelled {throw DiskError("已取消下载。下次扩容将从已下载位置继续。")}
    }
    private let fm=FileManager.default
    private func length(_ url:URL)throws->Int64{
        guard fm.fileExists(atPath:url.path) else{return 0}
        let info=try fm.attributesOfItem(atPath:url.path)
        guard info[.type] as? FileAttributeType == .typeRegular,
              (info[.referenceCount] as? NSNumber)?.intValue==1 else{throw DiskError("维护镜像缓存路径异常")}
        return (info[.size] as? NSNumber)?.int64Value ?? 0
    }
    func fetch(base:String,source:SourceConfig,status:(String)->Void,progress:(TransferProgress?)->Void)throws {
        let folder=URL(fileURLWithPath:base).appendingPathComponent("maintenance")
        try fm.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let file=folder.appendingPathComponent(Self.name)
        let part=file.appendingPathExtension("part")
        status("正在检查维护镜像缓存…")
        if try length(file)==Self.total,try Release.hash(file)==Self.digest {return}
        if fm.fileExists(atPath:file.path){try fm.removeItem(at:file)}
        let args=try source.proxyArguments()
        let route=source.direct ? "强制直连":(!source.proxy.isEmpty ? "更新代理":"跟随系统")
        var retries=0
        defer{progress(nil)}
        while true {
            try check()
            let offset=try length(part)
            if offset>=Self.total {
                progress(nil)
                status("正在验证维护镜像…")
                if offset==Self.total,try Release.hash(part)==Self.digest {
                    try check()
                    try fm.moveItem(at:part,to:file)
                    return
                }
                try fm.removeItem(at:part)
                throw DiskError("镜像校验失败，已清除损坏的缓存，请重新下载。")
            }
            func report(_ count:Int64,_ rate:Double=0){
                progress(TransferProgress(bytes:count,speed:rate,paused:state.paused,route:route,attempt:retries))
            }
            report(offset)
            while state.paused {try check();Thread.sleep(forTimeInterval:0.15)}
            try check()
            let task=Process()
            task.executableURL=URL(fileURLWithPath:"/usr/bin/curl")
            task.arguments=["-q","-fsSL","--proto","=https","--proto-redir","=https","--max-redirs","6",
                "--connect-timeout","20","--speed-limit","1","--speed-time","60","--max-filesize",String(Self.total),
                "--continue-at","-","--output",part.path]+args+[Self.endpoint]
            task.standardOutput=FileHandle.nullDevice
            task.standardError=FileHandle.nullDevice
            try task.run()
            var previous=offset,last=ProcessInfo.processInfo.systemUptime,rate=0.0
            var interrupted=false
            while task.isRunning {
                let control=state
                if control.cancelled || control.paused {
                    interrupted=true
                    if task.isRunning {task.terminate()}
                    break
                }
                Thread.sleep(forTimeInterval:0.25)
                let now=ProcessInfo.processInfo.systemUptime,elapsed=now-last
                let count=(try? length(part)) ?? previous
                if elapsed>=0.5 {
                    let current=Double(max(0,count-previous))/elapsed
                    rate=current==0 || rate==0 ? current:0.65*rate+0.35*current
                    previous=count;last=now
                }
                report(count,rate)
            }
            task.waitUntilExit()
            try check()
            let count=try length(part)
            if interrupted || count>=Self.total {continue}
            let code=task.terminationStatus
            if retries>=2 {throw DiskError("下载失败（curl "+String(code)+"），请检查更新代理与网络后重试。已保留下载进度。")}
            if offset>0 && code==33 {try fm.removeItem(at:part)}
            retries+=1
            report(try length(part))
            for _ in 0..<(retries*10) {
                try check()
                if state.paused {break}
                Thread.sleep(forTimeInterval:0.1)
            }
        }
    }
}
