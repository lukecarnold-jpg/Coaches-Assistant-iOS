import SwiftUI

struct CustomProviderConfigView: View {
    @Environment(\.dismiss) private var dismiss
    let currentKey: String
    let onSaveKey: (String) -> Bool

    // Edited as local copies and written to the shared settings only on Save, so Cancel discards changes.
    @State private var inputKey = ""
    @State private var baseURL = ""
    @State private var model = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Base URL", text: $baseURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Model Name", text: $model)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Custom Provider")
                } footer: {
                    Text("Any server that speaks the OpenAI-compatible Chat Completions API — e.g. Ollama, LM Studio, OpenRouter, or Groq. Base URL should be the API root, such as http://localhost:11434/v1.")
                }

                Section {
                    SecureField("API Key (optional)", text: $inputKey)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                } footer: {
                    Text("Leave blank if your server doesn't require one. Stored securely in the Keychain on this device.")
                }
            }
            .navigationTitle("Custom Provider")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        // Settings are written only if the key saved, so a failed save changes nothing.
                        if onSaveKey(inputKey) {
                            CustomProviderSettings.shared.baseURL = baseURL
                            CustomProviderSettings.shared.model = model
                        }
                        dismiss()
                    }
                }
            }
            .onAppear {
                inputKey = currentKey
                baseURL = CustomProviderSettings.shared.baseURL
                model = CustomProviderSettings.shared.model
            }
        }
    }
}
