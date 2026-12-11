import SwiftUI

struct PokerPageNavigationBar<TrailingContent: View>: ViewModifier {
    let title: String
    let canGoBack: Bool
    let onBackTap: () -> Void
    @ViewBuilder let trailing: () -> TrailingContent

    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.visible, for: .navigationBar)
            #endif
            .toolbar {
                ToolbarItem(placement: leadingPlacement) {
                    Button {
                        PokerTheme.hapticSelection()
                        onBackTap()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.backward")
                                .font(.body.weight(.semibold))
                            Text("返回")
                                .font(.subheadline.weight(.medium))
                        }
                    }
                    .disabled(!canGoBack)
                    .accessibilityLabel("返回")
                }

                ToolbarItem(placement: .principal) {
                    Text(title)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }

                ToolbarItemGroup(placement: trailingPlacement) {
                    trailing()
                }
            }
    }

    private var leadingPlacement: ToolbarItemPlacement {
        #if os(iOS)
        .topBarLeading
        #else
        .navigation
        #endif
    }

    private var trailingPlacement: ToolbarItemPlacement {
        #if os(iOS)
        .topBarTrailing
        #else
        .automatic
        #endif
    }
}

extension View {
    func pokerPageNavigationBar<TrailingContent: View>(
        title: String,
        canGoBack: Bool,
        onBackTap: @escaping () -> Void,
        @ViewBuilder trailing: @escaping () -> TrailingContent
    ) -> some View {
        modifier(
            PokerPageNavigationBar(
                title: title,
                canGoBack: canGoBack,
                onBackTap: onBackTap,
                trailing: trailing
            )
        )
    }
}
