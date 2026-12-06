package moments.core

import kotlin.math.roundToInt

data class Cutout(val pixels: IntArray,val width: Int,val height: Int,val left: Int,val top: Int)
object AlphaCutout {
    /** Confidence map is pixel aligned to the oriented preview. Threshold floor
     * prevents background noise from expanding bounds; preserve holes/soft alpha. */
    fun extract(pixels: IntArray,w: Int,h: Int,mask: FloatArray,mw: Int,mh: Int,x: Float,y: Float): Cutout? {
        require(w>0 && h>0 && mw>0 && mh>0 && w.toLong()*h==pixels.size.toLong() && mw.toLong()*mh==mask.size.toLong())
        require(x in 0f..1f && y in 0f..1f)
        fun confidence(px: Int,py: Int): Float {
            val v=mask[(py.toLong()*mh/h).toInt()*mw+(px.toLong()*mw/w).toInt()]
            return if(v.isFinite())v.coerceIn(0f,1f) else 0f
        }
        if(confidence((x*w).toInt().coerceAtMost(w-1),(y*h).toInt().coerceAtMost(h-1))<.5f)return null
        var left=w;var top=h;var right=-1;var bottom=-1;var count=0
        val result=IntArray(pixels.size)
        for(row in 0 until h)for(col in 0 until w){
            val i=row*w+col;val c=confidence(col,row)
            val alpha=(((c-.15f)/.7f).coerceIn(0f,1f)*((pixels[i] ushr 24) and 255)).roundToInt()
            if(alpha==0)continue
            result[i]=(alpha shl 24) or (pixels[i] and 0xffffff)
            if(c>=.5f)count++
            left=minOf(left,col);right=maxOf(right,col);top=minOf(top,row);bottom=maxOf(bottom,row)
        }
        if(right<left || count==0 || count.toDouble()/pixels.size>.98)return null
        val cw=right-left+1;val ch=bottom-top+1
        val crop=IntArray(cw*ch)
        for(row in 0 until ch)result.copyInto(crop,row*cw,(top+row)*w+left,(top+row)*w+right+1)
        return Cutout(crop,cw,ch,left,top)
    }
}
