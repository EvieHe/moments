const snapshots=require('./snapshot');
function createStorage(wx,options={}){
 const open=options.validate?snapshots.forValidator(options.validate).open:snapshots.open;
 const fs=wx.getFileSystemManager(),root=wx.env.USER_DATA_PATH+'/'+(options.namespace||'moments-spike-v1');
 function exists(path){try{fs.accessSync(path);return true;}catch(e){if(/no such file|not exist|ENOENT/i.test(String(e.errMsg||e.message||e)))return false;throw e;}}
 for(const dir of [root,root+'/media'])if(!exists(dir))fs.mkdirSync(dir,true);
 function filename(i){return root+'/scene-'+i+'.json';}
 const db=open({read(i){const path=filename(i);return exists(path)?fs.readFileSync(path,'utf8'):null;},write(i,raw){fs.writeFileSync(filename(i),raw,'utf8');}});
 function assetPath(id){if(!/^m_[a-f0-9]{32}_(jpg|png|webp|gif|bmp|heic)$/.test(id))throw Error('invalid local asset id');return root+'/media/'+id+'.'+id.split('_').pop();}
 function info(path){return new Promise((resolve,reject)=>fs.getFileInfo({filePath:path,digestAlgorithm:'md5',success:resolve,fail:reject}));}
 function imageInfo(src){return new Promise((resolve,reject)=>wx.getImageInfo({src,success:resolve,fail:reject}));}
 async function importImage(src){
  const image=await imageInfo(src),source=await info(src);
  const ext=({jpeg:'jpg',jpg:'jpg',png:'png',webp:'webp',gif:'gif',bmp:'bmp',heic:'heic'})[String(image.type).toLowerCase()];
  if(!Number.isFinite(image.width)||!Number.isFinite(image.height)||image.width<=0||image.height<=0||image.width*image.height>40000000||!ext||!source.size||source.size>12*1024*1024||!/^[a-f0-9]{32}$/i.test(source.digest))throw Error('unsupported image or exceeds 12 MiB spike budget');
  const id='m_'+source.digest.toLowerCase()+'_'+ext,dest=assetPath(id);
  if(!exists(dest))fs.copyFileSync(src,dest);
  const copy=await info(dest);if(copy.size!==source.size||copy.digest!==source.digest)throw Error('media copy verification failed; preserve files for recovery');
  return {id,path:dest,width:image.width,height:image.height};
 }
 function verifyRefs(scene){for(const l of (options.references?options.references(scene):scene.layers)){if(l.kind!=='text'&&!exists(assetPath(l.asset)))throw Error('missing asset: '+l.asset);if(l.sourceAsset&&!exists(assetPath(l.sourceAsset)))throw Error('missing original: '+l.sourceAsset);}}
 const current=db.get();if(current)verifyRefs(current);
 return {get:db.get,revision:db.revision,recovered:db.recovered,importImage,assetPath,commit(scene){verifyRefs(scene);return db.commit(scene);},root};
}
module.exports={createStorage};