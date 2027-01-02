/* Store editor: every read and write is checked against the signed-in admin's area. */
(()=>{'use strict';
const el=(tag,text,cls)=>{const n=document.createElement(tag);if(text!=null)n.textContent=text;if(cls)n.className=cls;return n;};
const button=(text,fn,cls='secondary')=>{const b=el('button',text,cls);b.type='button';b.onclick=fn;return b;};
function field(host,label,name,type='text',value=''){const l=el('label',label),n=el(type==='textarea'?'textarea':type==='select'?'select':'input');n.name=name;if(n.tagName==='INPUT')n.type=type;n.value=value??'';l.append(n);host.append(l);return n;}
function section(host,title){const d=el('details',null,'store-editor-section');d.append(el('summary',title));const grid=el('div',null,'form-grid');d.append(grid);host.append(d);return grid;}
function lock(form,on){for(const n of form.elements)n.disabled=on;}
let generation=0,current;
async function open(store,api){
 const ticket=++generation;if(current?.isConnected)current.close();
 const d=el('dialog',null,'store-editor');current=d;d.dataset.adminNative='';d.setAttribute('aria-label','Edit store · '+store.name);
 const head=el('header',null,'dialog-header'),title=el('h2',store.name),close=button('×',()=>d.close(),'icon-button');close.setAttribute('aria-label','Close store editor');head.append(title,close);
 const body=el('div',null,'dialog-body'),note=el('p','Loading store settings…','muted');note.setAttribute('role','status');body.append(note);d.append(head,body);document.body.append(d);
 let busy=false;d.oncancel=e=>{if(busy)e.preventDefault();};d.onclose=()=>{if(current===d)++generation;d.querySelectorAll('input[type=password]').forEach(n=>n.value='');d.remove();if(current===d)current=null;};d.showModal();
 try{
  const [row,logins]=await Promise.all([api.rpc('swift_admin_store_editor',{p_category:store.category}),api.rpc('swift_admin_store_logins',{p_category:store.category}),window.SwiftStoreCategories?.refresh()]);
  if(ticket!==generation||!d.open)return;body.replaceChildren();
  body.append(el('p',api.access.role==='owner'?'Manage this store’s details and merchant login.':'Changes apply to this store in your assigned service area.','muted'));
  const form=el('form'),grid=el('div',null,'form-grid');form.append(grid);body.append(form);
  const name=field(grid,'Store name','name','text',row.display_name||row.name);name.required=true;name.maxLength=120;
  const type=field(grid,'Store category','business_type','select');for(const c of window.SwiftStoreCategories?.list||[])type.add(new Option(c.name,c.name));if(![...type.options].some(o=>o.value===row.business_type))type.add(new Option(row.business_type,row.business_type));type.value=row.business_type;
  const area=field(grid,'Service area','zone_id','select');for(const z of api.zones)area.add(new Option(z.name,z.id));area.value=row.zone_id;if(api.access.role!=='owner')area.disabled=true;
  const status=field(grid,'Listing','status','select');status.add(new Option('Published','live'));status.add(new Option('Paused','paused'));if(!['live','paused'].includes(row.status))status.add(new Option(row.status,row.status));status.value=row.status;
  const phone=field(grid,'Store phone','phone','tel',row.phone);phone.maxLength=30;const address=field(grid,'Pickup address','address','text',row.address);address.maxLength=300;
  const description=field(grid,'About this store','description','textarea',row.description);description.maxLength=4000;description.parentElement.className='full';
  const lat=field(grid,'Pickup latitude','latitude','number',row.latitude),lng=field(grid,'Pickup longitude','longitude','number',row.longitude);lat.step=lng.step='any';lat.min='-90';lat.max='90';lng.min='-180';lng.max='180';
  const tags=field(grid,'Store labels · separate with commas','tags','text',(row.tags||[]).join(', '));tags.parentElement.className='full';
  const art=section(form,'Profile image & store banner');let images={},imagePending=0;
  const bannerType=field(art,'Banner shows','cover_media_type','select');bannerType.add(new Option('Image','image'));bannerType.add(new Option('Video link','video'));bannerType.value=row.cover_media_type||'image';
  const bannerVideo=field(art,'Direct video link','cover_video','url',row.cover_video);bannerVideo.maxLength=2048;bannerVideo.placeholder='https://your-host.com/banner.mp4';
  const videoHelp=el('p','Use a public HTTPS MP4 (H.264 recommended) or WebM link, not a YouTube or Instagram page. Keep it under 8 MB, 30 seconds and 1080p. Keep a cover image as the fallback.','muted');videoHelp.className+=' full';art.append(videoHelp);
  const bannerFields=()=>{bannerVideo.parentElement.hidden=bannerType.value!=='video';videoHelp.hidden=bannerType.value!=='video';bannerVideo.required=bannerType.value==='video';};bannerType.onchange=bannerFields;bannerFields();
  for(const [key,label,max,size]of [['logo','Profile image',200000,360],['cover_image','Cover image',1300000,1600]]){
   const wrap=el('div',null,'store-editor-art'),preview=el('img');preview.alt=label;preview.hidden=!row[key];if(row[key])preview.src=row[key];wrap.append(preview);art.append(wrap);
   const file=field(wrap,label,key,'file');file.accept='image/png,image/jpeg,image/webp';let seq=0;
   file.onchange=async()=>{const id=++seq;if(!file.files[0])return;imagePending++;save.disabled=true;try{const data=await api.image(file.files[0],size,max);if(id!==seq||!d.open)return;images[key]=data;preview.src=data;preview.hidden=false;message.textContent='Image ready. Save store to publish it.';}catch(e){message.textContent=e.message;}finally{imagePending--;save.disabled=imagePending>0||busy;}};
   wrap.append(button('Remove image',()=>{++seq;images[key]=null;preview.hidden=true;file.value='';}));
  }
  const hours=section(form,'Opening hours · Belize time'),auto=field(hours,'Use automatic opening hours','auto_close','checkbox');auto.checked=!!row.auto_close;
  const mode=field(hours,'Schedule','schedule_mode','select');mode.add(new Option('Same hours every day','daily'));mode.add(new Option('Different hours by day','weekly'));mode.value=row.weekly_hours?'weekly':'daily';
  const opens=field(hours,'Daily opening time','opens_at','time',row.opens_at?.slice(0,5)),closes=field(hours,'Daily closing time','closes_at','time',row.closes_at?.slice(0,5));
  const days=el('div',null,'store-editor-days');days.classList.add('full');hours.append(days);const weekly=[];
  ['Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday'].forEach((label,i)=>{const line=el('div',null,'store-editor-day'),v=row.weekly_hours?.[i+1],closed=field(line,label+' closed','closed_'+i,'checkbox');closed.checked=v?!!v.closed:false;const o=field(line,'Opens','open_'+i,'time',v?.open||row.opens_at?.slice(0,5)||'08:00'),c=field(line,'Closes','close_'+i,'time',v?.close||row.closes_at?.slice(0,5)||'17:00');closed.onchange=()=>{o.disabled=c.disabled=closed.checked;};closed.onchange();days.append(line);weekly.push({closed,o,c});});
  const schedule=()=>{days.hidden=mode.value!=='weekly';opens.parentElement.hidden=closes.parentElement.hidden=mode.value==='weekly';};mode.onchange=schedule;schedule();
  const isOpen=field(hours,'Current availability','is_open','select');isOpen.add(new Option('Open','yes'));isOpen.add(new Option('Closed','no'));isOpen.value=row.is_open||'no';
  const message=el('p',null,'store-editor-message');message.setAttribute('role','status');const foot=el('div',null,'store-editor-actions'),save=el('button','Save store','primary');save.type='submit';foot.append(save);form.append(message,foot);
  form.onsubmit=async e=>{e.preventDefault();if(busy||imagePending)return;if(!!lat.value!==!!lng.value){message.textContent='Enter both pickup coordinates or leave both empty.';return;}
   let videoLink=bannerVideo.value.trim();if(videoLink){try{const u=new URL(videoLink);if(u.protocol!=='https:'||u.username||u.password||!/^https:\/\/[a-z0-9][a-z0-9.-]+(?::443)?\//i.test(u.href)||!/\.(mp4|webm)$/i.test(u.pathname)||u.hash)throw Error();videoLink=u.href;}catch{message.textContent='Paste a direct, public HTTPS .mp4 or .webm video link.';return;}}
   if(bannerType.value==='video'&&(!videoLink||!(Object.hasOwn(images,'cover_image')?images.cover_image:row.cover_image))){message.textContent='Add a video link and a fallback cover image before saving.';return;}
   const h={};for(let i=0;i<7;i++){const v=weekly[i];if(mode.value==='weekly'&&!v.closed.checked&&(!v.o.value||!v.c.value||v.o.value===v.c.value)){message.textContent='Check the opening and closing time for each day.';return;}h[i+1]={closed:v.closed.checked,open:v.o.value,close:v.c.value};}
   if(mode.value==='daily'&&(!!opens.value!==!!closes.value||opens.value&&opens.value===closes.value)){message.textContent='Set different opening and closing times, or clear both.';return;}
   busy=true;close.disabled=true;lock(form,true);message.textContent='Saving store…';
   try{const payload={version:row.updated_at,name:name.value.trim(),business_type:type.value,phone:phone.value.trim()||null,address:address.value.trim()||null,description:description.value.trim()||null,latitude:lat.value?Number(lat.value):null,longitude:lng.value?Number(lng.value):null,tags:tags.value.split(',').map(s=>s.trim()).filter(Boolean),auto_close:auto.checked,weekly_hours:mode.value==='weekly'?h:null,opens_at:mode.value==='daily'?opens.value||null:null,closes_at:mode.value==='daily'?closes.value||null:null,...images};if(area.value!==row.zone_id)payload.zone_id=area.value;if(status.value!==row.status)payload.status=status.value;if(isOpen.value!==row.is_open)payload.is_open=isOpen.value;
    payload.cover_media_type=bannerType.value;payload.cover_video=videoLink||null;
    const result=await api.rpc('swift_admin_store_editor',{p_category:store.category,p_data:payload});if(!d.open)return;Object.assign(row,result);isOpen.value=row.is_open||'no';status.value=row.status;images={};title.textContent=row.display_name||row.name;window.SwiftAdminNative?.clear();await api.refresh(true);message.textContent='Store saved.';
   }catch(e){if(d.open)message.textContent=e.message||'Could not save this store.';}finally{busy=false;if(d.open){close.disabled=false;lock(form,false);area.disabled=api.access.role!=='owner';for(const v of weekly)v.closed.onchange();}}
  };
  const login=el('section',null,'store-editor-login');login.append(el('h3','Merchant login'),el('p','Set a new password when needed. Existing passwords are never shown. Changing a shared login affects every store linked to it.','muted'));body.append(login);
  const loginForm=el('form'),loginGrid=el('div',null,'form-grid'),account=field(loginGrid,'Store login','account','select');
  for(const l of logins)account.add(new Option(l.email+(l.shared_stores>1?' · shared login':''),l.user_id));if(!logins.length){account.add(new Option('Create a merchant login',''));account.disabled=true;}
  const email=field(loginGrid,'Login email','email','email'),pass=field(loginGrid,logins.length?'New password · leave blank to keep it':'New password','password','password');email.required=true;email.maxLength=254;email.autocomplete='off';pass.autocomplete='new-password';pass.minLength=10;pass.maxLength=128;pass.required=!logins.length;
  const populate=()=>{email.value=logins.find(l=>l.user_id===account.value)?.email||'';pass.value='';};account.onchange=populate;populate();
  const loginMessage=el('p',null,'store-editor-message');loginMessage.setAttribute('role','status');const loginSave=el('button',logins.length?'Update merchant login':'Create merchant login','primary');loginSave.type='submit';loginForm.append(loginGrid,loginMessage,loginSave);login.append(loginForm);let request=crypto.randomUUID();
  loginForm.onsubmit=async e=>{e.preventDefault();if(busy)return;const selected=logins.find(l=>l.user_id===account.value);busy=true;close.disabled=true;lock(form,true);lock(loginForm,true);loginMessage.textContent='Saving merchant login…';
   try{const result=await api.db.functions.invoke('admin-store-login',{body:{category:store.category,user_id:selected?.user_id||null,expected_email:selected?.email||null,email:email.value.trim(),password:pass.value,request_id:request}});if(result.error){let msg=result.error.message;try{msg=(await result.error.context.json()).error||msg;}catch{}throw Error(msg);}if(result.data?.error)throw Error(result.data.error);pass.value='';request=crypto.randomUUID();const updated=await api.rpc('swift_admin_store_logins',{p_category:store.category});logins.splice(0,logins.length,...updated);account.replaceChildren(...logins.map(l=>new Option(l.email,l.user_id)));account.value=selected?.user_id||logins[0]?.user_id||'';populate();pass.required=false;loginSave.textContent='Update merchant login';loginMessage.textContent='Merchant login saved. Use the new email and password at merchant sign-in.';
   }catch(e){loginMessage.textContent=e.message||'Could not update this login.';}finally{pass.value='';busy=false;if(d.open){close.disabled=false;lock(form,false);area.disabled=api.access.role!=='owner';for(const v of weekly)v.closed.onchange();lock(loginForm,false);account.disabled=!logins.length;}}
  };
 }catch(e){if(d.open)note.textContent=e.message||'Could not load store settings.';}
}
window.SwiftAdminStoreEditor={open,clear(){generation++;current?.close();}};
})();


