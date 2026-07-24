import Foundation
import Combine

class AppState: ObservableObject {
    let credentialManager = CredentialManager()
    let photoLibraryManager = PhotoLibraryManager()
    lazy var api = GPhotosAPI(authData: credentialManager.authString ?? "")
    lazy var uploadManager = UploadManager(api: api)
    
    @Published var isProcessing = false
    @Published var processLog: [String] = []
    
    func appendLog(_ msg: String) {
        DispatchQueue.main.async {
            self.processLog.append(msg)
            // keep last 100
            if self.processLog.count > 100 {
                self.processLog.removeFirst(self.processLog.count - 100)
            }
        }
    }
}
