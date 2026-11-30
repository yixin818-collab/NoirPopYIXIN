import CoreMotion
import Foundation
import QuartzCore
import UIKit

/// Low-power 20Hz CoreMotion accelerometer controller driving idle jelly jiggle on `TileNode.bodyNode`.
///
/// Power & lifecycle guarantees:
/// - Silently skips on devices without accelerometer hardware (e.g. Simulator).
/// - Immediately stops hardware updates on app resign-active / background or when leaving the board.
/// - Applies high-pass delta filtering so steady gravity tilt never shakes tiles; only real motion jiggles them.
final class MotionJiggleController {
    static let isEnabledStorageKey = "com.yixin.noirpop.motion.jiggleEnabled"

    static var isEnabled: Bool {
        get {
            if UserDefaults.standard.object(forKey: isEnabledStorageKey) != nil {
                return UserDefaults.standard.bool(forKey: isEnabledStorageKey)
            }
            return true
        }
        set {
            UserDefaults.standard.set(newValue, forKey: isEnabledStorageKey)
            NotificationCenter.default.post(name: .noirMotionJiggleSettingChanged, object: nil)
        }
    }

    private let motionManager = CMMotionManager()
    private var isBoardActive: Bool = false
    private var isPolling: Bool = false

    private var hasPreviousSample: Bool = false
    private var lastAccelX: Double = 0
    private var lastAccelY: Double = 0
    private var lastEmitTime: CFTimeInterval = 0

    private var onJiggle: ((CGFloat, CGFloat) -> Void)?

    init() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleWillResignActive),
            name: UIApplication.willResignActiveNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDidEnterBackground),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDidBecomeActive),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleSettingChanged),
            name: .noirMotionJiggleSettingChanged,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        stopHardwareUpdates()
    }

    /// Activates accelerometer monitoring while the game board is visible on screen.
    func start(onJiggle: @escaping (CGFloat, CGFloat) -> Void) {
        self.onJiggle = onJiggle
        self.isBoardActive = true
        updateHardwareState()
    }

    /// Immediately stops accelerometer updates when leaving the game scene.
    func stop() {
        self.isBoardActive = false
        self.onJiggle = nil
        stopHardwareUpdates()
    }

    @objc private func handleWillResignActive() {
        stopHardwareUpdates()
    }

    @objc private func handleDidEnterBackground() {
        stopHardwareUpdates()
    }

    @objc private func handleDidBecomeActive() {
        updateHardwareState()
    }

    @objc private func handleSettingChanged() {
        updateHardwareState()
    }

    private func updateHardwareState() {
        guard isBoardActive,
              MotionJiggleController.isEnabled,
              motionManager.isAccelerometerAvailable else {
            stopHardwareUpdates()
            return
        }
        guard !isPolling else { return }

        hasPreviousSample = false
        motionManager.accelerometerUpdateInterval = 1.0 / 20.0
        motionManager.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
            guard let self = self,
                  self.isBoardActive,
                  MotionJiggleController.isEnabled,
                  let accel = data?.acceleration else { return }

            if !self.hasPreviousSample {
                self.lastAccelX = accel.x
                self.lastAccelY = accel.y
                self.hasPreviousSample = true
                return
            }

            let dx = accel.x - self.lastAccelX
            let dy = accel.y - self.lastAccelY
            self.lastAccelX = accel.x
            self.lastAccelY = accel.y

            let magnitude = hypot(dx, dy)
            guard magnitude >= 0.30 else { return }

            let now = CACurrentMediaTime()
            guard now - self.lastEmitTime >= 0.085 else { return }
            self.lastEmitTime = now

            let clampedX = CGFloat(min(max(dx * 1.35, -1.0), 1.0))
            let clampedY = CGFloat(min(max(dy * 1.35, -1.0), 1.0))
            self.onJiggle?(clampedX, clampedY)
            HapticManager.shared.playMotionJiggle()
        }
        isPolling = true
    }

    private func stopHardwareUpdates() {
        if motionManager.isAccelerometerActive || isPolling {
            motionManager.stopAccelerometerUpdates()
        }
        isPolling = false
        hasPreviousSample = false
    }
}

extension Notification.Name {
    static let noirMotionJiggleSettingChanged = Notification.Name("com.yixin.noirpop.motion.jiggleSettingChanged")
}
