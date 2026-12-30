import Foundation
import Combine
import CoreMotion
import UIKit

@MainActor
final class MotionService: ObservableObject {
    @Published private(set) var reading: AngleReading = .initial

    @Published var isFrontCamera: Bool = false {
        didSet { recalculateFromLastSample() }
    }

    @Published var targetPitch: PitchTargetRange? = nil {
        didSet {
            hapticGate = HapticGateState()
            recalculateFromLastSample()
        }
    }

    @Published var isPitchLockEnabled: Bool = true {
        didSet {
            hapticGate = HapticGateState()
            recalculateFromLastSample()
        }
    }

    var hapticsEnabled: Bool = true

    private let motionManager = CMMotionManager()
    private let impactGenerator = UIImpactFeedbackGenerator(style: .light)
    private var smoothedGravity: GravitySample?
    private var hapticGate = HapticGateState()
    private var isRunning = false

    func start() {
        guard !isRunning else { return }
        guard motionManager.isDeviceMotionAvailable else { return }

        isRunning = true
        impactGenerator.prepare()
        motionManager.deviceMotionUpdateInterval = 1.0 / 60.0

        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            let raw = GravitySample(
                x: motion.gravity.x,
                y: motion.gravity.y,
                z: motion.gravity.z
            )
            self.processSample(raw)
        }
    }

    func stop() {
        guard isRunning else { return }
        motionManager.stopDeviceMotionUpdates()
        isRunning = false
    }

    private func processSample(_ raw: GravitySample) {
        let smoothed = AngleMath.smooth(previous: smoothedGravity, current: raw, alpha: 0.18)
        smoothedGravity = smoothed

        reading = AngleMath.evaluate(
            gravity: smoothed,
            isFrontCamera: isFrontCamera,
            targetPitch: targetPitch,
            isPitchLockEnabled: isPitchLockEnabled
        )

        let shouldVibrate = AngleMath.updateHapticGate(
            state: &hapticGate,
            gravity: smoothed,
            isFrontCamera: isFrontCamera,
            targetPitch: targetPitch,
            isPitchLockEnabled: isPitchLockEnabled,
            now: ProcessInfo.processInfo.systemUptime
        )

        if shouldVibrate && hapticsEnabled {
            impactGenerator.impactOccurred(intensity: 0.75)
            impactGenerator.prepare()
        }
    }

    private func recalculateFromLastSample() {
        guard let smoothedGravity else { return }
        reading = AngleMath.evaluate(
            gravity: smoothedGravity,
            isFrontCamera: isFrontCamera,
            targetPitch: targetPitch,
            isPitchLockEnabled: isPitchLockEnabled
        )
    }
}
