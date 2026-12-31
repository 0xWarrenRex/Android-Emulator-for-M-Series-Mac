import SwiftUI
import AppKit
@main struct BioTests {
    static func main(){
        precondition(screenSleeping("interactiveState=INTERACTIVE_STATE_SLEEP"))
        precondition(screenSleeping("mAwake=false"))
        precondition(!screenSleeping("interactiveState=INTERACTIVE_STATE_AWAKE\nshowing=true"))
        precondition(storageCapGB("128G")==128 && storageCapGB("9999")==1024 && storageCapGB("0")==16)
        let request="Current operation: {[17] com.android.server.biometrics.sensors.fingerprint.aidl.FingerprintAuthenticationClient, proto=3, owner=local.orbit.test, cookie=42, requestId=1, userId=0}, State: 4"
        let valid=FingerRequest(request)
        precondition(valid?.owner=="local.orbit.test")
        precondition(valid==FingerRequest(request.replacingOccurrences(of:"State: 4",with:"State: 2")))
        precondition(valid != FingerRequest(request.replacingOccurrences(of:"cookie=42",with:"cookie=43")))
        precondition(FingerRequest("Current operation: null")==nil)
        precondition(FingerRequest(request.replacingOccurrences(of:"Authentication",with:"Enroll"))==nil)
        precondition(FingerRequest(request.replacingOccurrences(of:"Authentication",with:"Enroll").replacingOccurrences(of:"local.orbit.test",with:"com.android.settings"))?.enrolling==true)
        precondition(visibleApps(" * Task{a #4 type=standard A=1000:com.test U=0 visible=true mode=freeform}\n * Task{b #2 type=standard A=1000:other U=0 visible=false}")==["com.test"])
        precondition(cameraNames("Camera 'webcam2' is connected to device 'Camera'")==["webcam2":"Camera"])
        let vm=Player()
        let guardState=vm.bio
        guardState.locked=false
        guardState.protected=["com.test"]
        guardState.inspect("",focus:"com.test")
        precondition(guardState.locked)
        guardState.unlock()
        guardState.inspect("",focus:"com.test")
        precondition(!guardState.locked)
        guardState.inspect("",focus:"home")
        guardState.inspect("",focus:"com.test")
        precondition(guardState.locked)
        let ref=[Float(1)]+[Float](repeating:0,count:127)
        let other=[Float(0),1]+[Float](repeating:0,count:126)
        var challenge=FaceChallenge(reference:ref,direction:1)
        for _ in 0..<8 {precondition(challenge.receive(ref,yaw:0)==nil)}
        for yaw in [0,0,0.4,0,0,0] {precondition(challenge.receive(other,yaw:yaw)==nil)}
        for yaw in [0,0,0.4,0,0] {precondition(challenge.receive(ref,yaw:yaw)==nil)}
        precondition(challenge.receive(ref,yaw:0)==ref)
        print("OK: request binding, app relock, camera parsing, face challenge and mismatch rejection")
    }
}
