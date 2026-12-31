import Foundation
import Darwin

struct DiskError:LocalizedError {
    let message:String
    init(_ value:String){message=value}
    var errorDescription:String? {message}
}

// Maintenance only boots a disposable clone. One atomic directory exchange
// commits it and leaves the complete previous generation in the recovery slot.
struct VolumeEngine {
    let base:String
    let root:String
    let script:String
    private let fm=FileManager.default
    var current:String {root+"/OrbitPlay.avd"}
    var capacity:Int {
        if let value=try? String(contentsOfFile:current+"/orbit-capacity",encoding:.utf8),
           let size=Int(value.trimmingCharacters(in:.whitespacesAndNewlines)),(16...1024).contains(size) {return size}
        if let text=try? String(contentsOfFile:current+"/config.ini",encoding:.utf8),
           let line=text.split(separator:"\n").first(where:{$0.hasPrefix("disk.dataPartition.size")}),
           let value=line.split(separator:"=").last {
            let field=value.trimmingCharacters(in:.whitespaces).uppercased()
            if field.hasSuffix("G"),let n=Int(field.dropLast()){return n}
            if let bytes=Int(field){return bytes/1073741824}
        }
        return 0
    }
    var recovery:String? {
        let names=(try? fm.contentsOfDirectory(atPath:root)) ?? []
        return names.filter{$0.hasPrefix("Recovery-") && fm.fileExists(atPath:root+"/"+$0+"/OrbitPlay.avd/config.ini")}.sorted().last.map{root+"/"+$0+"/OrbitPlay.avd"}
    }
    var cached:Bool {fm.fileExists(atPath:base+"/maintenance/arm64-v8a-35_r09.zip")}
    func minimumSpace(_ size:Int)->Int64 {Int64((cached ? 9:11)+size/32)}
    func checkSpace(_ bytes:Int64,_ size:Int)throws {
        let minimum=minimumSpace(size)
        guard bytes>=minimum*1073741824 else{throw DiskError("请在 Mac 上至少预留 "+String(minimum)+" GB 空间")}
    }
    func validate(_ dir:String)throws{
        for name in ["","/config.ini","/userdata-qemu.img","/userdata-qemu.img.qcow2","/encryptionkey.img","/encryptionkey.img.qcow2"] {
            let attributes=try fm.attributesOfItem(atPath:dir+name)
            guard attributes[.type] as? FileAttributeType == (name.isEmpty ? .typeDirectory:.typeRegular) else{throw DiskError("数据盘文件异常")}
        }
        guard !fm.fileExists(atPath:dir+"/hardware-qemu.ini.lock") else{throw DiskError("设备仍在使用，请完全关机后重试")}
        guard let files=fm.enumerator(atPath:dir) else{throw DiskError("无法检查数据盘")}
        for case let file as String in files {
            let attrs=try fm.attributesOfItem(atPath:dir+"/"+file)
            if attrs[.type] as? FileAttributeType == .typeSymbolicLink {throw DiskError("数据盘包含外部链接，已停止")}
        }
    }
    func run(target:Int?,prepare:()throws->Void = {},report:@escaping (String)->Void)throws {
        let lockFD=open(base+"/device.lock",O_CREAT|O_RDWR|O_NOFOLLOW,0o600)
        guard lockFD>=0 else{throw DiskError("无法锁定设备")}
        defer{close(lockFD)}
        guard flock(lockFD,LOCK_EX|LOCK_NB)==0 else{throw DiskError("设备忙，请先关机")}
        try validate(current)
        if target==nil {
            guard let prior=recovery else{throw DiskError("没有恢复点")}
            try validate(prior)
            try swap(prior)
            return
        }
        guard let size=target,(16...1024).contains(size),capacity>0,size>capacity else{throw DiskError("只能扩大现有容量")}
        let free=(try fm.attributesOfFileSystem(forPath:root)[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
        try checkSpace(free,size)
        try prepare()
        let id=UUID().uuidString
        let staging=root+"/.growing-"+id
        let saved=root+"/Recovery-"+String(Int(Date().timeIntervalSince1970))+"-"+id
        try fm.createDirectory(atPath:staging,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        let copy=staging+"/OrbitPlay.avd"
        var cleanup:String?=staging
        defer{if let path=cleanup {try? fm.removeItem(atPath:path)}}
        report("正在创建本地写时复制副本…")
        guard clonefile(current,copy,0)==0 else{throw DiskError("创建副本失败，请确认使用 APFS 并检查磁盘空间")}
        // Regenerate host-specific paths for the clone, never reuse source paths.
        for name in ["hardware-qemu.ini","emu-launch-params.txt"] {
            if fm.fileExists(atPath:copy+"/"+name){try fm.removeItem(atPath:copy+"/"+name)}
        }
        let task=Process(),pipe=Pipe()
        task.executableURL=URL(fileURLWithPath:"/bin/bash")
        task.arguments=[script,base,staging,String(size)]
        task.standardOutput=pipe
        task.standardError=FileHandle.nullDevice
        try task.run()
        var message="扩容未通过验证，原设备保持不变"
        while true {
            let data=pipe.fileHandleForReading.availableData
            if data.isEmpty {break}
            for line in String(decoding:data,as:UTF8.self).split(separator:"\n") {
                if line.hasPrefix("ERROR "){message=String(line.dropFirst(6))}
                if line.hasPrefix("STEP "){report(String(line.dropFirst(5)))}
            }
        }
        task.waitUntilExit()
        guard task.terminationStatus==0,fm.fileExists(atPath:staging+"/verified") else{throw DiskError(message)}
        try validate(current)
        try validate(copy)
        try String(size).write(toFile:copy+"/orbit-capacity",atomically:true,encoding:.utf8)
        for file in try fm.contentsOfDirectory(atPath:staging) where file != "OrbitPlay.avd" {
            try fm.removeItem(atPath:staging+"/"+file)
        }
        try fm.moveItem(atPath:staging,toPath:saved)
        cleanup=saved
        try swap(saved+"/OrbitPlay.avd")
        cleanup=nil
    }
    private func swap(_ other:String)throws{
        guard renamex_np(current,other,UInt32(RENAME_SWAP))==0 else{throw DiskError("无法原子切换，原设备保持不变")}
    }
}
