package com.eviehe.moments.personal

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import androidx.exifinterface.media.ExifInterface
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest
import kotlin.math.max

data class SourcePhoto(val key: String, val preview: Bitmap)

/** Immutable app-private media. Stage and sync bytes before publishing DB references.
 * Abandoned files are retained until reference-aware GC is implemented. */
class PhotoSource(private val context: Context) {
    private val dir = File(context.filesDir, "media-v1")
    private fun file(key: String): File {
        require(key.matches(Regex("[0-9a-f]{64}")))
        return File(dir,key)
    }
    private fun stage(write: (FileOutputStream, MessageDigest) -> Unit): String {
        check(dir.exists() || dir.mkdirs())
        val temp=File.createTempFile("stage-",".tmp",dir)
        try {
            val digest=MessageDigest.getInstance("SHA-256")
            FileOutputStream(temp).use { output -> write(output,digest); output.fd.sync() }
            val key=digest.digest().joinToString("") { "%02x".format(it.toInt() and 255) }
            val target=file(key)
            if (!target.exists()) check(temp.renameTo(target) || target.exists())
            return key
        } finally { temp.delete() }
    }
    suspend fun import(uri: Uri): SourcePhoto = withContext(Dispatchers.IO) {
        val key=stage { out,digest ->
            context.contentResolver.openInputStream(uri)?.use { input ->
                val buffer=ByteArray(64*1024)
                var total=0L
                while(true) {
                    val n=input.read(buffer)
                    if(n<0) break
                    total+=n
                    require(total<=40_000_000L) { "Photo too large" }
                    out.write(buffer,0,n);digest.update(buffer,0,n)
                }
                require(total>0)
            } ?: error("No photo data")
        }
        SourcePhoto(key,decode(key))
    }
    suspend fun readPreview(key: String): Bitmap = withContext(Dispatchers.IO) { decode(key) }
    private fun decode(key: String): Bitmap {
        val path=file(key).absolutePath
        val bounds=BitmapFactory.Options().apply{inJustDecodeBounds=true}
        BitmapFactory.decodeFile(path,bounds)
        require(bounds.outWidth>0 && bounds.outHeight>0)
        var sample=1
        while(max(bounds.outWidth,bounds.outHeight).toLong()>1600L*sample) sample*=2
        val bitmap=BitmapFactory.decodeFile(path,BitmapFactory.Options().apply{
            inSampleSize=sample;inPreferredConfig=Bitmap.Config.ARGB_8888
        }) ?: error("Unsupported image")
        val orientation=runCatching { ExifInterface(path).getAttributeInt(ExifInterface.TAG_ORIENTATION,1) }.getOrDefault(1)
        val matrix=Matrix().apply {
            when(orientation) {
                2 -> setScale(-1f,1f)
                3 -> setRotate(180f)
                4 -> setScale(1f,-1f)
                5 -> {setRotate(90f);postScale(-1f,1f)}
                6 -> setRotate(90f)
                7 -> {setRotate(270f);postScale(-1f,1f)}
                8 -> setRotate(270f)
            }
        }
        if(matrix.isIdentity) return bitmap
        return Bitmap.createBitmap(bitmap,0,0,bitmap.width,bitmap.height,matrix,true).also{if(it!==bitmap)bitmap.recycle()}
    }
    suspend fun storeCutout(bitmap: Bitmap): String = withContext(Dispatchers.IO) {
        val bytes=java.io.ByteArrayOutputStream().use { out ->
            check(bitmap.compress(Bitmap.CompressFormat.PNG,100,out));out.toByteArray()
        }
        require(bytes.size<=40_000_000)
        stage { out,digest -> out.write(bytes);digest.update(bytes) }
    }
}
