const N=require('./notebook');
const {createStorage}=require('./wx-storage');
function openRepository(wx){const db=createStorage(wx,{namespace:'moments-product-v1',validate:N.validate,references:N.references});return {get:()=>db.get()||N.empty(),commit:db.commit,importImage:db.importImage,assetPath:db.assetPath,recovered:db.recovered};}
module.exports={openRepository};