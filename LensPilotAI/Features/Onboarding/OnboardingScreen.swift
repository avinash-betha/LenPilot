import AVFoundation
import SwiftUI

struct OnboardingScreen: View {
    @Bindable var model: CameraViewModel
    @State private var requesting = false
    @State private var denied = false
    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    HStack { Image(systemName: "viewfinder").font(.title2); Text("LENSPILOT").font(.system(.caption, design: .monospaced, weight: .semibold)).tracking(4) }.foregroundStyle(Color.lpGreen)
                    Spacer(minLength: 50)
                    ZStack {
                        Circle().stroke(.white.opacity(0.08), lineWidth: 1).frame(width: 220, height: 220)
                        Circle().stroke(Color.lpGreen.opacity(0.35), lineWidth: 1).frame(width: 160, height: 160)
                        Image(systemName: "camera.aperture").font(.system(size: 100, weight: .ultraLight)).foregroundStyle(Color.lpGreen)
                    }.frame(maxWidth: .infinity).padding(.bottom, 16).accessibilityHidden(true)
                    Text("A little direction.\nA better photograph.").font(.system(size: 40, weight: .light, design: .rounded)).tracking(-1)
                    Text("Your personal photographer, right on your iPhone. Find the light, compose with confidence, and capture your moment.").font(.body).foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 15) {
                        Label("Real guidance from your live camera", systemImage: "viewfinder")
                        Label("Originals preserved. Edits stay yours.", systemImage: "square.3.layers.3d")
                        Label("On-device intelligence. No accounts.", systemImage: "lock.shield")
                    }.font(.subheadline)
                    Spacer(minLength: 25)
                    if denied {
                        Text("Camera access is off. LensPilot needs it only while your viewfinder is visible.").font(.caption).foregroundStyle(Color.lpAmber)
                        Button("Open iPhone Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } }
                    }
                    Button {
                        Task {
                            requesting = true; defer { requesting = false }
                            #if targetEnvironment(simulator)
                            model.settings.values.onboarded = true
                            #else
                            let granted = await AVCaptureDevice.requestAccess(for: .video)
                            if granted { model.settings.values.onboarded = true } else { denied = true }
                            #endif
                        }
                    } label: {
                        HStack { Spacer(); if requesting { ProgressView() } else { Text("Open my camera"); Image(systemName: "arrow.right") }; Spacer() }.padding(12)
                    }.buttonStyle(.borderedProminent).tint(.lpGreen).foregroundStyle(.black).disabled(requesting).accessibilityIdentifier("onboardingContinue")
                    Text("Camera permission is required. Photos permission is requested only when you save. No microphone access.").font(.caption2).foregroundStyle(.secondary)
                }.padding(28).frame(minHeight: proxy.size.height, alignment: .topLeading)
            }
        }.background(Color.black).preferredColorScheme(.dark)
    }
}
