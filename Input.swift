import SwiftUI
extension Player {
    func save(){config.set(try? JSONEncoder().encode(layout),forKey:profile)}
    func touch(_ id:Int,_ point:CGPoint,_ down:Bool){
        guard let image=stream.image else{return}
        var x=point.x,y=point.y
        switch rotation {
        case 1:(x,y)=(1-y,x)
        case 2:(x,y)=(1-x,1-y)
        case 3:(x,y)=(y,1-x)
        default:break
        }
        let a=Int(min(1,max(0,x))*CGFloat(image.width-1)),b=Int(min(1,max(0,y))*CGFloat(image.height-1))
        stream.send("T \(id) \(a) \(b) \(down ? 600:0)")
        fingers[id]=down ? point:nil
    }
    func releaseAll(){
        for (i,pt) in fingers {touch(i,pt,false)}
        for code in hardware {stream.send("K \(code) 1")}
        hardware.removeAll();keys.removeAll();held.removeAll();fingers.removeAll();pointerDown=false
    }
    func handleModifier(_ code:UInt16,_ flags:NSEvent.ModifierFlags){
        let flag:NSEvent.ModifierFlags
        switch code {
        case 56,60: flag = .shift
        case 58,61: flag = .option
        case 59,62: flag = .control
        case 57: flag = .capsLock
        default: return
        }
        let down=flags.contains(flag)
        if down {hardware.insert(code)} else {hardware.remove(code)}
        stream.send("K \(code) \(down ? 0:1)")
    }
    func handle(_ code:UInt16,_ key:String,_ down:Bool,_ repeated:Bool){
        if !locked,layout.enabled,let center=layout.points[stick],directions.contains(key) {
            if repeated {return}
            if down {keys.insert(key)}else{keys.remove(key)}
            if keys.isEmpty {if let point=fingers[1]{touch(1,point,false)};return}
            if fingers[1]==nil{touch(1,center,true)}
            let dx=Double((keys.contains("D") ? 1:0)-(keys.contains("A") ? 1:0))
            let dy=Double((keys.contains("S") ? 1:0)-(keys.contains("W") ? 1:0))
            let ratio=rotation%2==0 ? 9.0/16:16.0/9
            let distance=layout.radius/max(1,hypot(dx,dy))
            touch(1,CGPoint(x:center.x+dx*distance/max(1,ratio),y:center.y+dy*distance*min(1,ratio)),true)
        }else if !locked,layout.enabled,let point=layout.points[key] {
            if repeated {return}
            if down {
                if let slot=(2...9).first(where:{fingers[$0]==nil}){held[key]=slot;touch(slot,point,true)}
            }else if let slot=held.removeValue(forKey:key){touch(slot,point,false)}
        }else{
            if down{hardware.insert(code)}else{hardware.remove(code)}
            stream.send("K \(code) \(down ? 0:1)")
        }
    }
    func place(_ point:CGPoint){
        if selection==stick {for key in directions {layout.points[key]=nil}}
        if directions.contains(selection){layout.points[stick]=nil}
        layout.points[selection]=point;layout.enabled=true;save()
    }
}
