import SwiftUI
import AVFoundation
import Photos

struct ContentView: View {
    @StateObject private var camera = CameraModel()
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            CameraPreview(session: camera.session)
                .ignoresSafeArea()
            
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
                    camera.capturePhoto()
                }) {
                    ZStack {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 70, height: 70)
                        Circle()
                            .stroke(Color.white, lineWidth: 3)
                            .frame(width: 82, height: 82)
                    }
                }
                .padding(.bottom, 30)
                .padding(.top, 10)
            }
            
            // Fotoğraf Çekildi Bildirimi
            if camera.photoSaved {
                Text("Galeriye Kaydedildi!")
                    .padding()
                    .background(Color.green.opacity(0.85))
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
    @Published var photoSaved: Bool = false
    
    private var output = AVCapturePhotoOutput()
    private var device: AVCaptureDevice?
    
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
        
        // iPhone 13 Pro Max 3x Telefoto Lens Seçimi
        if let telephoto = AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back) {
            device = telephoto
        } else {
            device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        }
        
        guard let device = device, let input = try? AVCaptureDeviceInput(device: device) else { return }
        
        if session.canAddInput(input) { session.addInput(input) }
        if session.canAddOutput(output) { session.addOutput(output) }
        
        session.commitConfiguration()
        DispatchQueue.global(qos: .userInitiated).async {
            self.session.startRunning()
        }
    }
    
    func setZoom(_ level: Double) {
        guard let device = device else { return }
        do {
            try device.lockForConfiguration()
            // Telefoto lens zaten 3x optik olduğu için 3x'e bölerek faktör hesaplıyoruz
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
                // Ay Modu: En düşük ISO, hızlı enstantane, sonsuz odak
                let minISO = device.activeFormat.minISO
                let fastShutter = CMTimeMake(value: 1, timescale: 400) // 1/400s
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
    
    func capturePhoto() {
        let settings = AVCapturePhotoSettings()
        output.capturePhoto(with: settings, delegate: self)
    }
    
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard let data = photo.fileDataRepresentation(), let image = UIImage(data: data) else { return }
        PHPhotoLibrary.requestAuthorization { status in
            if status == .authorized || status == .limited {
                UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
                DispatchQueue.main.async {
                    self.photoSaved = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        self.photoSaved = false
                    }
                }
            }
        }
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
