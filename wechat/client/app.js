const {fallback}=require('./core/routes')
App({
 onLaunch(){require('./media/store').cleanTemporary()},
 onPageNotFound: fallback
})
