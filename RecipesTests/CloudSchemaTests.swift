import Foundation
import SQLiteData
import Testing

@testable import Recipes

/// Checks that `Configuration/CloudKit.ckdb` has every table and column that syncs. Releases only
/// compare that file with Production, so what it's missing would never sync for anyone.
struct CloudSchemaTests {
  /// Tables that never leave the device. Any other table is expected to sync.
  private static let localTables: Set = ["cooking_timers", "grdb_migrations"]

  @Test func hasEverySyncedColumn() throws {
    let recordTypes = try Self.recordTypes()
    let columns = try Self.syncedColumns()
    #expect(!columns.isEmpty)

    let missing = columns.flatMap { column in
      let fields = recordTypes[column.table] ?? [:]
      return column.expectedFields.filter { name, types in
        !types.contains(fields[name] ?? "")
      }.map { "\(column.table).\($0.key)" }
    }
    #expect(
      missing.isEmpty,
      """
      Save a record that uses these in Recipes Dev on an iPhone, then run `mise run cloudkit:pull`: \
      \(missing.sorted().joined(separator: ", "))
      """)
  }

  @Selection struct Column {
    var table: String
    var name: String
    var type: String

    /// The fields SQLiteData saves a column in, with the types each can have.
    var expectedFields: [String: Set<String>] {
      var fields: [String: Set<String>] = [
        "sqlitedata_icloud_userModificationTime_\(name)": ["ENCRYPTED INT64"]
      ]
      switch type {
      case "INTEGER": fields[name] = ["ENCRYPTED INT64"]
      case "REAL": fields[name] = ["ENCRYPTED DOUBLE"]
      case "BLOB":
        fields[name] = ["ASSET"]
        fields["\(name)_hash"] = ["ENCRYPTED BYTES"]
      // Dates are text in the database.
      default: fields[name] = ["ENCRYPTED STRING", "ENCRYPTED TIMESTAMP"]
      }
      return fields
    }
  }

  private static func syncedColumns() throws -> [Column] {
    try Storage.openDatabase().read { db in
      try #sql(
        """
        SELECT m.name, c.name, c.type
        FROM sqlite_master AS m, pragma_table_info(m.name) AS c
        WHERE m.type = 'table' AND m.name NOT LIKE 'sqlite_%'
        """,
        as: Column.self
      ).fetchAll(db)
    }
    .filter { !localTables.contains($0.table) }
  }

  /// The fields of each record type in the file, with their types.
  private static func recordTypes() throws -> [String: [String: String]] {
    let file = URL(filePath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent()
      .appending(path: "Configuration/CloudKit.ckdb")
    var recordTypes: [String: [String: String]] = [:]
    var current: String?
    for line in try String(contentsOf: file, encoding: .utf8).split(separator: "\n") {
      let words = line.split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init)
      if words.starts(with: ["RECORD", "TYPE"]), words.count > 2 {
        current = words[2]
      } else if let current, let name = words.first, words.count > 1, name != "GRANT" {
        recordTypes[current, default: [:]][name] = words.dropFirst().joined(separator: " ")
      }
    }
    return recordTypes
  }
}
