//
//  RecipeInbox.swift
//  Recipes
//

import Dependencies
import Foundation
import SQLiteData
import os

/// Moves recipes and techniques sent by Muse from the server into the library.
@MainActor
final class RecipeInbox {
  static let shared = RecipeInbox()

  private var currentImport: Task<Bool, Never>?
  /// Where each inbox item ended up. A recipe has another ID than its item when it was a duplicate.
  private var imported: [UUID: AppRouter.Route] = [:]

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

  /// Opens the recipe or technique a notification was about, importing it first if needed.
  func open(inboxID: UUID) async {
    if imported[inboxID] == nil { await importPending() }
    switch imported[inboxID] {
    case .technique(let id): AppRouter.shared.navigateToTechnique(id)
    case .recipe(let id): AppRouter.shared.navigateToRecipe(id)
    // Imported by an earlier launch, or by another device: a recipe keeps the item's ID.
    default: AppRouter.shared.navigateToRecipe(inboxID)
    }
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
    let source: SchemaRecipe
    switch item.content {
    case .recipe(let recipe): source = recipe
    case .technique(let technique):
      let details = TechniqueDetails(technique)
      let isNew = try await database.write { db in
        let isNew = try details.add(to: db)
        if isNew { try RecipeTechnique.linkAll(from: technique.url, in: db) }
        return isNew
      }
      imported[id] = .technique(details.id)
      return isNew
    }
    let website = source.url

    let existingID = try await database.read { db in
      try Recipe
        .where { $0.id.eq(id) || ($0.website.eq(website) && $0.website.isNot(nil)) }
        .select(\.id)
        .fetchOne(db)
    }
    if let existingID {
      imported[id] = .recipe(existingID)
      return false
    }

    let details = await RecipeImporter().details(for: source, id: id)
    try await database.write { db in
      try details.save(in: db)
      try RecipeTechnique.linkAll(from: website, in: db)
    }
    imported[id] = .recipe(id)
    return true
  }
}

private let logger = Logger(subsystem: Constants.bundleID, category: "RecipeInbox")
