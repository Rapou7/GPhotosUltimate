import Foundation

enum ProtoValue {
    case varint(UInt64)
    case fixed64(UInt64)
    case lengthDelimited(Data)
    case fixed32(UInt32)
    
    var asString: String? {
        if case .lengthDelimited(let data) = self {
            return String(data: data, encoding: .utf8)
        }
        return nil
    }
    
    var asMessage: [Int: [ProtoValue]]? {
        if case .lengthDelimited(let data) = self {
            return try? ProtobufDecoder.decode(data: data)
        }
        return nil
    }
}

/// Minimal protobuf wire-format decoder.
struct ProtobufDecoder {
    
    static func decode(data: Data) throws -> [Int: [ProtoValue]] {
        var result: [Int: [ProtoValue]] = [:]
        var offset = 0
        
        while offset < data.count {
            let (tagWire, tagBytes) = try readVarint(data: data, offset: offset)
            offset += tagBytes
            
            let fieldNumber = Int(tagWire >> 3)
            let wireType = Int(tagWire & 0x07)
            
            let value: ProtoValue
            
            switch wireType {
            case 0: // Varint
                let (v, bytes) = try readVarint(data: data, offset: offset)
                offset += bytes
                value = .varint(v)
                
            case 1: // 64-bit
                guard offset + 8 <= data.count else { throw NSError(domain: "ProtoDecoder", code: 1) }
                let bytes = data[offset..<offset+8]
                let v = bytes.withUnsafeBytes { $0.load(as: UInt64.self) }.littleEndian
                offset += 8
                value = .fixed64(v)
                
            case 2: // Length-delimited
                let (length, bytes) = try readVarint(data: data, offset: offset)
                offset += bytes
                let len = Int(length)
                guard offset + len <= data.count else { throw NSError(domain: "ProtoDecoder", code: 2) }
                let payload = data[offset..<offset+len]
                offset += len
                value = .lengthDelimited(payload)
                
            case 5: // 32-bit
                guard offset + 4 <= data.count else { throw NSError(domain: "ProtoDecoder", code: 5) }
                let bytes = data[offset..<offset+4]
                let v = bytes.withUnsafeBytes { $0.load(as: UInt32.self) }.littleEndian
                offset += 4
                value = .fixed32(v)
                
            default:
                throw NSError(domain: "ProtoDecoder", code: 99, userInfo: [NSLocalizedDescriptionKey: "Unknown wire type \(wireType)"])
            }
            
            result[fieldNumber, default: []].append(value)
        }
        
        return result
    }
    
    private static func readVarint(data: Data, offset: Int) throws -> (value: UInt64, bytesRead: Int) {
        var value: UInt64 = 0
        var shift = 0
        var bytesRead = 0
        
        while offset + bytesRead < data.count {
            let byte = data[offset + bytesRead]
            bytesRead += 1
            
            value |= UInt64(byte & 0x7F) << shift
            if byte & 0x80 == 0 {
                return (value, bytesRead)
            }
            shift += 7
            if shift >= 64 {
                throw NSError(domain: "ProtoDecoder", code: 3, userInfo: [NSLocalizedDescriptionKey: "Varint too long"])
            }
        }
        
        throw NSError(domain: "ProtoDecoder", code: 4, userInfo: [NSLocalizedDescriptionKey: "Unexpected EOF reading varint"])
    }
}
