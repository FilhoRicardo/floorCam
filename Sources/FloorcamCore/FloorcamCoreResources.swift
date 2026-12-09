import Foundation

public enum FloorcamCoreResources {
    public static func url(forResource name: String, withExtension ext: String) -> URL? {
        #if SWIFT_PACKAGE
        Bundle.module.url(forResource: name, withExtension: ext)
        #else
        Bundle.main.url(forResource: name, withExtension: ext)
        #endif
    }
}