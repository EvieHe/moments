package moments.core
fun checkAlphaCutout() {
    val p=IntArray(25){0xffabcdef.toInt()}
    val m=FloatArray(25)
    for(y in 1..3)for(x in 1..3)m[y*5+x]=1f
    m[12]=0f;m[6]=.5f
    val a=AlphaCutout.extract(p,5,5,m,5,5,.3f,.3f)!!
    check(a.width==3 && a.height==3 && a.left==1 && a.top==1)
    check(a.pixels[4]==0 && a.pixels[0] ushr 24 in 126..129)
    check(a.pixels[8]==p[0])
    check(AlphaCutout.extract(p,5,5,m,5,5,0f,0f)==null)
    check(AlphaCutout.extract(p,5,5,FloatArray(25){1f},5,5,.5f,.5f)==null)
    check(AlphaCutout.extract(p,5,5,FloatArray(25){Float.NaN},5,5,.5f,.5f)==null)
}
