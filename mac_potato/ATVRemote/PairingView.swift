import SwiftUI

struct PairingView: View {
    @EnvironmentObject var backendService: BackendService
    @Binding var showingPairing: Bool
    @State private var pin: String = ""
    @State private var isSubmittingPin: Bool = false
    @FocusState private var isPinFocused: Bool
    
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "tv.and.mediabox")
                .font(.system(size: 50))
                .foregroundColor(.accentColor)
            
            Text("Enter PIN")
                .font(.title2)
                .fontWeight(.semibold)
            
            Text("A 4-digit PIN is displayed on your Apple TV. Enter it below to complete pairing.")
                .font(.callout)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            
            // Debug info
            Text("Device: \(backendService.selectedDeviceId ?? "none")")
                .font(.caption2)
                .foregroundColor(.secondary)
            
            // PIN Entry
            TextField("0000", text: $pin)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 28, weight: .bold, design: .monospaced))
                .multilineTextAlignment(.center)
                .frame(width: 120)
                .focused($isPinFocused)
                .onChange(of: pin) { oldValue, newValue in
                    // Limit to 4 digits
                    let filtered = newValue.filter { $0.isNumber }
                    if filtered.count > 4 {
                        pin = String(filtered.prefix(4))
                    } else {
                        pin = filtered
                    }
                }
            
            if let error = backendService.lastError {
                Text(error)
                    .font(.caption)
                    .foregroundColor(.red)
                    .padding(.horizontal)
            }
            
            HStack(spacing: 16) {
                Button("Cancel") {
                    showingPairing = false
                }
                .buttonStyle(.borderless)
                
                Button(isSubmittingPin ? "Pairing..." : "Pair") {
                    guard !isSubmittingPin else { return }
                    isSubmittingPin = true
                    print("DEBUG: Submitting PIN: \(pin) for device: \(backendService.selectedDeviceId ?? "nil")")
                    Task {
                        let success = await backendService.finishPairing(pin: pin)
                        print("DEBUG: finishPairing returned: \(success)")
                        isSubmittingPin = false
                        if success {
                            showingPairing = false
                            // Auto-connect after successful pairing
                            if let deviceId = backendService.selectedDeviceId {
                                await backendService.connect(deviceId: deviceId)
                            }
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(pin.count != 4 || isSubmittingPin)
            }
            .padding(.bottom)
        }
        .padding()
        .frame(minHeight: 300)
        .onAppear {
            isPinFocused = true
            print("DEBUG: PairingView appeared, selectedDeviceId: \(backendService.selectedDeviceId ?? "nil")")
        }
    }
}

#Preview {
    PairingView(showingPairing: .constant(true))
        .environmentObject(BackendService())
        .frame(width: 280)
}

