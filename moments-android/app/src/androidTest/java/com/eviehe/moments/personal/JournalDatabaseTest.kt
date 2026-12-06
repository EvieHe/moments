package com.eviehe.moments.personal

import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import kotlinx.coroutines.runBlocking
import org.junit.Test
import org.junit.runner.RunWith
import org.junit.Assert.*
import java.util.UUID
import android.content.Context

@RunWith(AndroidJUnit4::class)
class JournalDatabaseTest {
    @Test fun durableDateIdentityAndClear() = runBlocking {
        val context=ApplicationProvider.getApplicationContext<Context>()
        val name="test-"+UUID.randomUUID()+".db"
        try {
            fun open()=Room.databaseBuilder(context,JournalDatabase::class.java,name).build()
            open().use { db ->
                val dao=db.journal()
                assertNull(dao.page("2026-12-06"))
                dao.savePrimaryNote("2026-12-06","")
                assertNull(dao.page("2026-12-06"))
                dao.savePrimaryNote("2026-12-06","A real moment")
                dao.savePrimaryNote("2026-12-06","A real moment, edited")
            }
            open().use { db ->
                assertEquals("A real moment, edited",db.journal().page("2026-12-06")?.primaryNote)
                db.journal().savePrimaryNote("2026-12-06"," ")
                assertNull(db.journal().page("2026-12-06"))
            }
        } finally { context.deleteDatabase(name) }
    }
}
