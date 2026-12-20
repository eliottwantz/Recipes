//
//  RecipeInbox.swift
//  Recipes
//

import CryptoKit
import Dependencies
import Foundation
import SQLiteData
import os

/// Moves recipes sent by Muse from the server into the library.
@MainActor
final class RecipeInbox {
  static let shared = RecipeInbox()

  private var currentImport: Task<Bool, Never>?
  /// Where each inbox item ended up, which differs from its own ID when it was a duplicate.
  private var importedRecipes: [UUID: Recipe.ID] = [:]

  private init() {}

  /// Imports everything that is waiting. Calls made while an import is running share its result.
  /// - Returns: Whether anything new was saved.
  @discardableResult
  func importPending() async -> Bool {
    if let currentImport { return await currentImport.value }
    let task = Task { await runImport() }
    currentImport = task
    defer { currentImport = nil }
    return await task.value
  }

  /// Opens the recipe a notification was about, importing it first if needed.
  func openRecipe(inboxID: UUID) async {
    if importedRecipes[inboxID] == nil { await importPending() }
    AppRouter.shared.navigateToRecipe(importedRecipes[inboxID] ?? inboxID)
  }

  private func runImport() async -> Bool {
    let account = AccountManager.shared
    guard account.isSignedIn else { return false }
    let api = account.api
    var savedAny = false

    do {
      // The server returns a limited number at a time.
      while true {
        let items = try await api.inbox()
        for item in items {
          savedAny = try await save(item) || savedAny
          try await api.acknowledge(item.id)
        }
        if items.isEmpty { return savedAny }
      }
    } catch RecipesAPI.APIError.unauthorized {
      account.endSession()
    } catch {
      // Anything not acknowledged stays on the server and is picked up next time.
      logger.error("Inbox import failed: \(error.localizedDescription)")
    }
    return savedAny
  }

  private func save(_ item: RecipesAPI.InboxItem) async throws -> Bool {
    @Dependency(\.defaultDatabase) var database
    let id = item.id
    let website = item.recipe["url"] as? String

    let existingID = try await database.read { db in
      try Recipe
        .where { $0.id.eq(id) || ($0.website.eq(website) && $0.website.isNot(nil)) }
        .select(\.id)
        .fetchOne(db)
    }
    if let existingID {
      importedRecipes[item.id] = existingID
      return false
    }

    let importManager = RecipeImportManager()
    var details = try await importManager.extractRecipe(
      from: item.recipe, sourceURL: website.flatMap(URL.init(string:))
    )
    .identified(by: item.id)
    details.recipe.notes = Self.notes(from: item.recipe)
    try importManager.persist(details.normalized(), in: database)
    importedRecipes[item.id] = item.id
    return true
  }

  private static func notes(from recipe: [String: Any]) -> String? {
    let author = (recipe["author"] as? [String: Any])?["name"] as? String
    let notes = [recipe["description"] as? String, author.map { "— \($0)" }]
      .compactMap(\.self)
      .filter { !$0.isEmpty }
    return notes.isEmpty ? nil : notes.joined(separator: "\n\n")
  }
}

extension RecipeDetails {
  /// Derives every ID from the given one, so that importing the same recipe twice, or on two
  /// devices at once, produces the same rows instead of duplicates once iCloud syncs them.
  fileprivate func identified(by id: UUID) -> Self {
    func derivedID(_ kind: String, _ index: Int) -> UUID {
      let digest = SHA256.hash(data: Data("\(id.uuidString)/\(kind)/\(index)".utf8))
      var bytes = Array(digest.prefix(16))
      bytes[6] = bytes[6] & 0x0F | 0x80  // Version 8: custom
      bytes[8] = bytes[8] & 0x3F | 0x80
      return bytes.withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) }
    }

    let source = recipe
    return RecipeDetails(
      recipe: Recipe(
        id: id,
        name: source.name,
        prepTimeMinutes: source.prepTimeMinutes,
        cookTimeMinutes: source.cookTimeMinutes,
        servings: source.servings,
        notes: source.notes,
        nutrition: source.nutrition,
        website: source.website
      ),
      ingredients: ingredients.enumerated().map { index, ingredient in
        RecipeIngredient(
          id: derivedID("ingredient", index), recipeId: id, position: index, text: ingredient.text)
      },
      instructions: instructions.enumerated().map { index, instruction in
        RecipeInstruction(
          id: derivedID("instruction", index), recipeId: id, position: index,
          text: instruction.text)
      },
      photos: photos.enumerated().map { index, photo in
        RecipePhoto(
          id: derivedID("photo", index), recipeId: id, position: index, photoData: photo.photoData)
      }
    )
  }
}

private let logger = Logger(subsystem: Constants.bundleID, category: "RecipeInbox")
