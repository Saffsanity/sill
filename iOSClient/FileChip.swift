import SwiftUI
import StreamProtocol

/// The chip over the stream for files and photos (docs/files-plan.md §10), in the clipboard chip's corner, which
/// waits while this one shows (files first, then the clipboard: the overview's §2.3): a transfer to the Mac with
/// its percentage and Cancel; its end for a moment ("Saved in Downloads › Sill on ‹Mac›.", or why it stopped);
/// and a file shared into Sill, "Send ‹name› to ‹Mac›?" with Send and Cancel. From the Mac: its question ("‹Mac›
/// wants to send you…", Accept, Decline), this device's Get Files waiting for the Mac's panel, the percentage and
/// Cancel, and the end with Preview, Open (both FilesOverStream's) and Save to Photos. Which transfer
/// shows when both directions have one is DeviceFilesCopy.chip's. While no transfer has it, what the Sill Folder's sync
/// did (SyncNotices, docs/files-sync-plan.md §12). Placed and hidden by StreamScreen; takes no touch outside itself.
struct FileChip: View {
    @ObservedObject var client: StreamClient

    private var mac: String { client.macName.isEmpty ? String(localized: "the Mac") : client.macName }

    /// Whether the chip shows: a transfer, its end, or a file shared into Sill, asked about while the session
    /// takes files and said why not while it cannot (an older Sill, its switch off, not paired). A locked Mac's
    /// cover says why on its own.
    static func shows(_ client: StreamClient) -> Bool { transferShows(client) || syncShows(client) }

    static func transferShows(_ client: StreamClient) -> Bool {
        DeviceFilesCopy.chip(out: client.fileOut, incoming: client.fileIn) != .none
            || (client.filesShared != nil && client.filesOffering != .hidden)
    }

    /// The Sill Folder's notice gives way at once to a recording's note and a Paste's, which answer something the person just
    /// did, and its line for files on their way to the clipboard's offer too, which a big file would hold up for minutes.
    static func syncShows(_ client: StreamClient) -> Bool {
        guard let n = client.syncNotice, client.recordingNote == nil, client.clipboardNote == nil else { return false }
        return n.kind != .moving || !client.clipboardChip
    }

    var body: some View {
        let which = DeviceFilesCopy.chip(out: client.fileOut, incoming: client.fileIn)
        ZStack(alignment: .trailing) {
            if which == .incoming, let i = client.fileIn, i.phase == .asking || i.phase == .picking {
                incoming(i).transition(.opacity.lettingGo)
            } else if let shared = client.filesShared, client.filesOffering == .yes, !OutgoingFiles.holdsMoves(client.fileOut) {
                question(shared)
                    .transition(.opacity.lettingGo)
            } else if let shared = client.filesShared, [.older, .off, .notPaired].contains(client.filesOffering),
                      let why = DeviceFilesCopy.footnote(client.filesOffering, mac: mac, device: StreamClient.deviceWord) {
                blocked(shared, why)
                    .transition(.opacity.lettingGo)
            } else if which == .incoming, let i = client.fileIn {
                incoming(i).transition(.opacity.lettingGo)
            } else if which == .outgoing, let out = client.fileOut {
                if out.isOver { result(out).transition(.opacity.lettingGo) } else { running(out).transition(.opacity.lettingGo) }
            } else if Self.syncShows(client), let n = client.syncNotice {
                syncNote(n).transition(.opacity.lettingGo)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .statsKeepOff()     // Stats for Nerds never covers it (StatsOverlay)
        .animation(.easeOut(duration: 0.2), value: client.fileOut?.serial)
        .animation(.easeOut(duration: 0.2), value: client.fileOut?.isOver)
        .animation(.easeOut(duration: 0.2), value: client.fileIn?.serial)
        .animation(.easeOut(duration: 0.2), value: client.fileIn?.isOver)
        .animation(.easeOut(duration: 0.2), value: client.filesShared)
        .animation(.easeOut(duration: 0.2), value: client.syncNotice?.id)
    }

    /// A transfer from the Mac, in its phase.
    @ViewBuilder private func incoming(_ i: IncomingFiles) -> some View {
        switch i.phase {
        case .asking: incomingQuestion(i)
        case .picking, .receiving: incomingRunning(i)
        case .done: incomingDone(i)
        case .stopped: incomingStopped(i)
        }
    }

    /// The Mac's question: on one row where its words fit beside Decline and Accept, else (the iPhone Duo's cover,
    /// a narrow Slide Over) the words above the buttons, whole, so the file's name is never cut away.
    private func incomingQuestion(_ i: IncomingFiles) -> some View {
        let title = DeviceFilesCopy.incomingTitle(i, mac: mac, device: StreamClient.deviceWord)
        let icon = Image(systemName: "arrow.down.doc")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Palette.muted)
            .accessibilityHidden(true)
        let words = Text(title)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Palette.text)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                icon
                words.lineLimit(2).truncationMode(.middle).layoutPriority(-1)
                incomingButtons
            }
            .padding(.leading, 14)
            .padding(.trailing, 6)
            .padding(.vertical, 6)
            .chipBackground()
            VStack(alignment: .trailing, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    icon
                    words.lineLimit(4).truncationMode(.middle).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                HStack(spacing: 8) { incomingButtons }
            }
            .padding(.leading, 14)
            .padding(.trailing, 8)
            .padding(.vertical, 10)
            .chipBackground(corner: 20)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var incomingButtons: some View {
        Button(DeviceFilesCopy.decline) { client.declineIncoming() }
            .font(.footnote.weight(.semibold))
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(Palette.muted)
        Button(DeviceFilesCopy.accept) { client.acceptIncoming() }
            .font(.footnote.weight(.semibold))
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .tint(Palette.accent)
    }

    private func incomingRunning(_ i: IncomingFiles) -> some View {
        let title = DeviceFilesCopy.incomingTitle(i, mac: mac, device: StreamClient.deviceWord)
        let detail = DeviceFilesCopy.incomingDetail(i)
        return HStack(spacing: 10) {
            Image(systemName: i.phase == .picking ? "folder" : "arrow.down.doc")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.muted)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let detail {
                    Text(detail)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                }
                if i.phase == .receiving {
                    ProgressView(value: i.fraction)
                        .tint(Palette.accent)
                        .frame(maxWidth: 160)
                }
            }
            .layoutPriority(-1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(detail ?? "")
            .accessibilityAddTraits(.updatesFrequently)
            Button(action: { client.cancelIncoming() }) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.muted)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(i.phase == .picking ? DeviceFilesCopy.cancelPickSpoken : DeviceFilesCopy.cancelReceivingSpoken)
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .chipBackground()
        .accessibilityElement(children: .contain)
    }

    /// Files from the Mac are kept: on one row where the words fit beside the buttons, else (an iPhone, the iPhone Duo's
    /// cover) the words above them, whole.
    private func incomingDone(_ i: IncomingFiles) -> some View {
        let buttons = DeviceFilesCopy.receivedButtons(i, photosAnswered: client.photosResult != nil)
        let icon = Image(systemName: "checkmark.circle.fill")
            .foregroundStyle(Palette.accent)
            .accessibilityHidden(true)
        let words = VStack(alignment: .leading, spacing: 3) {
            Text(DeviceFilesCopy.incomingTitle(i, mac: mac, device: StreamClient.deviceWord))
                .font(.footnote)
                .foregroundStyle(Palette.text)
                .fixedSize(horizontal: false, vertical: true)
            if let r = client.photosResult {
                Text(DeviceFilesCopy.photosLine(r))
                    .font(.caption)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                icon
                words.layoutPriority(-1)
                HStack(spacing: 8) { receivedFolder(buttons, icon: false); receivedPhotos(buttons) }
            }
            .padding(.leading, 14)
            .padding(.trailing, buttons.open ? 6 : 14)
            .padding(.vertical, buttons.open ? 6 : 9)
            .chipBackground()
            VStack(alignment: .trailing, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    icon
                    words
                    Spacer(minLength: 0)
                }
                if buttons.open {
                    ViewThatFits(in: .horizontal) {
                        ForEach(DeviceFilesCopy.receivedRows(buttons), id: \.self) { row in
                            VStack(alignment: .trailing, spacing: 8) {
                                HStack(spacing: 8) {
                                    receivedFolder(buttons, icon: row.icon)
                                    if !row.photosBelow { receivedPhotos(buttons) }
                                }
                                if row.photosBelow {
                                    // Alone on its row it says nothing about the width: the longest words may take two lines here.
                                    receivedPhotos(buttons, lines: 2).frame(idealWidth: 0, maxWidth: .infinity, alignment: .trailing)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 8)
            .padding(.vertical, 10)
            .chipBackground(corner: 20)
        }
        .accessibilityElement(children: .contain)
    }

    /// Preview, the first file over the stream, and Open, the folder they are all in: its word, or with `icon` a folder.
    @ViewBuilder private func receivedFolder(_ buttons: DeviceFilesCopy.ReceivedButtons, icon: Bool) -> some View {
        if buttons.preview != nil {
            Button(action: { client.previewReceived() }) { Text(DeviceFilesCopy.preview).lineLimit(1).fixedSize() }
                .font(.footnote.weight(.semibold))
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .tint(Palette.accent)
        }
        if buttons.open {
            Button(action: { client.openReceived() }) {
                if icon { FolderIcon() } else { Text(DeviceFilesCopy.open).lineLimit(1).fixedSize() }
            }
                .font(.footnote.weight(.semibold))
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .tint(Palette.accent)
                .accessibilityLabel(DeviceFilesCopy.openSpoken)
                .accessibilityInputLabels([DeviceFilesCopy.open])
        }
    }

    @ViewBuilder private func receivedPhotos(_ buttons: DeviceFilesCopy.ReceivedButtons, lines: Int = 1) -> some View {
        if buttons.photos > 0 {
            Button(action: { client.saveToPhotos() }) {
                Text(DeviceFilesCopy.saveToPhotos(count: buttons.photos)).lineLimit(lines).multilineTextAlignment(.center)
                    .fixedSize(horizontal: lines == 1, vertical: true)
            }
            .font(.footnote.weight(.semibold))
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .tint(Palette.accent)
        }
    }

    private func incomingStopped(_ i: IncomingFiles) -> some View {
        let warns = DeviceFilesCopy.incomingWarns(i)
        let title = DeviceFilesCopy.incomingTitle(i, mac: mac, device: StreamClient.deviceWord)
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: warns ? "exclamationmark.triangle.fill" : "xmark.circle")
                .foregroundStyle(warns ? Color.orange : Palette.accent)
                .accessibilityHidden(true)
            Text(title)
                .foregroundStyle(Palette.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .chipBackground()
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isStaticText)
    }

    private func running(_ out: OutgoingFiles) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.up.doc")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.muted)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(DeviceFilesCopy.title(out, mac: mac, device: StreamClient.deviceWord))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let detail = DeviceFilesCopy.detail(out, mac: mac) {
                    Text(detail)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                }
                if out.phase == .sending || out.phase == .finishing {
                    ProgressView(value: out.fraction)
                        .tint(Palette.accent)
                        .frame(maxWidth: 160)
                }
            }
            .layoutPriority(-1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(DeviceFilesCopy.title(out, mac: mac, device: StreamClient.deviceWord))
            .accessibilityValue(DeviceFilesCopy.detail(out, mac: mac) ?? "")
            .accessibilityAddTraits(.updatesFrequently)
            Button(action: { client.cancelFiles() }) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.muted)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(DeviceFilesCopy.cancelSpoken)
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .chipBackground()
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func result(_ out: OutgoingFiles) -> some View {
        let warns = DeviceFilesCopy.warns(out)
        if DeviceFilesCopy.copyablePaths(out) != nil {
            if let copied = client.filePathCopied, copied.serial == out.serial {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Palette.accent)
                        .accessibilityHidden(true)
                    Text(copied.text)
                        .foregroundStyle(Palette.text)
                }
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .chipBackground()
                .allowsHitTesting(false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(copied.text)
                .accessibilityAddTraits(.isStaticText)
            } else {
                HStack(spacing: 10) {
                    Image(systemName: warns ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(warns ? Color.orange : Palette.accent)
                        .accessibilityHidden(true)
                    Text(DeviceFilesCopy.title(out, mac: mac, device: StreamClient.deviceWord))
                        .font(.footnote)
                        .foregroundStyle(Palette.text)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .layoutPriority(-1)
                    Button {
                        client.copySavedFilePaths()
                    } label: {
                        Label(DeviceFilesCopy.copyPathLabel(count: out.names.count), systemImage: "doc.on.doc")
                            .font(.footnote.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .tint(Palette.accent)
                    Button(action: { client.dismissFileResult() }) {
                        Image(systemName: "xmark")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Palette.muted)
                            .frame(width: 32, height: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(DeviceFilesCopy.dismiss)
                }
                .padding(.leading, 14)
                .padding(.trailing, 6)
                .padding(.vertical, 6)
                .chipBackground()
                .accessibilityElement(children: .contain)
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: warns ? "exclamationmark.triangle.fill" : (out.phase.isDone ? "checkmark.circle.fill" : "xmark.circle"))
                    .foregroundStyle(warns ? Color.orange : Palette.accent)
                    .accessibilityHidden(true)
                Text(DeviceFilesCopy.title(out, mac: mac, device: StreamClient.deviceWord))
                    .foregroundStyle(Palette.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.footnote)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .chipBackground()
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(DeviceFilesCopy.title(out, mac: mac, device: StreamClient.deviceWord))
            .accessibilityAddTraits(.isStaticText)
        }
    }

    /// What the Sill Folder's sync did (SyncNotices), in the transfers' own form with a sync's arrows for their tick, so it
    /// never reads as one a person started: while files come, the line with its percentage and a way to hide it; else a
    /// result's. It says when it is on the screen, where alone its time runs (`syncNoticeSeen`).
    private func syncNote(_ n: SyncNotices.Notice) -> some View {
        Group {
            if n.kind == .moving { syncMoving(n) } else { syncResult(n) }
        }
        .id(n.id)
        .onAppear { client.syncNoticeSeen(n.id, true) }
        .onDisappear { client.syncNoticeSeen(n.id, false) }
    }

    private func syncResult(_ n: SyncNotices.Notice) -> some View {
        let warns = n.kind == .problem
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: warns ? "exclamationmark.triangle.fill" : n.kind == .both ? "doc.on.doc" : "arrow.triangle.2.circlepath")
                .foregroundStyle(warns ? Color.orange : Palette.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(n.text)
                    .foregroundStyle(Palette.text)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail = n.detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(.footnote)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .chipBackground(corner: 18)     // a capsule at one line, and at three its ends never cut into the words
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(n.spoken)
        .accessibilityAddTraits(.isStaticText)
    }

    private func syncMoving(_ n: SyncNotices.Notice) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.muted)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(n.text)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let detail = n.detail {
                    Text(detail)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                }
                ProgressView(value: n.fraction ?? 0)
                    .tint(Palette.accent)
                    .frame(maxWidth: 160)
            }
            .layoutPriority(-1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(n.spoken)
            .accessibilityValue(n.detail ?? "")
            .accessibilityAddTraits(.updatesFrequently)
            Button(action: { client.hideSyncNotice() }) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.muted)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(SyncNotices.hideSpoken)
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .chipBackground()
        .accessibilityElement(children: .contain)
    }

    /// A shared file this session cannot send: why (the rows' footnote's words), and Cancel.
    private func blocked(_ shared: FilesShared, _ why: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Color.orange)
                .accessibilityHidden(true)
            Text(why)
                .font(.footnote)
                .foregroundStyle(Palette.text)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(-1)
            Button(action: { client.cancelShared() }) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.muted)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Don’t send \(DeviceFilesCopy.what(shared.names))")
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .chipBackground()
        .accessibilityElement(children: .contain)
    }

    private func question(_ shared: FilesShared) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "square.and.arrow.up")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.muted)
                .accessibilityHidden(true)
            Text(DeviceFilesCopy.sendShared(shared.names, mac: mac))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.text)
                .lineLimit(2)
                .truncationMode(.middle)
                .layoutPriority(-1)
            Button(DeviceFilesCopy.send) { client.sendShared() }
                .font(.footnote.weight(.semibold))
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .tint(Palette.accent)
            Button(action: { client.cancelShared() }) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.muted)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(DeviceFilesCopy.cancel)
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .chipBackground()
        .accessibilityElement(children: .contain)
    }
}

/// A folder in outline, as high as a line of the button's text beside it and growing with it: Open's icon.
private struct FolderIcon: View {
    @ScaledMetric(relativeTo: .footnote) private var width = 17.0

    var body: some View {
        // The line gives the button the height of its neighbor.
        Text(verbatim: " ").hidden().frame(width: width).overlay {
            Outline()
                .stroke(style: StrokeStyle(lineWidth: width * 0.095, lineCap: .round, lineJoin: .round))
                .frame(width: width, height: width * 0.78)
        }
    }

    struct Outline: Shape {
        func path(in rect: CGRect) -> Path {
            // The stroke stays inside: its half width at each edge.
            let r = rect.insetBy(dx: rect.width * 0.05, dy: rect.width * 0.05)
            let corner = r.width * 0.14, top = r.minY + r.height * 0.18, lip = r.minY + r.height * 0.42
            var p = Path()
            // The folder's edge with its tab at the leading end of the top.
            p.move(to: CGPoint(x: r.minX + r.width * 0.36, y: r.minY))
            p.addLine(to: CGPoint(x: r.minX + r.width * 0.50, y: top))
            p.addArc(tangent1End: CGPoint(x: r.maxX, y: top), tangent2End: CGPoint(x: r.maxX, y: r.maxY), radius: corner)
            p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.maxY), radius: corner)
            p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.minY), radius: corner)
            p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY), radius: corner)
            p.closeSubpath()
            // The front's upper edge.
            p.move(to: CGPoint(x: r.minX, y: lip))
            p.addLine(to: CGPoint(x: r.maxX, y: lip))
            return p
        }
    }
}

private extension View {
    /// The clipboard chip's capsule, its edge and its shadow; with `corner`, a rounded rectangle of that radius (a
    /// chip of two rows, whose capsule's ends would cut into its words).
    @ViewBuilder func chipBackground(corner: CGFloat? = nil) -> some View {
        if let corner {
            background(RoundedRectangle(cornerRadius: corner, style: .continuous).fill(Palette.bar))
                .overlay(RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: 16, x: 0, y: 8)
        } else {
            background(Capsule(style: .continuous).fill(Palette.bar))
                .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: 16, x: 0, y: 8)
        }
    }
}

private extension OutgoingFiles.Phase {
    var isDone: Bool { if case .done = self { return true }; return false }
}
