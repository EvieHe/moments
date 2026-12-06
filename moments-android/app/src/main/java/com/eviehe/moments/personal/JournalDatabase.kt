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

@Entity(tableName="media_placement", indices=[Index("pageKey")])
data class MediaPlacement(@PrimaryKey val id:String,val pageKey:String,val mediaKey:String,val sourceKey:String,val kind:String)
@Entity(tableName="collected_sticker")
data class CollectedSticker(@PrimaryKey val mediaKey:String,val sourceKey:String)
@Dao
abstract class JournalDao {
    @Query("SELECT * FROM journal_page WHERE pageKey = :key")
    abstract suspend fun page(key: String): JournalPage?
    @Query("SELECT pageKey FROM journal_page")
    abstract fun keys(): Flow<List<String>>
    @Upsert abstract suspend fun upsert(page: JournalPage)
    @Query("SELECT * FROM media_placement WHERE pageKey=:key ORDER BY rowid")
    abstract fun placements(key:String): Flow<List<MediaPlacement>>
    @Query("SELECT COUNT(*) FROM media_placement WHERE pageKey=:key")
    abstract suspend fun mediaCount(key:String):Int
    @Query("SELECT * FROM collected_sticker ORDER BY rowid DESC")
    abstract fun stickers():Flow<List<CollectedSticker>>
    @Insert(onConflict=OnConflictStrategy.IGNORE) abstract suspend fun insertPlacement(value:MediaPlacement):Long
    @Insert(onConflict=OnConflictStrategy.IGNORE) abstract suspend fun collect(value:CollectedSticker):Long
    @Transaction open suspend fun saveMedia(value:MediaPlacement) {
        require(LocalDate.parse(value.pageKey).toString()==value.pageKey)
        require(value.kind=="photo" || value.kind=="sticker")
        require(listOf(value.mediaKey,value.sourceKey).all{it.matches(Regex("[0-9a-f]{64}"))})
        if(insertPlacement(value)==-1L)return
        if(page(value.pageKey)==null)upsert(JournalPage(value.pageKey,"",System.currentTimeMillis()))
        if(value.kind=="sticker")collect(CollectedSticker(value.mediaKey,value.sourceKey))
    }
    @Query("DELETE FROM journal_page WHERE pageKey = :key")
    abstract suspend fun delete(key: String)
    @Transaction
    open suspend fun savePrimaryNote(key: String, text: String) {
        require(LocalDate.parse(key).toString() == key)
        // This version stores only primary text. Before adding other objects,
        // change this transaction to preserve media/other layers on clear.
        if (text.isBlank() && mediaCount(key)==0) delete(key)
        else upsert(JournalPage(key, text, System.currentTimeMillis()))
    }
}
@Database(entities = [JournalPage::class,MediaPlacement::class,CollectedSticker::class], version = 2, exportSchema = true)
abstract class JournalDatabase : RoomDatabase() {
    abstract fun journal(): JournalDao
    companion object {
        val MIGRATION_1_2=object:androidx.room.migration.Migration(1,2){
            override fun migrate(db:androidx.sqlite.db.SupportSQLiteDatabase){
                db.execSQL("CREATE TABLE IF NOT EXISTS media_placement (id TEXT NOT NULL PRIMARY KEY, pageKey TEXT NOT NULL, mediaKey TEXT NOT NULL, sourceKey TEXT NOT NULL, kind TEXT NOT NULL)")
                db.execSQL("CREATE INDEX IF NOT EXISTS index_media_placement_pageKey ON media_placement(pageKey)")
                db.execSQL("CREATE TABLE IF NOT EXISTS collected_sticker (mediaKey TEXT NOT NULL PRIMARY KEY, sourceKey TEXT NOT NULL)")
            }
        }
        @Volatile private var instance: JournalDatabase? = null
        fun open(context: Context): JournalDatabase = instance ?: synchronized(this) {
            instance ?: Room.databaseBuilder(context.applicationContext, JournalDatabase::class.java,
                "moments-journal.db").addMigrations(MIGRATION_1_2).build().also { instance = it }
        }
    }
}
