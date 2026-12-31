import Foundation
// Run with an isolated cache containing a copy of the pinned SDK zip as .part,
// and a test HTTP CONNECT proxy. Only the temporary copy is truncated.
@main struct TransferTests {
    static func main()throws {
        let args=CommandLine.arguments
        guard args.count==3 else{throw DiskError("Expected test directory and proxy")}
        let root=URL(fileURLWithPath:args[1]).resolvingSymlinksInPath()
        guard root.path.hasPrefix(FileManager.default.temporaryDirectory.resolvingSymlinksInPath().path+"/") else{throw DiskError("Use a temporary directory")}
        let file=root.appendingPathComponent("maintenance/"+ImageTransfer.name)
        let part=file.appendingPathExtension("part")
        let handle=try FileHandle(forWritingTo:part)
        let start=ImageTransfer.total-48*1024*1024
        try handle.truncate(atOffset:UInt64(start));try handle.close()
        var source=SourceConfig()
        source.proxy=args[2];source.prefix="https://example.invalid/"
        let explicit=try source.proxyArguments()
        precondition(explicit==["--noproxy","","--proxy",args[2]])
        source.direct=true
        let direct=try source.proxyArguments()
        precondition(direct==["--noproxy","*"])
        source.direct=false
        let job=ImageTransfer()
        var phase=0
        do {
            try job.fetch(base:root.path,source:source,status:{print($0)}){event in
                guard let p=event else{return}
                precondition(p.route=="更新代理" && p.bytes>=start)
                if phase==0 && p.speed>0 {
                    print("pause",p.detail);phase=1;job.toggle()
                }else if phase==1 && p.paused {
                    print("resume",p.detail);phase=2;job.toggle()
                }else if phase==2 && p.speed>0 && !p.paused {
                    print("cancel",p.detail);phase=3;job.cancel()
                }
            }
            throw DiskError("Cancellation failed")
        }catch where phase==3 && error.localizedDescription.contains("已取消") {}
        let checkpoint=try FileManager.default.attributesOfItem(atPath:part.path)[.size] as! NSNumber
        precondition(checkpoint.int64Value>start && checkpoint.int64Value<ImageTransfer.total)
        var updates=0
        try ImageTransfer().fetch(base:root.path,source:source,status:{print($0)}){event in
            guard let p=event else{return}
            precondition(p.bytes>=checkpoint.int64Value)
            updates+=1
            if updates%5==0 {print("live",p.detail)}
        }
        let hash=try Release.hash(file)
        precondition(hash==ImageTransfer.digest && updates>2 && !FileManager.default.fileExists(atPath:part.path))
        print("OK: proxy, direct override, pause/resume, cancellation, restart at",checkpoint,"SHA-256",hash)
    }
}
