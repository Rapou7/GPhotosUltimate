import SwiftUI

struct HomeView: View {
    @EnvironmentObject var appState: AppState
    @State private var limitText = "10"
    
    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                if !appState.photoLibraryManager.isAuthorized {
                    Text("Photo Library Access Required")
                        .font(.headline)
                    Button("Grant Access") {
                        Task {
                            await appState.photoLibraryManager.requestAuthorization()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                } else if appState.credentialManager.authString == nil || appState.credentialManager.authString!.isEmpty {
                    Text("Google Photos Authentication Required")
                        .font(.headline)
                    Text("Please go to Settings to add your auth string.")
                        .foregroundColor(.secondary)
                } else {
                    HStack {
                        Text("Limit (0 for all):")
                        TextField("Limit", text: $limitText)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .keyboardType(.numberPad)
                            .frame(width: 80)
                    }
                    
                    Button("Mux & Upload") {
                        startUpload()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(appState.isProcessing)
                    
                    if appState.isProcessing {
                        ProgressView("Processing...")
                    }
                    
                    ScrollView {
                        ScrollViewReader { proxy in
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(appState.processLog.indices, id: \.self) { index in
                                    Text(appState.processLog[index])
                                        .font(.caption)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .id(index)
                                }
                            }
                            .onChange(of: appState.processLog.count) { _ in
                                if !appState.processLog.isEmpty {
                                    proxy.scrollTo(appState.processLog.count - 1, anchor: .bottom)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding()
                    .background(Color(UIColor.secondarySystemBackground))
                    .cornerRadius(8)
                }
            }
            .padding()
            .navigationTitle("GPhotos Ultimate")
        }
    }
    
    private func startUpload() {
        let limit = Int(limitText) ?? 10
        appState.isProcessing = true
        appState.processLog.removeAll()
        appState.api = GPhotosAPI(authData: appState.credentialManager.authString ?? "")
        appState.uploadManager = UploadManager(api: appState.api)
        
        Task {
            appState.appendLog("Starting extraction of \(limit == 0 ? "all" : "\(limit)") photos...")
            do {
                let items = try await appState.photoLibraryManager.extractAssets(limit: limit)
                appState.appendLog("Extracted \(items.count) items.")
                
                let muxer = MotionPhotoMuxer()
                var successCount = 0
                
                for item in items {
                    appState.appendLog("Processing \(item.fileName)...")
                    
                    var dataToUpload = item.imageData
                    if item.isLivePhoto, let videoData = item.videoData {
                        appState.appendLog("[\(item.fileName)] Is Live Photo. Muxing...")
                        let isHeic = item.fileName.lowercased().hasSuffix(".heic")
                        dataToUpload = try muxer.mux(imageData: item.imageData, videoData: videoData, imageType: isHeic ? .heic : .jpeg)
                        appState.appendLog("[\(item.fileName)] Muxing successful. Size: \(dataToUpload.count) bytes")
                    }
                    
                    appState.appendLog("[\(item.fileName)] Uploading...")
                    let timestamp = Int64((item.asset.creationDate?.timeIntervalSince1970 ?? Date().timeIntervalSince1970) * 1000)
                    let success = await appState.uploadManager.upload(data: dataToUpload, fileName: item.fileName, timestampMs: timestamp)
                    
                    if success {
                        successCount += 1
                        appState.appendLog("[\(item.fileName)] Completed.")
                    } else {
                        appState.appendLog("[\(item.fileName)] Failed.")
                    }
                }
                
                appState.appendLog("Finished! Successfully uploaded \(successCount)/\(items.count) items.")
                
            } catch {
                appState.appendLog("Error: \(error.localizedDescription)")
            }
            
            appState.isProcessing = false
        }
    }
}
