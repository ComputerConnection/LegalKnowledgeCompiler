import Foundation
import GRDB

/// Defines the initial database schema (version 1) for the Legal Knowledge Compiler.
///
/// This struct contains all CREATE TABLE, CREATE INDEX, CREATE VIRTUAL TABLE,
/// and CREATE TRIGGER statements needed to set up the complete database schema.
public struct SchemaV1 {

    /// Creates the full v1 schema in the given database connection.
    ///
    /// - Parameter db: An open GRDB `Database` connection within a migration transaction.
    /// - Throws: A `DatabaseError` if any DDL statement fails.
    public static func create(in db: Database) throws {

        // -- Pragmas --

        try db.execute(sql: "PRAGMA journal_mode = WAL")
        try db.execute(sql: "PRAGMA foreign_keys = ON")

        // -- Tables --

        try db.execute(sql: """
            CREATE TABLE courses (
                id TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                professor TEXT,
                semester TEXT,
                color TEXT,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
            )
            """)

        try db.execute(sql: """
            CREATE TABLE documents (
                id TEXT PRIMARY KEY,
                course_id TEXT REFERENCES courses(id) ON DELETE SET NULL,
                title TEXT NOT NULL,
                file_path TEXT NOT NULL,
                file_type TEXT NOT NULL,
                document_type TEXT,
                content_hash TEXT NOT NULL,
                raw_text TEXT,
                page_count INTEGER,
                word_count INTEGER,
                ingested_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
            )
            """)

        try db.execute(sql: "CREATE INDEX idx_documents_course ON documents(course_id)")
        try db.execute(sql: "CREATE INDEX idx_documents_hash ON documents(content_hash)")

        try db.execute(sql: """
            CREATE TABLE graph_nodes (
                id TEXT PRIMARY KEY,
                node_type TEXT NOT NULL CHECK(node_type IN ('concept','rule','case','course','note','statute')),
                name TEXT NOT NULL,
                description TEXT,
                canonical_name TEXT,
                source_doc_id TEXT REFERENCES documents(id) ON DELETE SET NULL,
                course_id TEXT REFERENCES courses(id) ON DELETE SET NULL,
                confidence REAL DEFAULT 1.0,
                metadata TEXT,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
            )
            """)

        try db.execute(sql: "CREATE INDEX idx_nodes_type ON graph_nodes(node_type)")
        try db.execute(sql: "CREATE INDEX idx_nodes_course ON graph_nodes(course_id)")
        try db.execute(sql: "CREATE INDEX idx_nodes_canonical ON graph_nodes(canonical_name)")
        try db.execute(sql: "CREATE INDEX idx_nodes_source ON graph_nodes(source_doc_id)")

        try db.execute(sql: """
            CREATE TABLE graph_edges (
                id TEXT PRIMARY KEY,
                source_node_id TEXT NOT NULL REFERENCES graph_nodes(id) ON DELETE CASCADE,
                target_node_id TEXT NOT NULL REFERENCES graph_nodes(id) ON DELETE CASCADE,
                edge_type TEXT NOT NULL CHECK(edge_type IN ('establishes','applies','discusses','modifies','distinguishes','belongs_to','relates_to')),
                relation_subtype TEXT,
                weight REAL DEFAULT 1.0,
                confidence REAL DEFAULT 1.0,
                source_doc_id TEXT REFERENCES documents(id) ON DELETE SET NULL,
                metadata TEXT,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL,
                UNIQUE(source_node_id, target_node_id, edge_type)
            )
            """)

        try db.execute(sql: "CREATE INDEX idx_edges_source ON graph_edges(source_node_id)")
        try db.execute(sql: "CREATE INDEX idx_edges_target ON graph_edges(target_node_id)")
        try db.execute(sql: "CREATE INDEX idx_edges_type ON graph_edges(edge_type)")

        try db.execute(sql: """
            CREATE TABLE embeddings (
                id TEXT PRIMARY KEY,
                source_type TEXT NOT NULL CHECK(source_type IN ('document','node','chunk')),
                source_id TEXT NOT NULL,
                chunk_index INTEGER DEFAULT 0,
                chunk_text TEXT NOT NULL,
                embedding BLOB NOT NULL,
                model_id TEXT NOT NULL,
                dimensions INTEGER NOT NULL,
                created_at TEXT NOT NULL
            )
            """)

        try db.execute(sql: "CREATE INDEX idx_embeddings_source ON embeddings(source_type, source_id)")

        try db.execute(sql: """
            CREATE TABLE conversations (
                id TEXT PRIMARY KEY,
                title TEXT,
                course_id TEXT REFERENCES courses(id) ON DELETE SET NULL,
                topic_node_id TEXT REFERENCES graph_nodes(id) ON DELETE SET NULL,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
            )
            """)

        try db.execute(sql: """
            CREATE TABLE messages (
                id TEXT PRIMARY KEY,
                conversation_id TEXT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
                role TEXT NOT NULL CHECK(role IN ('user','assistant','system')),
                content TEXT NOT NULL,
                citations TEXT,
                token_count INTEGER,
                created_at TEXT NOT NULL,
                sequence INTEGER NOT NULL
            )
            """)

        try db.execute(sql: "CREATE INDEX idx_messages_conversation ON messages(conversation_id, sequence)")

        try db.execute(sql: """
            CREATE TABLE outlines (
                id TEXT PRIMARY KEY,
                course_id TEXT NOT NULL REFERENCES courses(id) ON DELETE CASCADE,
                version INTEGER NOT NULL DEFAULT 1,
                generated_at TEXT NOT NULL,
                is_current INTEGER NOT NULL DEFAULT 1
            )
            """)

        try db.execute(sql: """
            CREATE TABLE outline_sections (
                id TEXT PRIMARY KEY,
                outline_id TEXT NOT NULL REFERENCES outlines(id) ON DELETE CASCADE,
                parent_id TEXT REFERENCES outline_sections(id) ON DELETE CASCADE,
                title TEXT NOT NULL,
                content TEXT,
                content_source TEXT NOT NULL CHECK(content_source IN ('generated','manual','mixed')),
                sort_order INTEGER NOT NULL,
                depth INTEGER NOT NULL DEFAULT 0,
                source_node_ids TEXT,
                gap_flag INTEGER DEFAULT 0,
                updated_at TEXT NOT NULL
            )
            """)

        try db.execute(sql: "CREATE INDEX idx_sections_outline ON outline_sections(outline_id, sort_order)")
        try db.execute(sql: "CREATE INDEX idx_sections_parent ON outline_sections(parent_id)")

        try db.execute(sql: """
            CREATE TABLE user_corrections (
                id TEXT PRIMARY KEY,
                correction_type TEXT NOT NULL CHECK(correction_type IN ('edge_confirmed','edge_rejected','edge_modified','course_reassigned','node_merged','node_renamed')),
                entity_id TEXT NOT NULL,
                old_value TEXT,
                new_value TEXT,
                created_at TEXT NOT NULL
            )
            """)

        try db.execute(sql: """
            CREATE TABLE app_state (
                key TEXT PRIMARY KEY,
                value TEXT NOT NULL,
                updated_at TEXT NOT NULL
            )
            """)

        // -- FTS5 Virtual Tables --

        try db.execute(sql: """
            CREATE VIRTUAL TABLE documents_fts USING fts5(
                title, raw_text,
                content=documents,
                content_rowid=rowid,
                tokenize='porter unicode61'
            )
            """)

        try db.execute(sql: """
            CREATE VIRTUAL TABLE nodes_fts USING fts5(
                name, description,
                content=graph_nodes,
                content_rowid=rowid,
                tokenize='porter unicode61'
            )
            """)

        // -- FTS sync triggers for documents --

        try db.execute(sql: """
            CREATE TRIGGER documents_ai AFTER INSERT ON documents BEGIN
                INSERT INTO documents_fts(rowid, title, raw_text)
                VALUES (new.rowid, new.title, new.raw_text);
            END
            """)

        try db.execute(sql: """
            CREATE TRIGGER documents_ad AFTER DELETE ON documents BEGIN
                INSERT INTO documents_fts(documents_fts, rowid, title, raw_text)
                VALUES ('delete', old.rowid, old.title, old.raw_text);
            END
            """)

        try db.execute(sql: """
            CREATE TRIGGER documents_au AFTER UPDATE ON documents BEGIN
                INSERT INTO documents_fts(documents_fts, rowid, title, raw_text)
                VALUES ('delete', old.rowid, old.title, old.raw_text);
                INSERT INTO documents_fts(rowid, title, raw_text)
                VALUES (new.rowid, new.title, new.raw_text);
            END
            """)

        // -- FTS sync triggers for graph_nodes --

        try db.execute(sql: """
            CREATE TRIGGER nodes_ai AFTER INSERT ON graph_nodes BEGIN
                INSERT INTO nodes_fts(rowid, name, description)
                VALUES (new.rowid, new.name, new.description);
            END
            """)

        try db.execute(sql: """
            CREATE TRIGGER nodes_ad AFTER DELETE ON graph_nodes BEGIN
                INSERT INTO nodes_fts(nodes_fts, rowid, name, description)
                VALUES ('delete', old.rowid, old.name, old.description);
            END
            """)

        try db.execute(sql: """
            CREATE TRIGGER nodes_au AFTER UPDATE ON graph_nodes BEGIN
                INSERT INTO nodes_fts(nodes_fts, rowid, name, description)
                VALUES ('delete', old.rowid, old.name, old.description);
                INSERT INTO nodes_fts(rowid, name, description)
                VALUES (new.rowid, new.name, new.description);
            END
            """)
    }
}
