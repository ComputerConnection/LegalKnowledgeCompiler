import Foundation
import GRDB

/// Manages database schema migrations for the Legal Knowledge Compiler.
///
/// This wrapper holds and configures a `DatabaseMigrator` with all registered
/// migration versions. Future schema changes should be added as new migrations
/// here to ensure safe, incremental upgrades of existing databases.
public struct Migrations {

    /// A fully configured `DatabaseMigrator` with all registered migrations.
    public static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()

        // Initial schema
        migrator.registerMigration("v1") { db in
            try SchemaV1.create(in: db)
        }

        // Future migrations should be registered here:
        // migrator.registerMigration("v2") { db in
        //     try SchemaV2.migrate(in: db)
        // }

        return migrator
    }

    /// Runs all pending migrations against the given database writer.
    ///
    /// - Parameter dbWriter: A GRDB `DatabaseWriter` (e.g. `DatabasePool` or `DatabaseQueue`).
    /// - Throws: A `DatabaseError` if any migration fails.
    public static func migrate(_ dbWriter: some DatabaseWriter) throws {
        try migrator.migrate(dbWriter)
    }
}
