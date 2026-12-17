import ShuntCore
import SwiftUI

/// Host, port and admin token. Saving validates the address, stores the
/// token in the shared Keychain item and reloads the widget.
struct SettingsScreen: View {
    /// Called after a successful save.
    let onSave: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var host = SharedSettings.host
    @State private var port = SharedSettings.port
    @State private var token = SharedSettings.keychain.loadToken() ?? ""
    @State private var saveError: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Host", text: $host, prompt: Text(verbatim: "rpi5-claw"))
                        .textContentType(.URL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Port", text: $port, prompt: Text(verbatim: "3001"))
                        .keyboardType(.numberPad)
                } header: {
                    Text("Server")
                } footer: {
                    if let url = previewURL {
                        Text(verbatim: url)
                    } else {
                        Text("A host without a scheme uses http://.")
                    }
                }
                Section {
                    SecureField("Admin token", text: $token, prompt: Text("x-shunt-admin-token value"))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Admin Token")
                } footer: {
                    Text("Stored in the Keychain and shared with the widget.")
                }
                if let saveError {
                    Section {
                        Label(saveError, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                }
            }
        }
    }

    /// The pool endpoint the current input would call, without the token.
    private var previewURL: String? {
        ServerAddress.baseURL(host: host, port: port)
            .flatMap { PoolClient.poolURL(host: $0)?.absoluteString }
    }

    private func save() {
        do {
            try SharedSettings.save(host: host, port: port, token: token)
            saveError = nil
            onSave()
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }
}
