import FloorcamCore
import SwiftUI

struct PhotoSheetView: View {
    @Environment(\.dismiss) private var dismiss

    let photoID: String
    let image: UIImage
    var isLiveCapture: Bool = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .accessibilityIdentifier(isLiveCapture ? "live-still-preview" : "sim-still-preview")
                    .accessibilityLabel(
                        isLiveCapture ? "LIVE STILL" : FixtureLiterals.offAxisStillImageAccessibilityLabel
                    )
                Text(photoID)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier(isLiveCapture ? "live-still-caption" : "sim-still-caption")
            }
            .padding()
            .navigationTitle(isLiveCapture ? "Live still" : "Simulated still")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("sim-still-done")
                }
            }
        }
    }
}