//
//  RecipeInbox.swift
//  Recipes
//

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
    let website = item.recipe.url

    let existingID = try await database.read { db in
      try Recipe
        .where { $0.id.eq(id) || ($0.website.eq(website) && $0.website.isNot(nil)) }
        .select(\.id)
        .fetchOne(db)
    }
    if let existingID {
      importedRecipes[id] = existingID
      return false
    }

    let details = await RecipeImporter().details(for: item.recipe, id: id)
    try await database.write { try details.save(in: $0) }
    importedRecipes[id] = id
    return true
  }
}

private let logger = Logger(subsystem: Constants.bundleID, category: "RecipeInbox")
