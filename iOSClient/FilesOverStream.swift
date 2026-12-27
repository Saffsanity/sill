import SwiftUI
import UIKit
import QuickLook
import UniformTypeIdentifiers

/// What the notice's buttons ask for once files from the Mac are kept (StreamClient.previewReceived, openReceived).
enum FilesAsk: Equatable {
    /// Quick Look on the first file, with the others beside it.
    case preview(URL, [URL])
    /// The folder they went to, in Files' own browser.
    case folder(URL)
}

/// Preview and Open over the stream. Behind the stream's screen and not in the chip, which goes after its seconds and would
/// take them with it.
///
/// Open is the system's document picker started at the folder (`directoryURL`), which is the Files app's browser inside
/// Sill. Apple documents no way to open the Files app itself at a folder: `shareddocuments:` does, but it is not a
/// documented scheme, and Apple's engineers say not to ship one (docs/files-plan.md, "Open"; developer.apple.com/forums/
/// thread/781930 and 761314). UIDocumentBrowserViewController may not be presented over a screen, and its documentation
/// sends such an app to the picker.
struct FilesOverStream: View {
    @ObservedObject var client: StreamClient
    @State private var preview: URL?
    @State private var previewed: [URL] = []
    @State private var folder: Folder?
    /// A file tapped in the folder: shown once the folder's sheet has gone.
    @State private var tapped: URL?
    /// The tapped file while it is shown, when iOS lent it to Sill (one from outside Sill's own folder).
    @State private var lent: URL?

    private struct Folder: Identifiable {
        let url: URL
        var id: URL { url }
    }

    var body: some View {
        Color.clear
            .quickLookPreview($preview, in: previewed)
            .sheet(item: $folder, onDismiss: folderClosed) { folder in
                FolderInFiles(folder: folder.url) { url in
                    tapped = url
                    self.folder = nil
                }
                .ignoresSafeArea()
            }
            .onAppear {
                // A session that ended under Preview or Open: its notice is over.
                if client.filesUp { client.filesUp = false; client.fileIn = nil; client.photosResult = nil }
                take(client.filesAsk)
            }
            .onChange(of: client.filesAsk) { _, ask in take(ask) }
            .onChange(of: preview) { old, new in
                guard old != nil, new == nil else { return }
                lent?.stopAccessingSecurityScopedResource()
                lent = nil
                client.filesClosed()
            }
    }

    private func take(_ ask: FilesAsk?) {
        guard let ask else { return }
        client.filesAsk = nil
        guard preview == nil, folder == nil else { return }
        client.filesUp = true
        switch ask {
        case .preview(let first, let all):
            previewed = all
            preview = first
        case .folder(let url):
            folder = Folder(url: url)
        }
    }

    private func folderClosed() {
        guard let url = tapped else { return client.filesClosed() }
        tapped = nil
        if url.startAccessingSecurityScopedResource() { lent = url }
        previewed = [url]
        preview = url
    }
}

/// The system's document picker, started at `folder`. `done` with the file tapped there, or nil for Cancel.
private struct FolderInFiles: UIViewControllerRepresentable {
    let folder: URL
    let done: (URL?) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item])
        picker.directoryURL = folder
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(done) }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let done: (URL?) -> Void
        init(_ done: @escaping (URL?) -> Void) { self.done = done }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { done(urls.first) }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { done(nil) }
    }
}
