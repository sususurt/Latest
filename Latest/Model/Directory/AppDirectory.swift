import Foundation

/// File events invalidate the scan. Opening or deleting a directory must never
/// unbalance an initial scan or leave its file descriptor open.
final class AppDirectory {
    private let source: DispatchSourceFileSystemObject

    init?(url: URL, queue: DispatchQueue, onChange: @escaping () -> Void) {
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return nil }
        source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd,
            eventMask: [.write, .rename, .delete, .revoke], queue: queue)
        source.setEventHandler(handler: onChange)
        source.setCancelHandler { close(fd) }
        source.activate()
    }

    deinit { source.cancel() }
}
