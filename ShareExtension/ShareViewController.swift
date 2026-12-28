import SwiftUI
import UIKit

@MainActor
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        guard let context = extensionContext else { return }
        let content = UIHostingController(rootView: ShareRecipeImportView(
            inbox: SharedRecipeInbox.appGroup(),
            resolveWebsite: {
                await SharedRecipeItems.website(in: context.inputItems.compactMap { $0 as? NSExtensionItem })
            },
            onSave: { context.completeRequest(returningItems: nil) },
            onCancel: { context.cancelRequest(withError: CocoaError(.userCancelled)) }
        ))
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
