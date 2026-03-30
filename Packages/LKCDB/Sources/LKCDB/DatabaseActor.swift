import Foundation
import GRDB
import LKCCore

/// The central database actor for all SQLite operations in the Legal Knowledge Compiler.
///
/// `DatabaseActor` wraps a GRDB `DatabasePool` behind Swift's actor isolation,
/// providing safe concurrent read access and serialized write access. It automatically
/// runs migrations on initialization to ensure the schema is up to date.
public actor DatabaseActor {
    private let dbPool: DatabasePool

    /// Creates a database actor backed by a file at the given path.
    ///
    /// - Parameter path: The filesystem path for the SQLite database file.
    /// - Throws: A GRDB `DatabaseError` if the database cannot be opened or migrated.
    public init(path: String) throws {
        var config = Configuration()
        config.prepareDatabase { db in
            db.trace { print("SQL: \($0)") }
        }
        dbPool = try DatabasePool(path: path, configuration: config)
        try migrator.migrate(dbPool)
    }

    /// Creates an in-memory database actor, primarily for testing.
    ///
    /// - Parameter inMemory: Ignored; the database is always in-memory when using this initializer.
    /// - Throws: A GRDB `DatabaseError` if the database cannot be created or migrated.
    public init(inMemory: Bool = true) throws {
        dbPool = try DatabasePool(path: ":memory:")
        try migrator.migrate(dbPool)
    }

    private var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try SchemaV1.create(in: db)
        }
        return migrator
    }

    /// Performs a read-only database access.
    ///
    /// - Parameter block: A closure that receives a `Database` connection for reading.
    /// - Returns: The value returned by the closure.
    /// - Throws: Any error thrown by the closure or by GRDB.
    public func read<T: Sendable>(
        _ block: @Sendable @escaping (Database) throws -> T
    ) async throws -> T {
        try await dbPool.read(block)
    }

    /// Performs a read-write database access.
    ///
    /// - Parameter block: A closure that receives a `Database` connection for writing.
    /// - Returns: The value returned by the closure.
    /// - Throws: Any error thrown by the closure or by GRDB.
    public func write<T: Sendable>(
        _ block: @Sendable @escaping (Database) throws -> T
    ) async throws -> T {
        try await dbPool.write(block)
    }
}
