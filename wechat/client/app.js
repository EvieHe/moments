const {fallback}=require('./core/routes')
App({
 onLaunch(){require('./media/store').cleanTemporary();require('./core/library').restore(true)},
 onPageNotFound: fallback
})
