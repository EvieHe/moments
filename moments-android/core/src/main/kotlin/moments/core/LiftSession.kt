package moments.core

/** UI-independent gate; host owns one pointer for entire gesture and dispatches effects once.
 * No storage writes here. A CommitIntent is only a request to the durable repository. */
data class Point(val x: Double, val y: Double) {
    init { require(x.isFinite() && y.isFinite()) }
}
data class PaperFrame(val page: String, val epoch: Long, val left: Double, val top: Double,
                      val right: Double, val bottom: Double, val basisX: Double,
                      val basisY: Double, val basisSize: Double) {
    init {
        require(page.isNotBlank())
        require(listOf(left,top,right,bottom,basisX,basisY,basisSize).all { it.isFinite() })
        require(right > left && bottom > top && basisSize > 0)
    }
    fun placement(p: Point): Point? {
        if (p.x < left || p.x >= right || p.y < top || p.y >= bottom) return null
        val x = (p.x-basisX)/basisSize
        val y = (p.y-basisY)/basisSize
        if (x !in -1000.0..1000.0 || y !in -1000.0..1000.0) return null
        return Point(x,y)
    }
}
data class CommitIntent(val id: String, val source: String, val subject: String, val page: String, val at: Point)
enum class Route { PHOTO, TARGETS, PAPER, FINISHED }
class LiftSession(val id: String, val source: String, private val pointer: Long) {
    init { require(id.isNotBlank() && source.isNotBlank()) }
    var route = Route.PHOTO; private set
    var epoch = 0L; private set
    var maskGeneration = 0L; private set
    var subject: String? = null; private set
    var page: String? = null; private set
    private var hover: String? = null
    private var hoverSince = 0L
    private var frame: PaperFrame? = null
    private fun transition(to: Route) {
        route = to; epoch++; frame = null; hover = null; page = null
    }
    fun maskReady(session: String, sourceId: String, subjectId: String, generation: Long): Boolean {
        if (route != Route.PHOTO || session != id || sourceId != source || generation != maskGeneration ||
            subjectId.isBlank() || subject != null) return false
        subject = subjectId
        return true
    }
    fun crossEdge(pointerId: Long): Boolean {
        if (pointerId != pointer || route != Route.PHOTO || subject == null) return false
        transition(Route.TARGETS); return true
    }
    /** Candidate must originate from fresh, visible layout hit testing in host. */
    fun hoverTarget(pointerId: Long, layoutEpoch: Long, target: String?, nowMs: Long): Boolean {
        if (pointerId != pointer || route != Route.TARGETS || layoutEpoch != epoch || nowMs < 0) return false
        val next = target?.takeIf { it.isNotBlank() }
        if (next == null || next != hover || nowMs < hoverSince) {
            hover = next; hoverSince = nowMs; return false
        }
        if (nowMs-hoverSince < 1000) return false
        transition(Route.PAPER); page = next; return true
    }
    fun acceptFrame(candidate: PaperFrame): Boolean {
        if (route != Route.PAPER || candidate.page != page || candidate.epoch != epoch) return false
        frame = candidate; return true
    }
    fun invalidateLayout() { if (route != Route.FINISHED) { epoch++; frame = null; hover = null } }
    fun returnToSource(pointerId: Long): Boolean {
        if (pointerId != pointer || route !in setOf(Route.PAPER,Route.TARGETS)) return false
        transition(Route.PHOTO); subject = null; maskGeneration++; return true
    }
    fun release(pointerId: Long, point: Point): CommitIntent? {
        if (pointerId != pointer || route == Route.FINISHED) return null
        val s = subject; val p = page
        val at = if (route == Route.PAPER) frame?.placement(point) else null
        transition(Route.FINISHED)
        return if (s != null && p != null && at != null) CommitIntent(id, source, s, p, at) else null
    }
    fun cancel() { if (route != Route.FINISHED) { transition(Route.FINISHED); subject = null } }
}
