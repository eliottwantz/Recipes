import SwiftUI

extension View {
  /// Asks for a link, imports the recipe on that page, and opens it for review. Pages without
  /// recipe data can be sent to Muse instead.
  func addFromLink(isPresented: Binding<Bool>) -> some View {
    modifier(AddFromLink(isPresented: isPresented))
  }
}

private struct AddFromLink: ViewModifier {
  @Binding var isPresented: Bool
  @Environment(\.openURL) private var openURL
  @State private var text = ""
  /// Whether what was entered before isn't a link, which the alert then says.
  @State private var isNotALink = false
  @State private var importing: Task<Void, Never>?
  @State private var failure: Failure?

  /// A page the importer couldn't read, and why.
  private struct Failure {
    let link: URL
    let reason: String
  }

  func body(content: Content) -> some View {
    content
      .alert("Add from a link", isPresented: $isPresented) {
        TextField("https://…", text: $text)
          .keyboardType(.URL)
          .textContentType(.URL)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
        Button("Cancel", role: .cancel) {
          text = ""
          isNotALink = false
        }
        Button("Add", action: start)
      } message: {
        if isNotALink {
          Text("That isn't a link. Paste the full address of the page.")
        } else {
          Text("Paste the address of a recipe page.")
        }
      }
      .alert(
        "No recipe found",
        isPresented: Binding { failure != nil } set: { if !$0 { failure = nil } },
        presenting: failure
      ) { failure in
        Button("Ask Muse") {
          MuseLink.copyRequest(for: failure.link)
          openURL(MuseLink.destination)
        }
        Button("Cancel", role: .cancel) {}
      } message: { failure in
        Text("\(failure.reason)\n\nMuse can read the page for you: paste the copied request and send it.")
      }
      .overlay {
        if importing != nil {
          VStack(spacing: 14) {
            ProgressView().controlSize(.large)
            Text("Importing the recipe…").font(.headline)
            Button("Cancel") { importing?.cancel() }
          }
          .padding(24)
          .glassEffect(.regular, in: .rect(cornerRadius: 28))
          .transition(.scale(scale: 0.9).combined(with: .opacity))
        }
      }
      .animation(.snappy, value: importing != nil)
  }

  /// Accepts addresses without "https://", as people often paste them.
  private var link: URL? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    let withScheme = trimmed.contains("://") ? trimmed : "https://" + trimmed
    guard let url = URL(string: withScheme), url.host() != nil,
      ["http", "https"].contains(url.scheme?.lowercased())
    else { return nil }
    return url
  }

  private func start() {
    guard let link else {
      // Alerts always close, so this one opens again, with what was entered.
      isNotALink = true
      Task { isPresented = true }
      return
    }
    text = ""
    isNotALink = false
    importing = Task {
      defer { importing = nil }
      let importer = RecipeImporter()
      do {
        let html = try await importer.html(from: link)
        let details = try await importer.recipe(inHTML: html, sourceURL: link)
        try Task.checkCancellation()
        AppRouter.shared.destination = .addRecipe(details)
      } catch is CancellationError {
        return
      } catch {
        guard !Task.isCancelled else { return }
        failure = Failure(link: link, reason: error.localizedDescription)
      }
    }
  }
}
