package com.urdu.quran.kanzul.iman

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.DatabaseErrorHandler
import android.database.sqlite.SQLiteDatabase
import android.util.Log
import java.io.File
import java.io.FileOutputStream

internal class QuranStore(private val context: Context) {
    private val connection = lazy { openDatabase() }
    private val database by connection

    fun close() {
        if (connection.isInitialized()) database.close()
    }
    private val readerPreferences = context.getSharedPreferences("flutter_reader", Context.MODE_PRIVATE)
    private val tasbih = context.getSharedPreferences("tasbih_preference", Context.MODE_PRIVATE)

    private fun openDatabase(): SQLiteDatabase = synchronized(seedLock) {
        val path = context.getDatabasePath("quran.db")
        if (!path.exists()) {
            val parent = checkNotNull(path.parentFile)
            check(parent.isDirectory || parent.mkdirs()) { "Could not create database directory" }
            val temporary = File.createTempFile("quran-", ".tmp", parent)
            try {
                context.assets.open("quran.db").use { source ->
                    FileOutputStream(temporary).use { output ->
                        source.copyTo(output)
                        output.fd.sync()
                    }
                }
                check(path.exists() || temporary.renameTo(path)) { "Could not install Quran database" }
            } finally {
                temporary.delete()
            }
        }
        // Open the native database directly. The legacy SQLiteOpenHelper can delete it on upgrade.
        // Android's default corruption handler deletes the database. Leave the file for recovery.
        val preserveDatabase = DatabaseErrorHandler { Log.e("KanzulIman", "Quran database reported corruption") }
        SQLiteDatabase.openDatabase(path.path, null, SQLiteDatabase.OPEN_READWRITE, preserveDatabase).also { db ->
            try {
                check(db.rawQuery("SELECT id FROM settings WHERE id = 1", null).use { it.moveToFirst() }) {
                    "Reader settings row is missing"
                }
                db.rawQuery("SELECT id, verse, translation, surah_name, ayah_no FROM bookmarks LIMIT 0", null)
                    .use { it.moveToFirst() }
                db.execSQL("CREATE TABLE IF NOT EXISTS ayah_notes (ayah_id INTEGER PRIMARY KEY, body TEXT NOT NULL)")
                db.execSQL("CREATE TABLE IF NOT EXISTS flutter_reader_preferences (key TEXT PRIMARY KEY, value INTEGER NOT NULL)")
            } catch (error: Exception) {
                db.close()
                throw error
            }
        }
    }

    fun bootstrap(): Map<String, Any?> {
        if (!readerPreferences.contains("language_setup_pending")) {
            check(readerPreferences.edit().putBoolean(
                "language_setup_pending", !context.getDatabasePath("quran.db").exists()
            ).commit())
        }
        val language = readerPreferences.getString("app_language", null)
        return mapOf(
            "appLanguage" to language,
            "needsAppLanguage" to (language == null && readerPreferences.getBoolean("language_setup_pending", false)),
            "settings" to settings(),
            "surahs" to query("""
                SELECT _id AS id, names AS arabic, roman AS title, type, verses
                FROM Surah_Names ORDER BY _id
            """),
            "paras" to query("""
                SELECT _id AS id, arabic_name AS arabic, roman_name AS title, verses
                FROM para_names ORDER BY _id
            """),
            "bookmarks" to bookmarks(),
            "notes" to query("SELECT ayah_id, body FROM ayah_notes"),
            "tasbih" to tasbih.getInt("counter", 0),
            "tasbihStone" to tasbih.getString("stone", null),
            "quickAccess" to readerPreferences.getString("quick_access", null)
                ?.split(",")?.mapNotNull(String::toIntOrNull),
        )
    }

    fun saveAppLanguage(code: String) {
        require(code in setOf("en", "hi", "ur", "bn", "ar"))
        check(readerPreferences.edit().putString("app_language", code).commit())
    }

    fun saveAyahNote(id: Int, body: String) {
        if (body.isEmpty()) {
            database.execSQL("DELETE FROM ayah_notes WHERE ayah_id = ?", arrayOf(id))
        } else {
            database.execSQL("INSERT OR REPLACE INTO ayah_notes (ayah_id, body) VALUES (?, ?)", arrayOf<Any>(id, body))
        }
    }

    fun verses(id: Int?, para: Boolean, translation: Int): List<Map<String, Any?>> {
        val column = when (translation) {
            2 -> "hi_kanzulimaan"
            3 -> "bn_kanzulimaan"
            4 -> "en_kanzulimaan"
            else -> "ur_kanzulimaan"
        }
        val text = if (translation == 0) {
            "''"
        } else if (column == "ur_kanzulimaan") {
            // The native Home screen corrects these two translations on launch.
            """
            CASE WHEN q.sura = 2 AND q.aya = 18 THEN 'بہرے، گونگے، اندھے تو وہ پھر آ نے والے نہیں،'
                 WHEN q.sura = 2 AND q.aya = 3 THEN 'وہ جو بے دیکھے ایمان لائیں اور نماز قائم رکھیں اور ہماری دی ہوئی روزی میں سے ہماری راہ میں اٹھائیں-'
                 ELSE k.$column END
            """
        } else {
            "k.$column"
        }
        val section = if (para) "para" else "sura"
        val filter = if (id == null) "" else "WHERE q.$section = ?"
        val args = if (id == null) emptyArray() else arrayOf(id.toString())
        return query("""
            SELECT q._id AS id, q.sura, q.aya, q.para, q.aya_me_quran AS arabic, $text AS translation
            FROM Quran_Text q
            LEFT JOIN kanzulimaan k ON k.sura = q.sura AND k.aya = q.aya
            $filter
            ORDER BY q.sura, q.aya
        """, *args)
    }

    fun verseLocation(id: Int) = query("SELECT sura, para FROM Quran_Text WHERE _id = ?", id.toString()).firstOrNull()

    fun bookmarks() = query("SELECT id, verse, translation, surah_name, ayah_no FROM bookmarks ORDER BY id")

    fun addBookmark(id: Int, name: String, verse: String, translation: String): List<Map<String, Any?>> =
        transaction {
            val existing = query("SELECT id FROM bookmarks WHERE ayah_no = ? LIMIT 1", id.toString())
            if (existing.isEmpty()) {
                val values = ContentValues().apply {
                    put("ayah_no", id)
                    put("surah_name", name)
                    put("verse", verse)
                    put("translation", translation)
                }
                database.insertOrThrow("bookmarks", null, values)
            }
            bookmarks()
        }

    fun deleteBookmark(id: Int, byAyah: Boolean = false): List<Map<String, Any?>> {
        val column = if (byAyah) "ayah_no" else "id"
        database.delete("bookmarks", "$column = ?", arrayOf(id.toString()))
        return bookmarks()
    }

    fun saveSetting(key: String, value: Any?): Map<String, Any?> {
        if (key == "translation") return saveTranslation((value as Number).toInt())
        val values = ContentValues()
        when (key) {
            "name", "recitation" -> values.put(key, value as String)
            "font", "dark_mode", "arabic_font_size", "trans_font_size" ->
                values.put(key, (value as Number).toInt())
            else -> error("Unknown reader setting")
        }
        check(database.update("settings", values, "id = 1", null) == 1)
        return settings()
    }

    private fun saveTranslation(selection: Int): Map<String, Any?> = transaction {
        require(selection in 0..4)
        if (selection != 0) {
            database.execSQL("UPDATE settings SET translation = ? WHERE id = 1", arrayOf(selection))
        }
        database.execSQL(
            "INSERT OR REPLACE INTO flutter_reader_preferences (key, value) VALUES ('show_translation', ?)",
            arrayOf(if (selection == 0) 0 else 1),
        )
        settings()
    }

    fun saveLastRead(args: Map<*, *>): Map<String, Any?> = transaction {
        val values = ContentValues().apply {
            put("surah_name", args["name"] as String)
            put("ayah_no", (args["ayah"] as Number).toInt())
            put("ayah_id", (args["ayah"] as Number).toInt())
            put("ind", args["section"].toString())
            put("verses", args["verses"].toString())
            put("type", args["type"] as String)
            put("img", "0")
        }
        check(database.update("settings", values, "id = 1", null) == 1)
        database.execSQL("""
            CREATE TABLE IF NOT EXISTS flutter_last_read (
                id INTEGER PRIMARY KEY CHECK (id = 1),
                verse_id INTEGER NOT NULL
            )
        """)
        database.execSQL("INSERT OR REPLACE INTO flutter_last_read (id, verse_id) VALUES (1, ?)",
            arrayOf(args["verseId"]))
        settings()
    }

    fun saveQuickAccess(ids: List<Int>) {
        require(ids.all { it in 1..114 } && ids.size == ids.distinct().size)
        check(readerPreferences.edit().putString("quick_access", ids.joinToString(",")).commit()) {
            "Could not save Quick Access"
        }
    }

    fun setTasbihStone(value: String) {
        check(tasbih.edit().putString("stone", value).commit()) { "Could not save Tasbih stone" }
    }

    fun setTasbih(value: Int): Int {
        check(tasbih.edit().putInt("counter", value).commit()) { "Could not save Tasbih count" }
        return value
    }

    private fun settings(): Map<String, Any?> {
        val row = query("""
            SELECT settings.*,
                   COALESCE((SELECT value FROM flutter_reader_preferences WHERE key = 'show_translation'), 1)
                       AS show_translation
            FROM settings WHERE id = 1
        """).single()
        val hasExactPosition = query("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'flutter_last_read'").isNotEmpty()
        return if (hasExactPosition) {
            row + ("verse_id" to query("SELECT verse_id FROM flutter_last_read WHERE id = 1").firstOrNull()?.get("verse_id"))
        } else row
    }

    private inline fun <T> transaction(work: () -> T): T {
        database.beginTransaction()
        try {
            val result = work()
            database.setTransactionSuccessful()
            return result
        } finally {
            database.endTransaction()
        }
    }

    private companion object {
        val seedLock = Any()
    }

    private fun query(sql: String, vararg args: String): List<Map<String, Any?>> =
        database.rawQuery(sql, args).use { cursor ->
            buildList {
                val names = cursor.columnNames
                while (cursor.moveToNext()) {
                    add(names.withIndex().associate { (index, name) ->
                        name to when (cursor.getType(index)) {
                            Cursor.FIELD_TYPE_NULL -> null
                            Cursor.FIELD_TYPE_INTEGER -> cursor.getLong(index)
                            Cursor.FIELD_TYPE_FLOAT -> cursor.getDouble(index)
                            else -> cursor.getString(index)
                        }
                    })
                }
            }
        }
}
