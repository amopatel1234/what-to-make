import SwiftUI
import UIKit

@MainActor
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        guard let context = extensionContext else { return }
        let content = UIHostingController(rootView: ShareRecipeLinkView(context: context))
        addChild(content)
        content.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(content.view)
        NSLayoutConstraint.activate([
            content.view.topAnchor.constraint(equalTo: view.topAnchor),
            content.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            content.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            content.view.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        content.didMove(toParent: self)
    }
}

private struct ShareRecipeLinkView: View {
    let context: NSExtensionContext
    @State private var state: Phase = .loading

    private enum Phase {
        case loading
        case ready(URL, SharedRecipeInbox)
        case error(String)
        case queued
    }

    var body: some View {
        NavigationStack {
            Form {
                switch state {
                case .loading:
                    ProgressView("Reading shared link…")
                case .ready(let website, let inbox):
                    Section {
                        Text(website.absoluteString)
                            .lineLimit(4)
                            .textSelection(.enabled)
                        Button("Queue recipe link") { stage(website, in: inbox) }
                    } footer: {
                        Text("Open ForkPlan to find the recipe and review it before saving.")
                    }
                case .error(let message):
                    Text(message)
                case .queued:
                    Text("Link queued. Open ForkPlan and choose Review shared link in Recipes.")
                    Button("Done") { context.completeRequest(returningItems: nil) }
                }
            }
            .navigationTitle("Import recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if canCancel {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") {
                            context.cancelRequest(withError: CocoaError(.userCancelled))
                        }
                    }
                }
            }
        }
        .task {
            guard case .loading = state else { return }
            let website = await SharedRecipeItems.website(in: context.inputItems.compactMap { $0 as? NSExtensionItem })
            guard !Task.isCancelled else { return }
            if let website, let inbox = SharedRecipeInbox.appGroup() {
                state = .ready(website, inbox)
            } else if website == nil {
                state = .error("No public website link was found in what you shared.")
            } else {
                state = .error("ForkPlan couldn’t access shared storage. Copy the link and use Import from website in ForkPlan.")
            }
        }
    }

    private var canCancel: Bool {
        if case .queued = state { return false }
        return true
    }

    private func stage(_ website: URL, in inbox: SharedRecipeInbox) {
        do {
            try inbox.stage(website)
            state = .queued
        } catch {
            state = .error("ForkPlan couldn’t queue the link. Copy it and use Import from website in ForkPlan.")
        }
    }
}
