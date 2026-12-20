import SwiftUI

struct NutritionSection: View {
  let nutrition: Nutrition

  var body: some View {
    DetailSection("Nutrition") {
      VStack(spacing: 12) {
        LabeledContent("Per serving") { Text(nutrition.servingSize ?? "") }
          .foregroundStyle(.secondary)
        ForEach(Nutrition.fields, id: \.name) { field in
          if let value = nutrition[keyPath: field.keyPath] {
            Divider()
            LabeledContent {
              Text(verbatim: "\(value.formatted()) \(field.unit.rawValue)")
            } label: {
              Text(field.label)
            }
          }
        }
      }
      .detailCard()
    }
  }
}
