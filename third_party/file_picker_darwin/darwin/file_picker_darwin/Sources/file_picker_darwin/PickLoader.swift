import Foundation
import UniformTypeIdentifiers

/// Turns picked items into the file descriptions sent back to Dart.
///
/// Kept free of UIKit, AppKit and Flutter so it can be unit tested on its own.
@available(iOS 14.0, macOS 11.0, *)
struct PickLoader {
    /// Where picked files are stored, each one in its own subdirectory.
    var temporaryDirectory = URL(fileURLWithPath: NSTemporaryDirectory())

    /// Loads and copies each of `items`, then calls `completion` on `queue`
    /// with the ones that loaded, in the order of `items`, and why the others
    /// could not be.
    ///
    /// The items load concurrently and may finish in any order, so the
    /// results are collected by index rather than appended as they arrive.
    func loadMedia(
        _ items: [PickedMediaItem],
        preferringCompatible: Bool,
        queue: DispatchQueue = .main,
        completion: @escaping ([[String: Any]], [LoadFailure]) -> Void
    ) {
        // 볼핀샷 보정(#383): 고른 항목을 동시에 56개씩 읽어 복사하지 않고 하나씩 차례로 (메모리·디스크 동시 사용 제한)
        var resolved = [[String: Any]?](repeating: nil, count: items.count)
        var failures: [LoadFailure] = []
        // 볼핀샷 보정(#472): 이전 선택의 취소 요청을 이어받지 않음
        PickCopyCancellation.reset()

        func loadItem(at index: Int) {
            guard index < items.count else {
                // 못 가져온 항목은 파일 없는 자리표시(skipped://)로 돌려 앱이 건너뛴 개수를 셈
                let skippedPlaceholder: [String: Any] = ["name": "skipped", "uri": "skipped://item", "size": 0]
                queue.async { completion(resolved.map { $0 ?? skippedPlaceholder }, failures) }
                return
            }
            // 볼핀샷 보정(#472): 앱이 취소를 요청했거나 빈 공간이 바닥 아래면 이 항목부터 남은 항목은 복사하지 않고 실패로 알림
            if PickCopyCancellation.isRequested || !hasEnoughFreeSpace() {
                for rest in index..<items.count {
                    failures.append(LoadFailure(index: rest, error: CocoaError(.fileWriteOutOfSpace)))
                }
                loadItem(at: items.count)
                return
            }
            let item = items[index]
            let typeIdentifier = MediaRepresentation.typeIdentifier(
                for: item.registeredTypeIdentifiers,
                preferringCompatible: preferringCompatible)
            // 항목마다 autoreleasepool 안에서 복사해 임시 객체를 바로 비움
            item.loadFile(forTypeIdentifier: typeIdentifier) { url, error in
                autoreleasepool {
                    do {
                        guard let url else {
                            throw error ?? CocoaError(.fileReadUnknown)
                        }
                        // 콜백이 끝나면 원본이 지워질 수 있어 복사
                        var info = try fileInfo(for: store(url, copying: true))
                        if let assetIdentifier = item.assetIdentifier {
                            info["assetIdentifier"] = assetIdentifier
                        }
                        resolved[index] = info
                    } catch {
                        failures.append(LoadFailure(index: index, error: error))
                    }
                }
                loadItem(at: index + 1)
            }
        }
        loadItem(at: 0)
    }

    // 복사 전에 남겨 둘 빈 공간 바닥 (1GB)
    static let minimumFreeBytes: Int64 = 1_000_000_000

    /// 임시 폴더 볼륨의 빈 공간이 바닥 이상인지 (읽지 못하면 계속 진행)
    func hasEnoughFreeSpace() -> Bool {
        let values = try? temporaryDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let available = values?.volumeAvailableCapacityForImportantUsage else { return true }
        return available >= PickLoader.minimumFreeBytes
    }

    /// Moves each of the document picker's `urls` into its own temporary
    /// subdirectory, and describes the ones that could be moved and why the
    /// others could not be.
    ///
    /// The picker opens with `asCopy`, so each file is already a copy the app
    /// owns, and moving it avoids storing it twice (#2261).
    func moveDocuments(_ urls: [URL]) -> (loaded: [[String: Any]], failures: [LoadFailure]) {
        var loaded: [[String: Any]] = []
        var failures: [LoadFailure] = []
        for (index, url) in urls.enumerated() {
            do {
                loaded.append(try fileInfo(for: store(url, copying: false)))
            } catch {
                failures.append(LoadFailure(index: index, error: error))
            }
        }
        return (loaded, failures)
    }

    /// Describes a picked photo library asset without copying it, by its
    /// `assetIdentifier` and a `ph:///` URI. Returns `nil` for items that do
    /// not come from the photo library and so have no identifier.
    func assetInfo(
        for item: PickedMediaItem,
        preferringCompatible: Bool
    ) -> [String: Any]? {
        guard let assetIdentifier = item.assetIdentifier else {
            return nil
        }

        var name = item.suggestedName ?? assetIdentifier
        // Use the extension of the image or video representation. A Live
        // Photo registers its bundle type first, and its suggested name may
        // already end in that bundle's ".pvt" extension, so replace any
        // extension that is not an image or video one.
        let mediaType = MediaRepresentation.mediaType(
            in: item.registeredTypeIdentifiers,
            preferringCompatible: preferringCompatible)
        let currentExtension = (name as NSString).pathExtension
        let hasMediaExtension = UTType(filenameExtension: currentExtension)
            .map(MediaRepresentation.isMedia) ?? false
        if !hasMediaExtension, let ext = mediaType?.preferredFilenameExtension {
            if !currentExtension.isEmpty {
                name = (name as NSString).deletingPathExtension
            }
            name += ".\(ext)"
        }

        return [
            // Three slashes keep the identifier out of the URI host, which
            // would be lowercased and stop matching the identifier.
            "uri": "ph:///\(assetIdentifier)",
            "name": name,
            "assetIdentifier": assetIdentifier,
        ]
    }

    /// Moves a picked item into its own freshly created subdirectory of
    /// `temporaryDirectory`, or copies it when `copying` is set, for sources
    /// the app does not own.
    ///
    /// The destination used to be `NSTemporaryDirectory()` plus the source's
    /// `lastPathComponent`, which is not unique: two picked assets can share a
    /// file name. Photos edited in the Photos app are exported under a fixed
    /// name, and Live Photos arrive as `.pvt` packages. These copies also run
    /// concurrently, because `loadFileRepresentation` calls its completion
    /// handler on an arbitrary queue, once per selected item. Colliding names
    /// therefore raced:
    ///
    ///     A: fileExists? no  -> starts copying to /tmp/NAME
    ///     B: fileExists? yes -> removes /tmp/NAME, deleting A's in-flight copy
    ///     A: copyItem throws -> returns nil
    ///     B: copyItem throws -> returns nil
    ///
    /// Both items are then dropped by the `compactMap` over `resolved`, and
    /// when every item loses the race the picker calls back with `nil`, which
    /// reaches Dart as an empty list. That is indistinguishable from the user
    /// cancelling, so the failure is silent.
    ///
    /// Giving each item its own directory removes the shared destination, so
    /// the copies can no longer observe or delete each other. The existence
    /// check is gone with it, the directory is new every time.
    ///
    /// Throws the file system error, such as a full disk, so the pick can
    /// report why the item could not be loaded.
    func store(_ sourceURL: URL, copying: Bool) throws -> URL {
        let directoryURL = temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let destinationURL = directoryURL
            .appendingPathComponent(sourceURL.lastPathComponent)

        try FileManager.default.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )
        do {
            if copying {
                try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
            } else {
                try FileManager.default.moveItem(at: sourceURL, to: destinationURL)
            }
        } catch {
            // 볼핀샷 보정(#383): 복사 실패 시 덜 복사된 파일을 바로 지움
            try? FileManager.default.removeItem(at: directoryURL)
            throw error
        }
        return destinationURL
    }

    /// Describes a stored file for Dart.
    func fileInfo(for fileURL: URL) throws -> [String: Any] {
        let values = try fileURL.resourceValues(forKeys: [.fileSizeKey])
        let size = values.fileSize ?? 0

        return [
            "path": fileURL.path,
            "identifier": fileURL.absoluteString,
            "name": fileURL.lastPathComponent,
            "size": size,
        ]
    }
}

/// 볼핀샷 보정(#472): 앱이 "남은 복사 멈춤"을 요청했는지 (메서드 cancelPickCopy, 복사 콜백은 임의 스레드라 잠금)
enum PickCopyCancellation {
    private static let lock = NSLock()
    private static var isCancelRequested = false

    static var isRequested: Bool {
        lock.lock()
        defer { lock.unlock() }
        return isCancelRequested
    }

    static func request() {
        lock.lock()
        isCancelRequested = true
        lock.unlock()
    }

    static func reset() {
        lock.lock()
        isCancelRequested = false
        lock.unlock()
    }
}
