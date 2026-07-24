import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var appState: AppState
    @State private var authInput: String = ""
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Google Photos Authentication")) {
                    if let auth = appState.credentialManager.authString, !auth.isEmpty {
                        VStack(alignment: .leading) {
                            Text("Status: Authenticated")
                                .foregroundColor(.green)
                            if let email = appState.credentialManager.userEmail {
                                Text(email)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        Button("Clear Credentials", role: .destructive) {
                            appState.credentialManager.clear()
                            authInput = ""
                        }
                    } else {
                        VStack(alignment: .leading) {
                            Text("Status: Not Authenticated")
                                .foregroundColor(.red)
                            
                            TextField("Paste auth string here...", text: $authInput)
                                .textFieldStyle(RoundedBorderTextFieldStyle())
                                .disableAutocorrection(true)
                                .autocapitalization(.none)
                            
                            Button("Save Credentials") {
                                if !authInput.isEmpty {
                                    appState.credentialManager.save(authString: authInput)
                                }
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }
                
                Section(header: Text("About")) {
                    Text("GPhotos Ultimate")
                    Text("Uploads Live Photos as Motion Photos")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle("Settings")
        }
    }
}
