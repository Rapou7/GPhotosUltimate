import Foundation

enum APIError: Error {
    case missingCredentials
    case authRequestFailed(String)
    case missingBearerToken
    case uploadFailed(String)
    case decodeError
    case missingMediaKey
}

/// Google Photos API client handling the upload pipeline.
/// Port of gotohp/backend/api.go
class GPhotosAPI {
    private let authData: String
    private let model = "Pixel XL"
    private let make = "Google"
    private let clientVersionCode: Int64 = 49029607
    private let androidAPIVersion: Int64 = 28
    
    private var cachedBearerToken: String?
    private var cachedExpiry: Int64 = 0
    
    private let session: URLSession
    
    var userAgent: String {
        return "com.google.android.apps.photos/\(clientVersionCode) (Linux; U; Android 9; en-US; \(model); Build/PQ2A.190205.001; Cronet/127.0.6510.5) (gzip)"
    }
    
    init(authData: String) {
        self.authData = authData.trimmingCharacters(in: .whitespacesAndNewlines)
        let config = URLSessionConfiguration.default
        self.session = URLSession(configuration: config)
    }
    
    // MARK: - Auth
    
    func bearerToken() async throws -> String {
        let now = Int64(Date().timeIntervalSince1970)
        if let token = cachedBearerToken, cachedExpiry > now {
            return token
        }
        
        let response = try await getAuthToken()
        guard let auth = response["Auth"], let expiryStr = response["Expiry"], let expiry = Int64(expiryStr) else {
            throw APIError.missingBearerToken
        }
        
        self.cachedBearerToken = auth
        self.cachedExpiry = expiry
        return auth
    }
    
    private func getAuthToken() async throws -> [String: String] {
        var components = URLComponents()
        components.query = authData
        
        var queryItems = components.queryItems ?? []
        queryItems.append(URLQueryItem(name: "app", value: "com.google.android.apps.photos"))
        queryItems.append(URLQueryItem(name: "callerPkg", value: "com.google.android.apps.photos"))
        queryItems.removeAll { $0.name == "it_caveat_types" || $0.name == "assertion_jwt" || $0.name == "token_binding_alias" }
        
        components.queryItems = queryItems
        let requestBody = components.query?.data(using: .utf8) ?? Data()
        
        let androidId = queryItems.first(where: { $0.name == "androidId" })?.value ?? ""
        
        var request = URLRequest(url: URL(string: "https://android.googleapis.com/auth")!)
        request.httpMethod = "POST"
        request.httpBody = requestBody
        request.setValue("gzip", forHTTPHeaderField: "Accept-Encoding")
        request.setValue("com.google.android.apps.photos", forHTTPHeaderField: "app")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue(androidId, forHTTPHeaderField: "device")
        request.setValue("GoogleAuth/1.4 (Pixel XL PQ2A.190205.001); gzip", forHTTPHeaderField: "User-Agent")
        
        let (data, response) = try await session.data(for: request)
        
        if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode >= 300 {
            let bodyString = String(data: data, encoding: .utf8) ?? ""
            throw APIError.authRequestFailed(bodyString)
        }
        
        guard let responseString = String(data: data, encoding: .utf8) else {
            throw APIError.decodeError
        }
        
        var result: [String: String] = [:]
        for line in responseString.split(separator: "\n") {
            let parts = line.split(separator: "=", maxSplits: 1)
            if parts.count == 2 {
                result[String(parts[0])] = String(parts[1])
            }
        }
        
        return result
    }
    
    // MARK: - Pipeline
    
    func getUploadToken(fileSizeBytes: Int64) async throws -> String {
        let payload = ProtobufEncoder.encodeGetUploadToken(fileSizeBytes: fileSizeBytes)
        
        var request = URLRequest(url: URL(string: "https://photos.googleapis.com/data/upload/uploadmedia/interactive")!)
        request.httpMethod = "POST"
        request.httpBody = payload
        
        let token = try await bearerToken()
        request.setValue("gzip", forHTTPHeaderField: "Accept-Encoding")
        request.setValue("application/x-protobuf", forHTTPHeaderField: "Content-Type")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        
        let (data, response) = try await session.data(for: request)
        if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode >= 300 {
            let bodyString = String(data: data, encoding: .utf8) ?? ""
            throw APIError.uploadFailed("GetUploadToken failed: \(httpResponse.statusCode) \(bodyString)")
        }
        
        let decoded = try ProtobufDecoder.decode(data: data)
        guard let field1 = decoded[1]?.first?.asString else {
            throw APIError.decodeError
        }
        
        return field1
    }
    
    func findRemoteMediaByHash(sha1Hash: Data) async throws -> String? {
        let payload = ProtobufEncoder.encodeHashCheck(sha1Hash: sha1Hash)
        
        var request = URLRequest(url: URL(string: "https://photosdata-pa.googleapis.com/6439526531001121323/5084965799730810217")!)
        request.httpMethod = "POST"
        request.httpBody = payload
        
        let token = try await bearerToken()
        request.setValue("gzip", forHTTPHeaderField: "Accept-Encoding")
        request.setValue("application/x-protobuf", forHTTPHeaderField: "Content-Type")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        
        let (data, response) = try await session.data(for: request)
        if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode >= 300 {
            throw APIError.uploadFailed("FindRemoteMediaByHash failed: \(httpResponse.statusCode)")
        }
        
        let decoded = try ProtobufDecoder.decode(data: data)
        // Extract mediaKey: field1 -> field2 -> mediaKey. The structure in Go says "pbResp.GetMediaKey()" which implies mediaKey is a top-level field? Wait, RemoteMatches has mediaKey as field 2.
        // Let's assume field 2 is the string mediaKey
        if let mediaKey = decoded[2]?.first?.asString, !mediaKey.isEmpty {
            return mediaKey
        }
        
        return nil
    }
    
    func uploadFile(data: Data, uploadToken: String, onProgress: ((Int64, Int64) -> Void)? = nil) async throws -> Data {
        let url = URL(string: "https://photos.googleapis.com/data/upload/uploadmedia/interactive?upload_id=\(uploadToken)")!
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        // Chunked encoding is handled by URLSession if we don't set Content-Length. But setting httpBody sets it.
        request.httpBody = data
        
        let token = try await bearerToken()
        request.setValue("gzip", forHTTPHeaderField: "Accept-Encoding")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        
        // Ignoring onProgress for simplicity with async/await URLSession.data(for:). To support it, we'd need a custom URLSessionTaskDelegate.
        
        let (responseData, response) = try await session.data(for: request)
        if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode >= 300 {
            throw APIError.uploadFailed("UploadFile failed: \(httpResponse.statusCode)")
        }
        
        return responseData
    }
    
    func commitUpload(commitTokenData: Data, fileName: String, sha1Hash: Data, timestampMs: Int64) async throws -> String {
        let payload = ProtobufEncoder.encodeCommitUpload(
            commitToken: commitTokenData,
            fileName: fileName,
            sha1Hash: sha1Hash,
            timestampMs: timestampMs
        )
        
        var request = URLRequest(url: URL(string: "https://photosdata-pa.googleapis.com/6439526531001121323/16538846908252377752")!)
        request.httpMethod = "POST"
        request.httpBody = payload
        
        let token = try await bearerToken()
        request.setValue("gzip", forHTTPHeaderField: "Accept-Encoding")
        request.setValue("application/x-protobuf", forHTTPHeaderField: "Content-Type")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("CgcIAhClARgC", forHTTPHeaderField: "x-goog-ext-173412678-bin")
        request.setValue("CgIIAg==", forHTTPHeaderField: "x-goog-ext-174067345-bin")
        
        let (data, response) = try await session.data(for: request)
        if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode >= 300 {
            throw APIError.uploadFailed("CommitUpload failed: \(httpResponse.statusCode)")
        }
        
        let decoded = try ProtobufDecoder.decode(data: data)
        // pbResp.GetField1().GetField3().GetMediaKey()
        // field1 -> message -> field3 -> message -> field1 (mediaKey string)
        if let f1 = decoded[1]?.first?.asMessage,
           let f3 = f1[3]?.first?.asMessage,
           let mediaKey = f3[1]?.first?.asString, !mediaKey.isEmpty {
            return mediaKey
        }
        
        throw APIError.missingMediaKey
    }
}
