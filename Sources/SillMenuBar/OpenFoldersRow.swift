import SillHostCore
import SwiftUI

/// The Open key's folders' row (Settings › Permissions; AGENT-RULES rule 16): one row for Documents, Desktop and Downloads, for
/// they are one feature's and one place's in System Settings, with a line each, for macOS asks about each by itself
/// (MacFolders). Given values, it asks macOS nothing. DebugHooks draws it in each state.
struct OpenFoldersRow: View {
    let folders: MacFolders
    /// One is being opened, or no host runs that could.
    let busy: Bool
    let allow: (MacFolders.Folder) -> Void
    let open: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LabeledContent {
                Button(MacFolders.openSettings, action: open)
            } label: {
                Text(MacFolders.title)
                Text(folders.explanation)
            }
            ForEach(MacFolders.Folder.allCases, id: \.self) { folder in
                let line = folders.line(folder)
                LabeledContent(folder.shown) {
                    HStack(spacing: 6) {
                        switch line.mark {
                        case .good:
                            Label(line.words, systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                        case .warning:
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text(line.words)
                                .foregroundStyle(.secondary)
                        case .none:
                            Text(line.words)
                                .foregroundStyle(.secondary)
                        }
                        if let button = line.button {
                            Button(button) { allow(folder) }
                                .disabled(busy)
                                .accessibilityLabel("\(button) \(folder.shown)")
                        }
                    }
                    .fixedSize()
                }
            }
        }
    }
}
