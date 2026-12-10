import SwiftUI
import AVFoundation
import Photos
import Vision
import CoreImage
import CoreImage.CIFilterBuiltins

extension CameraModel {
    func startCaptureFlow() {
        frozenImage = nil
        if timerSeconds > 0 { countdownRemaining = timerSeconds; runCountdown() }
        else { triggerCapture() }
    }
    
    func runCountdown() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            if self.countdownRemaining > 1 { self.countdownRemaining -= 1; self.runCountdown() }
            else { self.countdownRemaining = 0; self.triggerCapture() }
        }
    }
    
    func triggerCapture() {
        capturedImages.removeAll(); currentCaptureCount = 0
        targetBurstCount = isMultiFrameActive ? stackFrameCount : 1
        if targetBurstCount > 1 { isProcessing = true; statusMessage = "Kare 1 / \(targetBurstCount) çekiliyor..." }
        captureNextFrame()
    }
    
    func captureNextFrame() {
        let s = AVCapturePhotoSettings(); s.isHighResolutionPhotoEnabled = true
        output.capturePhoto(with: s, delegate: self)
    }
    
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let data = photo.fileDataRepresentation(), let img = UIImage(data: data) {
            let fixed = fixOrientation(img: img)
            if isCapturingFreezeFrame { isCapturingFreezeFrame = false; DispatchQueue.main.async { self.frozenImage = fixed }; return }
            capturedImages.append(fixed)
        }
        currentCaptureCount += 1
        if currentCaptureCount < targetBurstCount {
            DispatchQueue.main.async { self.statusMessage = "Kare \(self.currentCaptureCount + 1) / \(self.targetBurstCount) çekiliyor..." }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { self.captureNextFrame() }
        } else if targetBurstCount == 1 {
            savedMessage = "Fotoğraf Kaydedildi!"
            finishProcessing(finalImage: applyMono(to: capturedImages.first))
        } else {
            savedMessage = "\(targetBurstCount) Kare + Süper Çözünürlük!"
            DispatchQueue.main.async { self.statusMessage = "Hizalanıyor ve 2x Süper Çözünürlük uygulanıyor..." }
            DispatchQueue.global(qos: .userInitiated).async { self.processAndStackImages() }
        }
    }
    
    func applyMono(to image: UIImage?) -> UIImage? {
        guard let img = image, let cg = img.cgImage, isMonochrome else { return image }
        let ci = CIImage(cgImage: cg); let mono = CIFilter.photoEffectNoir(); mono.inputImage = ci
        if let out = mono.outputImage, let outCG = CIContext().createCGImage(out, from: ci.extent) { return UIImage(cgImage: outCG) }
        return img
    }
    
    func processAndStackImages() {
        guard let base = capturedImages.first, let baseCG = base.cgImage else { finishProcessing(finalImage: nil); return }
        var acc = CIImage(cgImage: baseCG)
        for i in 1..<capturedImages.count {
            guard let tCG = capturedImages[i].cgImage else { continue }
            var tCI = CIImage(cgImage: tCG)
            let req = VNTranslationalImageRegistrationRequest(targetedCGImage: tCG)
            if (try? VNImageRequestHandler(cgImage: baseCG).perform([req])) != nil,
               let obs = req.results?.first as? VNImageTranslationAlignmentObservation { tCI = tCI.transformed(by: obs.alignmentTransform) }
            let alpha = CIFilter.colorMatrix(); alpha.inputImage = tCI; alpha.aVector = CIVector(x: 0, y: 0, z: 0, w: 1.0 / CGFloat(i + 1))
            if let part = alpha.outputImage {
                let comp = CIFilter.sourceOverCompositing(); comp.inputImage = part; comp.backgroundImage = acc
                if let out = comp.outputImage { acc = out }
            }
        }
        var proc = acc; let full = CGRect(x: 0, y: 0, width: baseCG.width, height: baseCG.height)
        if extraPreviewScale > 1.01 {
            let cw = full.width / extraPreviewScale, ch = full.height / extraPreviewScale
            let cx = (full.width - cw) / 2.0, cy = (full.height - ch) / 2.0
            proc = proc.cropped(to: CGRect(x: cx, y: cy, width: cw, height: ch)).transformed(by: CGAffineTransform(translationX: -cx, y: -cy))
            
            // Lanczos 2x Süper Çözünürlük Ölçekleme
            let lanczos = CIFilter.lanczosScaleTransform()
            lanczos.inputImage = proc
            lanczos.scale = 2.0
            lanczos.aspectRatio = 1.0
            if let upscaled = lanczos.outputImage { proc = upscaled }
        }
        
        // Krater derinliği için Mikro-Kontrast (Clarity / ColorControls)
        let contrast = CIFilter.colorControls()
        contrast.inputImage = proc
        contrast.contrast = 1.12
        contrast.brightness = 0.0
        contrast.saturation = isMonochrome ? 0.0 : 1.05
        if let cOut = contrast.outputImage { proc = cOut }
        
        if isMonochrome { let mono = CIFilter.photoEffectNoir(); mono.inputImage = proc; if let m = mono.outputImage { proc = m } }
        let sharp = CIFilter.unsharpMask(); sharp.inputImage = proc; sharp.radius = 2.5; sharp.intensity = 0.95
        let fCI = sharp.outputImage ?? proc
        
        if let fCG = CIContext().createCGImage(fCI, from: fCI.extent) { finishProcessing(finalImage: UIImage(cgImage: fCG)) }
        else { finishProcessing(finalImage: base) }
    }
    
    func finishProcessing(finalImage: UIImage?) {
        guard let image = finalImage else { DispatchQueue.main.async { self.isProcessing = false }; return }
        DispatchQueue.main.async { self.lastCapturedImage = image }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            if status == .authorized || status == .limited {
                PHPhotoLibrary.shared().performChanges({ PHAssetChangeRequest.creationRequestForAsset(from: image) }) { ok, _ in
                    DispatchQueue.main.async {
                        self.isProcessing = false
                        if ok { self.photoSaved = true; DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { self.photoSaved = false } }
                    }
                }
            } else { DispatchQueue.main.async { self.isProcessing = false } }
        }
    }
    
    func fixOrientation(img: UIImage) -> UIImage {
        if img.imageOrientation == .up { return img }
        UIGraphicsBeginImageContextWithOptions(img.size, false, img.scale)
        img.draw(in: CGRect(origin: .zero, size: img.size))
        let norm = UIGraphicsGetImageFromCurrentImageContext(); UIGraphicsEndImageContext()
        return norm ?? img
    }
}
