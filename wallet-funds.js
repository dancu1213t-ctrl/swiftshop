/* Add funds opens a request draft; balances change only after confirmed payment. */

(()=>{'use strict';const districts=['Belize','Cayo','Corozal','Orange Walk','Stann Creek','Toledo'];let dialog,opener;

function request(values){const name=String(values.name||'').trim(),raw=String(values.phone||'').replace(/[\s()+.-]/g,''),district=String(values.district||''),amount=String(values.amount||'').trim();if(!name||name.length>100||/[\x00-\x1f]/.test(name))throw Error('Enter your full name.');if(!/^(?:501)?[0-9]{7}$/.test(raw))throw Error('Enter a 7-digit Belize phone number (or +501 followed by 7 digits).');if(!districts.includes(district))throw Error('Choose your district.');if(amount&&(!/^[0-9]+(?:\.[0-9]{1,2})?$/.test(amount)||Number(amount)<=0||Number(amount)>100000))throw Error('Enter a valid amount with up to two decimal places.');const phone=raw.length===7?'501'+raw:raw;const message=['*SwiftPay — Add funds request*','','Name: '+name,'Number to top up: +'+phone,'District: '+district,...(amount?['Amount: BZ$'+Number(amount).toFixed(2)]:[]),'','Please help me add funds to this SwiftPay account. Kindly confirm the payment instructions.'].join('\n');return{message,url:'https://wa.me/5016080205?text='+encodeURIComponent(message)};}

function create(){if(dialog)return;dialog=document.createElement('dialog');dialog.id='swiftAddFundsDialog';dialog.setAttribute('aria-labelledby','fundsTitle');dialog.innerHTML='<header><div><small>SWIFTPAY WALLET</small><h2 id="fundsTitle" tabindex="-1">Add funds</h2></div><button type="button" data-close aria-label="Close Add funds">×</button></header><form><p class="funds-intro">Tell us which account to top up. We’ll help you finish on WhatsApp.</p><label>Full name<input name="name" required maxlength="100" autocomplete="name" placeholder="Your full name"></label><label>Number to top up<input name="phone" type="tel" required maxlength="20" autocomplete="tel" inputmode="tel" placeholder="e.g. 6080205"><small>The phone number registered with SwiftPay.</small></label><div class="funds-pair"><label>District<select name="district" required><option value="">Choose your district</option></select></label><label><span class="funds-field-title">Amount in BZD <small>(optional)</small></span><input name="amount" type="text" inputmode="decimal" maxlength="12" placeholder="0.00"></label></div><p data-error role="status" aria-live="polite"></p><button type="submit" class="funds-continue">Continue in WhatsApp <span aria-hidden="true">↗</span></button><p class="funds-note">Review and send the message in WhatsApp. Your balance updates after payment is confirmed.</p><button type="button" class="funds-track">Track an existing top-up request</button></form>';for(const name of districts)dialog.querySelector('select').append(new Option(name,name));document.body.append(dialog);dialog.querySelector('[data-close]').onclick=()=>dialog.close();dialog.addEventListener('click',e=>{if(e.target===dialog)dialog.close();});dialog.addEventListener('close',()=>{window.SwiftNavigation?.refresh();opener?.focus({preventScroll:true});});dialog.querySelector('.funds-track').onclick=()=>{dialog.close();window.SwiftSupport?.open('topup_request');};let requestId=crypto.randomUUID(),receiptPath='',submitting=false;

const form=dialog.querySelector('form'),amount=form.elements.amount;

amount.required=true;amount.previousElementSibling.innerHTML='Amount in BZD';

form.querySelector('.funds-intro').textContent='Upload your bank transfer screenshot. SwiftShop reviews your payment before adding funds to your own wallet.';const help=document.createElement('a');help.className='funds-bank-help';help.textContent='Get bank transfer details on WhatsApp';help.href='https://wa.me/5016080205?text='+encodeURIComponent('Hi SwiftShop, please send the bank transfer details for a SwiftPay top-up.');help.target='_blank';help.rel='noopener noreferrer';form.querySelector('.funds-intro').after(help);

const reference=document.createElement('label');reference.textContent='Bank transfer reference';const ref=document.createElement('input');ref.name='bank_reference';ref.required=true;ref.minLength=3;ref.maxLength=100;reference.append(ref);

const proof=document.createElement('label');proof.textContent='Bank transfer screenshot';const file=document.createElement('input');file.type='file';file.name='receipt';file.accept='image/jpeg,image/png,image/webp';file.required=true;proof.append(file);const hint=document.createElement('small');hint.textContent='JPG, PNG or WebP · up to 5 MB. Only you and SwiftShop administrators can view it.';proof.append(hint);

form.querySelector('[data-error]').before(reference,proof);

const submit=form.querySelector('[type=submit]');submit.textContent='Send top-up request';

const next=document.createElement('a');next.className='funds-whatsapp';next.textContent='Continue in WhatsApp';next.target='_blank';next.rel='noopener noreferrer';next.hidden=true;submit.after(next);

form.querySelector('.funds-note').textContent='An uploaded screenshot is not confirmation of payment. Your balance updates only after approval.';

let historyTimer;const history=document.createElement('section');history.className='funds-history';form.append(history);

async function loadHistory(){const client=typeof customerDataClient!=='undefined'?customerDataClient:null;if(!client)return;try{const r=await client.from('swiftpay_topups').select('id,amount_cents,status,created_at,note').order('created_at',{ascending:false}).limit(10);if(r.error)throw r.error;history.replaceChildren();const title=document.createElement('h3');title.textContent='Your top-up requests';history.append(title);for(const row of r.data||[]){const item=document.createElement('p');item.textContent='BZ$'+(row.amount_cents/100).toFixed(2)+' · '+row.status+' · '+new Date(row.created_at).toLocaleDateString()+(row.note?' · '+row.note:'');history.append(item);}}catch{history.textContent='Open Add funds again to refresh your request status.';}}

dialog.addEventListener('cancel',event=>{if(submitting)event.preventDefault();});

dialog.querySelector('[data-close]').onclick=()=>{if(!submitting)dialog.close();};

dialog.addEventListener('click',event=>{if(event.target===dialog&&submitting){event.preventDefault();event.stopImmediatePropagation();}},true);

form.elements.phone.readOnly=true;form.elements.phone.parentElement.firstChild.textContent='Your contact number';form.elements.phone.parentElement.querySelector('small').textContent='Funds are added only to your signed-in SwiftPay wallet.';

dialog.addEventListener('close',()=>{clearInterval(historyTimer);window.SwiftPay?.refresh();});
form.querySelector('.funds-track').textContent='Refresh top-up requests';form.querySelector('.funds-track').onclick=loadHistory;
dialog._resetFunds=()=>{clearInterval(historyTimer);historyTimer=setInterval(()=>{if(dialog.open&&!document.hidden&&!submitting)loadHistory();},15000);requestId=crypto.randomUUID();receiptPath='';next.hidden=true;submit.hidden=false;submit.textContent='Send top-up request';loadHistory();};

form.onsubmit=async event=>{event.preventDefault();if(submitting)return;const error=dialog.querySelector('[data-error]');

try{const values=Object.fromEntries(new FormData(form)),draft=request(values);if(!values.amount)throw Error('Enter an amount.');const cents=Math.round(Number(values.amount)*100);if(cents<100)throw Error('The minimum top-up is BZ$1.00.');const image=file.files[0];if(!receiptPath&&(!image||!['image/png','image/jpeg','image/webp'].includes(image.type)||image.size>5242880||!image.size))throw Error('Choose a JPG, PNG or WebP screenshot up to 5 MB.');

const client=typeof customerDataClient!=='undefined'?customerDataClient:null;if(!client)throw Error('Sign in to continue.');submitting=true;for(const input of form.querySelectorAll('input,select,button'))input.disabled=true;submit.textContent='Sending…';const identity=await client.auth.getUser();if(identity.error||!identity.data.user)throw Error('Sign in to continue.');submitting=true;for(const input of form.querySelectorAll('input,select,button'))input.disabled=true;submit.textContent='Sending…';error.textContent='';

if(!receiptPath){const ext={'image/jpeg':'jpg','image/png':'png','image/webp':'webp'}[image.type],path=identity.data.user.id+'/'+requestId+'/receipt.'+ext;const upload=await client.storage.from('swiftpay-receipts').upload(path,image,{contentType:image.type,upsert:false});if(upload.error)throw upload.error;receiptPath=path;}

const result=await client.rpc('swiftpay_topup_submit',{p_id:requestId,p_name:values.name,p_district:values.district,p_amount_cents:cents,p_bank_reference:values.bank_reference,p_receipt_path:receiptPath}).abortSignal(AbortSignal.timeout(20000));if(result.error)throw result.error;

next.href=draft.url+'&source=swiftpay';const wa=new URL(draft.url);wa.searchParams.set('text',draft.message+'\n\nRequest: '+requestId+'\nBank transfer reference: '+values.bank_reference+'\nScreenshot uploaded securely in SwiftShop. Awaiting approval.');next.href=wa.href;next.hidden=false;submit.hidden=true;error.textContent='Request received · awaiting payment review. You may continue in WhatsApp below.';await loadHistory();

}catch(err){error.textContent=err.message||'Could not submit. Please retry; the same reference will be reused.';}finally{submitting=false;for(const input of form.querySelectorAll('input,select,button'))input.disabled=false;submit.textContent='Send top-up request';}

};}

function open(){create();const form=dialog.querySelector('form');form.reset();form.elements.name.value=localStorage.getItem('userName')||'';const phone=localStorage.getItem('contactPhone')||localStorage.getItem('userPhone')||'';if(/^(?:\+?501)?[0-9]{7}$/.test(phone.replace(/[\s()-]/g,'')))form.elements.phone.value=phone;const regions=window.SwiftRegions,zone=regions?.zones?.find(z=>z.id===regions.zone),district=regions?.districts?.find(d=>d.id===zone?.district_id)?.name;form.elements.district.value=districts.find(d=>d.toLowerCase()===String(district||'').toLowerCase())||(regions?.zone==='orange-walk'?'Orange Walk':'');dialog.querySelector('[data-error]').textContent='';dialog._resetFunds?.();opener=document.getElementById('swiftAddFundsButton');dialog.inert=false;if(!dialog.open)dialog.showModal();dialog.querySelector('form').scrollTop=0;dialog.querySelector('h2').focus({preventScroll:true});window.SwiftNavigation?.refresh();}

function mount(){const section=document.querySelector('#swiftPayPage .swiftpay-recharge');if(!section||document.getElementById('swiftAddFundsButton'))return;const old=section.closest('details.sp-add-funds');if(old){old.before(section);old.remove();}const button=document.createElement('button');button.id='swiftAddFundsButton';button.type='button';button.setAttribute('aria-haspopup','dialog');button.innerHTML='<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" aria-hidden="true"><path d="M4 5h15v15H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h13v2"/><path d="M14 10h7v6h-7z"/></svg><span>Add funds</span><span aria-hidden="true">↗</span>';button.onclick=open;section.before(button);section.hidden=true;}

window.SwiftWalletFunds={open,buildRequest:request};if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',mount);else mount();})();

