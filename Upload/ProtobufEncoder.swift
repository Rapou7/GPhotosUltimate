import Foundation

/// Minimal protobuf wire-format encoder.
/// Avoids the need for full swift-protobuf dependency.
struct ProtobufEncoder {
    var data = Data()

    mutating func appendVarint(_ value: UInt64) {
        var v = value
        while v >= 0x80 {
            data.append(UInt8(truncatingIfNeeded: v) | 0x80)
            v >>= 7
        }
        data.append(UInt8(truncatingIfNeeded: v))
    }

    mutating func appendTag(fieldNumber: Int, wireType: Int) {
        let tag = UInt64((fieldNumber << 3) | wireType)
        appendVarint(tag)
    }

    mutating func appendVarintField(fieldNumber: Int, value: UInt64) {
        appendTag(fieldNumber: fieldNumber, wireType: 0)
        appendVarint(value)
    }

    mutating func appendLengthDelimitedField(fieldNumber: Int, value: Data) {
        appendTag(fieldNumber: fieldNumber, wireType: 2)
        appendVarint(UInt64(value.count))
        data.append(value)
    }

    mutating func appendStringField(fieldNumber: Int, value: String) {
        appendLengthDelimitedField(fieldNumber: fieldNumber, value: Data(value.utf8))
    }
}

// MARK: - Specific Message Encoders

extension ProtobufEncoder {
    
    /// Encodes `GetUploadToken`
    static func encodeGetUploadToken(fileSizeBytes: Int64) -> Data {
        var encoder = ProtobufEncoder()
        encoder.appendVarintField(fieldNumber: 1, value: 1) // f1
        encoder.appendVarintField(fieldNumber: 2, value: 0) // f2
        encoder.appendVarintField(fieldNumber: 3, value: 0) // f3
        encoder.appendVarintField(fieldNumber: 4, value: 0) // f4
        encoder.appendVarintField(fieldNumber: 7, value: UInt64(fileSizeBytes)) // file_size_bytes
        return encoder.data
    }
    
    /// Encodes `HashCheck`
    static func encodeHashCheck(sha1Hash: Data) -> Data {
        // Build Field1TypeField1Type
        var f1f1 = ProtobufEncoder()
        f1f1.appendLengthDelimitedField(fieldNumber: 1, value: sha1Hash)
        
        // Build Field1Type
        var f1 = ProtobufEncoder()
        f1.appendLengthDelimitedField(fieldNumber: 1, value: f1f1.data)
        // Field2 is empty message
        var f1f2 = ProtobufEncoder()
        f1.appendLengthDelimitedField(fieldNumber: 2, value: f1f2.data)
        
        // Build root HashCheck
        var root = ProtobufEncoder()
        root.appendLengthDelimitedField(fieldNumber: 1, value: f1.data)
        
        return root.data
    }
    
    /// Encodes `CommitUpload`
    static func encodeCommitUpload(commitToken: Data, fileName: String, sha1Hash: Data, timestampMs: Int64) -> Data {
        // Build Field1TypeField1Type
        var f1f1 = ProtobufEncoder()
        f1f1.appendVarintField(fieldNumber: 1, value: 0) // field1
        f1f1.appendLengthDelimitedField(fieldNumber: 2, value: commitToken)
        
        // Build Field1TypeField4Type
        var f1f4 = ProtobufEncoder()
        f1f4.appendVarintField(fieldNumber: 1, value: UInt64(timestampMs))
        f1f4.appendVarintField(fieldNumber: 2, value: UInt64(timestampMs)) // Go code uses same value
        
        // Build Field1TypeField8TypeField1Type
        var f1f8f1 = ProtobufEncoder()
        f1f8f1.appendVarintField(fieldNumber: 1, value: 1)
        f1f8f1.appendVarintField(fieldNumber: 2, value: 1)
        f1f8f1.appendVarintField(fieldNumber: 3, value: 1)
        
        // Build Field1TypeField8Type
        var f1f8 = ProtobufEncoder()
        f1f8.appendLengthDelimitedField(fieldNumber: 1, value: f1f8f1.data)
        
        // Build Field1Type
        var f1 = ProtobufEncoder()
        f1.appendLengthDelimitedField(fieldNumber: 1, value: f1f1.data)
        f1.appendStringField(fieldNumber: 2, value: fileName)
        f1.appendLengthDelimitedField(fieldNumber: 3, value: sha1Hash)
        f1.appendLengthDelimitedField(fieldNumber: 4, value: f1f4.data)
        f1.appendVarintField(fieldNumber: 7, value: 1) // quality
        f1.appendLengthDelimitedField(fieldNumber: 8, value: f1f8.data)
        f1.appendVarintField(fieldNumber: 10, value: 4) // field10
        f1.appendVarintField(fieldNumber: 17, value: 0) // field17
        
        // Build Field2Type
        var f2 = ProtobufEncoder()
        f2.appendStringField(fieldNumber: 3, value: "Pixel XL")
        f2.appendStringField(fieldNumber: 4, value: "Google")
        f2.appendVarintField(fieldNumber: 5, value: 28)
        
        // Build root CommitUpload
        var root = ProtobufEncoder()
        root.appendLengthDelimitedField(fieldNumber: 1, value: f1.data)
        root.appendLengthDelimitedField(fieldNumber: 2, value: f2.data)
        
        // Magic bytes (field3) - as per Go code: []byte{0x00, 0x01}
        root.appendLengthDelimitedField(fieldNumber: 3, value: Data([0x00, 0x01]))
        
        return root.data
    }
}
