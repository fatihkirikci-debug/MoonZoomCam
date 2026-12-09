import SwiftUI
import AVFoundation
import Photos
import Vision
import CoreImage
import CoreImage.CIFilterBuiltins

class CameraModel: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    @Published var session = AVCaptureSession()
    @Published var currentZoom: Double = 1.0
    @Published var extraPreviewScale: CGFloat = 1.0
    @Published var isMoonMode: Bool = false
    @Published var isMonochrome: Bool = false
    @Published var isRedNightMode: Bool = false
    @Published var stackFrameCount: Int = 8
    @Published var frozenImage: UIImage? = nil
    @Published var manualFocus: Float = 1.0
    @Published var timerSeconds: Int = 0
    @Published var countdownRemaining: Int = 0
    @Published var shutterSpeed: Double = 500.0
    @Published var isProcessing: Bool = false
    @Published var statusMessage: String = ""
    @Published var photoSaved: Bool = false
    @Published var savedMessage: String = "Kaydedildi!"
    @Published var lastCapturedImage: UIImage? = nil
    
    var output = AVCapturePhotoOutput()
    var device: AVCaptureDevice?
    var capturedImages: [UIImage] = []
    var targetBurstCount = 1
    var currentCaptureCount = 0
    var isCapturingFreezeFrame = false
    
    var isMultiFrameActive: Bool { currentZoom >= 30.0 || isMoonMode }
    
    func cycleTimer() { timerSeconds = timerSeconds == 0 ? 3 : (timerSeconds == 3 ? 5 : 0) }
    func toggleStackCount() { stackFrameCount = (stackFrameCount == 8) ? 16 : 8 }
    
    func toggleFreeze() {
        if frozenImage != nil { frozenImage = nil }
        else { isCapturingFreezeFrame = true; output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self) }
    }
    
    func checkPermissions() {
        if AVCaptureDevice.authorizationStatus(for: .video) == .authorized { setupCamera(useTelephotoOnly: false) }
        else {
            AVCaptureDevice.requestAccess(for: .video) { g in
                if g { DispatchQueue.main.async { self.setupCamera(useTelephotoOnly: false) } }
            }
        }
    }
    
    func setupCamera(useTelephotoOnly: Bool) {
        session.beginConfiguration()
        session.sessionPreset = .photo
        session.inputs.forEach { session.removeInput($0) }
        
        device = useTelephotoOnly
            ? (AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back) ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back))
            : (AVCaptureDevice.default(.builtInTripleCamera, for: .video, position: .back) ?? AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back) ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back))
        
        guard let device = device, let input = try? AVCaptureDeviceInput(device: device) else { session.commitConfiguration(); return }
        if session.canAddInput(input) { session.addInput(input) }
        if session.outputs.isEmpty && session.canAddOutput(output) {
            output.isHighResolutionCaptureEnabled = true
            session.addOutput(output)
        }
        session.commitConfiguration()
        if !session.isRunning { DispatchQueue.global(qos: .userInitiated).async { self.session.startRunning() } }
        
        if useTelephotoOnly { applyMoonExposureAndFocus(); setZoom(max(3.0, currentZoom)) }
        else { setZoom(min(currentZoom, 150.0)) }
    }
    
    func setZoom(_ level: Double) {
        guard let device = device else { return }
        let clamped = min(max(level, isMoonMode ? 3.0 : 0.5), 150.0)
        do {
            try device.lockForConfiguration()
            let desired = isMoonMode ? max(1.0, CGFloat(clamped / 3.0)) : max(1.0, CGFloat(clamped * 2.0))
            let maxHw = device.activeFormat.videoMaxZoomFactor
            device.videoZoomFactor = min(desired, maxHw)
            device.unlockForConfiguration()
            DispatchQueue.main.async {
                self.currentZoom = clamped
                self.extraPreviewScale = desired > maxHw ? (desired / maxHw) : 1.0
            }
        } catch {}
    }
    
    func toggleMoonMode() { isMoonMode.toggle(); frozenImage = nil; setupCamera(useTelephotoOnly: isMoonMode) }
    func updateShutterSpeed(_ s: Double) { shutterSpeed = s; if isMoonMode { applyMoonExposureAndFocus() } }
    func updateManualFocus(_ f: Float) { manualFocus = f; if isMoonMode { applyMoonExposureAndFocus() } }
    
    func applyMoonExposureAndFocus() {
        guard let device = device else { return }
        do {
            try device.lockForConfiguration()
            if device.isExposureModeSupported(.custom) {
                device.setExposureModeCustom(duration: CMTimeMake(value: 1, timescale: Int32(shutterSpeed)), iso: device.activeFormat.minISO, completionHandler: nil)
            }
            if device.isFocusModeSupported(.locked) { device.setFocusModeLocked(lensPosition: manualFocus, completionHandler: nil) }
            device.unlockForConfiguration()
        } catch {}
    }
}
