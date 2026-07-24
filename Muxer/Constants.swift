import Foundation

// MARK: - XMP Template
// XMP metadata template for Google Photos Motion Photo recognition
let xmpTemplate = """
<x:xmpmeta xmlns:x="adobe:ns:meta/" x:xmptk="Adobe XMP Core 5.1.0-jc003">
  <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
    <rdf:Description rdf:about=""
        xmlns:GCamera="http://ns.google.com/photos/1.0/camera/"
        xmlns:Container="http://ns.google.com/photos/1.0/container/"
        xmlns:Item="http://ns.google.com/photos/1.0/container/item/"
        xmlns:HDRGainMap="http://ns.apple.com/HDRGainMap/1.0/"
      GCamera:MotionPhoto="1"
      GCamera:MotionPhotoVersion="1"
      GCamera:MotionPhotoPresentationTimestampUs="__TIMESTAMP__">
      <Container:Directory>
        <rdf:Seq>
          <rdf:li rdf:parseType="Resource">
            <Container:Item
              Item:Mime="__IMAGE_MIME__"
              Item:Semantic="Primary"
              Item:Length="0"
              Item:Padding="__IMAGE_PADDING__"/>
          </rdf:li>
          <rdf:li rdf:parseType="Resource">
            <Container:Item
              Item:Mime="video/quicktime"
              Item:Semantic="MotionPhoto"
              Item:Length="__VIDEO_LENGTH__"
              Item:Padding="0"/>
          </rdf:li>
        </rdf:Seq>
      </Container:Directory>
    </rdf:Description>
  </rdf:RDF>
</x:xmpmeta>
"""

// MARK: - Box Sizes
let mpvdBoxSize: Int = 8
let mpvdBoxName = Data("mpvd".utf8)

let sefdBoxSize: Int = 8
let sefdBoxName = Data("sefd".utf8)

// MARK: - Samsung Tag IDs
// Ordered dictionary of Samsung SEF tag identifiers
// Order matters: tags are written and indexed in this exact sequence
struct SamsungTagID {
    let name: String
    let id: Data

    static let allTags: [SamsungTagID] = [
        SamsungTagID(name: "Image_UTC_Data",           id: Data([0x00, 0x00, 0x01, 0x0a])),
        SamsungTagID(name: "MCC_Data",                 id: Data([0x00, 0x00, 0xa1, 0x0a])),
        SamsungTagID(name: "Camera_Scene_Info",        id: Data([0x00, 0x00, 0x01, 0x0d])),
        SamsungTagID(name: "Color_Display_P3",         id: Data([0x00, 0x00, 0xc1, 0x0c])),
        SamsungTagID(name: "Camera_Capture_Mode_Info", id: Data([0x00, 0x00, 0x61, 0x0c])),
        SamsungTagID(name: "MotionPhoto_Data",         id: Data([0x00, 0x00, 0x30, 0x0a])),
        SamsungTagID(name: "MotionPhoto_Version",      id: Data([0x00, 0x00, 0x31, 0x0a])),
    ]

    static func id(for name: String) -> Data? {
        allTags.first(where: { $0.name == name })?.id
    }
}

// MARK: - Samsung SEFH Version
let samsungSEFHVersion: Int32 = 107

// MARK: - Image Types
enum ImageType: String {
    case heic
    case jpeg

    var mimeType: String {
        switch self {
        case .heic: return "image/heic"
        case .jpeg: return "image/jpeg"
        }
    }
}
