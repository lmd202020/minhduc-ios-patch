import Foundation
import Combine

/// Manages only locations explicitly selected by the user in the iOS Files picker.
/// It does not resolve or grant access to another app's private container.
@MainActor
final class FilesAccessCoordinator: ObservableObject {
    @Published private(set) var selectedFolder: URL?
    @Published private(set) var entries: [URL] = []
    @Published private(set) var statusMessage = "Chưa chọn thư mục"
    @Published private(set) var lastError: String?

    private let defaultsKey = "files.userSelectedFolderBookmark.v1"
    private var isAccessing = false

    init() {}

    func acceptFolder(_ url: URL) {
        stopCurrentAccess()
        guard url.startAccessingSecurityScopedResource() else {
            selectedFolder = nil
            entries = []
            lastError = "iOS không cấp quyền cho thư mục này. Hãy chọn lại thư mục trong Files."
            statusMessage = "Chưa được cấp quyền"
            return
        }
        isAccessing = true
        do {
            let bookmark = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            UserDefaults.standard.set(bookmark, forKey: defaultsKey)
            selectedFolder = url
            lastError = nil
            refresh()
        } catch {
            url.stopAccessingSecurityScopedResource()
            isAccessing = false
            lastError = Self.describe(error)
            statusMessage = "Không lưu được quyền truy cập"
        }
    }

    func restoreBookmark() {
        stopCurrentAccess()
        guard let data = UserDefaults.standard.data(forKey: defaultsKey) else { return }
        do {
            var stale = false
            let url = try URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
            guard url.startAccessingSecurityScopedResource() else {
                throw CocoaError(.fileReadNoPermission)
            }
            isAccessing = true
            selectedFolder = url
            if stale {
                let renewed = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
                UserDefaults.standard.set(renewed, forKey: defaultsKey)
            }
            refresh()
        } catch {
            stopCurrentAccess()
            selectedFolder = nil
            entries = []
            lastError = Self.describe(error)
            statusMessage = "Quyền đã hết hạn — hãy chọn lại thư mục"
        }
    }

    func refresh() {
        guard let folder = selectedFolder, isAccessing else {
            entries = []
            statusMessage = "Chưa có quyền truy cập"
            return
        }
        do {
            let values = try FileManager.default.contentsOfDirectory(
                at: folder,
                includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]
            )
            entries = values.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            lastError = nil
            statusMessage = entries.isEmpty ? "Thư mục hợp lệ nhưng đang trống" : "Đã đọc được \(entries.count) mục"
        } catch {
            entries = []
            lastError = Self.describe(error)
            statusMessage = "Không đọc được thư mục — đây không phải kết quả thư mục trống"
        }
    }

    func releaseAccess() {
        stopCurrentAccess()
    }

    func forgetFolder() {
        stopCurrentAccess()
        UserDefaults.standard.removeObject(forKey: defaultsKey)
        selectedFolder = nil
        entries = []
        lastError = nil
        statusMessage = "Đã bỏ quyền truy cập đã lưu"
    }

    private func stopCurrentAccess() {
        if isAccessing, let selectedFolder {
            selectedFolder.stopAccessingSecurityScopedResource()
        }
        isAccessing = false
    }

    static func describe(_ error: Error) -> String {
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain && (ns.code == 257 || ns.code == 513) {
            return "Không có quyền đọc/ghi. Chọn lại thư mục bằng nút CHỌN THƯ MỤC trong Files."
        }
        if ns.domain == NSPOSIXErrorDomain && (ns.code == 1 || ns.code == 13) {
            return "Hệ thống từ chối quyền truy cập (EPERM/EACCES). Hãy cấp lại quyền trong Files."
        }
        if ns.code == CocoaError.Code.fileNoSuchFile.rawValue {
            return "Đường dẫn không còn tồn tại hoặc đã bị di chuyển."
        }
        return "\(ns.localizedDescription) (\(ns.domain):\(ns.code))"
    }
}
