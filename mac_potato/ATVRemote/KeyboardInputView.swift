import SwiftUI

struct KeyboardInputView: View {
    @EnvironmentObject var backendService: BackendService
    @State private var text: String = ""
    @FocusState private var isFocused: Bool
    
    var body: some View {
        VStack {
            HStack {
                Image(systemName: "keyboard")
                    .foregroundColor(.gray)
                
                TextField("Type to send...", text: $text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .focused($isFocused)
                    .onSubmit {
                        submitText()
                    }
                
                if !text.isEmpty {
                    Button {
                        text = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.gray)
                    }
                    .buttonStyle(.plain)
                }
                
                Button {
                    submitText()
                } label: {
                    Text("Send")
                        .fontWeight(.medium)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
            .padding(10)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(12)
            .shadow(radius: 4)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.gray.opacity(0.2), lineWidth: 1)
            )
        }
        .padding(.horizontal)
        .padding(.top, 10)
        .onAppear {
            // Give it a moment to stabilize before focusing
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                isFocused = true
            }
            
            // Fetch current text from TV
            Task {
                if let currentText = await backendService.getKeyboardText() {
                    text = currentText
                }
            }
        }
    }
    
    func submitText() {
        Task {
            await backendService.sendKeyboardText(text)
            // We don't clear text immediately so user can edit if needed,
            // but we could refresh it from backend if we wanted to be sure.
        }
    }
}
