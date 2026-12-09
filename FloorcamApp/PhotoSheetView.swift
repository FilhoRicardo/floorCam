import FloorcamCore
import SwiftUI

struct PhotoSheetView: View {
    @Environment(\.dismiss) private var dismiss

    let photoID: String
    let image: UIImage

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .accessibilityIdentifier("sim-still-preview")
                    .accessibilityLabel(FixtureLiterals.offAxisStillImageAccessibilityLabel)
                Text(photoID)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("sim-still-caption")
            }
            .padding()
            .navigationTitle("Simulated still")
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