import SwiftUI
import AVFoundation

struct ContentView: View {
    @StateObject private var camera = CameraModel()
    @StateObject private var motion = MotionManager()
    @State private var lastZoomScale: CGFloat = 1.0
    @State private var showLastPhotoSheet: Bool = false
    @State private var sheetZoom: CGFloat = 1.0
    @State private var lastSheetZoom: CGFloat = 1.0
    private var themeColor: Color { camera.isRedNightMode ? .red : .yellow }
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let frozen = camera.frozenImage {
                Image(uiImage: frozen).resizable().scaledToFill().scaleEffect(camera.extraPreviewScale).ignoresSafeArea()
            } else {
                CameraPreview(session: camera.session).scaleEffect(camera.extraPreviewScale).ignoresSafeArea()
                    .gesture(MagnificationGesture().onChanged { val in
                        let delta = val / lastZoomScale; lastZoomScale = val
                        camera.setZoom(camera.currentZoom * Double(delta))
                    }.onEnded { _ in lastZoomScale = 1.0 })
            }
            
            // Dijital Su Terazisi (Jiroskop) ve Nişangah
            if camera.currentZoom >= 15.0 {
                ZStack {
                    // Eğim Çizgisi (Tam düz olduğunda yeşil olur)
                    Rectangle()
                        .fill(motion.isLevel ? (camera.isRedNightMode ? Color.red : Color.green) : themeColor.opacity(0.4))
                        .frame(width: 240, height: motion.isLevel ? 2 : 1)
                        .rotationEffect(.degrees(-motion.rollAngle))
                    
                    if camera.currentZoom >= 30.0 {
                        Circle().stroke(themeColor.opacity(0.45), lineWidth: 1).frame(width: 180, height: 180)
                        Rectangle().fill(themeColor.opacity(0.55)).frame(width: 1, height: 20)
                    }
                }.allowsHitTesting(false)
            }
            
            if camera.countdownRemaining > 0 {
                Text("\(camera.countdownRemaining)").font(.system(size: 90, weight: .bold)).foregroundColor(themeColor)
            }
            
            VStack(spacing: 6) {
                // Ay Evresi Bilgi Şeridi
                Text(MoonPhaseHelper.currentPhaseInfo())
                    .font(.caption2.bold())
                    .padding(.horizontal, 12).padding(.vertical, 4)
                    .background(Color.black.opacity(0.65))
                    .foregroundColor(themeColor)
                    .cornerRadius(12)
                
                HStack(spacing: 6) {
                    Button(action: { camera.toggleMoonMode() }) {
                        Label(camera.isMoonMode ? "Ay: AÇIK" : "Ay", systemImage: camera.isMoonMode ? "moon.fill" : "moon")
                            .padding(.horizontal, 10).padding(.vertical, 8)
                            .background(camera.isMoonMode ? themeColor : Color.black.opacity(0.6))
                            .foregroundColor(camera.isMoonMode ? .black : themeColor).cornerRadius(20).font(.caption.bold())
                    }
                    Button(action: { camera.isMonochrome.toggle() }) {
                        Text("S/B").font(.caption.bold()).padding(.horizontal, 10).padding(.vertical, 8)
                            .background(camera.isMonochrome ? themeColor : Color.black.opacity(0.6))
                            .foregroundColor(camera.isMonochrome ? .black : themeColor).cornerRadius(20)
                    }
                    Button(action: { camera.isRedNightMode.toggle() }) {
                        Image(systemName: "eye.fill").font(.caption.bold()).padding(8)
                            .background(camera.isRedNightMode ? Color.red : Color.black.opacity(0.6))
                            .foregroundColor(camera.isRedNightMode ? .black : .red).clipShape(Circle())
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(String(format: "%.1fx", camera.currentZoom)).font(.headline.bold()).foregroundColor(themeColor)
                        Text(camera.isMultiFrameActive ? "\(camera.stackFrameCount)x" : "Tek").font(.caption2.bold()).foregroundColor(themeColor)
                    }.padding(8).background(Color.black.opacity(0.6)).cornerRadius(12)
                }.padding(.horizontal, 12)
                HStack(spacing: 8) {
                    Button(action: { camera.cycleTimer() }) {
                        Label(camera.timerSeconds == 0 ? "0s" : "\(camera.timerSeconds)s", systemImage: "timer")
                            .font(.caption.bold()).padding(.horizontal, 10).padding(.vertical, 7)
                            .background(camera.timerSeconds > 0 ? themeColor : Color.black.opacity(0.6))
                            .foregroundColor(camera.timerSeconds > 0 ? .black : themeColor).cornerRadius(16)
                    }
                    Button(action: { camera.toggleStackCount() }) {
                        Label("\(camera.stackFrameCount) Kare", systemImage: "square.stack.3d.up.fill")
                            .font(.caption.bold()).padding(.horizontal, 10).padding(.vertical, 7)
                            .background(camera.stackFrameCount == 16 ? themeColor : Color.black.opacity(0.6))
                            .foregroundColor(camera.stackFrameCount == 16 ? .black : themeColor).cornerRadius(16)
                    }
                    Button(action: { camera.toggleFreeze() }) {
                        Label(camera.frozenImage != nil ? "Devam" : "Dondur", systemImage: camera.frozenImage != nil ? "play.fill" : "snowflake")
                            .font(.caption.bold()).padding(.horizontal, 10).padding(.vertical, 7)
                            .background(camera.frozenImage != nil ? themeColor : Color.black.opacity(0.6))
                            .foregroundColor(camera.frozenImage != nil ? .black : themeColor).cornerRadius(16)
                    }
                    Spacer()
                }.padding(.horizontal, 12)
                
                if camera.isMoonMode {
                    VStack(spacing: 4) {
                        Text("Enstantane: 1/\(Int(camera.shutterSpeed))s").font(.caption2).foregroundColor(themeColor)
                        Slider(value: Binding(get: { camera.shutterSpeed }, set: { camera.updateShutterSpeed($0) }), in: 100...2000, step: 50).accentColor(themeColor).padding(.horizontal, 30)
                        Text(String(format: "Odak: %.2f", camera.manualFocus)).font(.caption2).foregroundColor(themeColor)
                        Slider(value: Binding(get: { camera.manualFocus }, set: { camera.updateManualFocus($0) }), in: 0.50...1.00, step: 0.01).accentColor(themeColor).padding(.horizontal, 30)
                    }.padding(.vertical, 6).background(Color.black.opacity(0.6)).cornerRadius(12).padding(.horizontal, 12)
                }
                Spacer()
                HStack(spacing: 8) {
                    ForEach(camera.isMoonMode ? [3.0, 15.0, 30.0, 60.0, 100.0, 150.0] : [0.5, 1.0, 3.0, 30.0, 100.0, 150.0], id: \.self) { level in
                        Button(level == 0.5 ? "0.5x" : "\(Int(level))x") { camera.setZoom(level) }
                            .font(.caption.bold()).frame(width: 46, height: 46)
                            .background(abs(camera.currentZoom - level) < 0.3 ? themeColor : Color.black.opacity(0.6))
                            .foregroundColor(abs(camera.currentZoom - level) < 0.3 ? .black : themeColor).clipShape(Circle())
                    }
                }
                Slider(value: Binding(get: { camera.currentZoom }, set: { camera.setZoom($0) }), in: (camera.isMoonMode ? 3.0 : 0.5)...150.0).accentColor(themeColor).padding(.horizontal, 30)
                ZStack {
                    HStack {
                        if let lastImg = camera.lastCapturedImage {
                            Button(action: { sheetZoom = 1.0; lastSheetZoom = 1.0; showLastPhotoSheet = true }) {
                                Image(uiImage: lastImg).resizable().scaledToFill().frame(width: 54, height: 54).clipShape(Circle()).overlay(Circle().stroke(themeColor, lineWidth: 2))
                            }.padding(.leading, 30)
                        }
                        Spacer()
                    }
                    Button(action: { if !camera.isProcessing && camera.countdownRemaining == 0 { camera.startCaptureFlow() } }) {
                        ZStack {
                            Circle().fill(camera.isProcessing ? Color.gray : (camera.isRedNightMode ? Color.red : Color.white)).frame(width: 70, height: 70)
                            Circle().stroke(camera.isMultiFrameActive ? themeColor : Color.white, lineWidth: 3).frame(width: 82, height: 82)
                        }
                    }.disabled(camera.isProcessing || camera.countdownRemaining > 0)
                }.padding(.bottom, 30).padding(.top, 10)
            }
            if camera.isProcessing {
                VStack(spacing: 10) { ProgressView().tint(themeColor); Text(camera.statusMessage).font(.headline).foregroundColor(themeColor) }
                    .padding(24).background(Color.black.opacity(0.85)).cornerRadius(16)
            } else if camera.photoSaved {
                Text(camera.savedMessage).font(.headline).padding().background(Color.green.opacity(0.9)).foregroundColor(.white).cornerRadius(12)
            }
        }
        .onAppear { camera.checkPermissions() }
        .sheet(isPresented: $showLastPhotoSheet) {
            if let img = camera.lastCapturedImage {
                ZStack {
                    Color.black.ignoresSafeArea()
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .scaleEffect(sheetZoom)
                        .gesture(MagnificationGesture().onChanged { val in
                            let delta = val / lastSheetZoom; lastSheetZoom = val
                            sheetZoom = max(1.0, min(sheetZoom * delta, 6.0))
                        }.onEnded { _ in lastSheetZoom = 1.0 })
                    VStack {
                        HStack {
                            Text("İki parmakla yakınlaştır").font(.caption).foregroundColor(themeColor.opacity(0.7)).padding()
                            Spacer()
                            Button("Kapat") { showLastPhotoSheet = false }.font(.headline).foregroundColor(themeColor).padding()
                        }
                        Spacer()
                    }
                }
            }
        }
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: UIScreen.main.bounds); let l = AVCaptureVideoPreviewLayer(session: session)
        l.frame = view.frame; l.videoGravity = .resizeAspectFill; view.layer.addSublayer(l); return view
    }
    func updateUIView(_ uiView: UIView, context: Context) {}
}
