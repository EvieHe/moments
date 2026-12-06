package com.eviehe.moments.personal

import android.content.Context
import androidx.room.*
import kotlinx.coroutines.flow.Flow
import java.time.LocalDate

/** Initial primary-note slice. Stable date keys are the same as iOS; no separate
 * per-screen store. Extend this database with typed page/object tables, not a
 * second journal implementation. No destructive migration fallback. */
@Entity(tableName = "journal_page")
data class JournalPage(@PrimaryKey val pageKey: String, val primaryNote: String, val updatedAt: Long)

@Dao
abstract class JournalDao {
    @Query("SELECT * FROM journal_page WHERE pageKey = :key")
    abstract suspend fun page(key: String): JournalPage?
    @Query("SELECT pageKey FROM journal_page")
    abstract fun keys(): Flow<List<String>>
    @Upsert abstract suspend fun upsert(page: JournalPage)
    @Query("DELETE FROM journal_page WHERE pageKey = :key")
    abstract suspend fun delete(key: String)
    @Transaction
    open suspend fun savePrimaryNote(key: String, text: String) {
        require(LocalDate.parse(key).toString() == key)
        // This version stores only primary text. Before adding other objects,
        // change this transaction to preserve media/other layers on clear.
        if (text.isBlank()) delete(key)
        else upsert(JournalPage(key, text, System.currentTimeMillis()))
    }
}
@Database(entities = [JournalPage::class], version = 1, exportSchema = true)
abstract class JournalDatabase : RoomDatabase() {
    abstract fun journal(): JournalDao
    companion object {
        @Volatile private var instance: JournalDatabase? = null
        fun open(context: Context): JournalDatabase = instance ?: synchronized(this) {
            instance ?: Room.databaseBuilder(context.applicationContext, JournalDatabase::class.java,
                "moments-journal.db").build().also { instance = it }
        }
    }
}
