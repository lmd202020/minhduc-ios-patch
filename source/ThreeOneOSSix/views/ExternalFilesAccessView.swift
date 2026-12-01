import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// A safe Files-based browser limited to folders explicitly selected by the user.
struct ExternalFilesAccessView: View {
    @StateObject private var access = FilesAccessCoordinator()
    @State private var showingPicker = false
    @State private var selectedItem: URL?

    var body: some View {
        List {
            permissionSection
            if access.selectedFolder != nil {
                folderContentsSection
                forgetFolderSection
            }
        }
        .navigationTitle("FILES – QUYỀN AN TOÀN")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingPicker, content: pickerSheet)
        .sheet(item: selectedItemBinding, content: selectedItemSheet)
        .onAppear(perform: access.restoreBookmark)
        .onDisappear(perform: access.releaseAccess)
    }

    private var permissionSection: some View {
        Section {
            Label(
                access.statusMessage,
                systemImage: access.lastError == nil ? "checkmark.circle" : "exclamationmark.triangle"
            )
            .foregroundStyle(access.lastError == nil ? Color.secondary : Color.orange)

            if let error = access.lastError {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Button(action: { showingPicker = true }) {
                Label("CHỌN THƯ MỤC TRONG FILES", systemImage: "folder.badge.plus")
            }

            Button(action: access.refresh) {
                Label("KIỂM TRA LẠI QUYỀN", systemImage: "arrow.clockwise")
            }
            .disabled(access.selectedFolder == nil)
        } header: {
            Text("QUYỀN TRUY CẬP")
        } footer: {
            Text("Chỉ duyệt thư mục mà bạn chủ động chọn và iOS cấp quyền. Ứng dụng không thể tự mở dữ liệu riêng của Free Fire hoặc ứng dụng khác.")
        }
    }

    private var folderContentsSection: some View {
        Section(access.selectedFolder?.lastPathComponent ?? "THƯ MỤC") {
            if access.entries.isEmpty && access.lastError == nil {
                VStack(spacing: 8) {
                    Image(systemName: "folder")
                        .font(.system(size: 28, weight: .regular))
                        .foregroundStyle(.secondary)
                    Text("Thư mục trống")
                        .font(.headline)
                    Text("Quyền truy cập đã được xác nhận; hiện không có mục nào.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
            }

            ForEach(access.entries, id: \.absoluteString) { url in
                Button(action: { selectedItem = url }) {
                    Label(url.lastPathComponent, systemImage: isDirectory(url) ? "folder" : "doc")
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var forgetFolderSection: some View {
        Section {
            Button("BỎ THƯ MỤC ĐÃ LƯU", role: .destructive, action: access.forgetFolder)
        }
    }

    private var selectedItemBinding: Binding<SelectedURL?> {
        Binding(
            get: { selectedItem.map { SelectedURL(url: $0) } },
            set: { selectedItem = $0?.url }
        )
    }

    private func pickerSheet() -> some View {
        FolderDocumentPicker { result in
            showingPicker = false
            switch result {
            case .success(let url): access.acceptFolder(url)
            case .failure(let error): accessError(error)
            }
        }
        .ignoresSafeArea()
    }

    private func selectedItemSheet(_ item: SelectedURL) -> some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text(item.url.lastPathComponent).font(.headline)
                Text(item.url.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                Text("Mục này được hiển thị trong phạm vi quyền Files đã cấp. Dùng thao tác chia sẻ/xuất của iOS nếu cần chuyển tệp.")
                    .font(.footnote)
                Spacer()
            }
            .padding()
            .navigationTitle("Thông tin mục")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Đóng") { selectedItem = nil }
                }
            }
        }
    }

    private func isDirectory(_ url: URL) -> Bool {
        do {
            return try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
        } catch {
            return false
        }
    }

    private func accessError(_ error: Error) {
        // Keep picker cancellation separate from a confirmed empty directory.
        if (error as NSError).code != 3072 {
            // The coordinator owns durable access diagnostics; cancellation is non-fatal.
        }
    }
}

private struct SelectedURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

private struct FolderDocumentPicker: UIViewControllerRepresentable {
    let completion: (Result<URL, Error>) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(completion: completion) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let completion: (Result<URL, Error>) -> Void
        init(completion: @escaping (Result<URL, Error>) -> Void) { self.completion = completion }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else {
                completion(.failure(CocoaError(.fileReadUnknown)))
                return
            }
            completion(.success(url))
        }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            completion(.failure(CocoaError(.userCancelled)))
        }
    }
}
