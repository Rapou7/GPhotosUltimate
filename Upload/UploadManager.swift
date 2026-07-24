import Foundation
import CryptoKit

/// Orchestrates the 4-stage Google Photos upload pipeline per file.
class UploadManager: ObservableObject {
    @Published var isUploading = false
    @Published var completedCount = 0
    @Published var failedCount = 0
    @Published var totalCount = 0
    
    private let api: GPhotosAPI
    
    init(api: GPhotosAPI) {
        self.api = api
    }
    
    /// Uploads a single pre-muxed Motion Photo or regular photo/video.
    /// - Parameters:
    ///   - data: The binary file data to upload.
    ///   - fileName: The original filename (e.g., "IMG_1234.heic").
    ///   - timestamp: The creation timestamp in milliseconds.
    /// - Returns: True if successful or already exists, false on error.
    func upload(data: Data, fileName: String, timestampMs: Int64) async -> Bool {
        do {
            // Stage 1: SHA1 Hash
            let sha1Hash = Insecure.SHA1.hash(data: data)
            let hashData = Data(sha1Hash)
            
            // Stage 2: Check if exists
            let existingKey = try await api.findRemoteMediaByHash(sha1Hash: hashData)
            if existingKey != nil {
                print("[\(fileName)] Already exists remotely, skipping upload.")
                return true
            }
            
            // Stage 3: Get upload token + upload bytes
            let uploadToken = try await api.getUploadToken(fileSizeBytes: Int64(data.count))
            print("[\(fileName)] Got upload token: \(uploadToken)")
            
            let commitTokenData = try await api.uploadFile(data: data, uploadToken: uploadToken)
            print("[\(fileName)] Uploaded bytes.")
            
            // Stage 4: Commit upload
            let mediaKey = try await api.commitUpload(
                commitTokenData: commitTokenData,
                fileName: fileName,
                sha1Hash: hashData,
                timestampMs: timestampMs
            )
            print("[\(fileName)] Commit successful: \(mediaKey)")
            
            return true
            
        } catch {
            print("[\(fileName)] Upload failed: \(error)")
            return false
        }
    }
}
