import AppKit
import AVFoundation
import os

enum CameraAccess: Equatable {
    case granted, notDetermined, denied

    /// From `AVAuthorizationStatus.rawValue`: 3 authorized, 0 not determined, 1/2 restricted/denied.
    init(rawStatus: Int) {
        switch rawStatus {
        case 3: self = .granted
        case 0: self = .notDetermined
        default: self = .denied
        }
    }

    /// The camera is on only while the Mirror tab is on screen and access was given.
    func shouldRun(visible: Bool) -> Bool {
        self == .granted && visible
    }
}

/// The camera behind the Mirror tab. It never asks for access on its own: the tab's button
/// does. The session starts when the tab appears and stops when it goes away, so the green
/// camera light is on only while the mirror is visible.
final class CameraService: ObservableObject {
    @Published private(set) var access = CameraAccess(rawStatus: AVCaptureDevice.authorizationStatus(for: .video).rawValue)
    @Published private(set) var hasCamera = true

    let session = AVCaptureSession()
    /// AVCaptureSession start/stop block, so they run here; `configured` is only touched here.
    private let queue = DispatchQueue(label: "dev.notchisland.camera")
    private var configured = false
    private var visible = false
    private var viewers = ViewerCount()
    private let log = Logger(subsystem: "dev.notchisland.app", category: "camera")

    func setVisible(_ visible: Bool) {
        switch viewers.set(visible) {
        case .unchanged: return
        case .started: self.visible = true
        case .stopped: self.visible = false
        }
        refreshAccess()
        apply()
    }

    func requestAccess() {
        AVCaptureDevice.requestAccess(for: .video) { [weak self] _ in
            DispatchQueue.main.async {
                self?.refreshAccess()
                self?.apply()
            }
        }
    }

    func openPrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") else { return }
        NSWorkspace.shared.open(url)
    }

    private func refreshAccess() {
        access = CameraAccess(rawStatus: AVCaptureDevice.authorizationStatus(for: .video).rawValue)
    }

    private func apply() {
        let run = access.shouldRun(visible: visible)
        queue.async { [weak self] in
            guard let self else { return }
            if run {
                guard self.configureIfNeeded() else { return }
                if !self.session.isRunning { self.session.startRunning() }
            } else if self.session.isRunning {
                self.session.stopRunning()
            }
        }
    }

    /// Runs on `queue`. False when there is no usable camera.
    private func configureIfNeeded() -> Bool {
        if configured { return true }
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            log.error("No usable camera")
            DispatchQueue.main.async { self.hasCamera = false }
            return false
        }
        session.beginConfiguration()
        session.sessionPreset = .medium
        session.addInput(input)
        session.commitConfiguration()
        configured = true
        DispatchQueue.main.async { self.hasCamera = true }
        return true
    }

    deinit {
        let session = session
        queue.async { if session.isRunning { session.stopRunning() } }
    }
}
