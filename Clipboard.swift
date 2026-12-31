import AppKit

extension Player {
    var pasteAvailable:Bool {ready && !bio.locked && !bio.panel && !updating && !library && !settings && !choosing && !editing && !pasting && stream.started}
    func pasteFromMac(clipboardOnly:Bool=false) {
        guard pasteAvailable else{return}
        let board=NSPasteboard.general
        guard let text=board.string(forType:.string) ?? board.string(forType:.URL),!text.isEmpty else{
            alert("Mac 剪贴板里没有可粘贴的文字");return
        }
        guard text.utf8.count<=256*1024,!text.utf8.contains(0) else{
            alert("请分段复制纯文本，每段最多 256 KB，不含空字符");return
        }
        let window=NSApp.keyWindow
        pasting=true
        let target=package
        // Pass UTF-8 through a private pipe. Never put clipboard text on the command line.
        DispatchQueue.global(qos:.userInitiated).async {
            let proc=Process(),pipe=Pipe()
            proc.executableURL=Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("OrbitLink")
            proc.arguments=["--clipboard"]
            proc.standardInput=pipe
            proc.standardOutput=FileHandle.nullDevice
            proc.standardError=FileHandle.nullDevice
            var synced=false
            do {
                try proc.run()
                defer {try? pipe.fileHandleForWriting.close()}
                try pipe.fileHandleForWriting.write(contentsOf:Data(text.utf8))
                try pipe.fileHandleForWriting.close()
                proc.waitUntilExit()
                synced=proc.terminationStatus==0
            } catch {if proc.isRunning {proc.terminate()}}
            guard synced else{
                DispatchQueue.main.async {self.pasting=false;self.alert("剪贴板未连接，请等安卓启动后重试")}
                return
            }
            let safeToPaste=DispatchQueue.main.sync {
                !clipboardOnly && !self.bio.locked && self.ready && !self.library && !self.settings && !self.choosing && !self.editing && self.package==target && window?.isKeyWindow==true && window?.attachedSheet==nil
            }
            if safeToPaste {
                let result=device("shell","input","keyevent","279")
                DispatchQueue.main.async {
                    self.pasting=false
                    if !result.isEmpty {self.alert("文字已复制到安卓，请长按输入框粘贴")}
                }
            }else{
                DispatchQueue.main.async {self.pasting=false;self.alert("已复制到安卓剪贴板，长按输入框即可粘贴")}
            }
        }
    }
}
