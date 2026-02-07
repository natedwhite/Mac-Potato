import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var appSettings: AppSettings
    @EnvironmentObject var backendService: BackendService
    @Binding var showingSettings: Bool
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("App Launcher Settings")
                    .font(.headline)
                    .foregroundColor(.white)
                
                Spacer()
                
                Button("Done") {
                    showingSettings = false
                }
                .buttonStyle(.plain)
                .foregroundColor(.blue)
            }
            .padding()
            .background(Color(white: 0.1))
            
            if !backendService.isConnected {
                // Not connected message
                VStack(spacing: 12) {
                    Image(systemName: "tv.slash")
                        .font(.system(size: 40))
                        .foregroundColor(.gray)
                    
                    Text("Connect to Apple TV")
                        .font(.headline)
                        .foregroundColor(.white)
                    
                    Text("Connect to your Apple TV first to see available apps")
                        .font(.caption)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)
            } else if appSettings.isLoading {
                // Loading state
                VStack {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    Text("Loading apps...")
                        .font(.caption)
                        .foregroundColor(.gray)
                        .padding(.top, 8)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)
            } else if let error = appSettings.error {
                // Error state
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 40))
                        .foregroundColor(.orange)
                    
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                    
                    Button("Retry") {
                        Task {
                            await appSettings.fetchAvailableApps()
                        }
                    }
                    .buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)
            } else {
                // App list
                VStack(spacing: 0) {
                    // Selected count
                    HStack {
                        Text("Selected: \(appSettings.selectedApps.count)")
                            .font(.caption)
                            .foregroundColor(.gray)
                        Spacer()
                        Text("Tap to select/deselect")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    
                    Divider().background(Color.gray.opacity(0.3))
                    
                    // Scrollable app list
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(appSettings.availableApps) { app in
                                AppRow(app: app, isSelected: appSettings.isSelected(app)) {
                                    appSettings.toggleApp(app)
                                }
                                
                                Divider()
                                    .background(Color.gray.opacity(0.2))
                                    .padding(.leading, 56)
                            }
                        }
                    }
                }
                .background(Color.black)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        .onAppear {
            if backendService.isConnected && appSettings.availableApps.isEmpty {
                Task {
                    await appSettings.fetchAvailableApps()
                }
            }
        }
    }
}

struct AppRow: View {
    let app: TVApp
    let isSelected: Bool
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                // App icon
                Circle()
                    .fill(app.appColor)
                    .frame(width: 36, height: 36)
                    .overlay(
                        Image(systemName: app.systemIcon)
                            .font(.system(size: 16))
                            .foregroundColor(.white)
                    )
                
                // App name
                Text(app.name)
                    .font(.system(size: 14))
                    .foregroundColor(.white)
                    .lineLimit(1)
                
                Spacer()
                
                // Checkmark
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.blue)
                } else {
                    Image(systemName: "circle")
                        .font(.system(size: 20))
                        .foregroundColor(.gray)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.0001)) // Hit area
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    SettingsView(showingSettings: .constant(true))
        .environmentObject(AppSettings())
        .environmentObject(BackendService())
}
