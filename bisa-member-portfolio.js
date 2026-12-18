(()=>{"use strict";
const db=window.supabaseClient,$=s=>document.querySelector(s),esc=v=>String(v??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const note=(el,msg,bad=false)=>{if(el){el.textContent=msg;el.className="feedback"+(bad?" error":"");}};
const split=v=>String(v||"").split(",").map(x=>x.trim()).filter(Boolean).slice(0,20);
const safeUrl=v=>/^https:\/\//i.test(String(v||"").trim())?String(v).trim():"";
const bucket="bisa-member-portfolio";let editorReady=false;
async function upload(file,userId,kind){
 let ready=file;
 if(file.type.startsWith("image/"))ready=await window.BISAMedia.image(file,5);
 else if(file.type==="video/mp4"||file.type==="video/webm")ready=(await window.BISAMedia.video(file,25,60,msg=>note($("#portfolio-feedback"),msg))).file;
 else throw Error("Use JPG, PNG, WebP, GIF, AVIF, MP4 or WebM files.");
 const clean=ready.name.replace(/[^a-zA-Z0-9._-]/g,"-");
 const path=userId+"/"+kind+"-"+Date.now()+"-"+Math.random().toString(36).slice(2,8)+"-"+clean;
 const {error}=await db.storage.from(bucket).upload(path,ready,{upsert:false,contentType:ready.type});
 if(error)throw error;
 return db.storage.from(bucket).getPublicUrl(path).data.publicUrl;
}
function itemCard(p){const cover=p.avatar_url||"";return '<a class="member-card" href="member-profile.html?u='+encodeURIComponent(p.username)+'">'+(cover?'<img src="'+esc(cover)+'" alt="">':'<div class="member-card-avatar">B</div>')+'<div class="member-card-copy"><span class="eyebrow">BISA member</span><h3>'+esc(p.full_name||p.username)+'</h3><p>'+esc(p.headline||"Campus creative · Entrepreneur · Collaborator")+'</p><small>'+esc([p.campus,p.location].filter(Boolean).join(" · "))+'</small><span class="member-card-link">View portfolio →</span></div></a>';}
async function loadDirectory(){const root=$("#member-directory-grid");if(!root)return;const count=$("#member-directory-count"),search=$("#member-directory-search");const {data,error}=await db.from("member_portfolios").select("username,full_name,headline,campus,location,avatar_url,skills").eq("is_published",true).order("updated_at",{ascending:false}).limit(100);if(error){root.innerHTML='<p class="empty">Member portfolios are temporarily unavailable.</p>';if(count)count.textContent="Could not load members right now.";return;}const members=data||[];const render=()=>{const term=(search?.value||"").trim().toLowerCase();const filtered=members.filter(p=>[p.full_name,p.username,p.headline,p.campus,p.location,...(p.skills||[])].filter(Boolean).join(" ").toLowerCase().includes(term));root.innerHTML=filtered.map(itemCard).join("")||'<p class="empty">No matching public portfolios. Try another name or skill.</p>';if(count)count.textContent=term?filtered.length+" members found":members.length+" public members to discover";};search?.addEventListener("input",render);render();}
async function initEditor(){
 const form=$("#member-portfolio-form");if(!form)return;
 const {data:{user}}=await db.auth.getUser();if(!user)return;
 let current=null,avatarUrl=null,items=[];
 const load=async()=>{
  const {data:approved,error}=await db.from("member_portfolios").select("*").eq("id",user.id).maybeSingle();
  if(error){note($("#portfolio-feedback"),error.message,true);return;}
  current=approved;
  const {data:pending,error:pendingError}=await db.from("member_portfolio_requests").select("id,proposed_profile,submitted_at").eq("member_id",user.id).eq("status","pending").order("submitted_at",{ascending:false}).limit(1).maybeSingle();
  if(pendingError){note($("#portfolio-feedback"),pendingError.message,true);return;}
  const data=pending?.proposed_profile||approved;
  const avatar=$("#account-dashboard-avatar");if(avatar&&data?.avatar_url){const img=document.createElement("img");img.src=data.avatar_url;img.alt="Your portfolio profile photo";img.referrerPolicy="no-referrer";avatar.replaceChildren(img);}
  if(data){
   ["username","full_name","headline","bio","campus","location","website","instagram","linkedin","whatsapp"].forEach(k=>{const el=$("#portfolio-"+k);if(el)el.value=data[k]||"";});
   $("#portfolio-skills").value=(data.skills||[]).join(", ");$("#portfolio-services").value=(data.services||[]).join(", ");$("#portfolio-published").checked=!!data.is_published;
   avatarUrl=data.avatar_url||null;items=Array.isArray(data.portfolio_items)?data.portfolio_items:[];renderMedia();
  }
  if(approved?.is_published)$("#portfolio-public-link").innerHTML='<a class="button secondary small" target="_blank" rel="noopener" href="member-profile.html?u='+encodeURIComponent(approved.username)+'">View currently approved public portfolio</a>';
  if(pending)note($("#portfolio-feedback"),"Your latest portfolio submission is awaiting BISA admin/CEO approval. It will not appear publicly until it is approved. You can still edit and resubmit while it is pending.");
  else if(approved)note($("#portfolio-feedback"),"Your approved portfolio is live. Any new edits must be reviewed and approved before the public version changes.");
 };
 const renderMedia=()=>{$("#portfolio-existing-media").innerHTML=items.map((x,i)=>'<label class="portfolio-media-item"><input type="checkbox" checked data-keep-media="'+i+'">'+(x.type==="video"?'<video src="'+esc(x.url)+'" muted></video>':'<img src="'+esc(x.url)+'" alt="">')+'<span>'+esc(x.title||"Portfolio item")+'</span></label>').join("")||'<p class="small-text muted">Your portfolio gallery is empty.</p>';};
 $("#portfolio-avatar")?.addEventListener("change",()=>{const f=$("#portfolio-avatar").files[0];if(f)$("#portfolio-avatar-name").textContent=f.name;});
 form.addEventListener("submit",async e=>{e.preventDefault();const btn=form.querySelector('[type="submit"]');btn.disabled=true;
 try{
  const typedUsername=$("#portfolio-username").value.trim();
  // Be forgiving: quietly turn a chosen display name into a URL-safe username.
  // If it becomes empty, keep the current handle or create one automatically.
  const cleanedUsername=typedUsername.toLowerCase().replace(/[^a-z0-9._-]/g,"").slice(0,30);
  const username=cleanedUsername||current?.username||("member-"+user.id.replace(/-/g,"").slice(0,8));
  const avatarFile=$("#portfolio-avatar").files[0];if(avatarFile)avatarUrl=await upload(avatarFile,user.id,"avatar");
  const kept=items.filter((x,i)=>$('[data-keep-media="'+i+'"]')?.checked);
  const newFiles=[...($("#portfolio-gallery").files||[])];let added=[];
  for(let i=0;i<newFiles.length;i++){const f=newFiles[i];note($("#portfolio-feedback"),"Uploading portfolio media "+(i+1)+" of "+newFiles.length+"…");const url=await upload(f,user.id,"work");added.push({url,type:f.type.startsWith("video/")?"video":"image",title:f.name.replace(/\.[^.]+$/,"")});}
  const payload={id:user.id,username,full_name:$("#portfolio-full_name").value.trim(),headline:$("#portfolio-headline").value.trim(),bio:$("#portfolio-bio").value.trim(),campus:$("#portfolio-campus").value.trim(),location:$("#portfolio-location").value.trim(),avatar_url:avatarUrl||null,skills:split($("#portfolio-skills").value),services:split($("#portfolio-services").value),portfolio_items:[...kept,...added],website:safeUrl($("#portfolio-website").value),instagram:safeUrl($("#portfolio-instagram").value),linkedin:safeUrl($("#portfolio-linkedin").value),whatsapp:$("#portfolio-whatsapp").value.trim()||null,is_published:$("#portfolio-published").checked,updated_at:new Date().toISOString()};
  const {data:requestId,error}=await db.rpc("submit_bisa_member_portfolio",{p_profile:payload});if(error)throw error;
  items=payload.portfolio_items;renderMedia();
  note($("#portfolio-feedback"),"Thank you. Your portfolio has been submitted to the BISA admin/CEO for approval. It will only become visible publicly after it is approved. Any future changes, even a single-field edit, must also be approved before the public version is updated.");
  $("#portfolio-public-link").innerHTML=current?.is_published?'<a class="button secondary small" target="_blank" rel="noopener" href="member-profile.html?u='+encodeURIComponent(current.username)+'">View currently approved public portfolio</a>':"";

 }catch(err){note($("#portfolio-feedback"),err.message||"Could not save your portfolio.",true);}finally{btn.disabled=false;}
 });
 load();
}
async function renderPublic(){const root=$("#member-profile-view");if(!root)return;const u=new URLSearchParams(location.search).get("u");if(!u){root.innerHTML='<p class="empty">No member username was provided.</p>';return;}
 const {data:p,error}=await db.from("member_portfolios").select("*").eq("username",u.toLowerCase()).eq("is_published",true).maybeSingle();
 if(error||!p){root.innerHTML='<p class="empty">This portfolio is unavailable or is not public.</p>';return;}
 document.title=(p.full_name||p.username)+" — BISA Portfolio";
 const socials=[["Website",p.website],["Instagram",p.instagram],["LinkedIn",p.linkedin]].filter(x=>safeUrl(x[1]));
 const gallery=(p.portfolio_items||[]).map(x=>'<article class="portfolio-work">'+(x.type==="video"?'<video src="'+esc(x.url)+'" controls playsinline preload="metadata"></video>':'<img src="'+esc(x.url)+'" alt="'+esc(x.title||"Portfolio work")+'">')+'<p>'+esc(x.title||"")+'</p></article>').join("");
 root.innerHTML='<section class="member-hero">'+(p.avatar_url?'<img class="member-avatar" src="'+esc(p.avatar_url)+'" alt="'+esc(p.full_name)+'">':'<div class="member-avatar member-avatar-fallback">B</div>')+'<div><span class="eyebrow">BISA member portfolio</span><h1>'+esc(p.full_name||p.username)+'</h1><h2>'+esc(p.headline||"")+'</h2><p>'+esc([p.campus,p.location].filter(Boolean).join(" · "))+'</p></div></section><section class="member-profile-section"><h2>About me</h2><p>'+esc(p.bio||"This member has not added an introduction yet.")+'</p></section>'+(p.skills?.length?'<section class="member-profile-section"><h2>Skills & expertise</h2><div class="portfolio-tags">'+p.skills.map(x=>'<span class="tag">'+esc(x)+'</span>').join("")+'</div></section>':"")+(p.services?.length?'<section class="member-profile-section"><h2>Services & interests</h2><div class="portfolio-tags">'+p.services.map(x=>'<span class="tag">'+esc(x)+'</span>').join("")+'</div></section>':"")+'<section class="member-profile-section"><h2>Selected work</h2><div class="portfolio-gallery">'+(gallery||'<p class="muted">No portfolio items have been added yet.</p>')+'</div></section>'+(socials.length?'<section class="member-profile-section"><h2>Find me online</h2><div class="actions">'+socials.map(x=>'<a class="button secondary" href="'+esc(x[1])+'" target="_blank" rel="noopener">'+esc(x[0])+'</a>').join("")+'</div></section>':"")+(p.whatsapp?'<a class="button" href="https://wa.me/'+encodeURIComponent(p.whatsapp.replace(/\D/g,""))+'" target="_blank" rel="noopener">Connect on WhatsApp</a>':"");
}
document.addEventListener("DOMContentLoaded",async()=>{if(!db)return;await initEditor();await loadDirectory();await renderPublic();db.auth.onAuthStateChange((event,session)=>{if(session?.user)setTimeout(initEditor,0);});});
})();