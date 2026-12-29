//
//  BiometricAuthManager.swift
//  DailyMoodTracker
//
//  Handles Face ID, Touch ID, Optic ID, and device Passcode authentication
//  with single-flight protection to avoid overlapping prompts.
//

import Foundation
import LocalAuthentication

final class BiometricAuthManager {
    static let shared = BiometricAuthManager()

    enum BiometryKind: Equatable {
        case faceID
        case touchID
        case opticID
        case passcode
        case unavailable

        var displayName: String {
            switch self {
            case .faceID: return "Face ID"
            case .touchID: return "Touch ID"
            case .opticID: return "Optic ID"
            case .passcode: return L10n.string("Passcode")
            case .unavailable: return L10n.string("Passcode")
            }
        }

        var systemImage: String {
            switch self {
            case .faceID: return "faceid"
            case .touchID: return "touchid"
            case .opticID: return "opticid"
            case .passcode, .unavailable: return "lock.fill"
            }
        }

        var unlockButtonTitle: String {
            L10n.format("Unlock with %@", displayName)
        }

        var settingsTitle: String {
            L10n.format("App Lock (%@)", displayName)
        }
    }

    private var isAuthenticating = false

    private init() {}

    func currentBiometryKind() -> BiometryKind {
        let context = LAContext()
        var bioError: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &bioError) {
            switch context.biometryType {
            case .faceID: return .faceID
            case .touchID: return .touchID
            case .opticID: return .opticID
            default: break
            }
        }
        var passError: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &passError) {
            return .passcode
        }
        return .unavailable
    }

    func authenticate(reason: String, completion: @escaping (Result<Void, Error>) -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            guard !self.isAuthenticating else { return }

            let context = LAContext()
            context.localizedFallbackTitle = L10n.string("Use Passcode")
            var error: NSError?

            guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
                let fallbackError = error ?? NSError(
                    domain: LAErrorDomain,
                    code: LAError.passcodeNotSet.rawValue,
                    userInfo: [NSLocalizedDescriptionKey: L10n.string("Device authentication is not configured on this device.")]
                )
                completion(.failure(fallbackError))
                return
            }

            self.isAuthenticating = true
            context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { [weak self] success, evalError in
                DispatchQueue.main.async {
                    self?.isAuthenticating = false
                    if success {
                        completion(.success(()))
                    } else {
                        let err = evalError ?? NSError(
                            domain: LAErrorDomain,
                            code: LAError.authenticationFailed.rawValue,
                            userInfo: [NSLocalizedDescriptionKey: L10n.string("Authentication failed. Please try again.")]
                        )
                        completion(.failure(err))
                    }
                }
            }
        }
    }
}
