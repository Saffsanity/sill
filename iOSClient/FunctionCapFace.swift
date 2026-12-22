import SwiftUI

/// A function key's cap: the icon of a Mac keyboard's own key over its name, at the design's places (Noah, 2026-12-21), the
/// brighter of the two what a tap presses; both in the accent while a hold has the other one lit.
struct FunctionCapFace: View {
    let key: FunctionKey
    let tap: FunctionKey.Press
    var lit = false

    var body: some View {
        ZStack {
            Image(systemName: key.symbol)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(lit ? Palette.accent : tap == .icon ? Palette.text : Palette.muted)
                .offset(y: -6.5)
            Text(key.name)
                .font(.system(size: 10.5, weight: tap == .icon ? .medium : .semibold))
                .foregroundStyle(lit ? Palette.accent : tap == .icon ? Palette.muted : Palette.text)
                .offset(y: 12)
        }
    }
}
