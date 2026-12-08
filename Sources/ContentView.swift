import SwiftUI
import AVFoundation
import Photos
import Vision
import CoreImage
import CoreImage.CIFilterBuiltins

struct ContentView: View {
    @StateObject private var camera = CameraModel()
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            CameraPreview(session: camera.session)
                .ignoresSafeArea()
            
            // Hedefleme Nişangahı (15x üzeri zoomda belirginleşir)
            if camera.currentZoom >= 15.0 {
                ZStack {
                    Circle()
                        .stroke(Color.yellow.opacity(0.4), lineWidth: 1)
                        .frame(width: 180, height: 180)
                    Rectangle()
                        .fill(Color.yellow.opacity(0.5))
                        .frame(width: 20, height: 1)
                    Rectangle()
                        .fill(Color.yellow.opacity(0.5))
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
                    Text(String(format: "%.1fx", camera.currentZoom))
                        .font(.title2.bold())
                        .foregroundColor(.yellow)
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
                HStack(spacing: 15) {
                    ForEach([3.0, 15.0, 50.0, 100.0], id: \.self) { level in
                        Button("\(Int(level))x") {
                            camera.setZoom(level)
                        }
                        .padding(10)
                        .background(Int(camera.currentZoom) == Int(level) ? Color.yellow : Color.black.opacity(0.6))
                        .foregroundColor(Int(camera.currentZoom) == Int(level) ? .black : .white)
                        .clipShape(Circle())
                    }
                }
                
                // Hassas Zoom Kaydırıcısı (3x - 100x)
                Slider(value: Binding(
                    get: { camera.currentZoom },
                    set: { camera.setZoom($0) }
                ), in: 3.0...100.0)
                .accentColor(.yellow)
                .padding(.horizontal, 30)
                
                // Deklanşör Butonu
                Button(action: {
                    if !camera.isProcessing {
                        camera.captureBurstAndStack()
                    }
                }) {
                    ZStack {
                        Circle()
                            .fill(camera.isProcessing ? Color.gray : Color.white)
                            .frame(width: 70, height: 70)
                        Circle()
                            .stroke(Color.white, lineWidth: 3)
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
                Text("8 Kare Birleştirildi ve Kaydedildi!")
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
    @Published var currentZoom: Double = 3.0
    @Published var isMoonMode: Bool = false
    @Published var shutterSpeed: Double = 500.0
    @Published var isProcessing: Bool = false
    @Published var statusMessage: String = ""
    @Published var photoSaved: Bool = false
    
    private var output = AVCapturePhotoOutput()
    private var device: AVCaptureDevice?
    private var capturedImages: [UIImage] = []
    private let targetBurstCount = 8
    private var currentCaptureCount = 0
    
    func checkPermissions() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            setupCamera()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                if granted { DispatchQueue.main.async { self.setupCamera() } }
            }
        default: break
        }
    }
    
    func setupCamera() {
        session.beginConfiguration()
        session.sessionPreset = .photo
        
        if let telephoto = AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back) {
            device = telephoto
        } else {
            device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        }
        
        guard let device = device, let input = try? AVCaptureDeviceInput(device: device) else { return }
        
        if session.canAddInput(input) { session.addInput(input) }
        if session.canAddOutput(output) {
            output.isHighResolutionCaptureEnabled = true
            session.addOutput(output)
        }
        
        session.commitConfiguration()
        DispatchQueue.global(qos: .userInitiated).async {
            self.session.startRunning()
        }
    }
    
    func setZoom(_ level: Double) {
        guard let device = device else { return }
        do {
            try device.lockForConfiguration()
            let factor = max(1.0, CGFloat(level / 3.0))
            device.videoZoomFactor = min(factor, device.activeFormat.videoMaxZoomFactor)
            device.unlockForConfiguration()
            DispatchQueue.main.async {
                self.currentZoom = level
            }
        } catch { print(error) }
    }
    
    func toggleMoonMode() {
        guard let device = device else { return }
        isMoonMode.toggle()
        do {
            try device.lockForConfiguration()
            if isMoonMode {
                let minISO = device.activeFormat.minISO
                let fastShutter = CMTimeMake(value: 1, timescale: Int32(shutterSpeed))
                device.setExposureModeCustom(duration: fastShutter, iso: minISO, completionHandler: nil)
                if device.isFocusModeSupported(.locked) {
                    device.setFocusModeLocked(lensPosition: 1.0, completionHandler: nil)
                }
            } else {
                device.exposureMode = .continuousAutoExposure
                device.focusMode = .continuousAutoFocus
            }
            device.unlockForConfiguration()
        } catch { print(error) }
    }
    
    func updateShutterSpeed(_ speed: Double) {
        shutterSpeed = speed
        guard isMoonMode, let device = device else { return }
        do {
            try device.lockForConfiguration()
            let minISO = device.activeFormat.minISO
            let customShutter = CMTimeMake(value: 1, timescale: Int32(speed))
            device.setExposureModeCustom(duration: customShutter, iso: minISO, completionHandler: nil)
            device.unlockForConfiguration()
        } catch { print(error) }
    }
    
    func captureBurstAndStack() {
        capturedImages.removeAll()
        currentCaptureCount = 0
        isProcessing = true
        statusMessage = "Kare 1 / \(targetBurstCount) çekiliyor..."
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
            DispatchQueue.main.async {
                self.statusMessage = "Kareler hizalanıp netleştiriliyor..."
            }
            DispatchQueue.global(qos: .userInitiated).async {
                self.processAndStackImages()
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
        
        let sharpen = CIFilter.unsharpMask()
        sharpen.inputImage = accumulator
        sharpen.radius = 2.5
        sharpen.intensity = 0.85
        
        let finalCI = sharpen.outputImage ?? accumulator
        let extent = CGRect(x: 0, y: 0, width: baseCG.width, height: baseCG.height)
        
        if let finalCG = context.createCGImage(finalCI, from: extent) {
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
