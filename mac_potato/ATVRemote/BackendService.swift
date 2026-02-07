import Foundation

/// Model representing a discovered Apple TV device
struct AppleTVDevice: Codable, Identifiable {
    let id: String
    let name: String
    let address: String
    let hasCredentials: Bool
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case address
        case hasCredentials = "has_credentials"
    }
}

/// Model for now playing information
struct NowPlayingInfo: Codable {
    let title: String?
    let artist: String?
    let album: String?
    let mediaType: String?
    let deviceState: String?
    
    enum CodingKeys: String, CodingKey {
        case title
        case artist
        case album
        case mediaType = "media_type"
        case deviceState = "device_state"
    }
}

/// Status response from the backend
struct StatusResponse: Codable {
    let connected: Bool
    let device: String?
    let nowPlaying: NowPlayingInfo?
    
    enum CodingKeys: String, CodingKey {
        case connected
        case device
        case nowPlaying = "now_playing"
    }
}

/// Generic response with status field
struct BasicResponse: Codable {
    let status: String?
    let error: String?
    let message: String?
}

/// Pairing response
struct PairingResponse: Codable {
    let status: String?
    let error: String?
    let message: String?
    let deviceId: String?
    
    enum CodingKeys: String, CodingKey {
        case status
        case error
        case message
        case deviceId = "device_id"
    }
}

/// Connection response
struct ConnectResponse: Codable {
    let status: String?
    let error: String?
    let name: String?
}

/// Keyboard text response
struct KeyboardTextResponse: Codable {
    let text: String?
    let error: String?
}

/// Keyboard focus response
struct KeyboardFocusResponse: Codable {
    let focused: Bool?
    let state: String?
    let error: String?
}

@MainActor
class BackendService: ObservableObject {
    private let baseURL = "http://127.0.0.1:8765"
    private let session = URLSession.shared
    
    @Published var isConnected = false
    @Published var connectedDeviceName: String?
    @Published var connectedDeviceId: String?
    @Published var discoveredDevices: [AppleTVDevice] = []
    @Published var isScanning = false
    @Published var isPairing = false
    @Published var lastError: String?
    @Published var nowPlaying: NowPlayingInfo?
    @Published var selectedDeviceId: String?
    @Published var isKeyboardFocused = false
    @Published var isKeyboardManuallyShown = false
    
    /// Whether to show keyboard input (auto-detected OR manually triggered)
    var showKeyboardInput: Bool {
        isKeyboardFocused || isKeyboardManuallyShown
    }
    
    func toggleKeyboardInput() {
        isKeyboardManuallyShown.toggle()
    }
    
    private var statusTimer: Timer?
    private let lastDeviceKey = "LastConnectedDeviceId"
    private var wasConnected = false  // Track previous connection state for reconnection
    private var reconnectAttempts = 0
    private let maxReconnectAttempts = 3
    
    init() {
        // Start periodic status checks
        startStatusPolling()
        
        // Initial scan and auto-connect when app starts
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000) // Wait 2 seconds for backend
            await self.scanDevices()
            await self.autoConnect()
        }
    }
    
    /// Attempt to auto-connect to last device or only recognized device
    func autoConnect() async {
        guard !isConnected else { return }
        
        // Get devices with credentials (already paired)
        let recognizedDevices = discoveredDevices.filter { $0.hasCredentials }
        
        // Try last connected device first
        if let lastDeviceId = UserDefaults.standard.string(forKey: lastDeviceKey),
           recognizedDevices.contains(where: { $0.id == lastDeviceId }) {
            await connect(deviceId: lastDeviceId)
            return
        }
        
        // If only one recognized device, connect to it
        if recognizedDevices.count == 1 {
            let device = recognizedDevices[0]
            await connect(deviceId: device.id)
            return
        }
        
        // No auto-connect: multiple or no recognized devices
    }
    
    /// Attempt to reconnect to the last device after connection loss
    private func attemptReconnect() async {
        guard reconnectAttempts < maxReconnectAttempts else {
            print("Max reconnection attempts reached")
            reconnectAttempts = 0
            return
        }
        
        reconnectAttempts += 1
        print("Attempting reconnection (\(reconnectAttempts)/\(maxReconnectAttempts))...")
        
        // Re-scan and try to connect
        await scanDevices()
        await autoConnect()
        
        // If still not connected after attempt, reset attempts counter
        if isConnected {
            reconnectAttempts = 0
        }
    }
    
    private func startStatusPolling() {
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                
                let previouslyConnected = self.isConnected
                await self.checkStatus()
                
                // Detect disconnection
                if previouslyConnected && !self.isConnected && self.wasConnected {
                    print("Connection lost! Will attempt to reconnect...")
                    // Wait a moment, then try to reconnect
                    try? await Task.sleep(nanoseconds: 3_000_000_000) // 3 second delay
                    await self.attemptReconnect()
                }
                
                // Track connection state
                if self.isConnected {
                    self.wasConnected = true
                    self.reconnectAttempts = 0
                }
                
                await self.updateKeyboardFocusState()
            }
        }
        // Add to .common mode so timer fires even during UI interaction
        RunLoop.main.add(timer, forMode: .common)
        statusTimer = timer
    }
    
    func updateKeyboardFocusState() async {
        if isConnected {
            let newFocusState = await checkKeyboardFocus()
            if newFocusState != isKeyboardFocused {
                objectWillChange.send()
                isKeyboardFocused = newFocusState
            }
        } else {
            if isKeyboardFocused {
                objectWillChange.send()
                isKeyboardFocused = false
            }
        }
    }

    
    // MARK: - API Methods
    
    func scanDevices() async {
        isScanning = true
        lastError = nil
        
        defer { isScanning = false }
        
        guard let url = URL(string: "\(baseURL)/scan") else { return }
        
        do {
            let (data, _) = try await session.data(from: url)
            let devices = try JSONDecoder().decode([AppleTVDevice].self, from: data)
            self.discoveredDevices = devices
        } catch {
            lastError = "Failed to scan: \(error.localizedDescription)"
            print("Scan error: \(error)")
        }
    }
    
    func connect(deviceId: String) async {
        lastError = nil
        
        guard let url = URL(string: "\(baseURL)/connect?id=\(deviceId)") else { return }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        
        do {
            let (data, _) = try await session.data(for: request)
            let response = try JSONDecoder().decode(ConnectResponse.self, from: data)
            
            if let name = response.name {
                isConnected = true
                connectedDeviceName = name
                connectedDeviceId = deviceId
                // Save as last connected device
                UserDefaults.standard.set(deviceId, forKey: lastDeviceKey)
            } else if let error = response.error {
                lastError = error
            }
        } catch {
            lastError = "Connection failed: \(error.localizedDescription)"
            print("Connect error: \(error)")
        }
    }
    
    func startPairing(deviceId: String) async {
        isPairing = true
        lastError = nil
        
        guard let url = URL(string: "\(baseURL)/pair?id=\(deviceId)") else { return }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        
        do {
            let (data, _) = try await session.data(for: request)
            let response = try JSONDecoder().decode(PairingResponse.self, from: data)
            
            if response.status == "awaiting_pin" {
                selectedDeviceId = deviceId
            } else if let error = response.error {
                lastError = error
                isPairing = false
            }
        } catch {
            lastError = "Pairing failed: \(error.localizedDescription)"
            isPairing = false
            print("Pairing error: \(error)")
        }
    }
    
    func finishPairing(pin: String) async -> Bool {
        lastError = nil
        
        guard let deviceId = selectedDeviceId,
              let url = URL(string: "\(baseURL)/pair/finish?pin=\(pin)&device_id=\(deviceId)") else {
            return false
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        
        defer { isPairing = false }
        
        do {
            let (data, _) = try await session.data(for: request)
            let response = try JSONDecoder().decode(BasicResponse.self, from: data)
            
            if response.status == "paired" {
                // Refresh device list to show updated credentials
                await scanDevices()
                return true
            } else if let error = response.error {
                lastError = error
                return false
            }
        } catch {
            lastError = "Pairing failed: \(error.localizedDescription)"
            print("Finish pairing error: \(error)")
        }
        
        return false
    }
    
    func sendCommand(_ command: String) async {
        guard let url = URL(string: "\(baseURL)/command/\(command)") else { return }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        
        do {
            let _ = try await session.data(for: request)
        } catch {
            print("Command error: \(error)")
        }
    }
    
    func launchApp(_ appId: String) async {
        guard let url = URL(string: "\(baseURL)/launch/\(appId)") else { return }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        
        do {
            let _ = try await session.data(for: request)
            print("Launched app: \(appId)")
        } catch {
            print("Launch app error: \(error)")
        }
    }
    
    func sendKeyboardText(_ text: String) async {
        guard let url = URL(string: "\(baseURL)/keyboard/text") else { return }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        do {
            let body = ["text": text]
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            let _ = try await session.data(for: request)
        } catch {
            print("Send keyboard text error: \(error)")
        }
    }
    
    func getKeyboardText() async -> String? {
        guard let url = URL(string: "\(baseURL)/keyboard/text") else { return nil }
        
        do {
            let (data, _) = try await session.data(from: url)
            let response = try JSONDecoder().decode(KeyboardTextResponse.self, from: data)
            return response.text
        } catch {
            print("Get keyboard text error: \(error)")
            return nil
        }
    }
    
    func checkKeyboardFocus() async -> Bool {
        guard let url = URL(string: "\(baseURL)/keyboard/focus") else { return false }
        
        do {
            let (data, _) = try await session.data(from: url)
            let response = try JSONDecoder().decode(KeyboardFocusResponse.self, from: data)
            return response.focused ?? false
        } catch {
            print("Check keyboard focus error: \(error)")
            return false
        }
    }
    
    func checkStatus() async {
        guard let url = URL(string: "\(baseURL)/status") else { return }
        
        do {
            let (data, _) = try await session.data(from: url)
            let status = try JSONDecoder().decode(StatusResponse.self, from: data)
            
            // Only update if state changed, and notify SwiftUI explicitly
            if isConnected != status.connected {
                objectWillChange.send()
            }
            isConnected = status.connected
            connectedDeviceName = status.device
            nowPlaying = status.nowPlaying
        } catch {
            // Backend might not be running - mark as disconnected
            if isConnected {
                objectWillChange.send()
            }
            isConnected = false
            connectedDeviceName = nil
        }
    }
    
    func disconnect() async {
        guard let url = URL(string: "\(baseURL)/disconnect") else { return }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        
        do {
            let _ = try await session.data(for: request)
            isConnected = false
            connectedDeviceName = nil
            connectedDeviceId = nil
            nowPlaying = nil
        } catch {
            print("Disconnect error: \(error)")
        }
    }
}
