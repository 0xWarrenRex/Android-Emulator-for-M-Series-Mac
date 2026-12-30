import SwiftUI
import Combine
import AppKit

let home=NSHomeDirectory()+"/Library/Application Support/Orbit15"
let assets=Bundle.main.resourcePath!
let logURL=URL(fileURLWithPath:home+"/play.log")
let tasks=DispatchQueue(label:"play.commands",qos:.userInitiated)
func device(_ arguments:String...) -> String { command(arguments) }
func command(_ arguments:[String])->String {
    let task=Process(), pipe=Pipe()
    task.executableURL=URL(fileURLWithPath:home+"/sdk/platform-tools/adb")
    task.arguments=["-s","emulator-5582"]+arguments
    task.standardOutput=pipe
    task.standardError=pipe
    do {
        try task.run()
        let bytes=pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return String(decoding:bytes,as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines)
    } catch {return error.localizedDescription}
}
func owned()->Bool { device("emu","avd","name").split(whereSeparator:{$0.isNewline}).first=="OrbitPlay" }
func install(_ urls:[String])->String {
    command([urls.count>1 ? "install-multiple":"install","--no-incremental","-r"]+urls)
}

final class Stream:ObservableObject {
    @Published var image:CGImage?
    var process:Process?
    var input:FileHandle?
    var count=0
    var signal=DispatchSemaphore(value:1)
    var started=false
    func connect(){
        guard !started else{return}
        started=true
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("orbit-"+UUID().uuidString)
        let fd=open(url.path,O_CREAT|O_EXCL|O_RDWR,0o600)
        let capacity=1080*1920*4
        guard fd>=0 else {started=false;return}
        defer {close(fd)}
        guard ftruncate(fd,off_t(capacity))==0,let raw=mmap(nil,capacity,PROT_READ,MAP_SHARED,fd,0),raw != MAP_FAILED else {started=false;try? FileManager.default.removeItem(at:url);return}
        let p=Process(),out=Pipe(),inbox=Pipe()
        p.executableURL=Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("OrbitLink")
        p.arguments=[url.absoluteString]
        p.standardInput=inbox
        p.standardOutput=out
        FileManager.default.createFile(atPath:home+"/link.log",contents:nil)
        if let log=try? FileHandle(forWritingTo:URL(fileURLWithPath:home+"/link.log")){
            try? log.truncate(atOffset:0)
            p.standardError=log
        }
        do {try p.run()} catch {started=false;munmap(raw,capacity);try? FileManager.default.removeItem(at:url);return}
        process=p
        input=inbox.fileHandleForWriting
        let address=Int(bitPattern:raw)
        DispatchQueue.global(qos:.userInteractive).async { [self] in
            let memory=UnsafeMutableRawPointer(bitPattern:address)!
            let source=out.fileHandleForReading
            var remainder=Data()
            while true {
                let chunk=source.availableData
                if chunk.isEmpty {break}
                remainder.append(chunk)
                guard let end=remainder.lastIndex(of:10) else {continue}
                let lines=String(decoding:remainder[...end],as:UTF8.self)
                remainder.removeSubrange(...end)
                guard let dims=lines.split(separator:"\n").last?.split(separator:" ").compactMap({Int($0)}),
                    dims.count==4,dims[0]>0,dims[1]>0,dims[0]<=1920,dims[1]<=1920,
                    dims[0]*dims[1]*4<=capacity,signal.wait(timeout:.now()) == .success else {continue}
                let w=dims[0],h=dims[1]
                let copy=Data(bytes:memory,count:w*h*4)
                let frame=CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.noneSkipLast.rawValue),provider:CGDataProvider(data:copy as CFData)!,decode:nil,shouldInterpolate:true,intent:.defaultIntent)
                DispatchQueue.main.async { [self] in
                    if process===p {image=frame;count+=1}
                    signal.signal()
                }
            }
            munmap(memory,capacity)
            try? FileManager.default.removeItem(at:url)
            DispatchQueue.main.async { [self] in
                if process===p {started=false;input=nil;process=nil;image=nil}
            }
        }
    }
    func send(_ line:String){
        guard process?.isRunning==true,let pipe=input else{return}
        try? pipe.write(contentsOf:Data((line+"\n").utf8))
    }
    func disconnect(){
        if process?.isRunning==true {process?.terminate()}
        try? input?.close()
        input=nil;process=nil;image=nil;started=false
    }
}
