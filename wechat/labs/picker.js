// Require from a user tap in a disposable WeChat test page, after privacy setup.
// No upload, path logging, file creation or original bytes in the report.
// Example: require('./picker')('image', report => console.log(report))
module.exports = function probe(mode, done) {
  if (!['image', 'mix', 'video'].includes(mode)) throw Error('mode')
  const info = wx.getAppBaseInfo ? wx.getAppBaseInfo() : wx.getSystemInfoSync()
  const base = { mode, sdk: info.SDKVersion, client: info.version }
  wx.chooseMedia({
    count: 1, sourceType: ['album'], mediaType: [mode], sizeType: ['original'],
    fail: e => done({ ...base, status: /cancel/.test(e.errMsg) ? 'cancel' : 'failed' }),
    success: res => {
      const f = res.tempFiles[0]
      if (!f) return done({ ...base, status: 'empty' })
      const result = { ...base, count: res.tempFiles.length, keys: Object.keys(f),
        type: f.fileType, bytes: f.size, duration: f.duration, width: f.width, height: f.height }
      wx.getFileSystemManager().readFile({
        filePath: f.tempFilePath, position: 0, length: 16,
        fail: () => done({ ...result, container: 'unknown' }),
        success: r => {
          const head = String.fromCharCode(...new Uint8Array(r.data).slice(0,16))
          const container = /^GIF8[79]a/.test(head) ? 'gif' : head.slice(4,8)==='ftyp' ?
            'iso-bmff' : head.startsWith('\xff\xd8') ? 'jpeg' : 'other'
          const finish = data => done({ ...result, container, ...data })
          if (f.fileType==='video') wx.getVideoInfo({src:f.tempFilePath,
            success: v => finish({ orientation:v.orientation, videoDuration:v.duration }),
            fail: () => finish({ videoInfoFailed:true })})
          else wx.getImageInfo({src:f.tempFilePath,
            success: v => finish({ orientation:v.orientation, imageType:v.type }),
            fail: () => finish({ imageInfoFailed:true })})
        }
      })
    }
  })
}
