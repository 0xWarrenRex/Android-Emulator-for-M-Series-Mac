import Foundation
import Darwin

@main struct StorageTests {
    static func main()throws{
        let fm=FileManager.default
        let base=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
        let root=base+"/avd",disk=root+"/OrbitPlay.avd",script=base+"/mock.sh"
        try fm.createDirectory(atPath:disk,withIntermediateDirectories:true)
        defer{try? fm.removeItem(atPath:base)}
        func write(_ value:String,_ path:String)throws{try value.write(toFile:path,atomically:true,encoding:.utf8)}
        for name in ["userdata-qemu.img","userdata-qemu.img.qcow2","encryptionkey.img","encryptionkey.img.qcow2"] {
            try write("original",disk+"/"+name)
        }
        try write("disk.dataPartition.size=16G",disk+"/config.ini")
        let engine=VolumeEngine(base:base,root:root,script:script)
        do {try engine.checkSpace(1024,32);fatalError("accepted insufficient space")}
        catch {precondition(error.localizedDescription.contains("预留"))}
        func run(_ size:Int?)throws{try engine.run(target:size){_ in}}
        func rejects(_ size:Int?,_ reason:String){
            do {try run(size);fatalError("accepted invalid transaction")}
            catch {precondition(error.localizedDescription.contains(reason),error.localizedDescription)}
        }
        rejects(16,"只能扩大");rejects(8,"只能扩大");rejects(1025,"只能扩大");rejects(nil,"没有恢复点")
        let lock=open(base+"/device.lock",O_RDWR)
        precondition(flock(lock,LOCK_EX|LOCK_NB)==0)
        rejects(32,"设备忙");close(lock)
        let marker=disk+"/hardware-qemu.ini.lock"
        try write("",marker);rejects(32,"仍在使用");try fm.removeItem(atPath:marker)
        try write("echo changed > \"$2/OrbitPlay.avd/userdata-qemu.img\"\nexit 1",script)
        rejects(32,"未通过验证")
        let original=try String(contentsOfFile:disk+"/userdata-qemu.img",encoding:.utf8)
        precondition(original=="original" && engine.recovery==nil)
        try write("exit 0",script)
        rejects(32,"未通过验证")
        try write("touch \"$2/verified\"",script)
        try run(32);precondition(engine.capacity==32)
        try run(nil);precondition(engine.capacity==16)
        try run(nil);precondition(engine.capacity==32)
        print("OK: size limits, exclusive lock, active disk, failed clone verification, commit, rollback and return")
    }
}
