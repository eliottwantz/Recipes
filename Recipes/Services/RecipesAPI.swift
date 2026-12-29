//
//  RecipesAPI.swift
//  Recipes
//

import Dependencies
import Foundation

/// Client for the Worker in `worker/`, which holds what Muse sent until the app saves it.
struct RecipesAPI: Sendable {
  enum APIError: LocalizedError {
    case notConfigured
    case unauthorized
    case server(statusCode: Int)

    var errorDescription: String? {
      switch self {
      case .notConfigured: String(localized: "The recipe server is not configured.")
      case .unauthorized: String(localized: "Your session has ended. Please sign in again.")
      case .server(let statusCode): String(localized: "Server error (HTTP \(statusCode)).")
      }
    }
  }

  enum PushEnvironment: String {
    /// Named as in the `aps-environment` entitlement and the Push Notifications Console.
    case development, production
  }

  struct InboxItem: Decodable {
    enum Content {
      case recipe(SchemaRecipe)
      case technique(SchemaTechnique)
    }

    let id: UUID
    let content: Content

    private enum CodingKeys: CodingKey {
      case id, recipe, technique
    }

    init(from decoder: any Decoder) throws {
      let container = try decoder.container(keyedBy: CodingKeys.self)
      id = try container.decode(UUID.self, forKey: .id)
      content =
        if let technique = try container.decodeIfPresent(SchemaTechnique.self, forKey: .technique) {
          .technique(technique)
        } else {
          .recipe(try container.decode(SchemaRecipe.self, forKey: .recipe))
        }
    }
  }

  var token: String?

  func signIn(identityToken: String) async throws -> String {
    let response = try await send("POST", "v1/sessions", body: ["identityToken": identityToken])
    return try JSONDecoder().decode([String: String].self, from: response)["token"]
      .orThrow(APIError.server(statusCode: 200))
  }

  func signOut(deviceToken: String?) async throws {
    try await send("DELETE", "v1/sessions", body: deviceToken.map { ["deviceToken": $0] } ?? [:])
  }

  func deleteAccount() async throws {
    try await send("DELETE", "v1/account")
  }

  func registerDevice(token deviceToken: String, environment: PushEnvironment) async throws {
    try await send(
      "PUT", "v1/device", body: ["token": deviceToken, "environment": environment.rawValue])
  }

  func hasMuseKey() async throws -> Bool {
    let response = try await send("GET", "v1/mcp-key")
    return try JSONDecoder().decode([String: Bool].self, from: response)["exists"] ?? false
  }

  /// Replaces any existing key. The server only keeps a hash, so this is the one chance to read it.
  func createMuseKey() async throws -> String {
    let response = try await send("POST", "v1/mcp-key")
    return try JSONDecoder().decode([String: String].self, from: response)["key"]
      .orThrow(APIError.server(statusCode: 200))
  }

  func inbox() async throws -> [InboxItem] {
    // Versions of the app that can't read techniques don't ask for them.
    let response = try await send(
      "GET", "v1/inbox", query: [URLQueryItem(name: "include", value: "techniques")])
    return try JSONDecoder().decode([String: [InboxItem]].self, from: response)["items"] ?? []
  }

  func acknowledge(_ id: UUID) async throws {
    try await send("DELETE", "v1/inbox/\(id.uuidString.lowercased())")
  }

  @discardableResult
  private func send(
    _ method: String, _ path: String, query: [URLQueryItem] = [], body: [String: String]? = nil
  ) async throws -> Data {
    guard let baseURL = Constants.apiURL else { throw APIError.notConfigured }
    @Dependency(\.urlSession) var session

    var request = URLRequest(
      url: baseURL.appending(path: path).appending(queryItems: query), timeoutInterval: 20)
    request.httpMethod = method
    if let token {
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }
    if let body {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = try JSONEncoder().encode(body)
    }

    let (data, response) = try await session.data(for: request)
    let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
    if statusCode == 401 { throw APIError.unauthorized }
    guard (200...299).contains(statusCode) else { throw APIError.server(statusCode: statusCode) }
    return data
  }
}

extension Optional {
  fileprivate func orThrow(_ error: some Error) throws -> Wrapped {
    guard let self else { throw error }
    return self
  }
}
