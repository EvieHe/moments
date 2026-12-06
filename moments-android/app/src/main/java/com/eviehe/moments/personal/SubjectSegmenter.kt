package com.eviehe.moments.personal

import android.content.Context
import android.graphics.Bitmap
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.framework.image.ByteBufferExtractor
import com.google.mediapipe.tasks.components.containers.NormalizedKeypoint
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.core.Delegate
import com.google.mediapipe.tasks.vision.interactivesegmenter.InteractiveSegmenter
import com.google.mediapipe.tasks.vision.interactivesegmenter.InteractiveSegmenterOptions
import com.google.mediapipe.tasks.vision.interactivesegmenter.Stroke
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import moments.core.AlphaCutout
import java.nio.ByteOrder

/** Actual on-device inference, not a crop or a person-only mask. CPU baseline.
 * Model initialization per request is provisional; warm cache follows profiling. */
class SubjectSegmenter(private val context: Context) {
    suspend fun lift(bitmap: Bitmap,x: Float,y: Float): Bitmap? = withContext(Dispatchers.Default) {
        require(x in 0f..1f && y in 0f..1f)
        val base=BaseOptions.builder().setModelAssetPath("interactive_segmentation.task").setDelegate(Delegate.CPU).build()
        val options=InteractiveSegmenterOptions.builder().setBaseOptions(base).build()
        val engine=InteractiveSegmenter.createFromOptions(context,options)
        try {
            val image=BitmapImageBuilder(bitmap).build()
            try {
                engine.setImage(image)
                val stroke=Stroke.builder().setBrushMode(Stroke.BrushMode.POSITIVE)
                    .setPoints(listOf(NormalizedKeypoint.create(x,y))).setCompleted(true).build()
                val mask=engine.segment(listOf(stroke))
                try {
                    val width=mask.width;val height=mask.height
                    val buffer=ByteBufferExtractor.extract(mask).order(ByteOrder.nativeOrder()).asFloatBuffer()
                    require(buffer.remaining()==width*height)
                    val confidence=FloatArray(buffer.remaining());buffer.get(confidence)
                    val pixels=IntArray(bitmap.width*bitmap.height)
                    bitmap.getPixels(pixels,0,bitmap.width,0,0,bitmap.width,bitmap.height)
                    val cut=AlphaCutout.extract(pixels,bitmap.width,bitmap.height,confidence,width,height,x,y)
                    cut?.let{Bitmap.createBitmap(it.pixels,it.width,it.height,Bitmap.Config.ARGB_8888)}
                } finally { mask.close() }
            } finally { image.close() }
        } finally { engine.close() }
    }
}
