import SwiftUI
import AVFoundation
import Photos
import Vision
import CoreImage
import CoreImage.CIFilterBuiltins

struct ContentView: View {
    @StateObject private var camera = CameraModel()
    @State private var lastZoomScale: CGFloat = 1.0
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            // Donanım sınırını aşan 120x-150x arası için ekstra önizleme ölçeklemesi + İki Parmakla Zoom
            CameraPreview(session: camera.session)
                .scaleEffect(camera.extraPreviewScale)
                .ignoresSafeArea()
                .gesture(
                    MagnificationGesture()
                        .onChanged { val in
                            let delta = val / lastZoomScale
                            lastZoomScale = val
                            let newZoom = camera.currentZoom * Double(delta)
                            camera.setZoom(newZoom)
                        }
                        .onEnded { _ in
                            lastZoomScale = 1.0
                        }
                )
            
            // Hedefleme Nişangahı (30x üzeri zoomda belirginleşir)
            if camera.currentZoom >= 30.0 {
                ZStack {
                    Circle()
                        .stroke(Color.yellow.opacity(0.45), lineWidth: 1)
                        .frame(width: 180, height: 180)
                    Rectangle()
                        .fill(Color.yellow.opacity(0.55))
                        .frame(width: 20, height: 1)
                    Rectangle()
                        .fill(Color.yellow.opacity(0.55))
                        .frame(width: 1, height: 20)
                }
                .allowsHitTesting(false)
            }
            
            VStack {
                // Üst Bilgi ve Ay Modu Butonu
                HStack {
                    Button(action: {
                        camera.toggleMoonMode()
                    }) {
                        HStack {
                            Image(systemName: camera.isMoonMode ? "moon.fill" : "moon")
                            Text(camera.isMoonMode ? "Ay Modu: AÇIK" : "Ay Modu: KAPALI")
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(camera.isMoonMode ? Color.yellow : Color.black.opacity(0.6))
                        .foregroundColor(camera.isMoonMode ? .black : .white)
                        .cornerRadius(20)
                        .font(.headline)
                    }
                    Spacer()
                    
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(String(format: "%.1fx", camera.currentZoom))
                            .font(.title2.bold())
                            .foregroundColor(.yellow)
                        Text(camera.isMultiFrameActive ? "8x Stacking" : "Tek Kare")
                            .font(.caption2.bold())
                            .foregroundColor(camera.isMultiFrameActive ? .green : .white.opacity(0.7))
                    }
                    .padding(10)
                    .background(Color.black.opacity(0.6))
                    .cornerRadius(12)
                }
                .padding()
                
                // Ay Modu Açıkken İnce Işık (Enstantane) Ayarı
                if camera.isMoonMode {
                    VStack(spacing: 4) {
                        Text("Ay Parlaklık Ayarı (Enstantane: 1/\(Int(camera.shutterSpeed))s)")
                            .font(.caption)
                            .foregroundColor(.yellow)
                        Slider(value: Binding(
                            get: { camera.shutterSpeed },
                            set: { camera.updateShutterSpeed($0) }
                        ), in: 100...2000, step: 50)
                        .accentColor(.yellow)
                        .padding(.horizontal, 40)
                    }
                    .padding(.vertical, 8)
                    .background(Color.black.opacity(0.5))
                    .cornerRadius(12)
                    .padding(.horizontal)
                }
                
                Spacer()
                
                // Hızlı Zoom Butonları
                HStack(spacing: 8) {
                    ForEach(camera.isMoonMode ? [3.0, 15.0, 30.0, 60.0, 100.0, 150.0] : [0.5, 1.0, 3.0, 30.0, 100.0, 150.0], id: \.self) { level in
                        Button(level == 0.5 ? "0.5x" : "\(Int(level))x") {
                            camera.setZoom(level)
                        }
                        .font(.caption.bold())
                        .frame(width: 46, height: 46)
                        .background(abs(camera.currentZoom - level) < 0.3 ? Color.yellow : Color.black.opacity(0.6))
                        .foregroundColor(abs(camera.currentZoom - level) < 0.3 ? .black : .white)
                        .clipShape(Circle())
                    }
                }
                
                // Hassas Zoom Kaydırıcısı
                Slider(value: Binding(
                    get: { camera.currentZoom },
                    set: { camera.setZoom($0) }
                ), in: (camera.isMoonMode ? 3.0 : 0.5)...150.0)
                .accentColor(.yellow)
                .padding(.horizontal, 30)
                
                // Deklanşör Butonu
                Button(action: {
                    if !camera.isProcessing {
                        camera.triggerCapture()
                    }
                }) {
                    ZStack {
                        Circle()
                            .fill(camera.isProcessing ? Color.gray : Color.white)
                            .frame(width: 70, height: 70)
                        Circle()
                            .stroke(camera.isMultiFrameActive ? Color.yellow : Color.white, lineWidth: 3)
                            .frame(width: 82, height: 82)
                        if camera.isProcessing {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .black))
                        }
                    }
                }
                .disabled(camera.isProcessing)
                .padding(.bottom, 30)
                .padding(.top, 10)
            }
            
            // İşlem ve Kayıt Bildirimleri
            if camera.isProcessing {
                VStack(spacing: 10) {
                    ProgressView()
                        .scaleEffect(1.5)
                        .tint(.yellow)
                    Text(camera.statusMessage)
                        .font(.headline)
                        .foregroundColor(.white)
                }
                .padding(24)
                .background(Color.black.opacity(0.85))
                .cornerRadius(16)
            } else if camera.photoSaved {
                Text(camera.savedMessage)
                    .font(.headline)
                    .padding()
                    .background(Color.green.opacity(0.9))
                    .foregroundColor(.white)
                    .cornerRadius(12)
                    .transition(.opacity)
            }
        }
        .onAppear {
            camera.checkPermissions()
        }
    }
}

class CameraModel: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    @Published var session = AVCaptureSession()
    @Published var currentZoom: Double = 1.0
    @Published var extraPreviewScale: CGFloat = 1.0
    @Published var isMoonMode: Bool = false
    @Published var shutterSpeed: Double = 500.0
    @Published var isProcessing: Bool = false
    @Published var statusMessage: String = ""
    @Published var photoSaved: Bool = false
    @Published var savedMessage: String = "Kaydedildi!"
    
    private var output = AVCapturePhotoOutput()
    private var device: AVCaptureDevice?
    private var capturedImages: [UIImage] = []
    private var targetBurstCount = 1
    private var currentCaptureCount = 0
    
    var isMultiFrameActive: Bool {
        return currentZoom >= 30.0 || isMoonMode
    }
    
    func checkPermissions() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            setupCamera(useTelephotoOnly: false)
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
        
        // Mevcut girişleri temizle
        for input in session.inputs {
            session.removeInput(input)
        }
        
        if useTelephotoOnly {
            // Ay Modu için fiziksel 3x Telefoto lensi (manuel odak ve ISO destekler)
            device = AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back)
                ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        } else {
            // Normal Mod için 0.5x - 150x arası geçiş sağlayan Triple Camera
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
            DispatchQueue.global(qos: .userInitiated).async {
                self.session.startRunning()
            }
        }
        
        if useTelephotoOnly {
            applyMoonExposureAndFocus()
            let targetZ = max(3.0, currentZoom)
            setZoom(targetZ)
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
            // Ay Modunda doğrudan 3x lens olduğu için 3'e bölüyoruz; TripleCamera'da 2 ile çarpıyoruz
            let desiredFactor = isMoonMode ? max(1.0, CGFloat(clampedLevel / 3.0)) : max(1.0, CGFloat(clampedLevel * 2.0))
            let maxHardwareFactor = device.activeFormat.videoMaxZoomFactor
            
            let appliedHardwareFactor = min(desiredFactor, maxHardwareFactor)
            device.videoZoomFactor = appliedHardwareFactor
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
        // Ay Modu açıldığında fiziksel 3x telefoto lense geç, kapatıldığında üçlü kameraya dön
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
                device.setFocusModeLocked(lensPosition: 1.0, completionHandler: nil)
            }
            device.unlockForConfiguration()
        } catch { print(error) }
    }
    
    func updateShutterSpeed(_ speed: Double) {
        shutterSpeed = speed
        guard isMoonMode else { return }
        applyMoonExposureAndFocus()
    }
    
    func triggerCapture() {
        capturedImages.removeAll()
        currentCaptureCount = 0
        targetBurstCount = isMultiFrameActive ? 8 : 1
        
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
            capturedImages.append(fixOrientation(img: image))
        }
        
        currentCaptureCount += 1
        if currentCaptureCount < targetBurstCount {
            DispatchQueue.main.async {
                self.statusMessage = "Kare \(self.currentCaptureCount + 1) / \(self.targetBurstCount) çekiliyor..."
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                self.captureNextFrame()
            }
        } else {
            if targetBurstCount == 1 {
                savedMessage = "Fotoğraf Kaydedildi!"
                finishProcessing(finalImage: capturedImages.first)
            } else {
                savedMessage = "8 Kare Birleştirildi ve Kaydedildi!"
                DispatchQueue.main.async {
                    self.statusMessage = "Kareler hizalanıp netleştiriliyor..."
                }
                DispatchQueue.global(qos: .userInitiated).async {
                    self.processAndStackImages()
                }
            }
        }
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
                let transform = observation.alignmentTransform
                targetCI = targetCI.transformed(by: transform)
            }
            
            let alpha = 1.0 / CGFloat(i + 1)
            let alphaFilter = CIFilter.colorMatrix()
            alphaFilter.inputImage = targetCI
            alphaFilter.aVector = CIVector(x: 0, y: 0, z: 0, w: alpha)
            
            if let blendedPart = alphaFilter.outputImage {
                let composite = CIFilter.sourceOverCompositing()
                composite.inputImage = blendedPart
                composite.backgroundImage = accumulator
                if let outputCI = composite.outputImage {
                    accumulator = outputCI
                }
            }
        }
        
        var processedCI = accumulator
        let fullExtent = CGRect(x: 0, y: 0, width: baseCG.width, height: baseCG.height)
        
        if extraPreviewScale > 1.01 {
            let cropWidth = fullExtent.width / extraPreviewScale
            let cropHeight = fullExtent.height / extraPreviewScale
            let cropX = (fullExtent.width - cropWidth) / 2.0
            let cropY = (fullExtent.height - cropHeight) / 2.0
            let cropRect = CGRect(x: cropX, y: cropY, width: cropWidth, height: cropHeight)
            
            processedCI = processedCI.cropped(to: cropRect)
                .transformed(by: CGAffineTransform(translationX: -cropX, y: -cropY))
        }
        
        let sharpen = CIFilter.unsharpMask()
        sharpen.inputImage = processedCI
        sharpen.radius = 2.5
        sharpen.intensity = 0.90
        
        let finalCI = sharpen.outputImage ?? processedCI
        let finalExtent = extraPreviewScale > 1.01
            ? CGRect(x: 0, y: 0, width: fullExtent.width / extraPreviewScale, height: fullExtent.height / extraPreviewScale)
            : fullExtent
        
        if let finalCG = context.createCGImage(finalCI, from: finalExtent) {
            let resultUIImage = UIImage(cgImage: finalCG)
            finishProcessing(finalImage: resultUIImage)
        } else {
            finishProcessing(finalImage: baseImage)
        }
    }
    
    private func finishProcessing(finalImage: UIImage?) {
        guard let image = finalImage else {
            DispatchQueue.main.async { self.isProcessing = false }
            return
        }
        
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            if status == .authorized || status == .limited {
                PHPhotoLibrary.shared().performChanges({
                    PHAssetChangeRequest.creationRequestForAsset(from: image)
                }) { success, error in
                    DispatchQueue.main.async {
                        self.isProcessing = false
                        if success {
                            self.photoSaved = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                                self.photoSaved = false
                            }
                        }
                    }
                }
            } else {
                DispatchQueue.main.async {
                    self.isProcessing = false
                }
            }
        }
    }
    
    private func fixOrientation(img: UIImage) -> UIImage {
        if img.imageOrientation == .up { return img }
        UIGraphicsBeginImageContextWithOptions(img.size, false, img.scale)
        img.draw(in: CGRect(origin: .zero, size: img.size))
        let normalizedImage = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return normalizedImage ?? img
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: UIScreen.main.bounds)
        let previewLayer = AVCaptureVideoPreviewLayer(session: session)
        previewLayer.frame = view.frame
        previewLayer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(previewLayer)
        return view
    }
    func updateUIView(_ uiView: UIView, context: Context) {}
}

