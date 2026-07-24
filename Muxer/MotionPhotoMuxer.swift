import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Muxes a photo and a video into a Google Photos Motion Photo.
/// Ported from MotionPhoto2/Muxer.py
class MotionPhotoMuxer {
    
    enum MuxError: Error {
        case imageSourceCreationFailed
        case imageDestinationCreationFailed
        case xmpInjectionFailed
    }
    
    /// Muxes the image and video data.
    /// - Parameters:
    ///   - imageData: The original HEIC/JPEG image data
    ///   - videoData: The original QuickTime MOV video data
    ///   - imageType: The type of the image (.heic or .jpeg)
    /// - Returns: The muxed Motion Photo data ready for upload
    func mux(imageData: Data, videoData: Data, imageType: ImageType = .heic) throws -> Data {
        
        // 1. Prepare Samsung tags and calculate video padding
        var samsungTags = SamsungTags(videoBytes: videoData, imageType: imageType)
        let imagePadding = samsungTags.getImagePadding()
        let videoLength = samsungTags.getVideoSize()
        
        // 2. We don't have a reliable way to extract the Live Photo keyframe track duration
        // without an external tool like exiftool or deep MP4 parsing.
        // Google Photos works fine with timestampUs = -1 (default).
        let timestampUs = -1
        
        // 3. Build XMP metadata
        let xmpBuilder = XMPBuilder(
            imageMime: imageType.mimeType,
            imagePadding: imagePadding,
            videoLength: videoLength,
            timestampUs: timestampUs
        )
        let xmpData = xmpBuilder.buildData()
        
        // 4. Inject XMP into the image
        let xmpImage = try injectXMP(into: imageData, xmpData: xmpData, imageType: imageType)
        
        // 5. Build Samsung video footer
        samsungTags.setImageSize(xmpImage.count)
        let videoFooter = samsungTags.videoFooter()
        
        // 6. Concatenate
        var finalData = Data()
        finalData.append(xmpImage)
        finalData.append(videoFooter)
        
        return finalData
    }
    
    /// Injects raw XMP data into an image without re-encoding the pixel data
    private func injectXMP(into imageData: Data, xmpData: Data, imageType: ImageType) throws -> Data {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil) else {
            throw MuxError.imageSourceCreationFailed
        }
        
        let mutableData = NSMutableData()
        let uti = imageType == .heic ? "public.heic" : "public.jpeg"
        
        guard let destination = CGImageDestinationCreateWithData(mutableData as CFMutableData, uti as CFString, 1, nil) else {
            throw MuxError.imageDestinationCreationFailed
        }
        
        guard let metadata = CGImageMetadataCreateFromXMPData(xmpData as CFData) else {
            throw MuxError.xmpInjectionFailed
        }
        
        let options: [CFString: Any] = [
            kCGImageDestinationMergeMetadata: true,
            kCGImageDestinationMetadata: metadata
        ]
        
        // Copy the image from source to destination, merging in the new metadata.
        // For HEIC and JPEG, this generally avoids re-encoding the compressed bitstream.
        CGImageDestinationAddImageFromSource(destination, source, 0, options as CFDictionary)
        
        if CGImageDestinationFinalize(destination) {
            return mutableData as Data
        } else {
            throw MuxError.xmpInjectionFailed
        }
    }
}
