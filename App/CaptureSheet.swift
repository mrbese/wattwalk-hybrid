import PhotosUI
import SwiftUI
import UIKit

struct CaptureSheet: View {
    @Environment(\.dismiss) private var dismiss

    let store: WalkStore
    let walkID: UUID

    @State private var note = ""
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var photoData: Data?
    @State private var showCamera = false
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Nameplate photo (optional)") {
                    if let photoData, let uiImage = UIImage(data: photoData) {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 200)
                            .clipShape(RoundedRectangle(cornerRadius: 8))

                        Button("Remove photo", role: .destructive) {
                            self.photoData = nil
                            selectedPhotoItem = nil
                        }
                    }

                    HStack(spacing: 12) {
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            Button {
                                showCamera = true
                            } label: {
                                Label("Camera", systemImage: "camera")
                            }
                            .buttonStyle(.bordered)
                        }

                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            Label("Library", systemImage: "photo")
                        }
                        .buttonStyle(.bordered)

                        Button {
                            photoData = SampleNameplate.makeJPEG()
                        } label: {
                            Label("Sample plate", systemImage: "doc.text.image")
                        }
                        .buttonStyle(.bordered)
                    }
                }

                Section("Auditor note") {
                    TextField(
                        "e.g. RTU-2 on roof, worn belt, damper stuck",
                        text: $note,
                        axis: .vertical
                    )
                    .lineLimit(3...6)
                }

                Section("Routing policy") {
                    if photoData != nil {
                        Text(
                            store.isOnline
                            ? "Photo attached and online: sends nameplate photo to Gemini in the cloud (\(HybridAI.cloudModelName)) for high-accuracy reading."
                            : "Photo attached while offline: runs local Vision OCR + Apple Foundation Models on device now and queues for cloud upgrade when signal returns."
                        )
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    } else {
                        Text(
                            "Note only: runs on device first using Apple Foundation Models so site notes stay on your phone."
                        )
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    }
                }

                if let errorMessage {
                    Section("Error") {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Capture Equipment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Saving..." : "Capture") {
                        Task { await save() }
                    }
                    .disabled(
                        isSaving
                        || (photoData == nil
                            && note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    )
                }
            }
            .onChange(of: selectedPhotoItem) { _, newValue in
                guard let newValue else { return }
                Task {
                    if let raw = try? await newValue.loadTransferable(type: Data.self),
                       let image = UIImage(data: raw),
                       let jpeg = image.jpegData(compressionQuality: 0.8) {
                        photoData = jpeg
                    }
                }
            }
            .sheet(isPresented: $showCamera) {
                CameraPicker { data in
                    photoData = data
                }
            }
        }
    }

    private func save() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            try await store.captureEquipment(
                walkID: walkID,
                note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                photoData: photoData
            )
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct CameraPicker: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let onCapture: (Data) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        private let parent: CameraPicker

        init(_ parent: CameraPicker) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage,
               let jpeg = image.jpegData(compressionQuality: 0.8) {
                parent.onCapture(jpeg)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
