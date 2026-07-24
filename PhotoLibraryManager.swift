import Foundation
import Photos
import Combine

struct ProcessableItem: Identifiable {
    let id: String
    let asset: PHAsset
    let fileName: String
    
    // Extracted data
    let imageData: Data
    let videoData: Data? // Nil if not a live photo
    
    var isLivePhoto: Bool {
        return videoData != nil
    }
}

class PhotoLibraryManager: ObservableObject {
    @Published var isAuthorized = false
    @Published var errorMsg: String?
    
    init() {
        checkAuthorization()
    }
    
    func checkAuthorization() {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if status == .authorized || status == .limited {
            DispatchQueue.main.async { self.isAuthorized = true }
        }
    }
    
    func requestAuthorization() async {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        DispatchQueue.main.async {
            self.isAuthorized = (status == .authorized || status == .limited)
        }
    }
    
    /// Fetches assets and extracts their binary data into memory.
    func extractAssets(limit: Int = 0) async throws -> [ProcessableItem] {
        guard isAuthorized else { throw NSError(domain: "PhotoLib", code: 1, userInfo: [NSLocalizedDescriptionKey: "Not authorized"]) }
        
        var results: [ProcessableItem] = []
        let fetchOptions = PHFetchOptions()
        fetchOptions.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        if limit > 0 {
            fetchOptions.fetchLimit = limit
        }
        
        let assets = PHAsset.fetchAssets(with: .image, options: fetchOptions)
        
        for i in 0..<assets.count {
            let asset = assets.object(at: i)
            let isLivePhoto = asset.mediaSubtypes.contains(.photoLive)
            
            do {
                let (imageData, fileName) = try await requestImageData(for: asset)
                var videoData: Data? = nil
                
                if isLivePhoto {
                    videoData = try await requestVideoData(for: asset)
                }
                
                results.append(ProcessableItem(
                    id: asset.localIdentifier,
                    asset: asset,
                    fileName: fileName,
                    imageData: imageData,
                    videoData: videoData
                ))
                
            } catch {
                print("Failed to extract asset \(asset.localIdentifier): \(error)")
            }
        }
        
        return results
    }
    
    private func requestImageData(for asset: PHAsset) async throws -> (Data, String) {
        return try await withCheckedThrowingContinuation { continuation in
            let options = PHImageRequestOptions()
            options.isSynchronous = false // Use true if not on main thread, but false is safer with continuation if callback is immediate
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, dataUTI, orientation, info in
                if let data = data {
                    // Try to get filename from info dictionary
                    var filename = "photo.jpg"
                    if let fileURL = info?["PHImageFileURLKey"] as? URL {
                        filename = fileURL.lastPathComponent
                    } else if let assetResource = PHAssetResource.assetResources(for: asset).first {
                        filename = assetResource.originalFilename
                    }
                    
                    continuation.resume(returning: (data, filename))
                } else {
                    let error = info?[PHImageErrorKey] as? Error ?? NSError(domain: "PhotoLib", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to fetch image data"])
                    continuation.resume(throwing: error)
                }
            }
        }
    }
    
    private func requestVideoData(for asset: PHAsset) async throws -> Data {
        return try await withCheckedThrowingContinuation { continuation in
            let options = PHLivePhotoRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            
            var callbackFired = false
            
            PHImageManager.default().requestLivePhoto(for: asset, targetSize: PHImageManagerMaximumSize, contentMode: .default, options: options) { livePhoto, info in
                guard !callbackFired else { return }
                
                let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                if isDegraded { return }
                
                callbackFired = true
                
                guard let livePhoto = livePhoto else {
                    let error = info?[PHImageErrorKey] as? Error ?? NSError(domain: "PhotoLib", code: 3, userInfo: [NSLocalizedDescriptionKey: "Failed to fetch live photo"])
                    continuation.resume(throwing: error)
                    return
                }
                
                let resources = PHAssetResource.assetResources(for: livePhoto)
                guard let videoResource = resources.first(where: { $0.type == .pairedVideo }) else {
                    continuation.resume(throwing: NSError(domain: "PhotoLib", code: 4, userInfo: [NSLocalizedDescriptionKey: "No paired video resource"]))
                    return
                }
                
                let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("mov")
                
                PHAssetResourceManager.default().writeData(for: videoResource, toFile: tempURL, options: nil) { error in
                    defer { try? FileManager.default.removeItem(at: tempURL) }
                    
                    if let error = error {
                        continuation.resume(throwing: error)
                    } else {
                        do {
                            let videoData = try Data(contentsOf: tempURL)
                            continuation.resume(returning: videoData)
                        } catch {
                            continuation.resume(throwing: error)
                        }
                    }
                }
            }
        }
    }
}
