import Foundation

extension String {
  /// A localized string with its `^[…](inflect: true)` markup applied, which `String(localized:)`
  /// leaves as is.
  init(inflecting resource: LocalizedStringResource) {
    self.init(AttributedString(localized: resource).characters)
  }
}
