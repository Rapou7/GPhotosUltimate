import Foundation

/// Port of MotionPhoto2/SamsungTags.py
/// Creates the Samsung SEF video footer that is appended after image data
/// to create a Google Photos-compatible Motion Photo.
struct SamsungTags {
    private let videoBytes: Data
    private let imageType: ImageType
    private var imageSize: Int = 0
    private var tags: [(String, Data)]

    init(videoBytes: Data, imageType: ImageType = .heic) {
        self.videoBytes = videoBytes
        self.imageType = imageType

        // Initialize tags — order must match SamsungTagID.allTags iteration order
        var tags: [(String, Data)] = []
        tags.append(("MotionPhoto_Version", Data("mpv3".utf8)))

        if imageType != .heic {
            // For JPEG: embed the full video bytes in the tag
            tags.append(("MotionPhoto_Data", videoBytes))
        } else {
            // For HEIC: placeholder — will be replaced in setImageSize
            tags.append(("MotionPhoto_Data", Data("mpv2___.___." .utf8)))
        }
        self.tags = tags
    }

    /// Must be called after the final image size is known (after XMP injection if any)
    mutating func setImageSize(_ size: Int) {
        imageSize = size
        if imageType == .heic {
            // For HEIC: MotionPhoto_Data contains mpv2 marker + video offset + video size
            let videoOffset = Int32(imageSize + mpvdBoxSize)
            let videoSize = Int32(videoBytes.count)
            var mpData = Data("mpv2".utf8) // 4 bytes
            mpData.appendBigEndian(videoOffset)   // 4 bytes
            mpData.appendBigEndian(videoSize)     // 4 bytes
            setTagValue("MotionPhoto_Data", mpData) // total 12 bytes
        }
    }

    /// Builds the complete video footer to append after image data
    func videoFooter() -> Data {
        // Build tag_data: concatenation of all tag entries
        var tagData = Data()
        var tagLengths: [String: Int] = [:]

        let activeTagNames = tags.map { $0.0 }

        for tagDef in SamsungTagID.allTags {
            guard let tagValue = value(for: tagDef.name) else { continue }

            var tagBytes = Data()
            tagBytes.append(tagDef.id)                          // 4 bytes: tag ID
            tagBytes.appendLittleEndian(Int32(tagDef.name.count)) // 4 bytes: tag name length (LE)
            tagBytes.append(Data(tagDef.name.utf8))              // N bytes: tag name string
            tagBytes.append(tagValue)                            // M bytes: tag value

            tagData.append(tagBytes)
            tagLengths[tagDef.name] = tagBytes.count
        }

        // Calculate reverse offsets (bytes from end of tag_data to start of each tag)
        var tagOffsets: [String: Int] = [:]
        for tagDef in SamsungTagID.allTags {
            guard tagLengths[tagDef.name] != nil else { continue }
            let currentLength = tagLengths[tagDef.name]!

            for precedingTagDef in SamsungTagID.allTags {
                guard activeTagNames.contains(precedingTagDef.name) else { continue }
                tagOffsets[precedingTagDef.name, default: 0] += currentLength
                if precedingTagDef.name == tagDef.name { break }
            }
        }

        // Build SEFH (Samsung Embedded Format Header)
        var sefh = Data()
        sefh.append(Data("SEFH".utf8))
        sefh.appendLittleEndian(samsungSEFHVersion)       // SEFH version 107 (LE)
        sefh.appendLittleEndian(Int32(activeTagNames.count)) // number of tags (LE)

        for tagDef in SamsungTagID.allTags {
            guard let offset = tagOffsets[tagDef.name],
                  let length = tagLengths[tagDef.name] else { continue }
            sefh.append(tagDef.id)                      // 4 bytes: tag ID
            sefh.appendLittleEndian(Int32(offset))      // 4 bytes: reverse offset (LE)
            sefh.appendLittleEndian(Int32(length))      // 4 bytes: tag entry length (LE)
        }

        let sefhLen = sefh.count
        sefh.appendLittleEndian(Int32(sefhLen))         // 4 bytes: SEFH header length (LE)
        sefh.append(Data("SEFT".utf8))                  // 4 bytes: SEFT marker

        // Assemble the final footer
        var result = Data()
        if imageType == .heic {
            // HEIC: wrap everything in an mpvd ISOBMFF box
            result.append(videoBytes) // actual video data

            // SEFD box wrapping the tag data + SEFH
            let sefdSize = Int32(tagData.count + sefh.count + sefdBoxSize)
            result.appendBigEndian(sefdSize)             // 4 bytes: sefd box size (BE)
            result.append(sefdBoxName)                   // 4 bytes: "sefd"
        }

        result.append(tagData)
        result.append(sefh)

        if imageType == .heic {
            // Wrap in mpvd box
            let mpvdSize = Int32(result.count + mpvdBoxSize)
            var mpvdHeader = Data()
            mpvdHeader.appendBigEndian(mpvdSize)         // 4 bytes: mpvd box size (BE)
            mpvdHeader.append(mpvdBoxName)               // 4 bytes: "mpvd"
            result = mpvdHeader + result
        }

        return result
    }

    /// Get image padding value for XMP
    func getImagePadding() -> Int {
        if imageType == .heic {
            return mpvdBoxSize
        }
        // For JPEG: calculate offset to where MotionPhoto_Data value starts
        var size = 0
        for tagDef in SamsungTagID.allTags {
            guard value(for: tagDef.name) != nil else { continue }
            size += tagDef.id.count          // 4
            size += 4                         // tag name length field
            size += tagDef.name.count         // tag name
            if tagDef.name == "MotionPhoto_Data" { return size }
            size += value(for: tagDef.name)!.count
        }
        return -1
    }

    /// Get video size for XMP
    func getVideoSize() -> Int {
        return videoFooter().count - getImagePadding()
    }

    // MARK: - Private helpers

    private func value(for name: String) -> Data? {
        tags.first(where: { $0.0 == name })?.1
    }

    private mutating func setTagValue(_ name: String, _ value: Data) {
        if let idx = tags.firstIndex(where: { $0.0 == name }) {
            tags[idx] = (name, value)
        }
    }
}

// MARK: - Data Extension for Binary Packing

extension Data {
    mutating func appendBigEndian(_ value: Int32) {
        var big = value.bigEndian
        append(Data(bytes: &big, count: 4))
    }

    mutating func appendLittleEndian(_ value: Int32) {
        var little = value.littleEndian
        append(Data(bytes: &little, count: 4))
    }

    mutating func appendBigEndian(_ value: UInt32) {
        var big = value.bigEndian
        append(Data(bytes: &big, count: 4))
    }
}
