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
            Section {
                Label(access.statusMessage, systemImage: access.lastError == nil ? "checkmark.circle" : "exclamationmark.triangle")
                    .foregroundStyle(access.lastError == nil ? .secondary : .orange)
                if let error = access.lastError {
                    Text(error).font(.footnote).foregroundStyle(.secondary)
                }
                Button {
                    showingPicker = true
                } label: {
                    Label("CHỌN THƯ MỤC TRONG FILES", systemImage: "folder.badge.plus")
                }
                Button {
                    access.refresh()
                } label: {
                    Label("KIỂM TRA LẠI QUYỀN", systemImage: "arrow.clockwise")
                }
                .disabled(access.selectedFolder == nil)
            } header: {
                Text("QUYỀN TRUY CẬP")
            } footer: {
                Text("Chỉ duyệt thư mục mà bạn chủ động chọn và iOS cấp quyền. Ứng dụng không thể tự mở dữ liệu riêng của Free Fire hoặc ứng dụng khác.")
            }

            if let folder = access.selectedFolder {
                Section("\(folder.lastPathComponent)") {
                    if access.entries.isEmpty && access.lastError == nil {
                        ContentUnavailableView("Thư mục trống", systemImage: "folder", description: Text("Quyền truy cập đã được xác nhận; hiện không có mục nào."))
                    }
                    ForEach(access.entries, id: \.absoluteString) { url in
                        Button {
                            selectedItem = url
                        } label: {
                            Label(url.lastPathComponent, systemImage: (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true ? "folder" : "doc")
                        }
                        .buttonStyle(.plain)
                    }
                }
                Section {
                    Button("BỎ THƯ MỤC ĐÃ LƯU", role: .destructive) {
                        access.forgetFolder()
                    }
                }
            }
        }
        .navigationTitle("FILES – QUYỀN AN TOÀN")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingPicker) {
            FolderDocumentPicker { result in
                showingPicker = false
                if case .success(let url) = result { access.acceptFolder(url) }
                if case .failure(let error) = result { accessError(error) }
            }
            .ignoresSafeArea()
        }
        .sheet(item: Binding(
            get: { selectedItem.map(SelectedURL.init) },
            set: { selectedItem = $0?.url }
        )) { item in
            NavigationStack {
                VStack(alignment: .leading, spacing: 12) {
                    Text(item.url.lastPathComponent).font(.headline)
                    Text(item.url.path).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                    Text("Mục này được hiển thị trong phạm vi quyền Files đã cấp. Dùng thao tác chia sẻ/xuất của iOS nếu cần chuyển tệp.")
                        .font(.footnote)
                    Spacer()
                }
                .padding()
                .navigationTitle("Thông tin mục")
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Đóng") { selectedItem = nil } } }
            }
        }
        .onAppear { access.restoreBookmark() }
        .onDisappear { access.releaseAccess() }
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
