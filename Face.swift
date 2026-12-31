import Foundation
import LocalAuthentication
import Security
import AVFoundation
import CoreML
import Vision
import CoreImage

enum FaceVault {
    static let query:[String:Any]=[
        kSecClass as String:kSecClassGenericPassword,
        kSecAttrService as String:"local.orbit.play15.face",
        kSecAttrAccount as String:"sface-1",
        kSecAttrSynchronizable as String:false
    ]
    static func read()->[Float]? {
        var q=query
        q[kSecReturnData as String]=true
        var value:CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary,&value)==errSecSuccess,
              let bytes=value as? Data,let vector=try? JSONDecoder().decode([Float].self,from:bytes),
              vector.count==128 else{return nil}
        return vector
    }
    static func store(_ vector:[Float])->Bool {
        guard vector.count==128,let bytes=try? JSONEncoder().encode(vector) else{return false}
        var q=query
        q[kSecValueData as String]=bytes
        q[kSecAttrAccessible as String]=kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status=SecItemAdd(q as CFDictionary,nil)
        if status==errSecDuplicateItem {
            return SecItemUpdate(query as CFDictionary,[kSecValueData as String:bytes] as CFDictionary)==errSecSuccess
        }
        return status==errSecSuccess
    }
    static func remove()->Bool {
        let status=SecItemDelete(query as CFDictionary)
        return status==errSecSuccess || status==errSecItemNotFound
    }
}

struct FaceChallenge {
    let reference:[Float]?
    let direction:Double
    var samples=[[Float]]()
    var turned=false
    var instruction:String {
        if samples.count<2 {return "请正对摄像头，保持一张脸在画面中央"}
        if !turned {return direction>0 ? "请向左缓慢转头，未响应时换另一侧":"请向右缓慢转头，未响应时换另一侧"}
        return "请转回正面并保持不动"
    }
    static func similarity(_ a:[Float],_ b:[Float])->Float {
        guard a.count==128,b.count==128 else{return -1}
        return zip(a,b).reduce(Float(0)){$0+$1.0*$1.1}
    }
    mutating func receive(_ vector:[Float],yaw:Double)->[Float]? {
        guard vector.count==128,yaw.isFinite,vector.allSatisfy({$0.isFinite}) else{reset();return nil}
        if let ref=reference,Self.similarity(ref,vector)<(abs(yaw)>0.19 ? 0.40:0.55) {reset();return nil}
        if let first=samples.first,Self.similarity(first,vector)<0.42 {reset();return nil}
        if samples.count<2 {
            if abs(yaw)<0.16 {samples.append(vector)}
        }else if !turned {
            if yaw*direction>0.24 && abs(yaw)<0.67 {turned=true}
        }else if abs(yaw)<0.16 {
            samples.append(vector)
            if samples.count>=5 {
                let sum=(0..<128).map{i in samples.reduce(Float(0)){$0+$1[i]}}
                let norm=sqrt(sum.reduce(Float(0)){$0+$1*$1})
                guard norm>0 else{return nil}
                return sum.map{$0/norm}
            }
        }
        return nil
    }
    mutating func reset(){samples=[];turned=false}
}

final class FaceScan:NSObject,AVCaptureVideoDataOutputSampleBufferDelegate {
    let queue=DispatchQueue(label:"orbit.local.face",qos:.userInitiated)
    private let session=AVCaptureSession()
    private let context=CIContext(options:[.cacheIntermediates:false])
    private var model:MLModel?
    private var last=Date.distantPast
    private var challenge:FaceChallenge
    private var ended=false
    private let progress:(String)->Void
    private let completion:([Float]?,String)->Void
    init(reference:[Float]?,progress:@escaping(String)->Void,completion:@escaping([Float]?,String)->Void){
        self.challenge=FaceChallenge(reference:reference,direction:Bool.random() ? 1:-1)
        self.progress=progress;self.completion=completion
    }
    func start(){
        AVCaptureDevice.requestAccess(for:.video){[weak self] granted in
            guard let self=self else{return}
            self.queue.async{ [self] in
                guard !self.ended else{return}
                guard granted else{self.finish(nil,"请在系统设置中允许 安卓模拟器 for M系列 Mac 使用摄像头");return}
                do {
                    guard let cam=AVCaptureDevice.default(.builtInWideAngleCamera,for:.video,position:.unspecified),
                          let url=Bundle.main.url(forResource:"SFace",withExtension:"mlmodelc") else{throw UpdateError("需要内置摄像头和本地人脸模型")}
                    self.model=try MLModel(contentsOf:url)
                    let input=try AVCaptureDeviceInput(device:cam)
                    let output=AVCaptureVideoDataOutput()
                    output.alwaysDiscardsLateVideoFrames=true
                    output.videoSettings=[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA]
                    output.setSampleBufferDelegate(self,queue:self.queue)
                    if self.session.canSetSessionPreset(.hd1280x720){self.session.sessionPreset = .hd1280x720}
                    guard self.session.canAddInput(input),self.session.canAddOutput(output) else{throw UpdateError("摄像头不可用")}
                    self.session.addInput(input);self.session.addOutput(output)
                    self.session.startRunning()
                    self.progress(self.challenge.instruction)
                    self.queue.asyncAfter(deadline:.now()+20){[weak self] in self?.finish(nil,"未能验证，请重试或使用 Mac 验证")}
                }catch{self.finish(nil,"无法启动本地人脸检测，请检查内置摄像头与权限")}
            }
        }
    }
    func cancel(){queue.async{self.finish(nil,"已取消")}}
    private func finish(_ result:[Float]?,_ message:String){
        guard !ended else{return}
        ended=true
        if session.isRunning{session.stopRunning()}
        completion(result,message)
    }
    func captureOutput(_ output:AVCaptureOutput,didOutput sample:CMSampleBuffer,from connection:AVCaptureConnection){
        guard !ended,Date().timeIntervalSince(last)>0.16,let pixels=CMSampleBufferGetImageBuffer(sample) else{return}
        last=Date()
        autoreleasepool{
            do {
                let req=VNDetectFaceLandmarksRequest()
                try VNImageRequestHandler(cvPixelBuffer:pixels,orientation:.up,options:[:]).perform([req])
                guard let faces=req.results,faces.count==1,let face=faces.first,face.boundingBox.height>0.22,
                      let lm=face.landmarks,let l=lm.leftEye,let r=lm.rightEye,l.pointCount>0,r.pointCount>0,
                      let yaw=face.yaw?.doubleValue else{
                    challenge.reset();progress("请靠近摄像头，确保只有一张脸且光线充足");return
                }
                let size=CGSize(width:CVPixelBufferGetWidth(pixels),height:CVPixelBufferGetHeight(pixels))
                func center(_ region:VNFaceLandmarkRegion2D)->CGPoint{
                    let points=region.pointsInImage(imageSize:size)
                    let n=CGFloat(points.count)
                    return CGPoint(x:points.reduce(CGFloat(0)){$0+$1.x}/n,y:points.reduce(CGFloat(0)){$0+$1.y}/n)
                }
                let eyes=[center(l),center(r)].sorted{$0.x<$1.x}
                let dx=eyes[1].x-eyes[0].x,dy=eyes[1].y-eyes[0].y
                guard hypot(dx,dy)>30,abs(yaw)<0.68 else{challenge.reset();progress("请靠近一点或减少转头幅度");return}
                let t=CGAffineTransform(translationX:38.3,y:60.3).rotated(by:-atan2(dy,dx))
                    .scaledBy(x:35.24/hypot(dx,dy),y:35.24/hypot(dx,dy)).translatedBy(x:-eyes[0].x,y:-eyes[0].y)
                let image=CIImage(cvPixelBuffer:pixels).transformed(by:t)
                var target:CVPixelBuffer?
                guard CVPixelBufferCreate(nil,112,112,kCVPixelFormatType_32BGRA,[kCVPixelBufferIOSurfacePropertiesKey:[:]] as CFDictionary,&target)==kCVReturnSuccess,let buf=target else{return}
                context.render(image,to:buf,bounds:CGRect(x:0,y:0,width:112,height:112),colorSpace:CGColorSpaceCreateDeviceRGB())
                let features=try MLDictionaryFeatureProvider(dictionary:["data":MLFeatureValue(pixelBuffer:buf)])
                guard let values=try model?.prediction(from:features).featureValue(for:"fc1")?.multiArrayValue,values.count==128 else{throw UpdateError("模型输出异常")}
                let raw=(0..<128).map{values[$0].floatValue}
                let norm=sqrt(raw.reduce(Float(0)){$0+$1*$1})
                guard norm.isFinite,norm>0 else{return}
                if let result=challenge.receive(raw.map{$0/norm},yaw:yaw) {finish(result,"验证完成")}
                else {progress(challenge.instruction)}
            }catch{finish(nil,"本地人脸处理失败，可改用 Mac 验证")}
        }
    }
}
