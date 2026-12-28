import SwiftUI
import WebKit

/// Holds both web pages behind the interface. They must be in the window at a real
/// size, or iOS suspends them and fares never load.
struct WebStage: UIViewRepresentable {
    let sessions: [ProviderSession]

    func makeUIView(context: Context) -> UIView {
        let stage = UIView()
        stage.isUserInteractionEnabled = false
        stage.accessibilityElementsHidden = true
        for session in sessions {
            session.stage = stage
            session.returnToStage()
        }
        return stage
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

/// Borrows a session's live page while a sheet is up, then gives it back.
struct BorrowedWebView: UIViewRepresentable {
    let session: ProviderSession

    func makeCoordinator() -> ProviderSession { session }

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        session.webView.frame = container.bounds
        session.webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(session.webView)
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {}

    static func dismantleUIView(_ uiView: UIView, coordinator: ProviderSession) {
        guard coordinator.webView.superview === uiView else { return }
        coordinator.returnToStage()
    }
}

struct ProviderPageSheet: View {
    let session: ProviderSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            BorrowedWebView(session: session)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(session.provider.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Menu {
                            Button("Reload", systemImage: "arrow.clockwise") { session.webView.reload() }
                            Button("Sign out of \(session.provider.name)", systemImage: "rectangle.portrait.and.arrow.right",
                                   role: .destructive) {
                                Task { await session.signOut() }
                            }
                        } label: {
                            Label("More", systemImage: "ellipsis")
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
        .onAppear { session.openHomeIfNeeded() }
        .interactiveDismissDisabled()
    }
}
