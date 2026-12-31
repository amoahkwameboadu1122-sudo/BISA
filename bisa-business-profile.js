(()=> {
 const db=window.supabaseClient,$=s=>document.querySelector(s),$$=(s,r=document)=>[...r.querySelectorAll(s)];
 const esc=v=>String(v??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
 let user=null,businesses=[],editing=null;
 const say=(m,bad=false)=>{const e=$("#owner-business-feedback");if(e){e.textContent=m;e.className="feedback"+(bad?" error":"");}};
 async function load(){
  if(!user)return;
  const {data,error}=await db.from("businesses").select("*").eq("owner_id",user.id).order("created_at",{ascending:false});
  const host=$("#owner-business-list");if(error){host.textContent=error.message;return;}
  businesses=data||[];
  const req=await db.from("business_update_requests").select("business_id,status,submitted_at").eq("owner_id",user.id).eq("status","pending");
  const pending=new Set((req.data||[]).map(x=>x.business_id));
  host.innerHTML=businesses.length?businesses.map(b=>'<article class="owner-business-card"><strong>'+esc(b.name)+'</strong> <span class="status '+esc(b.status)+'">'+esc(b.status)+'</span>'+(pending.has(b.id)?'<p class="pending-note">Your profile changes are awaiting BISA approval. The current approved listing remains visible.</p>':'')+'<p class="small-text muted">'+esc(b.category)+' · '+esc(b.location)+'</p><button class="button secondary small" data-owner-edit="'+b.id+'" '+(pending.has(b.id)?'disabled title="An update is already awaiting review"':'')+'>Edit business profile</button></article>').join(""):'<p class="empty">You have not submitted a business yet. <a href="business.html">List your business</a>.</p>';
  $$("[data-owner-edit]",host).forEach(b=>b.onclick=()=>open(businesses.find(x=>x.id===b.dataset.ownerEdit)));
 }
 async function open(b){
  if(!b)return;editing=b;$("#owner-business-id").value=b.id;const {data:privateContact}=await db.from("business_private_contacts").select("phone").eq("business_id",b.id).maybeSingle();
  const vals={"name":b.name,"category":b.category,"description":b.description,"location":b.location,"phone":privateContact?.phone||"","website":b.website,"hours":b.opening_hours,"price":b.price_range,"area":b.service_area};
  Object.entries(vals).forEach(([k,v])=>$("#owner-business-"+k).value=v||"");
  const socials=Array.isArray(b.social_links)?b.social_links:Object.values(b.social_links||{});
  $("#owner-business-socials").value=socials.join("\n");
  $("#owner-business-current-images").innerHTML=(b.image_urls||[]).map((u,i)=>'<span class="owner-current-image"><img src="'+esc(u)+'" alt="Business photo '+(i+1)+'"><label><input type="checkbox" data-keep-image="'+i+'" checked> Keep</label></span>').join("")||'<span class="muted small-text">No images yet.</span>';
  const videos=await Promise.all((Array.isArray(b.media_urls)?b.media_urls:[]).map(async(m,i)=>{
   if(!m?.path)return "";
   const {data,error}=await db.storage.from("bisa-business-videos").createSignedUrl(m.path,3600);
   if(error)return '<span class="muted small-text">Video preview unavailable.</span>';
   return '<span class="owner-current-image"><video src="'+esc(data.signedUrl)+'" controls muted playsinline preload="metadata"></video><label><input type="checkbox" data-keep-media="'+i+'" checked> Keep video</label></span>';
  }));
  $("#owner-business-current-media").innerHTML=videos.join("")||'<span class="muted small-text">No videos yet.</span>';
  $("#owner-business-images").value="";$("#owner-business-videos").value="";
  $("#owner-business-editor").classList.remove("hidden");$("#owner-business-editor").scrollIntoView({behavior:"smooth",block:"start"});
 }
 async function uploadImages(files){
  const urls=[];for(const original of files){
   if(!original.type.startsWith("image/"))throw Error("Choose image files only.");
   const file=await window.BISAMedia.image(original,5),path="businesses/"+user.id+"/"+crypto.randomUUID()+"-"+file.name.replace(/[^a-zA-Z0-9._-]/g,"-");
   const {error}=await db.storage.from("bisa-media").upload(path,file,{cacheControl:"3600",upsert:false,contentType:file.type});if(error)throw error;
   urls.push(db.storage.from("bisa-media").getPublicUrl(path).data.publicUrl);
  }return urls;
 }
 async function uploadVideos(files){
  const media=[];for(const original of files){
   const result=await window.BISAMedia.video(original,25,60,msg=>say(msg)),file=result.file,ext=file.type==="video/mp4"?"mp4":"webm",path=user.id+"/"+crypto.randomUUID()+"."+ext;
   const {error}=await db.storage.from("bisa-business-videos").upload(path,file,{cacheControl:"3600",upsert:false,contentType:file.type});if(error)throw error;
   media.push({path,type:"video",duration:Math.round(result.duration||0)});
  }return media;
 }
 function bind(){
  const form=$("#owner-business-form");if(!form)return;
  $("#owner-business-cancel").onclick=()=>$("#owner-business-editor").classList.add("hidden");
  form.onsubmit=async e=>{
   e.preventDefault();const btn=$('button[type="submit"]',form);btn.disabled=true;
   try{
    const keep=[...$$("[data-keep-image]")].filter(x=>x.checked).map(x=>editing.image_urls[+x.dataset.keepImage]);
    const keepMedia=[...$$("[data-keep-media]")].filter(x=>x.checked).map(x=>editing.media_urls[+x.dataset.keepMedia]);
    const added=await uploadImages($("#owner-business-images").files||[]),addedVideos=await uploadVideos($("#owner-business-videos").files||[]);
    const socials=$("#owner-business-socials").value.split(/\n/).map(x=>x.trim()).filter(Boolean);
    const changes={name:$("#owner-business-name").value.trim(),category:$("#owner-business-category").value.trim(),description:$("#owner-business-description").value.trim(),location:$("#owner-business-location").value.trim(),website:$("#owner-business-website").value.trim(),opening_hours:$("#owner-business-hours").value.trim(),price_range:$("#owner-business-price").value.trim(),service_area:$("#owner-business-area").value.trim(),social_links:socials,image_urls:[...keep,...added],media_urls:[...keepMedia,...addedVideos]};
    const {error}=await db.rpc("submit_bisa_business_update",{p_business_id:editing.id,p_changes:changes});if(error)throw error;const {error:phoneError}=await db.from("business_private_contacts").update({phone:$("#owner-business-phone").value.trim()}).eq("business_id",editing.id);if(phoneError)throw phoneError;
    say("Your changes, including any videos, have been submitted to BISA for approval. Your current approved listing remains visible until the update is approved.");
    form.reset();$("#owner-business-editor").classList.add("hidden");await load();
   }catch(err){say(err.message||"Could not submit your changes.",true);}finally{btn.disabled=false;}
  };
 }
 async function init(){bind();const {data:{user:u}}=await db.auth.getUser();user=u;if(user)await load();}
 document.addEventListener("DOMContentLoaded",init);
 db.auth.onAuthStateChange((_e,s)=>{user=s?.user||null;if(user)load();});
})();