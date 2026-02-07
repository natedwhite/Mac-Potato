import SwiftUI

struct ContentView: View {
    @EnvironmentObject var backendService: BackendService
    @EnvironmentObject var backendManager: BackendManager
    @EnvironmentObject var appSettings: AppSettings
    @State private var showingPairing = false
    @State private var isDeviceMenuOpen = false
    @State private var isAppMenuOpen = false
    @State private var showingSettings = false
    
    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                Spacer().frame(height: 2)
                // Header with connection status - Apple TV Remote style
                HStack(spacing: 4) {
                    // App Launcher button (left) - fades out when menu open
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                            isAppMenuOpen.toggle()
                        }
                    } label: {
                        Circle()
                            .fill(isAppMenuOpen ? Color.blue.opacity(0.3) : Color(white: 0.18))
                            .frame(width: 40, height: 40)
                            .overlay(
                                Image(systemName: "square.grid.2x2")
                                    .font(.system(size: 14))
                                    .foregroundColor(isAppMenuOpen ? .blue : .white)
                            )
                    }
                    .buttonStyle(.plain)
                    .opacity(isDeviceMenuOpen ? 0 : 1)
                    
                    Spacer().frame(width: 8)
                    
                    // Device selector pill (center)
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isDeviceMenuOpen.toggle()
                        }
                        // Auto-scan when opening
                        if isDeviceMenuOpen {
                            Task {
                                await backendService.scanDevices()
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "appletv.fill")
                                .font(.system(size: 12))
                            Text(statusText)
                                .font(.system(size: 13, weight: .medium))
                                .lineLimit(1)
                            Image(systemName: isDeviceMenuOpen ? "chevron.down" : "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(minWidth: 150)
                        .background(
                            Capsule()
                                .fill(Color(white: isDeviceMenuOpen ? 0.3 : 0.22))
                        )
                    }
                    .buttonStyle(.plain)
                    
                    Spacer().frame(width: 8)
                    
                    // Power button (right) - fades out when menu open
                    Button {
                        Task { await backendService.sendCommand("turn_off") }
                    } label: {
                        Circle()
                            .fill(Color(white: 0.18))
                            .frame(width: 40, height: 40)
                            .overlay(
                                Image(systemName: "power")
                                    .font(.system(size: 14))
                                    .foregroundColor(.white)
                            )
                    }
                    .buttonStyle(.plain)
                    .opacity(isDeviceMenuOpen ? 0 : 1)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.black)
                
                
                if !backendManager.isRunning {
                    // Backend not running - show startup view
                    BackendStartupView()
                        .environmentObject(backendManager)
                } else if showingPairing {
                    PairingView(showingPairing: $showingPairing)
                        .environmentObject(backendService)
                } else if showingSettings {
                    SettingsView(showingSettings: $showingSettings)
                        .environmentObject(appSettings)
                        .environmentObject(backendService)
                } else {
                    RemoteView(hideControls: isDeviceMenuOpen)
                        .environmentObject(backendService)
                }
                
                Spacer()
            }
            
            // Device menu overlay - only show when on RemoteView (not when pairing)
            if isDeviceMenuOpen && !showingPairing && backendManager.isRunning {
                DeviceMenuOverlay(
                    isOpen: $isDeviceMenuOpen,
                    showingPairing: $showingPairing
                )
                .environmentObject(backendService)
                .environmentObject(backendManager)
                .transition(.opacity)
            }
            
            // App launcher overlay
            if isAppMenuOpen && !showingPairing && backendManager.isRunning {
                AppLauncherOverlay(
                    isOpen: $isAppMenuOpen,
                    showingSettings: $showingSettings
                )
                .environmentObject(backendService)
                .environmentObject(appSettings)
                .transition(.opacity)
            }
        }
        .frame(width: 280, height: 540)
        .background(Color.black)
        .background(Color.black)
        .overlay {
            // Setup / Initial Loading View
            if !backendManager.isRunning && backendManager.lastError == nil {
                ZStack {
                    Color.black.opacity(0.9)
                    VStack(spacing: 20) {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            .scaleEffect(1.2)
                        
                        Text(backendManager.setupStatus.isEmpty ? "Starting Backend..." : backendManager.setupStatus)
                            .foregroundColor(.white)
                            .font(.system(size: 14, weight: .medium))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }
                }
            }
        }
        .onAppear {
            Task {
                // Wait for backend to be ready
                while !backendManager.isRunning && backendManager.lastError == nil {
                    try? await Task.sleep(nanoseconds: 500_000_000)
                }
                await backendService.checkStatus()
                if backendManager.isRunning && !backendService.isConnected {
                    await backendService.scanDevices()
                }
                // Set initial device for app settings
                appSettings.setDevice(backendService.connectedDeviceId)
            }
        }
        .onChange(of: backendService.connectedDeviceId) { _, newDeviceId in
            // Update app settings when connected device changes
            appSettings.setDevice(newDeviceId)
        }
    }
    
    private var statusColor: Color {
        if !backendManager.isRunning {
            return .orange
        } else if backendService.isConnected {
            return .green
        } else {
            return .red
        }
    }
    
    private var statusText: String {
        if !backendManager.isRunning {
            return "Starting..."
        } else if let name = backendService.connectedDeviceName {
            return name
        } else {
            return "Not Connected"
        }
    }
}

struct BackendStartupView: View {
    @EnvironmentObject var backendManager: BackendManager
    
    var body: some View {
        VStack(spacing: 16) {
            if backendManager.lastError != nil {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 40))
                    .foregroundColor(.orange)
                
                Text("Backend Failed to Start")
                    .font(.headline)
                
                if let error = backendManager.lastError {
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                
                Button("Retry") {
                    backendManager.start()
                }
                .buttonStyle(.borderedProminent)
            } else {
                ProgressView()
                    .scaleEffect(1.5)
                
                Text("Starting Backend...")
                    .font(.headline)
                    .padding(.top, 8)
                
                Text("This may take a few seconds")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding()
        .frame(minHeight: 200)
    }
}


struct DeviceMenuOverlay: View {
    @EnvironmentObject var backendService: BackendService
    @EnvironmentObject var backendManager: BackendManager
    @Binding var isOpen: Bool
    @Binding var showingPairing: Bool
    
    var body: some View {
        VStack(spacing: 0) {
            // Spacer to push menu below header into touchpad area
            Spacer()
                .frame(height: 70)
            
            // Device list inside rounded rect (matching touchpad style)
            VStack(alignment: .leading, spacing: 4) {
                // Connected device with checkmark - tap to disconnect
                if backendService.isConnected, let name = backendService.connectedDeviceName {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isOpen = false
                        }
                        Task {
                            await backendService.disconnect()
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(width: 20)
                            
                            Image(systemName: "appletv.fill")
                                .font(.system(size: 14))
                                .foregroundColor(.white)
                            
                            Text(name)
                                .font(.system(size: 15))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            
                            Spacer()
                            
                            Text("Tap to disconnect")
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.4))
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(Color.white.opacity(0.001))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                
                // Other discovered devices
                ForEach(backendService.discoveredDevices.filter { $0.name != backendService.connectedDeviceName }, id: \.id) { device in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isOpen = false
                        }
                        Task {
                            if device.hasCredentials {
                                await backendService.connect(deviceId: device.id)
                            } else {
                                // Start pairing
                                backendService.selectedDeviceId = device.id
                                await backendService.startPairing(deviceId: device.id)
                                showingPairing = true
                            }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Spacer()
                                .frame(width: 20)
                            
                            Image(systemName: "appletv.fill")
                                .font(.system(size: 14))
                                .foregroundColor(.white.opacity(0.6))
                            
                            Text(device.name)
                                .font(.system(size: 15))
                                .foregroundColor(.white.opacity(0.6))
                                .lineLimit(1)
                            
                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(Color.white.opacity(0.001)) // Invisible but tappable
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                
                // Divider
                Rectangle()
                    .fill(Color.white.opacity(0.1))
                    .frame(height: 1)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                
                // Quit
                Button {
                    NSApplication.shared.terminate(nil)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "power")
                            .font(.system(size: 14))
                            .foregroundColor(.red.opacity(0.8))
                        
                        Text("Quit")
                            .font(.system(size: 15))
                            .foregroundColor(.red.opacity(0.8))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(white: 0.15))
            )
            .padding(.horizontal, 16)
            
            Spacer()
        }
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.2)) {
                isOpen = false
            }
        }
    }
}

struct AppLauncherOverlay: View {
    @EnvironmentObject var backendService: BackendService
    @EnvironmentObject var appSettings: AppSettings
    @Binding var isOpen: Bool
    @Binding var showingSettings: Bool
    
    var body: some View {
        ZStack(alignment: .topLeading) {
            // Tap outside to dismiss
            Color.black.opacity(0.4)
                .edgesIgnoringSafeArea(.all)
                .onTapGesture {
                    withAnimation(.easeOut(duration: 0.15)) {
                        isOpen = false
                    }
                }
            
            // Menu container
            VStack(alignment: .leading, spacing: 0) {
                if appSettings.selectedApps.isEmpty {
                    // No apps configured message
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle")
                            .foregroundColor(.gray)
                        Text("No apps selected")
                            .font(.system(size: 13))
                            .foregroundColor(.gray)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 12)
                } else {
                    // App list
                    ForEach(Array(appSettings.selectedApps.enumerated()), id: \.element.id) { index, app in
                        Button {
                            Task {
                                await backendService.launchApp(app.identifier)
                            }
                            withAnimation(.easeOut(duration: 0.15)) {
                                isOpen = false
                            }
                        } label: {
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(app.appColor)
                                    .frame(width: 32, height: 32)
                                    .overlay(
                                        Image(systemName: app.systemIcon)
                                            .font(.system(size: 14))
                                            .foregroundColor(.white)
                                    )
                                
                                Text(app.name)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.white)
                                
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.white.opacity(0.0001))
                        }
                        .buttonStyle(.plain)
                        
                        if index < appSettings.selectedApps.count - 1 {
                            Divider()
                                .background(Color.white.opacity(0.1))
                                .padding(.leading, 54)
                        }
                    }
                }
                
                // Divider before settings
                Divider()
                    .background(Color.white.opacity(0.2))
                
                // Settings button
                Button {
                    withAnimation(.easeOut(duration: 0.15)) {
                        isOpen = false
                    }
                    showingSettings = true
                } label: {
                    HStack(spacing: 10) {
                        Circle()
                            .fill(Color.gray)
                            .frame(width: 32, height: 32)
                            .overlay(
                                Image(systemName: "gear")
                                    .font(.system(size: 14))
                                    .foregroundColor(.white)
                            )
                        
                        Text("Configure Apps...")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.gray)
                        
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.0001))
                }
                .buttonStyle(.plain)
            }
            .frame(width: 180)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(white: 0.2))
                    .shadow(color: .black.opacity(0.4), radius: 10, x: 0, y: 5)
            )
            .offset(x: 12, y: 60)
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(BackendService())
        .environmentObject(BackendManager.shared)
        .environmentObject(AppSettings())
}

