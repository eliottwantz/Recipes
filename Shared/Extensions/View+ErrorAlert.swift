import SwiftUI

extension View {
  /// Shows the message while there is one.
  func errorAlert(_ title: LocalizedStringKey, message: Binding<String?>) -> some View {
    alert(
      title,
      isPresented: Binding {
        message.wrappedValue != nil
      } set: {
        if !$0 { message.wrappedValue = nil }
      }
    ) {
      Button("OK") {}
    } message: {
      Text(message.wrappedValue ?? "")
    }
  }
}
