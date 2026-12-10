import ARKit
import FloorcamCore
import SceneKit
import SwiftUI

struct LiveCaptureView: View {
  @Environment(\.dismiss) private var dismiss
  @State private var model = LiveCaptureViewModel()

  var localPlanContext: LiveCapturePlanContext?
  let onComplete: (LiveCaptureResult) -> Void

  var body: some View {
    NavigationStack {
      ZStack {
        ARViewfinderRepresentable(session: model.arViewSession)
          .ignoresSafeArea()
        if let preview = model.previewImage {
          Image(uiImage: preview)
            .resizable()
            .scaledToFill()
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityIdentifier("live-viewfinder")
        }
        viewfinderChrome
      }
      .navigationTitle("Live iPhone")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Close") {
            model.pauseAndTeardown()
            dismiss()
          }
          .accessibilityIdentifier("live-close")
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") {
            model.dismissWithResults()
            dismiss()
          }
          .disabled(!model.canCommitLiveSession)
          .accessibilityIdentifier("live-done")
        }
      }
      .onAppear {
        model.begin(localPlanContext: localPlanContext) { result in
          onComplete(result)
        }
      }
      .onDisappear {
        model.pauseAndTeardown()
      }
    }
  }

  private var viewfinderChrome: some View {
    VStack {
      Text(model.statusMessage)
        .font(.footnote)
        .multilineTextAlignment(.center)
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial)
        .accessibilityIdentifier("live-status")

      if let banner = model.rejectionBanner {
        Text(banner)
          .font(.footnote.weight(.semibold))
          .foregroundStyle(.white)
          .multilineTextAlignment(.center)
          .padding(8)
          .frame(maxWidth: .infinity)
          .background(Color.red.opacity(0.85))
          .accessibilityIdentifier("live-rejection-banner")
      }

      Spacer()

      HStack(spacing: 12) {
        Button("Record A") { model.recordMarkA() }
          .buttonStyle(.borderedProminent)
          .disabled(model.recordedFieldA != nil)
          .accessibilityIdentifier("live-record-a")

        Button("Record B") { model.recordMarkB() }
          .buttonStyle(.borderedProminent)
          .disabled(model.recordedFieldA == nil || model.recordedFieldB != nil)
          .accessibilityIdentifier("live-record-b")

        Button("Capture") { model.captureStill() }
          .buttonStyle(.borderedProminent)
          .tint(.orange)
          .disabled(model.recordedFieldB == nil)
          .accessibilityIdentifier("live-capture")
      }
      .padding()
      .background(.ultraThinMaterial)
    }
  }
}

private struct ARViewfinderRepresentable: UIViewRepresentable {
  let session: ARSession

  func makeUIView(context: Context) -> ARSCNView {
    let view = ARSCNView(frame: .zero)
    view.session = session
    view.automaticallyUpdatesLighting = true
    view.scene = SCNScene()
    view.isHidden = true
    return view
  }

  func updateUIView(_ uiView: ARSCNView, context: Context) {
    if uiView.session !== session {
      uiView.session = session
    }
  }
}