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
    
    private var output = AVCapturePhotoOutput()
    private var device: AVCaptureDevice?
    private var capturedImages: [UIImage] = []
    private var targetBurstCount = 1
    private var currentCaptureCount = 0
    private var isCapturingFreezeFrame = false
    
    var isMultiFrameActive: Bool { return currentZoom >= 30.0 || isMoonMode }
    
    func cycleTimer() {
        if timerSeconds == 0 { timerSeconds = 3 }
        else if timerSeconds == 3 { timerSeconds = 5 }
        else { timerSeconds = 0 }
    }
    
    func toggleStackCount() { stackFrameCount = (stackFrameCount == 8) ? 16 : 8 }
    
    func toggleFreeze() {
        if frozenImage != nil { frozenImage = nil }
        else {
            isCapturingFreezeFrame = true
            output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
        }
    }
    
    func checkPermissions() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: setupCamera(useTelephotoOnly: false)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                if granted { DispatchQueue.main.async { self.setupCamera(useTelephotoOnly: false) } }
            }
        default: break
        }
    }
    
    func setupCamera(useTelephotoOnly: Bool) {
        session.beginConfiguration()
        session.sessionPreset = .photo
        for input in session.inputs { session.removeInput(input) }
        
        if useTelephotoOnly {
            device = AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back)
                ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        } else {
            device = AVCaptureDevice.default(.builtInTripleCamera, for: .video, position: .back)
                ?? AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back)
                ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        }
        
        guard let device = device, let input = try? AVCaptureDeviceInput(device: device) else {
            session.commitConfiguration()
            return
        }
        
        if session.canAddInput(input) { session.addInput(input) }
        if session.outputs.isEmpty && session.canAddOutput(output) {
            output.isHighResolutionCaptureEnabled = true
            session.addOutput(output)
        }
        session.commitConfiguration()
        
        if !session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async { self.session.startRunning() }
        }
        
        if useTelephotoOnly {
            applyMoonExposureAndFocus()
            setZoom(max(3.0, currentZoom))
        } else {
            setZoom(min(currentZoom, 150.0))
        }
    }
    
    func setZoom(_ level: Double) {
        guard let device = device else { return }
        let minAllowed = isMoonMode ? 3.0 : 0.5
        let clampedLevel = min(max(level, minAllowed), 150.0)
        do {
            try device.lockForConfiguration()
            let desiredFactor = isMoonMode ? max(1.0, CGFloat(clampedLevel / 3.0)) : max(1.0, CGFloat(clampedLevel * 2.0))
            let maxHardwareFactor = device.activeFormat.videoMaxZoomFactor
            device.videoZoomFactor = min(desiredFactor, maxHardwareFactor)
            device.unlockForConfiguration()
            let digitalExtra = desiredFactor > maxHardwareFactor ? (desiredFactor / maxHardwareFactor) : 1.0
            DispatchQueue.main.async {
                self.currentZoom = clampedLevel
                self.extraPreviewScale = digitalExtra
            }
        } catch { print(error) }
    }
    
    func toggleMoonMode() {
        isMoonMode.toggle()
        frozenImage = nil
        setupCamera(useTelephotoOnly: isMoonMode)
    }
    
    private func applyMoonExposureAndFocus() {
        guard let device = device else { return }
        do {
            try device.lockForConfiguration()
            let minISO = device.activeFormat.minISO
            let fastShutter = CMTimeMake(value: 1, timescale: Int32(shutterSpeed))
            if device.isExposureModeSupported(.custom) {
                device.setExposureModeCustom(duration: fastShutter, iso: minISO, completionHandler: nil)
            }
            if device.isFocusModeSupported(.locked) {
                device.setFocusModeLocked(lensPosition: manualFocus, completionHandler: nil)
            }
            device.unlockForConfiguration()
        } catch { print(error) }
    }
    
    func updateShutterSpeed(_ speed: Double) {
        shutterSpeed = speed
        if isMoonMode { applyMoonExposureAndFocus() }
    }
    
    func updateManualFocus(_ focus: Float) {
        manualFocus = focus
        if isMoonMode { applyMoonExposureAndFocus() }
    }
    func startCaptureFlow() {
        frozenImage = nil
        if timerSeconds > 0 {
            countdownRemaining = timerSeconds
            runCountdown()
        } else {
            triggerCapture()
        }
    }
    
    private func runCountdown() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            if self.countdownRemaining > 1 {
                self.countdownRemaining -= 1
                self.runCountdown()
            } else {
                self.countdownRemaining = 0
                self.triggerCapture()
            }
        }
    }
    
    func triggerCapture() {
        capturedImages.removeAll()
        currentCaptureCount = 0
        targetBurstCount = isMultiFrameActive ? stackFrameCount : 1
        if targetBurstCount > 1 {
            isProcessing = true
            statusMessage = "Kare 1 / \(targetBurstCount) çekiliyor..."
        }
        captureNextFrame()
    }
    
    private func captureNextFrame() {
        let settings = AVCapturePhotoSettings()
        settings.isHighResolutionPhotoEnabled = true
        output.capturePhoto(with: settings, delegate: self)
    }
    
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let data = photo.fileDataRepresentation(), let image = UIImage(data: data) {
            let fixed = fixOrientation(img: image)
            if isCapturingFreezeFrame {
                isCapturingFreezeFrame = false
                DispatchQueue.main.async { self.frozenImage = fixed }
                return
            }
            capturedImages.append(fixed)
        }
        
        currentCaptureCount += 1
        if currentCaptureCount < targetBurstCount {
            DispatchQueue.main.async {
                self.statusMessage = "Kare \(self.currentCaptureCount + 1) / \(self.targetBurstCount) çekiliyor..."
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { self.captureNextFrame() }
        } else if targetBurstCount == 1 {
            savedMessage = "Fotoğraf Kaydedildi!"
            finishProcessing(finalImage: applyFiltersIfNeeded(to: capturedImages.first))
        } else {
            savedMessage = "\(targetBurstCount) Kare Birleştirildi ve Kaydedildi!"
            DispatchQueue.main.async { self.statusMessage = "\(targetBurstCount) kare hizalanıp netleştiriliyor..." }
            DispatchQueue.global(qos: .userInitiated).async { self.processAndStackImages() }
        }
    }
    
    private func applyFiltersIfNeeded(to image: UIImage?) -> UIImage? {
        guard let img = image, let cg = img.cgImage, isMonochrome else { return image }
        let ciImage = CIImage(cgImage: cg)
        let context = CIContext(options: [.useSoftwareRenderer: false])
        let mono = CIFilter.photoEffectNoir()
        mono.inputImage = ciImage
        if let out = mono.outputImage, let outCG = context.createCGImage(out, from: ciImage.extent) {
            return UIImage(cgImage: outCG)
        }
        return img
    }
    
    private func processAndStackImages() {
        guard let baseImage = capturedImages.first, let baseCG = baseImage.cgImage else {
            finishProcessing(finalImage: nil)
            return
        }
        var accumulator = CIImage(cgImage: baseCG)
        let context = CIContext(options: [.useSoftwareRenderer: false])
        
        for i in 1..<capturedImages.count {
            guard let targetCG = capturedImages[i].cgImage else { continue }
            var targetCI = CIImage(cgImage: targetCG)
            let request = VNTranslationalImageRegistrationRequest(targetedCGImage: targetCG)
            let handler = VNImageRequestHandler(cgImage: baseCG, options: [:])
            if (try? handler.perform([request])) != nil,
               let observation = request.results?.first as? VNImageTranslationAlignmentObservation {
                targetCI = targetCI.transformed(by: observation.alignmentTransform)
            }
            let alphaFilter = CIFilter.colorMatrix()
            alphaFilter.inputImage = targetCI
            alphaFilter.aVector = CIVector(x: 0, y: 0, z: 0, w: 1.0 / CGFloat(i + 1))
            if let blendedPart = alphaFilter.outputImage {
                let composite = CIFilter.sourceOverCompositing()
                composite.inputImage = blendedPart
                composite.backgroundImage = accumulator
                if let outputCI = composite.outputImage { accumulator = outputCI }
            }
        }
        
        var processedCI = accumulator
        let fullExtent = CGRect(x: 0, y: 0, width: baseCG.width, height: baseCG.height)
        if extraPreviewScale > 1.01 {
            let cropW = fullExtent.width / extraPreviewScale
            let cropH = fullExtent.height / extraPreviewScale
            let cropX = (fullExtent.width - cropW) / 2.0
            let cropY = (fullExtent.height - cropH) / 2.0
            processedCI = processedCI.cropped(to: CGRect(x: cropX, y: cropY, width: cropW, height: cropH))
                .transformed(by: CGAffineTransform(translationX: -cropX, y: -cropY))
        }
        if isMonochrome {
            let mono = CIFilter.photoEffectNoir()
            mono.inputImage = processedCI
            if let monoOut = mono.outputImage { processedCI = monoOut }
        }
        let sharpen = CIFilter.unsharpMask()
        sharpen.inputImage = processedCI
        sharpen.radius = 2.5
        sharpen.intensity = 0.90
        let finalCI = sharpen.outputImage ?? processedCI
        let finalExtent = extraPreviewScale > 1.01 ? CGRect(x: 0, y: 0, width: fullExtent.width / extraPreviewScale, height: fullExtent.height / extraPreviewScale) : fullExtent
        if let finalCG = context.createCGImage(finalCI, from: finalExtent) {
            finishProcessing(finalImage: UIImage(cgImage: finalCG))
        } else {
            finishProcessing(finalImage: baseImage)
        }
    }
    
    private func finishProcessing(finalImage: UIImage?) {
        guard let image = finalImage else {
            DispatchQueue.main.async { self.isProcessing = false }
            return
        }
        DispatchQueue.main.async { self.lastCapturedImage = image }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            if status == .authorized || status == .limited {
                PHPhotoLibrary.shared().performChanges({
                    PHAssetChangeRequest.creationRequestForAsset(from: image)
                }) { success, _ in
                    DispatchQueue.main.async {
                        self.isProcessing = false
                        if success {
                            self.photoSaved = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { self.photoSaved = false }
                        }
                    }
                }
            } else {
                DispatchQueue.main.async { self.isProcessing = false }
            }
        }
    }
    
    private func fixOrientation(img: UIImage) -> UIImage {
        if img.imageOrientation == .up { return img }
        UIGraphicsBeginImageContextWithOptions(img.size, false, img.scale)
        img.draw(in: CGRect(origin: .zero, size: img.size))
        let normalized = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return normalized ?? img
    }
}
