import SwiftUI

/// Quick filters: all recipes, quick ones, and the most common categories and cuisines.
struct FilterChips: View {
  let recipes: [Recipe]
  @Binding var filter: LibraryFilter

  /// The tags shared by at least two recipes, most common first.
  private var tags: [String] {
    let counts = recipes.flatMap(LibraryFilter.tags(of:)).reduce(into: [:]) { $0[$1, default: 0] += 1 }
    return counts.filter { $0.value > 1 }
      .sorted { ($1.value, $0.key) < ($0.value, $1.key) }
      .prefix(6)
      .map(\.key)
  }

  var body: some View {
    ScrollView(.horizontal) {
      HStack(spacing: 8) {
        chip(Text("All"), for: .all)
        if recipes.contains(where: LibraryFilter.quick.includes) {
          chip(Text("Under 30 min"), systemImage: "bolt.fill", for: .quick)
        }
        ForEach(tags, id: \.self) { tag in
          chip(Text(verbatim: tag), for: .tag(tag))
        }
      }
      .padding(.horizontal, 16)
    }
    .scrollIndicators(.hidden)
    .sensoryFeedback(.selection, trigger: filter)
  }

  private func chip(
    _ title: Text, systemImage: String? = nil, for value: LibraryFilter
  ) -> some View {
    let isOn = filter == value
    return Button {
      withAnimation(.snappy) { filter = isOn ? .all : value }
    } label: {
      HStack(spacing: 5) {
        if let systemImage { Image(systemName: systemImage).imageScale(.small) }
        title
      }
      .font(.subheadline.weight(.semibold))
      .padding(.horizontal, 14)
      .padding(.vertical, 8)
      .foregroundStyle(isOn ? Color(.systemBackground) : .primary)
      .background(isOn ? Color.primary : Color.cardBackground, in: .capsule)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isOn ? .isSelected : [])
  }
}
