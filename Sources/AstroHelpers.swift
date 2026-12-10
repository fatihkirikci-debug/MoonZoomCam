import SwiftUI
import CoreMotion

class MotionManager: ObservableObject {
    private var motion = CMMotionManager()
    @Published var rollAngle: Double = 0.0
    @Published var isLevel: Bool = false
    
    init() {
        if motion.isDeviceMotionAvailable {
            motion.deviceMotionUpdateInterval = 0.05
            motion.startDeviceMotionUpdates(to: .main) { data, _ in
                guard let gravity = data?.gravity else { return }
                let angle = atan2(gravity.x, -gravity.y) * 180 / .pi
                self.rollAngle = angle
                self.isLevel = abs(angle) < 1.2
            }
        }
    }
}

struct MoonPhaseHelper {
    static func currentPhaseInfo() -> String {
        // Bilinen referans yeni ay: 6 Ocak 2000 18:14 UTC
        let knownNewMoon = Date(timeIntervalSince1970: 947182440)
        let synodicMonth = 29.53058867 * 86400.0
        let elapsed = Date().timeIntervalSince(knownNewMoon)
        let phase = (elapsed.truncatingRemainder(dividingBy: synodicMonth)) / synodicMonth
        let normalizedPhase = phase < 0 ? phase + 1.0 : phase
        
        let illumination = Int(round((1.0 - cos(normalizedPhase * 2.0 * .pi)) / 2.0 * 100.0))
        
        let name: String
        switch normalizedPhase {
        case 0.0..<0.06, 0.94...1.0: name = "Yeni Ay"
        case 0.06..<0.22: name = "Hilal (Büyüyen)"
        case 0.22..<0.28: name = "İlk Dördün"
        case 0.28..<0.47: name = "Şişkin Ay"
        case 0.47..<0.53: name = "Dolunay"
        case 0.53..<0.72: name = "Şişkin Ay (Küçülen)"
        case 0.72..<0.78: name = "Son Dördün"
        default: name = "Hilal (Küçülen)"
        }
        return "\(name) • %\(illumination)"
    }
}
