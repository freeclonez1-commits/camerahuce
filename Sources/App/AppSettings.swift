import Foundation
import Combine
import SwiftUI

@MainActor
final class AppSettings: ObservableObject {
    private enum Keys {
        static let saveOriginalCopy = "camguidelut.saveOriginalCopy"
        static let hapticsEnabled = "camguidelut.hapticsEnabled"
        static let shutterSoundEnabled = "camguidelut.shutterSoundEnabled"
        static let selectedAspectRatio = "camguidelut.selectedAspectRatio"
        static let lutIntensity = "camguidelut.lutIntensity"
    }

    private let defaults: UserDefaults

    @Published var saveOriginalCopy: Bool {
        didSet { defaults.set(saveOriginalCopy, forKey: Keys.saveOriginalCopy) }
    }

    @Published var hapticsEnabled: Bool {
        didSet { defaults.set(hapticsEnabled, forKey: Keys.hapticsEnabled) }
    }

    @Published var shutterSoundEnabled: Bool {
        didSet { defaults.set(shutterSoundEnabled, forKey: Keys.shutterSoundEnabled) }
    }

    @Published var selectedAspectRatio: CameraAspectRatio {
        didSet { defaults.set(selectedAspectRatio.rawValue, forKey: Keys.selectedAspectRatio) }
    }

    @Published var lutIntensity: Double {
        didSet { defaults.set(min(max(lutIntensity, 0.0), 1.0), forKey: Keys.lutIntensity) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if defaults.object(forKey: Keys.saveOriginalCopy) != nil {
            self.saveOriginalCopy = defaults.bool(forKey: Keys.saveOriginalCopy)
        } else {
            self.saveOriginalCopy = false
        }

        if defaults.object(forKey: Keys.hapticsEnabled) != nil {
            self.hapticsEnabled = defaults.bool(forKey: Keys.hapticsEnabled)
        } else {
            self.hapticsEnabled = true
        }

        if defaults.object(forKey: Keys.shutterSoundEnabled) != nil {
            self.shutterSoundEnabled = defaults.bool(forKey: Keys.shutterSoundEnabled)
        } else {
            self.shutterSoundEnabled = true
        }

        if let rawRatio = defaults.string(forKey: Keys.selectedAspectRatio),
           let ratio = CameraAspectRatio(rawValue: rawRatio) {
            self.selectedAspectRatio = ratio
        } else {
            self.selectedAspectRatio = .fourThree
        }

        if defaults.object(forKey: Keys.lutIntensity) != nil {
            self.lutIntensity = min(max(defaults.double(forKey: Keys.lutIntensity), 0.0), 1.0)
        } else {
            self.lutIntensity = 0.80
        }
    }
}
