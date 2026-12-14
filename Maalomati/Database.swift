import Foundation
import Logging
import NIOCore
import NIOPosix
import NIOSSL
import PostgresNIO

/// Connection string pasted by the user (Supabase → Connect → Session pooler). Nothing is built into the app.
struct ServerConfig {
    var host: String
    var port: Int
    var user: String
    var password: String
    var database: String

    static let placeholder = try! NSRegularExpression(pattern: "\\[[A-Z _-]*PASSWORD[A-Z _-]*\\]|<password>", options: [.caseInsensitive])

    /// Same rules as build_server_url in the Python app: the password typed in its own field fills the
    /// [YOUR-PASSWORD] slot of the copied connection string.
    static func parse(url raw: String, password: String) throws -> ServerConfig {
        var url = raw.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
        if url.isEmpty { throw AppError("الصق رابط الاتصال (Session pooler) من Supabase.") }
        let lower = url.lowercased()
        guard lower.hasPrefix("postgresql://") || lower.hasPrefix("postgres://") || lower.hasPrefix("postgresql+") else {
            throw AppError("رابط الاتصال يجب أن يبدأ بـ postgresql://")
        }
        let range = NSRange(url.startIndex..., in: url)
        url = placeholder.stringByReplacingMatches(in: url, range: range, withTemplate: "")
        guard let schemeEnd = url.range(of: "://") else { throw AppError("رابط الاتصال غير صحيح.") }
        var rest = String(url[schemeEnd.upperBound...])
        if let q = rest.firstIndex(of: "?") { rest = String(rest[..<q]) }
        guard let at = rest.range(of: "@", options: .backwards) else { throw AppError("رابط الاتصال لا يحتوي اسم المستخدم.") }
        let userInfo = String(rest[..<at.lowerBound])
        var hostPart = String(rest[at.upperBound...])
        var database = "postgres"
        if let slash = hostPart.firstIndex(of: "/") {
            let db = String(hostPart[hostPart.index(after: slash)...])
            if !db.isEmpty { database = db.removingPercentEncoding ?? db }
            hostPart = String(hostPart[..<slash])
        }
        var host = hostPart
        var port = 5432
        if let colon = hostPart.lastIndex(of: ":") {
            host = String(hostPart[..<colon])
            port = Int(hostPart[hostPart.index(after: colon)...]) ?? 5432
        }
        var user = userInfo
        var urlPassword = ""
        if let colon = userInfo.firstIndex(of: ":") {
            user = String(userInfo[..<colon])
            urlPassword = String(userInfo[userInfo.index(after: colon)...]).removingPercentEncoding ?? ""
        }
        user = user.removingPercentEncoding ?? user
        let finalPassword = password.isEmpty ? urlPassword : password
        if finalPassword.isEmpty { throw AppError("أدخل كلمة مرور قاعدة البيانات.") }
        if host.isEmpty || user.isEmpty { throw AppError("رابط الاتصال غير صحيح.") }
        return ServerConfig(host: host, port: port, user: user, password: finalPassword, database: database)
    }

    var displayHost: String { "\(host)/\(database)" }
}

struct AppError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// A value written to one column. Text goes in as text and is cast to the column's own type on the
/// server; bytes travel as base64 and are decoded there.
enum DBValue {
    case text(String?)
    case bytes(Data?)
}

typealias DBRow = [String: String]

/// One open connection, used by one task at a time (so a transaction is never interleaved).
actor Database {
    static let shared = Database()

    private var connection: PostgresConnection?
    private var config: ServerConfig?
    private(set) var columnTypes: [String: [String: String]] = [:]
    private var busy = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private let logger = Logger(label: "maalomati.db")

    func configure(_ config: ServerConfig) async {
        self.config = config
        if let connection { try? await connection.close() }
        connection = nil
        columnTypes = [:]
    }

    private func lock() async {
        if busy {
            await withCheckedContinuation { waiters.append($0) }
        } else {
            busy = true
        }
    }

    private func unlock() {
        if waiters.isEmpty {
            busy = false
        } else {
            waiters.removeFirst().resume()
        }
    }

    private func open() async throws -> PostgresConnection {
        if let connection, !connection.isClosed { return connection }
        guard let config else { throw AppError("لم يتم إعداد الاتصال بالسيرفر.") }
        var tls = TLSConfiguration.makeClientConfiguration()
        tls.certificateVerification = .none  // Supabase pooler certificate is not publicly signed (same as the Python app)
        let context = try NIOSSLContext(configuration: tls)
        var pgConfig = PostgresConnection.Configuration(
            host: config.host, port: config.port, username: config.user, password: config.password,
            database: config.database, tls: .require(context))
        pgConfig.options.connectTimeout = .seconds(20)
        let newConnection = try await PostgresConnection.connect(
            on: MultiThreadedEventLoopGroup.singleton.next(), configuration: pgConfig, id: 1, logger: logger)
        connection = newConnection
        if columnTypes.isEmpty {
            let session = DBSession(connection: newConnection, logger: logger, types: [:])
            let rows = try await session.rows(
                "SELECT table_name::text AS t, column_name::text AS c, data_type::text AS d FROM information_schema.columns WHERE table_schema = 'public'")
            var types: [String: [String: String]] = [:]
            for row in rows {
                guard let table = row["t"], let column = row["c"], let type = row["d"] else { continue }
                types[table, default: [:]][column] = type
            }
            columnTypes = types
        }
        return newConnection
    }

    /// Runs `body` with the connection (reconnecting once if the old connection dropped).
    func run<T>(_ body: (DBSession) async throws -> T) async throws -> T {
        await lock()
        defer { unlock() }
        var attempt = 0
        while true {
            let conn = try await open()
            do {
                return try await body(DBSession(connection: conn, logger: logger, types: columnTypes))
            } catch let error as PSQLError where attempt == 0 && conn.isClosed {
                _ = error
                connection = nil
                attempt += 1
            }
        }
    }

    /// All or nothing: BEGIN … COMMIT, ROLLBACK on any error.
    func transaction<T>(_ body: (DBSession) async throws -> T) async throws -> T {
        try await run { session in
            _ = try await session.rows("BEGIN")
            do {
                let result = try await body(session)
                _ = try await session.rows("COMMIT")
                return result
            } catch {
                _ = try? await session.rows("ROLLBACK")
                throw error
            }
        }
    }

    func close() async {
        if let connection { try? await connection.close() }
        connection = nil
    }

    /// Adds a text column that a newer version of the program uses, if the server does not have it yet.
    /// ADD COLUMN IF NOT EXISTS with an empty default: existing rows and columns stay as they are.
    func ensureTextColumn(_ table: String, _ column: String) async throws {
        try await run { _ in }  // opens the connection and reads the column list
        if columnTypes[table]?[column] != nil { return }
        try await run { db in
            _ = try await db.rows("ALTER TABLE \"\(table)\" ADD COLUMN IF NOT EXISTS \"\(column)\" TEXT DEFAULT ''")
        }
        columnTypes[table, default: [:]][column] = "text"
    }
}

struct DBSession {
    let connection: PostgresConnection
    let logger: Logger
    let types: [String: [String: String]]

    func hasColumn(_ table: String, _ column: String) -> Bool {
        types.isEmpty || types[table]?[column] != nil
    }

    /// Every value comes back as text (NULL is left out of the row).
    func rows(_ sql: String, _ params: [String?] = []) async throws -> [DBRow] {
        var bindings = PostgresBindings()
        for param in params {
            if let param { bindings.append(param) } else { bindings.appendNull() }
        }
        let result = try await connection.query(PostgresQuery(unsafeSQL: sql, binds: bindings), logger: logger)
        var out: [DBRow] = []
        for try await row in result {
            var dict: DBRow = [:]
            for cell in row {
                if let value = try cell.decode(String?.self) {
                    dict[cell.columnName] = value
                }
            }
            out.append(dict)
        }
        return out
    }

    func select(_ table: String, _ columns: [String], where condition: String = "", _ params: [String?] = []) async throws -> [DBRow] {
        let available = columns.filter { hasColumn(table, $0) }
        let list = available.map { column -> String in
            if types[table]?[column] == "bytea" { return "encode(\"\(column)\", 'base64') AS \"\(column)\"" }
            return "\"\(column)\"::text AS \"\(column)\""
        }.joined(separator: ", ")
        var sql = "SELECT \(list) FROM \"\(table)\""
        if !condition.isEmpty { sql += " WHERE " + condition }
        return try await rows(sql, params)
    }

    private func placeholder(_ table: String, _ column: String, _ index: Int, _ value: DBValue) -> String {
        switch value {
        case .bytes: return "decode($\(index), 'base64')"
        case .text:
            let type = types[table]?[column] ?? "text"
            return "CAST($\(index) AS \(type))"
        }
    }

    private func param(_ value: DBValue) -> String? {
        switch value {
        case .text(let text): return text
        case .bytes(let data): return data?.base64EncodedString()
        }
    }

    @discardableResult
    func insert(_ table: String, _ values: [(String, DBValue)], returning: String? = "id") async throws -> Int? {
        let usable = values.filter { hasColumn(table, $0.0) }
        let columns = usable.map { "\"\($0.0)\"" }.joined(separator: ", ")
        let holders = usable.enumerated().map { placeholder(table, $0.element.0, $0.offset + 1, $0.element.1) }.joined(separator: ", ")
        var sql = "INSERT INTO \"\(table)\" (\(columns)) VALUES (\(holders))"
        if let returning { sql += " RETURNING \"\(returning)\"::text AS \"\(returning)\"" }
        let result = try await rows(sql, usable.map { param($0.1) })
        if let returning, let value = result.first?[returning] { return Int(value) }
        return nil
    }

    func update(_ table: String, key: String = "id", id: Int, _ values: [(String, DBValue)]) async throws {
        let usable = values.filter { hasColumn(table, $0.0) }
        if usable.isEmpty { return }
        let sets = usable.enumerated().map { "\"\($0.element.0)\" = " + placeholder(table, $0.element.0, $0.offset + 1, $0.element.1) }
            .joined(separator: ", ")
        let sql = "UPDATE \"\(table)\" SET \(sets) WHERE \"\(key)\" = $\(usable.count + 1)::integer"
        _ = try await rows(sql, usable.map { param($0.1) } + [String(id)])
    }

    func delete(_ table: String, key: String = "id", id: Int) async throws {
        _ = try await rows("DELETE FROM \"\(table)\" WHERE \"\(key)\" = $1::integer", [String(id)])
    }
}
