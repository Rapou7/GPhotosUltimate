import Foundation

/// Builds XMP metadata XML for Google Photos Motion Photo recognition.
/// Port of the XMP handling from MotionPhoto2/constants.py and Muxer.py
struct XMPBuilder {
    var imageMime: String = "image/heic"
    var imagePadding: Int = 8
    var videoLength: Int = 0
    var timestampUs: Int = -1

    /// Generate the complete XMP XML string with all values filled in
    func build() -> String {
        var xmp = xmpTemplate
        xmp = xmp.replacingOccurrences(of: "__IMAGE_MIME__", with: imageMime)
        xmp = xmp.replacingOccurrences(of: "__IMAGE_PADDING__", with: String(imagePadding))
        xmp = xmp.replacingOccurrences(of: "__VIDEO_LENGTH__", with: String(videoLength))
        xmp = xmp.replacingOccurrences(of: "__TIMESTAMP__", with: String(timestampUs))
        return xmp
    }

    /// Generate XMP as UTF-8 Data
    func buildData() -> Data {
        Data(build().utf8)
    }
}
