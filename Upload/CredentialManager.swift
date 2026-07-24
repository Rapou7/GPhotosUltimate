import Foundation
import Security

/// Manages Google Photos authorization string using iOS Keychain.
class CredentialManager: ObservableObject {
    @Published var authString: String?
    @Published var userEmail: String?
    
    private let service = "com.gphotosultimate.auth"
    private let account = "pixel_token"
    
    init() {
        load()
    }
    
    func save(authString: String) {
        let data = Data(authString.utf8)
        
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        
        let attributes: [String: Any] = [
            kSecValueData as String: data
        ]
        
        // Attempt update first
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        
        if status == errSecItemNotFound {
            // Item not found, add it
            var newQuery = query
            newQuery[kSecValueData as String] = data
            SecItemAdd(newQuery as CFDictionary, nil)
        }
        
        load()
    }
    
    func clear() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        
        SecItemDelete(query as CFDictionary)
        load()
    }
    
    private func load() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        
        var dataTypeRef: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &dataTypeRef)
        
        if status == errSecSuccess, let data = dataTypeRef as? Data {
            let auth = String(data: data, encoding: .utf8)
            DispatchQueue.main.async {
                self.authString = auth
                self.userEmail = self.extractEmail(from: auth)
            }
        } else {
            DispatchQueue.main.async {
                self.authString = nil
                self.userEmail = nil
            }
        }
    }
    
    private func extractEmail(from auth: String?) -> String? {
        guard let auth = auth else { return nil }
        // Attempt to extract email assuming format starts with "email:" or similar if present,
        // or just return a substring of the token for identification
        if let range = auth.range(of: "accounts.google.com") {
            return "Authenticated" // In gotohp, we'd extract it from oauth payload, but "Authenticated" is fine
        }
        return "Token stored"
    }
}
