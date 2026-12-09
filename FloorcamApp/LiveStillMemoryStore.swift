import UIKit

/// In-memory stills for the current app session (live captures only).
@MainActor
final class LiveStillMemoryStore {
  private var images: [String: UIImage] = [:]

  func store(_ image: UIImage, forPhotoID photoID: String) {
    images[photoID] = image
  }

  func image(forPhotoID photoID: String) -> UIImage? {
    images[photoID]
  }
}