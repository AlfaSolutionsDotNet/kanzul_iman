import Foundation
import SQLite3

/// Accessed only from the platform bridge's serial storage queue.
final class QuranStore {
    private var database: OpaquePointer?
    private let defaults = UserDefaults.standard

    deinit { sqlite3_close(database) }

    func handle(_ method: String, arguments: [String: Any]) throws -> Any? {
        switch method {
        case "bootstrap":
            let languageKey = "reader.appLanguage"
            let pendingKey = "reader.languageSetupPending"
            if defaults.object(forKey: pendingKey) == nil {
                defaults.set(!FileManager.default.fileExists(atPath: try databasePath().path), forKey: pendingKey)
            }
            var state: [String: Any] = [
                "settings": try settings(),
                "surahs": try query("SELECT _id AS id, names AS arabic, roman AS title, type, verses FROM Surah_Names ORDER BY _id"),
                "paras": try query("SELECT _id AS id, arabic_name AS arabic, roman_name AS title, verses FROM para_names ORDER BY _id"),
                "bookmarks": try bookmarks(),
                "notes": try query("SELECT ayah_id, body FROM ayah_notes"),
                "tasbih": defaults.integer(forKey: "tasbih.counter"),
            ]
            state["appLanguage"] = defaults.string(forKey: languageKey)
            state["needsAppLanguage"] = defaults.bool(forKey: pendingKey) && defaults.string(forKey: languageKey) == nil
            state["tasbihStone"] = defaults.string(forKey: "tasbih.stone")
            state["quickAccess"] = defaults.array(forKey: "reader.quickAccess")
            return state
        case "saveAppLanguage":
            let code: String = try argument("code", in: arguments)
            guard ["en", "hi", "ur", "bn", "ar"].contains(code) else {
                throw StoreError.invalidArgument("code")
            }
            defaults.set(code, forKey: "reader.appLanguage")
            return nil
        case "searchCorpus":
            let translation: Int = try argument("translation", in: arguments)
            return try verses(id: nil, para: false, translation: translation)
        case "verses":
            let id: Int = try argument("id", in: arguments)
            let para: Bool = try argument("para", in: arguments)
            let translation: Int = try argument("translation", in: arguments)
            return try verses(id: id, para: para, translation: translation)
        case "verseLocation":
            let id: Int = try argument("id", in: arguments)
            return try query("SELECT sura, para FROM Quran_Text WHERE _id = ?", [id]).first
        case "addBookmark":
            let id: Int = try argument("id", in: arguments)
            let name: String = try argument("name", in: arguments)
            let verse: String = try argument("verse", in: arguments)
            let translation: String = try argument("translation", in: arguments)
            try query("""
                INSERT INTO bookmarks (ayah_no, surah_name, verse, translation)
                SELECT ?, ?, ?, ? WHERE NOT EXISTS (SELECT 1 FROM bookmarks WHERE ayah_no = ?)
                """, [id, name, verse, translation, id])
            return try bookmarks()
        case "deleteBookmark":
            if let ayahId = arguments["ayahId"] as? Int {
                try query("DELETE FROM bookmarks WHERE ayah_no = ?", [ayahId])
            } else {
                let id: Int = try argument("id", in: arguments)
                try query("DELETE FROM bookmarks WHERE id = ?", [id])
            }
            return try bookmarks()
        case "saveAyahNote":
            let id: Int = try argument("id", in: arguments)
            let body: String = try argument("body", in: arguments)
            if body.isEmpty {
                try query("DELETE FROM ayah_notes WHERE ayah_id = ?", [id])
            } else {
                try query("INSERT OR REPLACE INTO ayah_notes (ayah_id, body) VALUES (?, ?)", [id, body])
            }
            return nil
        case "saveSetting":
            let key: String = try argument("key", in: arguments)
            let value: Any
            switch key {
            case "translation":
                let selection: Int = try argument("value", in: arguments)
                return try saveTranslation(selection)
            case "name", "recitation":
                let text: String = try argument("value", in: arguments)
                value = text
            case "font", "dark_mode", "arabic_font_size", "trans_font_size":
                let number: Int = try argument("value", in: arguments)
                value = number
            default:
                throw StoreError.invalidArgument(key)
            }
            try query("UPDATE settings SET \(key) = ? WHERE id = 1", [value])
            return try settings()
        case "saveLastRead":
            return try saveLastRead(arguments)
        case "saveQuickAccess":
            let ids: [Int] = try argument("ids", in: arguments)
            guard ids.allSatisfy({ (1...114).contains($0) }), Set(ids).count == ids.count else {
                throw StoreError.invalidArgument("ids")
            }
            defaults.set(ids, forKey: "reader.quickAccess")
            return nil
        case "setTasbihStone":
            let value: String = try argument("value", in: arguments)
            defaults.set(value, forKey: "tasbih.stone")
            return nil
        case "setTasbih":
            let value: Int = try argument("value", in: arguments)
            defaults.set(value, forKey: "tasbih.counter")
            return value
        default:
            throw StoreError.invalidArgument(method)
        }
    }

    private func verses(id: Int?, para: Bool, translation: Int) throws -> [[String: Any]] {
        let column = [2: "hi_kanzulimaan", 3: "bn_kanzulimaan", 4: "en_kanzulimaan"][translation]
        var text = "k.\(column ?? "ur_kanzulimaan")"
        if translation == 0 {
            text = "''"
        } else if column == nil {
            text = """
                CASE WHEN q.sura = 2 AND q.aya = 18 THEN 'بہرے، گونگے، اندھے تو وہ پھر آ نے والے نہیں،'
                     WHEN q.sura = 2 AND q.aya = 3 THEN 'وہ جو بے دیکھے ایمان لائیں اور نماز قائم رکھیں اور ہماری دی ہوئی روزی میں سے ہماری راہ میں اٹھائیں-'
                     ELSE k.ur_kanzulimaan END
                """
        }
        let section = para ? "para" : "sura"
        let filter = id == nil ? "" : "WHERE q.\(section) = ?"
        return try query("""
            SELECT q._id AS id, q.sura, q.aya, q.para, q.aya_me_quran AS arabic, \(text) AS translation
            FROM Quran_Text q LEFT JOIN kanzulimaan k ON k.sura = q.sura AND k.aya = q.aya
            \(filter) ORDER BY q.sura, q.aya
            """, id.map { [$0] } ?? [])
    }

    private func saveTranslation(_ selection: Int) throws -> [String: Any] {
        guard (0...4).contains(selection) else { throw StoreError.invalidArgument("translation") }
        try query("BEGIN IMMEDIATE")
        do {
            if selection != 0 {
                try query("UPDATE settings SET translation = ? WHERE id = 1", [selection])
            }
            try query("""
                INSERT OR REPLACE INTO flutter_reader_preferences (key, value) VALUES ('show_translation', ?)
                """, [selection == 0 ? 0 : 1])
            let updated = try settings()
            try query("COMMIT")
            return updated
        } catch {
            _ = try? query("ROLLBACK")
            throw error
        }
    }

    private func settings() throws -> [String: Any] {
        guard var row = try query("""
            SELECT settings.*,
                   COALESCE((SELECT value FROM flutter_reader_preferences WHERE key = 'show_translation'), 1)
                       AS show_translation
            FROM settings WHERE id = 1
            """).first else {
            throw StoreError.missingSettings
        }
        if let position = try query("SELECT verse_id FROM flutter_last_read WHERE id = 1").first {
            row["verse_id"] = position["verse_id"]
        }
        return row
    }

    private func bookmarks() throws -> [[String: Any]] {
        try query("SELECT id, verse, translation, surah_name, ayah_no FROM bookmarks ORDER BY id")
    }

    private func saveLastRead(_ arguments: [String: Any]) throws -> [String: Any] {
        let name: String = try argument("name", in: arguments)
        let section: Int = try argument("section", in: arguments)
        let type: String = try argument("type", in: arguments)
        let verses: Int = try argument("verses", in: arguments)
        let ayah: Int = try argument("ayah", in: arguments)
        let verseId: Int = try argument("verseId", in: arguments)
        try query("BEGIN IMMEDIATE")
        do {
            try query("""
                UPDATE settings SET surah_name = ?, ind = ?, type = ?, verses = ?, ayah_no = ?, ayah_id = ?
                WHERE id = 1
                """, [name, section, type, verses, ayah, ayah])
            try query("INSERT OR REPLACE INTO flutter_last_read (id, verse_id) VALUES (1, ?)", [verseId])
            let updated = try settings()
            try query("COMMIT")
            return updated
        } catch {
            _ = try? query("ROLLBACK")
            throw error
        }
    }

    private func databasePath() throws -> URL {
        try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                    appropriateFor: nil, create: true).appendingPathComponent("quran.db")
    }

    private func connection() throws -> OpaquePointer {
        if let database { return database }
        let destination = try databasePath()
        let files = FileManager.default
        if !files.fileExists(atPath: destination.path) {
            guard let seed = Bundle.main.url(forResource: "quran", withExtension: "db") else {
                throw StoreError.missingSeed
            }
            try Data(contentsOf: seed, options: .mappedIfSafe).write(to: destination, options: .atomic)
        }
        var opened: OpaquePointer?
        let result = sqlite3_open_v2(destination.path, &opened, SQLITE_OPEN_READWRITE, nil)
        guard result == SQLITE_OK, let opened else {
            let error = sqlError(opened)
            sqlite3_close(opened)
            throw error
        }
        database = opened
        do {
            try query("""
                CREATE TABLE IF NOT EXISTS flutter_last_read (
                    id INTEGER PRIMARY KEY CHECK (id = 1), verse_id INTEGER NOT NULL
                )
                """)
            try query("CREATE TABLE IF NOT EXISTS ayah_notes (ayah_id INTEGER PRIMARY KEY, body TEXT NOT NULL)")
            try query("CREATE TABLE IF NOT EXISTS flutter_reader_preferences (key TEXT PRIMARY KEY, value INTEGER NOT NULL)")
        } catch {
            database = nil
            sqlite3_close(opened)
            throw error
        }
        return opened
    }

    @discardableResult
    private func query(_ sql: String, _ values: [Any] = []) throws -> [[String: Any]] {
        let db = try connection()
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            throw sqlError(db)
        }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (index, value) in values.enumerated() {
            let parameter = Int32(index + 1)
            let status: Int32
            if let number = value as? Int {
                status = sqlite3_bind_int64(statement, parameter, Int64(number))
            } else if let text = value as? String {
                status = sqlite3_bind_text(statement, parameter, text, -1, transient)
            } else {
                throw StoreError.invalidArgument("SQL parameter")
            }
            guard status == SQLITE_OK else { throw sqlError(db) }
        }
        var rows: [[String: Any]] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_DONE:
                return rows
            case SQLITE_ROW:
                var row: [String: Any] = [:]
                for index in 0..<sqlite3_column_count(statement) {
                    let name = String(cString: sqlite3_column_name(statement, index))
                    switch sqlite3_column_type(statement, index) {
                    case SQLITE_INTEGER:
                        row[name] = sqlite3_column_int64(statement, index)
                    case SQLITE_FLOAT:
                        row[name] = sqlite3_column_double(statement, index)
                    case SQLITE_TEXT:
                        if let text = sqlite3_column_text(statement, index) {
                            row[name] = String(cString: text)
                        }
                    default:
                        break
                    }
                }
                rows.append(row)
            default:
                throw sqlError(db)
            }
        }
    }

    private func argument<T>(_ key: String, in arguments: [String: Any]) throws -> T {
        guard let value = arguments[key] as? T else { throw StoreError.invalidArgument(key) }
        return value
    }

    private func sqlError(_ db: OpaquePointer?) -> StoreError {
        .sqlite(db.map { String(cString: sqlite3_errmsg($0)) } ?? "Unable to open SQLite")
    }

    private enum StoreError: Error {
        case missingSeed
        case missingSettings
        case invalidArgument(String)
        case sqlite(String)
    }
}
