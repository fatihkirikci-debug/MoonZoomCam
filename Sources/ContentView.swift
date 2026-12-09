import SwiftUI
import AVFoundation

struct ContentView: View {
    @StateObject private var camera = CameraModel()
    @State private var lastZoomScale: CGFloat = 1.0
    @State private var showLastPhotoSheet: Bool = false
    
    private var themeColor: Color { camera.isRedNightMode ? .red : .yellow }
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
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
                                camera.setZoom(camera.currentZoom * Double(delta))
                            }
                            .onEnded { _ in lastZoomScale = 1.0 }
                    )
            }
            
            if camera.currentZoom >= 30.0 {
                ZStack {
                    Circle().stroke(themeColor.opacity(0.45), lineWidth: 1).frame(width: 180, height: 180)
                    Rectangle().fill(themeColor.opacity(0.55)).frame(width: 20, height: 1)
                    Rectangle().fill(themeColor.opacity(0.55)).frame(width: 1, height: 20)
                }.allowsHitTesting(false)
            }
            
            if camera.countdownRemaining > 0 {
                Text("\(camera.countdownRemaining)")
                    .font(.system(size: 90, weight: .bold))
                    .foregroundColor(themeColor)
                    .shadow(color: .black, radius: 10)
            }
            
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    Button(action: { camera.toggleMoonMode() }) {
                        HStack(spacing: 4) {
                            Image(systemName: camera.isMoonMode ? "moon.fill" : "moon")
                            Text(camera.isMoonMode ? "Ay: AÇIK" : "Ay")
                        }
                        .padding(.horizontal, 10).padding(.vertical, 8)
                        .background(camera.isMoonMode ? themeColor : Color.black.opacity(0.6))
                        .foregroundColor(camera.isMoonMode ? .black : themeColor)
                        .cornerRadius(20).font(.caption.bold())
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
                        Text(camera.isMultiFrameActive ? "\(camera.stackFrameCount)x Stack" : "Tek")
                            .font(.caption2.bold())
                            .foregroundColor(camera.isMultiFrameActive ? (camera.isRedNightMode ? .red : .green) : themeColor.opacity(0.7))
                    }.padding(8).background(Color.black.opacity(0.6)).cornerRadius(12)
                }.padding(.horizontal, 12).padding(.top, 8)
                HStack(spacing: 8) {
                    Button(action: { camera.cycleTimer() }) {
                        HStack(spacing: 3) {
                            Image(systemName: "timer")
                            Text(camera.timerSeconds == 0 ? "0s" : "\(camera.timerSeconds)s")
                        }
                        .font(.caption.bold()).padding(.horizontal, 10).padding(.vertical, 7)
                        .background(camera.timerSeconds > 0 ? themeColor : Color.black.opacity(0.6))
                        .foregroundColor(camera.timerSeconds > 0 ? .black : themeColor).cornerRadius(16)
                    }
                    
                    Button(action: { camera.toggleStackCount() }) {
                        HStack(spacing: 3) {
                            Image(systemName: "square.stack.3d.up.fill")
                            Text("\(camera.stackFrameCount) Kare")
                        }
                        .font(.caption.bold()).padding(.horizontal, 10).padding(.vertical, 7)
                        .background(camera.stackFrameCount == 16 ? themeColor : Color.black.opacity(0.6))
                        .foregroundColor(camera.stackFrameCount == 16 ? .black : themeColor).cornerRadius(16)
                    }
                    
                    Button(action: { camera.toggleFreeze() }) {
                        HStack(spacing: 3) {
                            Image(systemName: camera.frozenImage != nil ? "play.fill" : "snowflake")
                            Text(camera.frozenImage != nil ? "Devam Et" : "Dondur")
                        }
                        .font(.caption.bold()).padding(.horizontal, 10).padding(.vertical, 7)
                        .background(camera.frozenImage != nil ? themeColor : Color.black.opacity(0.6))
                        .foregroundColor(camera.frozenImage != nil ? .black : themeColor).cornerRadius(16)
                    }
                    Spacer()
                }.padding(.horizontal, 12)
                
                if camera.isMoonMode {
                    VStack(spacing: 6) {
                        VStack(spacing: 2) {
                            Text("Parlaklık (Enstantane: 1/\(Int(camera.shutterSpeed))s)").font(.caption2).foregroundColor(themeColor)
                            Slider(value: Binding(get: { camera.shutterSpeed }, set: { camera.updateShutterSpeed($0) }), in: 100...2000, step: 50)
                                .accentColor(themeColor).padding(.horizontal, 30)
                        }
                        VStack(spacing: 2) {
                            Text(String(format: "Manuel Odak: %.2f (1.00 = Sonsuz)", camera.manualFocus)).font(.caption2).foregroundColor(themeColor)
                            Slider(value: Binding(get: { camera.manualFocus }, set: { camera.updateManualFocus($0) }), in: 0.50...1.00, step: 0.01)
                                .accentColor(themeColor).padding(.horizontal, 30)
                        }
                    }.padding(.vertical, 8).background(Color.black.opacity(0.6)).cornerRadius(12).padding(.horizontal, 12)
                }
                
                Spacer()
                
                HStack(spacing: 8) {
                    let zoomOptions = camera.isMoonMode ? [3.0, 15.0, 30.0, 60.0, 100.0, 150.0] : [0.5, 1.0, 3.0, 30.0, 100.0, 150.0]
                    ForEach(zoomOptions, id: \.self) { level in
                        Button(level == 0.5 ? "0.5x" : "\(Int(level))x") { camera.setZoom(level) }
                            .font(.caption.bold()).frame(width: 46, height: 46)
                            .background(abs(camera.currentZoom - level) < 0.3 ? themeColor : Color.black.opacity(0.6))
                            .foregroundColor(abs(camera.currentZoom - level) < 0.3 ? .black : themeColor).clipShape(Circle())
                    }
                }
                
                Slider(value: Binding(get: { camera.currentZoom }, set: { camera.setZoom($0) }), in: (camera.isMoonMode ? 3.0 : 0.5)...150.0)
                    .accentColor(themeColor).padding(.horizontal, 30)
                
                ZStack {
                    HStack {
                        if let lastImg = camera.lastCapturedImage {
                            Button(action: { showLastPhotoSheet = true }) {
                                Image(uiImage: lastImg).resizable().scaledToFill().frame(width: 54, height: 54)
                                    .clipShape(Circle()).overlay(Circle().stroke(themeColor, lineWidth: 2))
                            }.padding(.leading, 30)
                        }
                        Spacer()
                    }
                    Button(action: {
                        if !camera.isProcessing && camera.countdownRemaining == 0 { camera.startCaptureFlow() }
                    }) {
                        ZStack {
                            Circle().fill(camera.isProcessing ? Color.gray : (camera.isRedNightMode ? Color.red : Color.white)).frame(width: 70, height: 70)
                            Circle().stroke(camera.isMultiFrameActive ? themeColor : Color.white, lineWidth: 3).frame(width: 82, height: 82)
                            if camera.isProcessing { ProgressView().progressViewStyle(CircularProgressViewStyle(tint: .black)) }
                        }
                    }.disabled(camera.isProcessing || camera.countdownRemaining > 0)
                }.padding(.bottom, 30).padding(.top, 10)
            }
            
            if camera.isProcessing {
                VStack(spacing: 10) {
                    ProgressView().scaleEffect(1.5).tint(themeColor)
                    Text(camera.statusMessage).font(.headline).foregroundColor(themeColor)
                }.padding(24).background(Color.black.opacity(0.85)).cornerRadius(16)
            } else if camera.photoSaved {
                Text(camera.savedMessage).font(.headline).padding()
                    .background(camera.isRedNightMode ? Color.red.opacity(0.9) : Color.green.opacity(0.9))
                    .foregroundColor(.white).cornerRadius(12)
            }
        }
        .onAppear { camera.checkPermissions() }
        .sheet(isPresented: $showLastPhotoSheet) {
            if let img = camera.lastCapturedImage {
                ZStack {
                    Color.black.ignoresSafeArea()
                    VStack {
                        HStack {
                            Spacer()
                            Button("Kapat") { showLastPhotoSheet = false }.font(.headline).foregroundColor(themeColor).padding()
                        }
                        Spacer()
                        Image(uiImage: img).resizable().scaledToFit()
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
        let view = UIView(frame: UIScreen.main.bounds)
        let previewLayer = AVCaptureVideoPreviewLayer(session: session)
        previewLayer.frame = view.frame
        previewLayer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(previewLayer)
        return view
    }
    func updateUIView(_ uiView: UIView, context: Context) {}
}
