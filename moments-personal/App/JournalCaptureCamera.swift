import SwiftUI
import UIKit
import AVFoundation
import ImageIO

extension JournalCameraAspect {
    func staticData(_ bytes:Data)throws->Data {
        guard let image=UIImage(data:bytes),image.size.width>0,image.size.height>0,
              let window=window(source:Double(image.size.width/image.size.height)) else{throw PersonalStorageError.invalid}
        if abs(window.width-1)<0.002 && abs(window.height-1)<0.002 {return bytes}
        let w=image.size.width*image.scale,h=image.size.height*image.scale
        guard w*h<=48_000_000 else{throw PersonalStorageError.invalid}
        let size=CGSize(width:max(1,floor(w*window.width)),height:max(1,floor(h*window.height)))
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=true
        return UIGraphicsImageRenderer(size:size,format:format).jpegData(withCompressionQuality:0.96) { _ in
            image.draw(in:CGRect(x:-w*window.minX,y:-h*window.minY,width:w,height:h))
        }
    }
}

struct JournalCameraResult {
    let still:Data
    let movie:Data?
    let aspect:JournalCameraAspect
    let capturedAt:Date
}

private final class JournalCaptureProcessor:NSObject,AVCapturePhotoCaptureDelegate {
    let url:URL?
    let aspect:JournalCameraAspect
    let capturedAt=Date()
    let completion:(Result<JournalCameraResult,Error>)->Void
    private var still:Data?
    private var movie:Data?
    private var failure:Error?
    init(url:URL?,aspect:JournalCameraAspect,completion:@escaping(Result<JournalCameraResult,Error>)->Void) {
        self.url=url;self.aspect=aspect;self.completion=completion
    }
    func photoOutput(_ output:AVCapturePhotoOutput,didFinishProcessingPhoto photo:AVCapturePhoto,error:Error?) {
        if let error {failure=error;return}
        still=photo.fileDataRepresentation()
    }
    func photoOutput(_ output:AVCapturePhotoOutput,didFinishProcessingLivePhotoToMovieFileAt outputFileURL:URL,duration:CMTime,photoDisplayTime:CMTime,resolvedSettings:AVCaptureResolvedPhotoSettings,error:Error?) {
        defer {try? FileManager.default.removeItem(at:outputFileURL)}
        if let error {failure=error;return}
        do {
            let size=try outputFileURL.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
            guard (24...40_000_000).contains(size),duration.seconds.isFinite,duration.seconds>0,duration.seconds<=10 else{throw PersonalStorageError.invalid}
            let data=try Data(contentsOf:outputFileURL)
            guard PaperBackgroundAsset.validMovie(data) else{throw PersonalStorageError.invalid}
            movie=data
        } catch {failure=error}
    }
    func discardTemporaryMovie() {if let url {try? FileManager.default.removeItem(at:url)}}
    func photoOutput(_ output:AVCapturePhotoOutput,didFinishCaptureFor resolvedSettings:AVCaptureResolvedPhotoSettings,error:Error?) {
        defer {if let url {try? FileManager.default.removeItem(at:url)}}
        if let error=error ?? failure {completion(.failure(error));return}
        guard let still,still.count<=40_000_000,(url==nil || movie != nil) else{completion(.failure(PersonalStorageError.invalid));return}
        completion(.success(JournalCameraResult(still:still,movie:movie,aspect:aspect,capturedAt:capturedAt)))
    }
}

/// Session and processor ownership stay on the serial queue. UI publication
/// is on the main queue, and cancelled presentations discard late captures.
private final class JournalCameraController:ObservableObject {
    let session=AVCaptureSession()
    private let output=AVCapturePhotoOutput()
    private let queue=DispatchQueue(label:"moments.camera.session")
    private var video:AVCaptureDeviceInput?
    private var audio:AVCaptureDeviceInput?
    private var processor:JournalCaptureProcessor?
    private var generation=0
    // Main-queue presentation epoch fences callbacks already dispatched by
    // the session queue when the full-screen camera is dismissed.
    private var presentationEpoch=UUID()
    /// Owned exclusively by the serial session queue. Interruption recovery
    /// must never restart a camera after its presentation has been dismissed.
    private var wantsRunning=false
    private var observers:[NSObjectProtocol]=[]
    @Published private(set) var ready=false
    @Published private(set) var busy=false
    @Published private(set) var live=false
    @Published private(set) var front=false
    @Published var error:String?
    init() {
        let center=NotificationCenter.default
        observers.append(center.addObserver(forName:AVCaptureSession.wasInterruptedNotification,object:session,queue:nil){[weak self] _ in
            guard let self else{return}
            self.queue.async {
                guard self.wantsRunning else{return}
                self.generation+=1;self.processor?.discardTemporaryMovie();self.processor=nil
                self.disableLiveCapture()
                DispatchQueue.main.async {
                    self.ready=false;self.live=false;self.busy=false
                    self.error="Camera temporarily unavailable. It will resume when the interruption ends."
                }
            }
        })
        observers.append(center.addObserver(forName:AVCaptureSession.interruptionEndedNotification,object:session,queue:nil){[weak self] _ in
            guard let self else{return}
            self.queue.async {
                guard self.wantsRunning else{return}
                if !self.session.isRunning {self.session.startRunning()}
                let resumed=self.session.isRunning
                DispatchQueue.main.async {
                    self.ready=resumed;self.live=false;self.busy=false
                    self.error=resumed ? nil:"Camera could not resume. Retry or choose a photo."
                }
            }
        })
        observers.append(center.addObserver(forName:AVCaptureSession.runtimeErrorNotification,object:session,queue:nil){[weak self] note in
            guard let self else{return}
            let detail=(note.userInfo?[AVCaptureSessionErrorKey] as? NSError)?.localizedDescription
            self.queue.async {
                guard self.wantsRunning else{return}
                self.generation+=1;self.processor?.discardTemporaryMovie();self.processor=nil
                self.disableLiveCapture()
                if self.session.isRunning {self.session.stopRunning()}
                self.session.startRunning()
                let resumed=self.session.isRunning
                DispatchQueue.main.async {
                    self.ready=resumed;self.live=false;self.busy=false
                    self.error=resumed ? nil:"Camera stopped unexpectedly. \(detail ?? "Retry or choose a photo.")"
                }
            }
        })
    }
    deinit {observers.forEach {NotificationCenter.default.removeObserver($0)}}
    private func disableLiveCapture() {
        session.beginConfiguration()
        if session.outputs.contains(where:{$0 === output}) {output.isLivePhotoCaptureEnabled=false}
        if let input=audio {session.removeInput(input);audio=nil}
        session.commitConfiguration()
    }
    func start() {
        let presentation=presentationEpoch
        queue.async {
            if self.wantsRunning,self.session.isRunning,self.processor != nil {return}
            self.wantsRunning=true
            self.generation+=1
            do {
                if self.video==nil {
                    self.session.beginConfiguration()
                    self.session.sessionPreset = .photo
                    do {
                        try self.installVideo(.back)
                        guard self.session.canAddOutput(self.output) else{throw PersonalStorageError.unavailable}
                        self.session.addOutput(self.output)
                        self.session.commitConfiguration()
                    } catch {if let input=self.video {self.session.removeInput(input);self.video=nil};self.session.commitConfiguration();throw error}
                }
                if !self.session.isRunning {self.session.startRunning()}
                let running=self.session.isRunning
                let front=self.video?.device.position == .front
                DispatchQueue.main.async {
                    guard self.presentationEpoch==presentation else{return}
                    self.ready=running;self.front=front
                    self.error=running ? nil:"Camera unavailable. Choose a photo instead."
                }
            } catch {DispatchQueue.main.async {
                guard self.presentationEpoch==presentation else{return}
                self.ready=false;self.error="Camera unavailable. Choose a photo instead."
            }}
        }
    }
    private func installVideo(_ position:AVCaptureDevice.Position)throws {
        guard let device=AVCaptureDevice.default(.builtInWideAngleCamera,for:.video,position:position) else{throw PersonalStorageError.unavailable}
        let input=try AVCaptureDeviceInput(device:device),old=video
        if let old {session.removeInput(old)}
        guard session.canAddInput(input) else {
            if let old,session.canAddInput(old){session.addInput(old);video=old}
            else {video=nil}
            throw PersonalStorageError.unavailable
        }
        session.addInput(input);video=input
    }
    func adjust(zoom:CGFloat?=nil,bias:Float?=nil) {
        guard ready,!busy else{return}
        queue.async {
            guard self.wantsRunning,self.processor==nil,let device=self.video?.device else{return}
            do {
                try device.lockForConfiguration()
                defer {device.unlockForConfiguration()}
                if let zoom,zoom.isFinite {
                    device.videoZoomFactor=max(device.minAvailableVideoZoomFactor,min(device.maxAvailableVideoZoomFactor,zoom))
                }
                if let bias,bias.isFinite,device.isExposureModeSupported(.continuousAutoExposure) {
                    device.setExposureTargetBias(max(device.minExposureTargetBias,min(device.maxExposureTargetBias,bias)),completionHandler:nil)
                }
            } catch {DispatchQueue.main.async {self.error=error.localizedDescription}}
        }
    }

    func flip() {
        guard ready,!busy else{return}
        busy=true
        queue.async {
            guard self.wantsRunning,self.session.isRunning else {DispatchQueue.main.async{self.busy=false};return}
            self.session.beginConfiguration()
            self.output.isLivePhotoCaptureEnabled=false
            if let input=self.audio {self.session.removeInput(input);self.audio=nil}
            var failed=false
            do {try self.installVideo(self.video?.device.position == .front ? .back:.front)}
            catch {failed=true}
            self.session.commitConfiguration()
            let isFront=self.video?.device.position == .front
            DispatchQueue.main.async {self.front=isFront;self.live=false;self.busy=false;if failed {self.error="Could not switch cameras."}}
        }
    }
    func toggleLive() {
        guard ready,!busy else{return}
        if live {
            busy=true
            queue.async {
                guard self.wantsRunning,self.session.isRunning else {DispatchQueue.main.async{self.busy=false};return}
                self.session.beginConfiguration()
                self.output.isLivePhotoCaptureEnabled=false
                if let input=self.audio {self.session.removeInput(input);self.audio=nil}
                self.session.commitConfiguration()
                DispatchQueue.main.async {self.live=false;self.busy=false}
            }
            return
        }
        busy=true
        let configure:(Bool)->Void={allowed in
            self.queue.async {
                guard self.wantsRunning,self.session.isRunning else{DispatchQueue.main.async{self.busy=false};return}
                if allowed,self.audio==nil,let mic=AVCaptureDevice.default(for:.audio),let input=try? AVCaptureDeviceInput(device:mic) {
                    self.session.beginConfiguration()
                    if self.session.canAddInput(input) {self.session.addInput(input);self.audio=input}
                    self.session.commitConfiguration()
                }
                let supported=allowed && self.audio != nil && self.output.isLivePhotoCaptureSupported
                self.output.isLivePhotoCaptureEnabled=supported
                if !supported,let input=self.audio {self.session.beginConfiguration();self.session.removeInput(input);self.audio=nil;self.session.commitConfiguration()}
                DispatchQueue.main.async {
                    self.live=supported;self.busy=false
                    if !supported {self.error=allowed ? "Live Photo is not supported on this camera. Still photos remain available." : "Microphone access is off. Still photos remain available."}
                }
            }
        }
        AVCaptureDevice.requestAccess(for:.audio,completionHandler:configure)
    }
    func shoot(aspect:JournalCameraAspect,completion:@escaping(JournalCameraResult)->Void) {
        guard ready,!busy else{return}
        busy=true;error=nil
        let wantsLive=live
        let presentation=presentationEpoch
        queue.async {
            guard self.wantsRunning,self.session.isRunning,self.processor==nil else {
                DispatchQueue.main.async{self.busy=false};return
            }
            let token=self.generation
            let settings=AVCapturePhotoSettings()
            if let connection=self.output.connection(with:.video) {
                if connection.isVideoRotationAngleSupported(90) {connection.videoRotationAngle = 90}
                if connection.isVideoMirroringSupported {
                    connection.automaticallyAdjustsVideoMirroring=false
                    connection.isVideoMirrored=self.video?.device.position == .front
                }
            }
            var url:URL?
            if wantsLive {
                guard self.output.isLivePhotoCaptureEnabled,!self.output.isLivePhotoCaptureSuspended else {
                    DispatchQueue.main.async {self.busy=false;self.error="Live Photo is not ready. Try again or switch to still."};return
                }
                url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("mov")
                settings.livePhotoMovieFileURL=url
            }
            let processor=JournalCaptureProcessor(url:url,aspect:aspect) { result in
                self.queue.async {
                    // Never release a newer processor when a cancelled capture
                    // finally calls its delegate on the old presentation.
                    guard token==self.generation,self.wantsRunning else{return}
                    self.processor=nil
                    DispatchQueue.main.async {
                        guard self.presentationEpoch==presentation else{return}
                        self.busy=false
                        switch result {
                        case .success(let shot):completion(shot)
                        case .failure:self.error="Capture failed. Try again."
                        }
                    }
                }
            }
            self.processor=processor
            self.output.capturePhoto(with:settings,delegate:processor)
        }
    }
    func stop() {
        presentationEpoch=UUID()
        ready=false;live=false;busy=false
        queue.async {
            self.wantsRunning=false
            self.generation+=1
            self.processor?.discardTemporaryMovie();self.processor=nil
            self.disableLiveCapture()
            if self.session.isRunning {self.session.stopRunning()}
        }
    }
}

private struct JournalCameraPreview:UIViewRepresentable {
    let session:AVCaptureSession
    let front:Bool
    final class Surface:UIView {
        override class var layerClass:AnyClass {AVCaptureVideoPreviewLayer.self}
        var preview:AVCaptureVideoPreviewLayer {layer as! AVCaptureVideoPreviewLayer}
    }
    func makeUIView(context:Context)->Surface {
        let view=Surface();view.preview.session=session;view.preview.videoGravity = .resizeAspectFill
        return view
    }
    func updateUIView(_ view:Surface,context:Context) {
        if let connection=view.preview.connection {
            if connection.isVideoRotationAngleSupported(90) {connection.videoRotationAngle = 90}
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring=false;connection.isVideoMirrored=front
            }
        }
    }
}

struct JournalCaptureCamera:View {
    let allowLive:Bool
    let onGallery:()->Void
    let onCancel:()->Void
    let onPhoto:(JournalCameraResult)->Void
    @StateObject private var controller=JournalCameraController()
    @State private var zoom:CGFloat=1
    @State private var exposure:Double=0
    @State private var aspect:JournalCameraAspect = .standard
    @Environment(\.scenePhase) private var phase
    var body:some View {
        GeometryReader {g in
            VStack(spacing:12) {
                HStack {
                    Button(action:onCancel){Image(systemName:"xmark").frame(width:48,height:48)}.accessibilityLabel("Cancel")
                    Spacer()
                    if allowLive {
                        Button {controller.toggleLive()} label:{
                            Label(controller.live ? "LIVE":"Live off",systemImage:controller.live ? "livephoto":"livephoto.slash")
                                .font(.caption.weight(.semibold)).frame(minHeight:44)
                        }.disabled(!controller.ready || controller.busy).accessibilityIdentifier("camera-live-toggle")
                    } else {Text("Photo").font(.caption)}
                    Spacer()
                    Button {controller.flip()} label:{Image(systemName:"arrow.triangle.2.circlepath.camera").frame(width:48,height:48)}
                        .disabled(!controller.ready || controller.busy).accessibilityLabel("Switch camera")
                }
                let available=max(1,g.size.height-206)
                let width=min(g.size.width,available*aspect.portraitRatio)
                JournalCameraPreview(session:controller.session,front:controller.front)
                    .frame(width:width,height:width/aspect.portraitRatio).clipped()
                    .contentShape(Rectangle())
                    .gesture(MagnifyGesture().onChanged{value in
                        controller.adjust(zoom:min(5,max(1,zoom*value.magnification)))
                    }.onEnded{value in
                        zoom=min(5,max(1,zoom*value.magnification))
                        controller.adjust(zoom:zoom)
                    })
                    .overlay(alignment:.bottom) {
                        if controller.ready {
                            HStack(spacing:10) {
                                Button {zoom=1;exposure=0;controller.adjust(zoom:1,bias:0)} label:{
                                    Text(String(format:"%.1f×",Double(zoom))).monospacedDigit().frame(minWidth:44,minHeight:44)
                                }
                                Image(systemName:"sun.max")
                                Slider(value:$exposure,in:-2...2,step:0.1)
                                    .accessibilityLabel(MomentL10n.text("Exposure"))
                                    .onChange(of:exposure){_,v in controller.adjust(bias:Float(v))}
                            }.font(.caption).padding(.horizontal,10).frame(maxWidth:240)
                                .background(.black.opacity(0.42),in:Capsule()).padding(8).disabled(controller.busy)
                        }
                    }
                    .onChange(of:controller.front){_,_ in zoom=1;exposure=0;controller.adjust(zoom:1,bias:0)}
                    .overlay {if !controller.ready {ProgressView().tint(.white)}}
                    .accessibilityIdentifier("camera-preview")
                HStack(spacing:24) {
                    ForEach(JournalCameraAspect.allCases,id:\.self){value in
                        Button(value.rawValue){aspect=value}
                            .font(.caption.weight(aspect==value ? .bold:.regular))
                            .foregroundStyle(aspect==value ? Color.yellow:Color.white)
                            .frame(minWidth:44,minHeight:44).disabled(controller.busy)
                            .accessibilityAddTraits(aspect==value ? .isSelected:[])
                    }
                }
                if let error=controller.error {
                    Text(error).font(.caption2).multilineTextAlignment(.center)
                    if !controller.ready {
                        Button("Retry camera"){controller.start()}
                            .font(.caption.weight(.medium)).frame(minHeight:44)
                            .accessibilityIdentifier("camera-retry")
                    }
                }
                Spacer(minLength:0)
                HStack {
                    Button(action:onGallery){Image(systemName:"photo.on.rectangle").frame(width:62,height:62)}
                        .disabled(controller.busy).accessibilityLabel("Photo library")
                    Spacer()
                    Button {controller.shoot(aspect:aspect,completion:onPhoto)} label:{
                        ZStack {Circle().strokeBorder(.white,lineWidth:3).frame(width:72,height:72)
                            if controller.busy {ProgressView().tint(.white)}
                            else {Circle().fill(.white).frame(width:60,height:60)}
                        }
                    }.disabled(!controller.ready || controller.busy).accessibilityLabel("Take photo")
                    Spacer()
                    Color.clear.frame(width:62,height:62).accessibilityHidden(true)
                }.padding(.horizontal,24)
            }.padding(.vertical,8).frame(maxWidth:.infinity,maxHeight:.infinity)
        }.foregroundStyle(.white).background(Color.black.ignoresSafeArea())
            .onAppear{controller.start()}
            .onDisappear{controller.stop()}
            .onChange(of:phase){_,next in
                if next == .background {controller.stop()}
                else if next == .active && !controller.ready {controller.start()}
            }
    }
}
