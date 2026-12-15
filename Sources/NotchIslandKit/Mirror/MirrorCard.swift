import AVFoundation
import SwiftUI

/// A quick look at yourself before a call, flipped like a mirror. The Island tab shows on
/// every open, so the camera stays off until you click; it goes off again on a second click
/// or when the notch closes.
struct MirrorCard: View {
    @ObservedObject var camera: CameraService
    @State private var isOn = false

    var body: some View {
        Group {
            if isOn, camera.access == .granted, camera.hasCamera {
                Button(action: turnOff) {
                    CameraPreview(session: camera.session)
                        .scaleEffect(x: -1, y: 1)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("Click to turn the camera off")
                .accessibilityLabel("Camera preview. Turn the camera off")
            } else {
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        CardTitle(text: "Mirror", symbol: "person.crop.square")
                        Spacer(minLength: 0)
                        placeholder
                            .frame(maxWidth: .infinity)
                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .onDisappear(perform: turnOff)
    }

    @ViewBuilder private var placeholder: some View {
        switch camera.access {
        case .denied:
            VStack(spacing: 6) {
                Text("Camera access is off")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondaryText)
                PillButton(title: "Open Privacy Settings", action: camera.openPrivacySettings)
            }
        case .granted where isOn && !camera.hasCamera:
            Text("No camera found")
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondaryText)
        default:
            PillButton(title: "Show Camera", action: turnOn)
        }
    }

    private func turnOn() {
        guard !isOn else { return }
        isOn = true
        camera.setVisible(true)
        if camera.access == .notDetermined { camera.requestAccess() }
    }

    private func turnOff() {
        guard isOn else { return }
        isOn = false
        camera.setVisible(false)
    }
}

/// Hosts the capture session's preview layer.
private struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        view.layer = layer
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
