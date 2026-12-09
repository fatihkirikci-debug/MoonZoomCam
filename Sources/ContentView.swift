import SwiftUI
import AVFoundation
import Photos
import Vision
import CoreImage
import CoreImage.CIFilterBuiltins

struct ContentView: View {
    @StateObject private var camera = CameraModel()
    @State private var lastZoomScale: CGFloat = 1.0
    @State private var showLastPhotoSheet: Bool = false
    
    // Kırmızı Gece Modu aktifse tüm vurgular kırmızı, değilse sarı olur
    private var themeColor: Color {
        camera.isRedNightMode ? .red : .yellow
    }
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            // Canlı Kamera Önizlemesi veya Dondurulmuş Kare
            if let frozen = camera.frozenImage {
                Image(uiImage: frozen)
                    .resizable()
                    .scaledToFill()
                    .scaleEffect(camera.extraPreviewScale)
                    .ignoresSafeArea()
            } else {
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
            }
            
            // Hedefleme Nişangahı (30x üzeri zoomda belirginleşir)
            if camera.currentZoom >= 30.0 {
                ZStack {
                    Circle()
                        .stroke(themeColor.opacity(0.45), lineWidth: 1)
                        .frame(width: 180, height: 180)
                    Rectangle()
                        .fill(themeColor.opacity(0.55))
                        .frame(width: 20, height: 1)
                    Rectangle()
                        .fill(themeColor.opacity(0.55))
                        .frame(width: 1, height: 20)
                }
                .allowsHitTesting(false)
            }
            
            // Geri Sayım Sayacı (Ortada Büyük Rakam)
            if camera.countdownRemaining > 0 {
                Text("\(camera.countdownRemaining)")
                    .font(.system(size: 90, weight: .bold))
                    .foregroundColor(themeColor)
                    .shadow(color: .black, radius: 10)
            }
            
            VStack(spacing: 8) {
                // 1. Üst Kontrol Satırı: Ay Modu, S/B, Kırmızı Gece Modu, Zoom Bilgisi
                HStack(spacing: 6) {
                    Button(action: {
                        camera.toggleMoonMode()
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: camera.isMoonMode ? "moon.fill" : "moon")
                            Text(camera.isMoonMode ? "Ay: AÇIK" : "Ay")
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(camera.isMoonMode ? themeColor : Color.black.opacity(0.6))
                        .foregroundColor(camera.isMoonMode ? .black : themeColor)
                        .cornerRadius(20)
                        .font(.caption.bold())
                    }
                    
                    Button(action: {
                        camera.isMonochrome.toggle()
                    }) {
                        Text("S/B")
                            .font(.caption.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(camera.isMonochrome ? themeColor : Color.black.opacity(0.6))
                            .foregroundColor(camera.isMonochrome ? .black : themeColor)
                            .cornerRadius(20)
                    }
                    
                    // Kırmızı Gece Görüşü Butonu
                    Button(action: {
                        camera.isRedNightMode.toggle()
                    }) {
                        Image(systemName: "eye.fill")
                            .font(.caption.bold())
                            .padding(8)
                            .background(camera.isRedNightMode ? Color.red : Color.black.opacity(0.6))
                            .foregroundColor(camera.isRedNightMode ? .black : .red)
                            .clipShape(Circle())
                    }
                    
                    Spacer()
                    
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(String(format: "%.1fx", camera.currentZoom))
                            .font(.headline.bold())
                            .foregroundColor(themeColor)
                        Text(camera.isMultiFrameActive ? "\(camera.stackFrameCount)x Stack" : "Tek")
                            .font(.caption2.bold())
                            .foregroundColor(camera.isMultiFrameActive ? (camera.isRedNightMode ? .red : .green) : themeColor.opacity(0.7))
                    }
                    .padding(8)
                    .background(Color.black.opacity(0.6))
                    .cornerRadius(12)
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                
                // 2. Üst Kontrol Satırı: Zamanlayıcı, 8x/16x Seçimi ve Ekran Dondurma
                HStack(spacing: 8) {
                    Button(action: {
                        camera.cycleTimer()
                    }) {
                        HStack(spacing: 3) {
                            Image(systemName: "timer")
                            Text(camera.timerSeconds == 0 ? "0s" : "\(camera.timerSeconds)s")
                        }
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(camera.timerSeconds > 0 ? themeColor : Color.black.opacity(0.6))
                        .foregroundColor(camera.timerSeconds > 0 ? .black : themeColor)
                        .cornerRadius(16)
                    }
                    
                    // 8x / 16x Kare Birleştirme Seçici
                    Button(action: {
                        camera.toggleStackCount()
                    }) {
                        HStack(spacing: 3) {
                            Image(systemName: "square.stack.3d.up.fill")
                            Text("\(camera.stackFrameCount) Kare")
                        }
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(camera.stackFrameCount == 16 ? themeColor : Color.black.opacity(0.6))
                        .foregroundColor(camera.stackFrameCount == 16 ? .black : themeColor)
                        .cornerRadius(16)
                    }
                    
                    // Ekran Dondurma (Freeze Frame) Butonu
                    Button(action: {
                        camera.toggleFreeze()
                    }) {
                        HStack(spacing: 3) {
                            Image(systemName: camera.frozenImage != nil ? "play.fill" : "snowflake")
                            Text(camera.frozenImage != nil ? "Devam Et" : "Dondur")
                        }
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(camera.frozenImage != nil ? themeColor : Color.black.opacity(0.6))
                        .foregroundColor(camera.frozenImage != nil ? .black : themeColor)
                        .cornerRadius(16)
                    }
                    
                    Spacer()
                }
                .padding(.horizontal, 12)
                // Ay Modu Açıkken Enstantane ve Manuel Odak Kaydırıcıları
                if camera.isMoonMode {
                    VStack(spacing: 6) {
                        VStack(spacing: 2) {
                            Text("Parlaklık (Enstantane: 1/\(Int(camera.shutterSpeed))s)")
                                .font(.caption2)
                                .foregroundColor(themeColor)
                            Slider(value: Binding(
                                get: { camera.shutterSpeed },
                                set: { camera.updateShutterSpeed($0) }
                            ), in: 100...2000, step: 50)
                            .accentColor(themeColor)
                            .padding(.horizontal, 30)
                        }
                        
                        VStack(spacing: 2) {
                            Text(String(format: "Manuel Odak: %.2f (1.00 = Sonsuz)", camera.manualFocus))
                                .font(.caption2)
                                .foregroundColor(themeColor)
                            Slider(value: Binding(
                                get: { camera.manualFocus },
                                set: { camera.updateManualFocus($0) }
                            ), in: 0.50...1.00, step: 0.01)
                            .accentColor(themeColor)
                            .padding(.horizontal, 30)
                        }
                    }
                    .padding(.vertical, 8)
                    .background(Color.black.opacity(0.6))
                    .cornerRadius(12)
                    .padding(.horizontal, 12)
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
                        .background(abs(camera.currentZoom - level) < 0.3 ? themeColor : Color.black.opacity(0.6))
                        .foregroundColor(abs(camera.currentZoom - level) < 0.3 ? .black : themeColor)
                        .clipShape(Circle())
                    }
                }
                
                // Hassas Zoom Kaydırıcısı
                Slider(value: Binding(
                    get: { camera.currentZoom },
                    set: { camera.setZoom($0) }
                ), in: (camera.isMoonMode ? 3.0 : 0.5)...150.0)
                .accentColor(themeColor)
                .padding(.horizontal, 30)
                
                // Alt Satır: Son Fotoğraf Önizleme + Deklanşör
                ZStack {
                    HStack {
                        if let lastImg = camera.lastCapturedImage {
                            Button(action: {
                                showLastPhotoSheet = true
                            }) {
                                Image(uiImage: lastImg)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 54, height: 54)
                                    .clipShape(Circle())
                                    .overlay(Circle().stroke(themeColor, lineWidth: 2))
                            }
                            .padding(.leading, 30)
                        }
                        Spacer()
                    }
                    
                    Button(action: {
                        if !camera.isProcessing && camera.countdownRemaining == 0 {
                            camera.startCaptureFlow()
                        }
                    }) {
                        ZStack {
                            Circle()
                                .fill(camera.isProcessing ? Color.gray : (camera.isRedNightMode ? Color.red : Color.white))
                                .frame(width: 70, height: 70)
                            Circle()
                                .stroke(camera.isMultiFrameActive ? themeColor : Color.white, lineWidth: 3)
                                .frame(width: 82, height: 82)
                            if camera.isProcessing {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .black))
                            }
                        }
                    }
                    .disabled(camera.isProcessing || camera.countdownRemaining > 0)
                }
                .padding(.bottom, 30)
                .padding(.top, 10)
            }
            
            // İşlem ve Kayıt Bildirimleri
            if camera.isProcessing {
                VStack(spacing: 10) {
                    ProgressView()
                        .scaleEffect(1.5)
                        .tint(themeColor)
                    Text(camera.statusMessage)
                        .font(.headline)
                        .foregroundColor(themeColor)
                }
                .padding(24)
                .background(Color.black.opacity(0.85))
                .cornerRadius(16)
            } else if camera.photoSaved {
                Text(camera.savedMessage)
                    .font(.headline)
                    .padding()
                    .background(camera.isRedNightMode ? Color.red.opacity(0.9) : Color.green.opacity(0.9))
                    .foregroundColor(.white)
                    .cornerRadius(12)
                    .transition(.opacity)
            }
        }
        .onAppear {
            camera.checkPermissions()
        }
        .sheet(isPresented: $showLastPhotoSheet) {
            if let img = camera.lastCapturedImage {
                ZStack {
                    Color.black.ignoresSafeArea()
                    VStack {
                        HStack {
                            Spacer()
                            Button("Kapat") {
                                showLastPhotoSheet = false
                            }
                            .font(.headline)
                            .foregroundColor(themeColor)
                            .padding()
                        }
                        Spacer()
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFit()
                        Spacer()
                    }
                }
            }
        }
    }
}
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
    
    var isMultiFrameActive: Bool {
        return currentZoom >= 30.0 || isMoonMode
    }
    
    func cycleTimer() {
        if timerSeconds == 0 { timerSeconds = 3 }
        else if timerSeconds == 3 { timerSeconds = 5 }
        else { timerSeconds = 0 }
    }
    
    func toggleStackCount() {
        stackFrameCount = (stackFrameCount == 8) ? 16 : 8
    }
    
    func toggleFreeze() {
        if frozenImage != nil {
            frozenImage = nil
        } else {
            isCapturingFreezeFrame = true
            let settings = AVCapturePhotoSettings()
            output.capturePhoto(with: settings, delegate: self)
        }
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
        
        for input in session.inputs {
            session.removeInput(input)
        }
        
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
        guard isMoonMode else { return }
        applyMoonExposureAndFocus()
    }
    
    func updateManualFocus(_ focus: Float) {
        manualFocus = focus
        guard isMoonMode else { return }
        applyMoonExposureAndFocus()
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
            
            // Eğer "Dondur" butonuna basıldıysa sadece ekranda dondur ve çık
            if isCapturingFreezeFrame {
                isCapturingFreezeFrame = false
                DispatchQueue.main.async {
                    self.frozenImage = fixed
                }
                return
            }
            
            capturedImages.append(fixed)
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
                let singleImg = applyFiltersIfNeeded(to: capturedImages.first)
                finishProcessing(finalImage: singleImg)
            } else {
                savedMessage = "\(targetBurstCount) Kare Birleştirildi ve Kaydedildi!"
                DispatchQueue.main.async {
                    self.statusMessage = "\(targetBurstCount) kare hizalanıp netleştiriliyor..."
                }
                DispatchQueue.global(qos: .userInitiated).async {
                    self.processAndStackImages()
                }
            }
        }
    }
    
    private func applyFiltersIfNeeded(to image: UIImage?) -> UIImage? {
        guard let img = image, let cg = img.cgImage else { return image }
        if !isMonochrome { return img }
        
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
        
        if isMonochrome {
            let mono = CIFilter.photoEffectNoir()
            mono.inputImage = processedCI
            if let monoOut = mono.outputImage {
                processedCI = monoOut
            }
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
        
        DispatchQueue.main.async {
            self.lastCapturedImage = image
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
