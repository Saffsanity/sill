import StreamProtocol
import SwiftUI

/// Settings › the line about the connection's protection, tapped: its card (ConnectionCard) over the pane, never a system sheet
/// (HostSettingsPanel says why there is none). Where it goes is `SettingsPane.Layout.cardPlace`: up from the bottom on a phone and
/// the Duo's cover, in the middle of a large screen, and beside the Duo's fold a page of its own, "This Connection", over this
/// device's part, with "‹ Settings" back.
struct ConnectionPane<Done: View>: View {
    /// Nil: closed.
    let details: ConnectionDetails?
    let layout: SettingsPane.Layout
    /// The Duo's fold: in the laptop pose, where Settings is one list, the card is still a page below it.
    let fold: FoldInfo
    /// Reduce Motion: it fades in and out where it stands.
    let fades: Bool
    let motion: Animation
    let focus: AccessibilityFocusState<HostSettingsPanel.HeaderFocus?>.Binding
    let back: () -> Void
    /// The pane's Done, which the page covers in the book pose.
    @ViewBuilder let done: () -> Done

    /// How far a finger has drawn the sheet down.
    @State private var pull: CGFloat = 0

    var body: some View {
        let place = layout.cardPlace(around: fold)
        ZStack(alignment: .topLeading) {
            if let details {
                if place == .page {
                    page(details)
                } else {
                    Color.black.opacity(0.45)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture(perform: back)
                        .accessibilityHidden(true)
                        .transition(.opacity.lettingGo)
                    floating(details, place)
                        .transition((fades || place == .centre ? AnyTransition.opacity : .move(edge: .bottom)).lettingGo)
                        .zIndex(1)
                }
            }
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .onChange(of: details == nil) { _, _ in pull = 0 }
    }

    private func floating(_ details: ConnectionDetails, _ place: SettingsPane.CardPlace) -> some View {
        let sheet = place == .sheet
        return fitted {
            ConnectionCard(details: details, corner: sheet ? 36 : ConnectionCard.corner, foot: sheet && layout.size.height >= SettingsPane.cardCentres ? 10 : 0)   // a low screen has no room to spare
        }
        .overlay(alignment: .top) {
            if sheet {
                Capsule().fill(.white.opacity(0.28)).frame(width: 36, height: 5).padding(.top, 6).accessibilityHidden(true)
            }
        }
        .overlay(alignment: .topTrailing) { closeButton }
        .frame(width: layout.cardWidth)
        .offset(y: pull)
        .gesture(DragGesture(minimumDistance: 8)
            .onChanged { if sheet { pull = max(0, $0.translation.height) } }
            .onEnded { stroke in
                guard sheet else { return }
                if SettingsPane.closesCard(drawn: stroke.translation.height, heading: stroke.predictedEndTranslation.height) { back() } else {
                    withAnimation(motion) { pull = 0 }
                }
            })
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ConnectionDetails.page)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, back)
        .padding(.vertical, SettingsPane.cardGap)
        .frame(width: layout.size.width, height: layout.size.height, alignment: sheet ? .bottom : .center)
    }

    /// The card as tall as it is, or in a scroll view of its own where the screen is lower than that.
    private func fitted<Card: View>(@ViewBuilder _ card: () -> Card) -> some View {
        let card = card()
        return ViewThatFits(in: .vertical) {
            card
            ScrollView { card }.scrollBounceBehavior(.basedOnSize)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }

    private var closeButton: some View {
        Button(action: back) {
            Image(systemName: "xmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Palette.barLabel)
                .frame(width: 30, height: 30)
                .background(Circle().fill(.white.opacity(0.12)))
                .padding(7)                                             // a 44 pt tap area
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close")
        .padding(5)
    }

    /// Beside the fold: this device's page, the way back and the name as a menu's page has them.
    private func page(_ details: ConnectionDetails) -> some View {
        let room = layout.belowFold(fold) ?? layout.page(layout.deviceScroll), column = layout.device
        return VStack(alignment: .leading, spacing: 0) {
            SettingsPageHeader(title: ConnectionDetails.page, words: nil, focus: focus, back: back) {
                if layout.arrangement == .twoColumns { done() }
            }
            .padding(.horizontal, SettingsPane.Layout.headerInset)
            .padding(.top, 16)
            .padding(.bottom, 16)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            ScrollView {
                ConnectionCard(details: details)
                    .frame(width: layout.cardWidth)
                    .frame(maxWidth: .infinity)                         // the laptop pose's column is wider than the card
                    .padding(.bottom, max(layout.bottom, SettingsPane.footGap))
            }
            .scrollBounceBehavior(.basedOnSize)
            .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        }
        .frame(width: column.width, alignment: .leading)
        .frame(width: room.width, height: room.height, alignment: .top)
        .background(Palette.bar)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, back)
        .transition((fades ? AnyTransition.opacity : .move(edge: .trailing)).lettingGo)
        .frame(width: room.width, height: room.height)
        .clipped()                                                      // it never slides over the fold
        .padding(.leading, room.minX)
        .padding(.top, room.minY)
    }
}
