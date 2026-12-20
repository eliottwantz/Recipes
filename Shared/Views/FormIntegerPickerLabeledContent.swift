//
//  FormIntegerPickerLabeledContent.swift
//  Recipes
//
//  Created by Eliott on 2025-11-09.
//

import SwiftUI

struct FormIntegerPickerLabeledContent: View {
  let labelText: LocalizedStringKey
  @Binding var amount: Int

  @State private var isPresented = false

  init(_ labelText: LocalizedStringKey, amount: Binding<Int>) {
    self.labelText = labelText
    self._amount = amount

  }

  var body: some View {
    LabeledContent(labelText) {
      Button {
        isPresented.toggle()
      } label: {
        Text("\(amount)")
      }
    }
    .popover(isPresented: $isPresented, attachmentAnchor: .point(.bottom), arrowEdge: .top) {
      AmountPicker(labelText, amount: $amount)
        .presentationCompactAdaptation(.none)
    }
  }
}

private struct AmountPicker: View {
  let titleKey: LocalizedStringKey
  @Binding var amount: Int

  init(_ titleKey: LocalizedStringKey, amount: Binding<Int>) {
    self.titleKey = titleKey
    self._amount = amount
  }

  var body: some View {
    Picker(titleKey, selection: $amount) {
      ForEach((0...500), id: \.self) { value in
        Text("\(value)")
          .tag(value)
      }
    }
    .pickerStyle(.wheel)
    .clipped()
  }
}

#Preview {
  @Previewable @State var servings = 2
  AmountPicker(
    "Servings",
    amount: $servings
  )
}

#Preview {
  @Previewable @State var servings = 2
  Form {
    FormIntegerPickerLabeledContent(
      "Servings", amount: $servings
    )
  }
}
