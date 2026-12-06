package moments.core

fun main() {
    checkAlphaCutout()
    fun ready(): LiftSession = LiftSession("tx","photo",7).also {
        check(!it.maskReady("old","photo","subject",0))
        check(!it.maskReady("tx","other","subject",0))
        check(it.maskReady("tx","photo","subject",0))
        check(!it.crossEdge(8))
        check(it.crossEdge(7))
    }
    fun open(s: LiftSession) {
        check(!s.hoverTarget(7,s.epoch,"day",100))
        check(!s.hoverTarget(7,s.epoch,"day",1099))
        check(s.hoverTarget(7,s.epoch,"day",1100))
        check(s.route == Route.PAPER)
    }
    fun frame(s: LiftSession) = PaperFrame("day",s.epoch,0.0,0.0,100.0,100.0,20.0,20.0,50.0)
    val a=ready(); open(a)
    check(!a.acceptFrame(frame(a).copy(epoch=a.epoch-1)))
    check(!a.acceptFrame(frame(a).copy(page="other")))
    check(a.acceptFrame(frame(a)))
    check(a.release(8,Point(10.0,10.0))==null)
    check(a.release(7,Point(10.0,10.0))==CommitIntent("tx","photo","subject","day",Point(-0.2,-0.2)))
    check(a.release(7,Point(10.0,10.0))==null)
    val b=ready(); open(b); check(b.acceptFrame(frame(b))); b.invalidateLayout()
    check(b.release(7,Point(10.0,10.0))==null)
    val c=ready(); open(c); check(c.acceptFrame(frame(c)))
    check(c.release(7,Point(100.0,10.0))==null)
    val d=ready(); d.cancel(); check(!d.maskReady("tx","photo","subject",0)); check(d.release(7,Point(10.0,10.0))==null)
    val e=ready(); check(!e.hoverTarget(7,e.epoch,"first",0)); check(!e.hoverTarget(7,e.epoch,"second",999))
    check(!e.hoverTarget(7,e.epoch,"second",1000)); check(e.hoverTarget(7,e.epoch,"second",1999))
    check(e.returnToSource(7)); check(e.route==Route.PHOTO); check(e.subject==null); check(!e.maskReady("tx","photo","stale",0)); check(e.maskReady("tx","photo","new",e.maskGeneration))
    check(e.release(7,Point(10.0,10.0))==null)
    val f=ready(); check(!f.hoverTarget(7,f.epoch,"day",0)); f.invalidateLayout()
    check(!f.hoverTarget(7,f.epoch-1,"day",1000)); check(!f.hoverTarget(7,f.epoch,"day",1000))
    check(f.hoverTarget(7,f.epoch,"day",2000)); check(f.release(7,Point(10.0,10.0))==null)
    println("LiftSession portable checks passed (not Android/native acceptance)")
}
