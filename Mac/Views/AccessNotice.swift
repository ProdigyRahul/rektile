import SwiftUI

/// Says what macOS still needs from the user, above the workspace.
struct AccessNotice<Actions: View>: View {
    let symbol: String
    let title: String
    var detail: String?
    @ViewBuilder let actions: Actions

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(Ink.muted).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail { Text(detail).font(.system(size: 12)).foregroundStyle(Ink.muted) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 14)
            actions
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Ink.input, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .padding(.top, 12)
    }
}
