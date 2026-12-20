//
//  ShareViewController.swift
//  RecipeShareExtension
//
//  Created by Eliott on 2025-10-25.
//

import SwiftUI
import UIKit

final class ShareViewController: UIViewController {
  private static let storage = Result { try Storage.bootstrap(startsSync: false) }

  override func viewDidLoad() {
    super.viewDidLoad()

    view.backgroundColor = .systemBackground
    guard let context = extensionContext else { return }
    // The process can outlive one share, and the database only has to be opened once.
    let storage = Self.storage
    let rootView = ShareExtensionScreen(context: context, storage: storage) { [weak self] url in
      self?.open(url)
    }

    let hostingController = UIHostingController(rootView: rootView)
    hostingController.view.translatesAutoresizingMaskIntoConstraints = false

    addChild(hostingController)
    view.addSubview(hostingController.view)
    NSLayoutConstraint.activate([
      hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      hostingController.view.topAnchor.constraint(equalTo: view.topAnchor),
      hostingController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
    ])
    hostingController.didMove(toParent: self)

    self.isModalInPresentation = true
  }

  /// Share extensions cannot use `NSExtensionContext.open`, so this asks the hosting application
  /// object, which is at the end of the responder chain.
  private func open(_ url: URL) {
    var responder: UIResponder? = self
    while let current = responder {
      if let application = current as? UIApplication {
        application.open(url)
        return
      }
      responder = current.next
    }
  }

  override func viewWillTransition(
    to size: CGSize,
    with coordinator: UIViewControllerTransitionCoordinator
  ) {
    super.viewWillTransition(to: size, with: coordinator)
    coordinator.animate(alongsideTransition: { _ in
      self.preferredContentSize = size
    })
  }
}
