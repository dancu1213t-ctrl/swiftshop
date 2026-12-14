/* Public map decorations only; order and GPS authorization remain in their existing APIs. */
(()=>{'use strict';
const client=()=>{try{return typeof customerDataClient!=='undefined'?customerDataClient:null;}catch{return null;}};
window.SwiftMapHost={
 get client(){return client();},actor:()=>'',async rpc(name,args={}){
  const db=client();if(!db)throw Error('Map service is starting.');
  let endpoint,params;
  if(name==='swift_map_features'){endpoint='swift_customer_map_features';params={p_revision:args.p_revision??null};}
  else if(name==='swift_map_icons'){endpoint='swift_customer_map_icons';params={p_hashes:args.p_hashes||[]};}
  else throw Error('Unsupported public map request');
  const result=await db.rpc(endpoint,params).abortSignal(AbortSignal.timeout(12000));
  if(result.error)throw Error('Map decorations could not refresh');return result.data;
 }
};
})();
