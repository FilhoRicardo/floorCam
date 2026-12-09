import Foundation

public enum SimulatedStillCatalog: Sendable {
    public static func bundledImageName(forPhotoID photoID: String) -> String? {
        switch photoID {
        case FixtureLiterals.offAxisPhotoID:
            FixtureLiterals.offAxisStillImageBaseName
        default:
            nil
        }
    }
}