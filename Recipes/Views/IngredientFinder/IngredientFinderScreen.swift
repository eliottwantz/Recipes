//
//  IngredientFinderScreen.swift
//  Recipes
//
//  Created by Eliott on 2025-12-31.
//

import SQLiteData
import SwiftUI

/// Finds recipes for the ingredients the user has, in the library and with Muse.
struct IngredientFinderScreen: View {
  @Environment(\.openURL) private var openURL

  @State private var ingredients: [String] = []
  /// What's being typed or said, before it becomes an ingredient.
  @State private var draft = ""
  @State private var speechRecognizer = SpeechRecognizer()
  @State private var errorMessage: String?
  @FocusState private var isEditing: Bool

  @Fetch private var matches: [IngredientMatch] = []

  private var query: String {
    (ingredients + [draft]).map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { !$0.isEmpty }
      .joined(separator: ", ")
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 24) {
          inputCard
          if query.isEmpty {
            suggestions
          } else {
            results
            museCard
          }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 24)
      }
      .scrollDismissesKeyboard(.interactively)
      .background(Color.screenBackground)
      .navigationTitle("Cook with…")
      .toolbarTitleDisplayMode(.inlineLarge)
      .toolbar {
        if !query.isEmpty {
          ToolbarItem(placement: .primaryAction) {
            Button("Clear") {
              withAnimation(.snappy) {
                ingredients = []
                draft = ""
              }
            }
          }
        }
      }
    }
    .errorAlert("Voice input stopped", message: $errorMessage)
    .onChange(of: speechRecognizer.transcript) { _, transcript in
      if !transcript.isEmpty { draft = transcript }
    }
    .onChange(of: isListening) { wasListening, listening in
      if wasListening, !listening { commitDraft() }
    }
    .task(id: query) {
      // Waits for a pause in typing.
      guard (try? await Task.sleep(for: .milliseconds(200))) != nil else { return }
      _ = await withErrorReporting {
        try await $matches.load(IngredientMatch.Request(ingredients: query), animation: .default)
      }
    }
    .onDisappear { Task { await speechRecognizer.stop() } }
  }

  // MARK: - Input

  private var inputCard: some View {
    VStack(alignment: .leading, spacing: 12) {
      FlowLayout(spacing: 6) {
        ForEach(ingredients, id: \.self) { ingredient in
          Button {
            withAnimation(.snappy) { ingredients.removeAll { $0 == ingredient } }
          } label: {
            HStack(spacing: 4) {
              Text(ingredient)
              Image(systemName: "xmark").font(.caption2.weight(.bold))
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.tint)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(Color.accentColor.opacity(0.15), in: .capsule)
          }
          .buttonStyle(.plain)
          .accessibilityLabel(ingredient)
          .accessibilityHint("Removes this ingredient")
          .transition(.scale.combined(with: .opacity))
        }
        TextField(ingredients.isEmpty ? "Tomatoes, basil, garlic…" : "Add more", text: $draft)
          .focused($isEditing)
          .submitLabel(.done)
          .onSubmit(commitDraft)
          .disabled(!isIdle)
          .frame(minWidth: 120)
          .padding(.vertical, 6)
          .onChange(of: draft) { _, text in
            if text.contains(",") { commitDraft() }
          }
      }

      Divider()
      microphoneButton
    }
    .padding(14)
    .background(Color.cardBackground, in: .rect(cornerRadius: 24))
  }

  private var suggestions: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Try")
        .font(.headline)
        .foregroundStyle(.secondary)
      FlowLayout(spacing: 8) {
        ForEach(Self.suggestedIngredients, id: \.self) { name in
          Button {
            withAnimation(.snappy) { add([name]) }
          } label: {
            Label(name, systemImage: "plus")
              .font(.subheadline.weight(.medium))
              .padding(.horizontal, 12)
              .padding(.vertical, 8)
              .background(Color.cardBackground, in: .capsule)
          }
          .buttonStyle(.plain)
        }
      }
    }
  }

  private static let suggestedIngredients = [
    String(localized: "eggs"), String(localized: "rice"), String(localized: "tomatoes"),
    String(localized: "chicken"), String(localized: "pasta"), String(localized: "potatoes"),
    String(localized: "mushrooms"), String(localized: "cheese"),
  ]

  // MARK: - Results

  @ViewBuilder private var results: some View {
    VStack(alignment: .leading, spacing: 12) {
      Group {
        if matches.isEmpty {
          Text("None of your recipes use these yet")
        } else {
          Text("^[\(matches.count) recipe](inflect: true) to try")
        }
      }
      .font(.title3.weight(.bold))
      .accessibilityAddTraits(.isHeader)

      ForEach(matches) { match in
        Button {
          AppRouter.shared.navigateToRecipe(match.recipe.id)
        } label: {
          MatchCard(match: match)
        }
        .buttonStyle(.plain)
      }
    }
  }

  private var museCard: some View {
    Button {
      MuseLink.copyRequest(forIngredients: query)
      openURL(MuseLink.destination)
    } label: {
      HStack(spacing: 14) {
        Image(systemName: "sparkles")
          .font(.title2)
          .foregroundStyle(.purple)
        VStack(alignment: .leading, spacing: 2) {
          Text("Find new ideas with Muse")
            .font(.headline)
          Text("Copies your ingredients. Paste them in Muse, which can add recipes here.")
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
        }
        Spacer(minLength: 0)
        Image(systemName: "arrow.up.right")
          .foregroundStyle(.secondary)
      }
      .padding(14)
      .background(
        LinearGradient(
          colors: [.purple.opacity(0.14), .pink.opacity(0.12)], startPoint: .topLeading,
          endPoint: .bottomTrailing),
        in: .rect(cornerRadius: 22)
      )
      .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(.purple.opacity(0.2)))
    }
    .buttonStyle(.plain)
  }

  // MARK: - Ingredients

  /// Turns what was typed or said into ingredients, split at commas and "and".
  private func commitDraft() {
    let parts = draft.replacing(/\s+(and|et)\s+/.ignoresCase(), with: ",")
      .split(whereSeparator: { $0 == "," || $0.isNewline })
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    withAnimation(.snappy) {
      add(parts)
      draft = ""
    }
  }

  private func add(_ names: [String]) {
    for name in names where !name.isEmpty {
      if !ingredients.contains(where: { $0.localizedCaseInsensitiveCompare(name) == .orderedSame }) {
        ingredients.append(name)
      }
    }
  }

  // MARK: - Voice input

  private var isIdle: Bool {
    if case .idle = speechRecognizer.state { true } else { false }
  }

  private var isListening: Bool {
    if case .listening = speechRecognizer.state { true } else { false }
  }

  private var microphoneButton: some View {
    Button(action: toggleListening) {
      HStack(spacing: 12) {
        Image(systemName: isListening ? "stop.fill" : "mic.fill")
          .font(.body.weight(.semibold))
          .foregroundStyle(isListening ? .white : Color.accentForeground)
          .frame(width: 36, height: 36)
          .background(isListening ? Color.red : Color.accentColor, in: .circle)
          .symbolEffect(.pulse, isActive: isListening)
        switch speechRecognizer.state {
        case .idle:
          Text("Say what you have")
        case .listening:
          Text("Listening… tap to stop")
        case .preparing, .finishing:
          ProgressView()
        case .downloading(let progress):
          ProgressView(progress)
        }
        Spacer(minLength: 0)
      }
      .font(.subheadline.weight(.medium))
      .foregroundStyle(.secondary)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .disabled(!isIdle && !isListening)
    .sensoryFeedback(.impact, trigger: isListening)
  }

  private func toggleListening() {
    Task {
      if isListening {
        await speechRecognizer.stop()
        return
      }
      isEditing = false
      commitDraft()
      do {
        try await speechRecognizer.start()
      } catch {
        errorMessage = error.localizedDescription
      }
    }
  }
}

/// A recipe that uses some of the ingredients, with how many and what's missing.
private struct MatchCard: View {
  let match: IngredientMatch
  @FetchOne private var thumbnail: Data?

  init(match: IngredientMatch) {
    self.match = match
    _thumbnail = .thumbnail(of: match.recipe.id)
  }

  private var share: Double {
    match.totalCount > 0 ? Double(match.ingredientCount) / Double(match.totalCount) : 0
  }

  private var missingSummary: String {
    var items = Array(match.missing.prefix(3))
    let others = match.missing.count - items.count
    if others > 0 {
      items.append(String(inflecting: "^[\(others) more](inflect: true)"))
    }
    return String(localized: "Missing: \(items.formatted(.list(type: .and)))")
  }

  var body: some View {
    HStack(spacing: 14) {
      RecipeArtwork(photo: thumbnail, recipe: match.recipe)
        .frame(width: 64, height: 64)
        .clipShape(.rect(cornerRadius: 16))

      VStack(alignment: .leading, spacing: 4) {
        Text(match.recipe.name)
          .font(.headline)
          .lineLimit(2)
          .multilineTextAlignment(.leading)
        Text("\(match.ingredientCount) of \(match.totalCount) ingredients")
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(.secondary)
        if !match.missing.isEmpty {
          Text(missingSummary)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .lineLimit(2)
        }
      }
      Spacer(minLength: 0)

      ZStack {
        Circle().stroke(Color.secondary.opacity(0.2), lineWidth: 5)
        Circle()
          .trim(from: 0, to: share)
          .stroke(share >= 0.75 ? Color.green : .orange, style: StrokeStyle(lineWidth: 5, lineCap: .round))
          .rotationEffect(.degrees(-90))
        Text(share, format: .percent.precision(.fractionLength(0)))
          .font(.caption2.weight(.bold))
      }
      .frame(width: 44, height: 44)
      .accessibilityHidden(true)
    }
    .padding(12)
    .background(Color.cardBackground, in: .rect(cornerRadius: 22))
    .accessibilityElement(children: .combine)
  }
}

/// Lays out views in rows, wrapping to the next row when one is full.
struct FlowLayout: Layout {
  var spacing: CGFloat = 8

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let rows = rows(for: subviews, width: proposal.width ?? .infinity)
    let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1))
    let width = rows.map(\.width).max() ?? 0
    return CGSize(width: proposal.width ?? width, height: height)
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    var y = bounds.minY
    for row in rows(for: subviews, width: bounds.width) {
      var x = bounds.minX
      for index in row.indices {
        let size = subviews[index].sizeThatFits(.unspecified)
        let width = min(size.width, bounds.width)
        subviews[index].place(
          at: CGPoint(x: x, y: y + (row.height - size.height) / 2), anchor: .topLeading,
          proposal: ProposedViewSize(width: width, height: size.height))
        x += width + spacing
      }
      y += row.height + spacing
    }
  }

  private struct Row {
    var indices: [Int] = []
    var width: CGFloat = 0
    var height: CGFloat = 0
  }

  private func rows(for subviews: Subviews, width: CGFloat) -> [Row] {
    var rows: [Row] = []
    var row = Row()
    for index in subviews.indices {
      let size = subviews[index].sizeThatFits(.unspecified)
      let itemWidth = min(size.width, width)
      if !row.indices.isEmpty, row.width + spacing + itemWidth > width {
        rows.append(row)
        row = Row()
      }
      row.width += (row.indices.isEmpty ? 0 : spacing) + itemWidth
      row.height = max(row.height, size.height)
      row.indices.append(index)
    }
    if !row.indices.isEmpty { rows.append(row) }
    return rows
  }
}

#if DEBUG
  #Preview(traits: .sampleData) {
    IngredientFinderScreen()
  }
#endif
