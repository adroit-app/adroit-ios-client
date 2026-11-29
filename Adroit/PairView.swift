import AdroitKit
import SwiftUI

struct PairView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var pairing = PairingModel()

    var body: some View {
        NavigationStack {
            Form {
                switch pairing.phase {
                case .editing, .failed:
                    fields
                case .waiting(let code):
                    waiting(code)
                }
            }
            .navigationTitle("Pair")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        pairing.cancel()
                        dismiss()
                    }
                }
                if pairing.phase == .editing {
                    ToolbarItem(placement: .confirmationAction) { pairButton }
                }
            }
        }
    }

    @ViewBuilder private var fields: some View {
        @Bindable var pairing = pairing
        Section {
            TextField("mac.local or 10.0.0.2:7413", text: $pairing.address)
                .textContentType(.URL)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            TextField("Name (optional)", text: $pairing.name)
        } header: {
            Text("Server")
        } footer: {
            Text("The address `adroit-server remote gateway` listens on. The port is 7413 unless given.")
        }
        Section("This phone") {
            TextField("Name the server shows", text: $pairing.deviceName)
        }
        if case .failed(let reason) = pairing.phase {
            Section {
                Label(reason, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
                pairButton
            }
        }
    }

    private func waiting(_ code: PairingCode) -> some View {
        Section {
            VStack(spacing: 16) {
                Text(code.shown)
                    .font(.system(size: 48, weight: .semibold, design: .monospaced))
                    .textSelection(.enabled)
                    .accessibilityLabel("Pairing code \(code.digits.map(String.init).joined(separator: " "))")
                Text("On the server, run `adroit-server remote pair` and type this code.")
                    .multilineTextAlignment(.center)
                ProgressView("Waiting for the server…")
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical)
        }
    }

    private var pairButton: some View {
        Button("Pair") {
            guard let identity = model.identity else { return }
            pairing.pair(with: identity) { server in
                model.add(server)
                dismiss()
            }
        }
        .disabled(!pairing.canPair)
    }
}
