/* BISA client-side media optimizer. Images are resized/re-encoded; oversized videos are re-recorded in-browser. */
(()=>{"use strict";
 const MB=1024*1024;
 const extName=n=>String(n||"media").replace(/\.[^.]+$/,"");
 async function image(file,limitMB=5){
  const limit=limitMB*MB;if(file.size<=limit)return file;
  if(!file.type.startsWith("image/"))throw Error("Please choose an image file.");
  let bitmap;try{bitmap=await createImageBitmap(file);}catch{throw Error("This image format cannot be compressed by this browser. Please convert it to JPEG, PNG or WebP and try again.");}
  try{
   const scale=Math.min(1,2560/Math.max(bitmap.width,bitmap.height));let w=Math.max(1,Math.round(bitmap.width*scale)),h=Math.max(1,Math.round(bitmap.height*scale));
   const canvas=document.createElement("canvas"),ctx=canvas.getContext("2d",{alpha:true});let blob=null;
   for(let pass=0;pass<10;pass++){
    canvas.width=w;canvas.height=h;ctx.clearRect(0,0,w,h);ctx.drawImage(bitmap,0,0,w,h);
    const quality=[.86,.78,.70,.62,.54,.46,.40,.35,.30,.25][pass];
    blob=await new Promise(resolve=>canvas.toBlob(resolve,"image/webp",quality));
    if(blob&&blob.size<=limit)break;
    if(pass===3||pass===6){w=Math.max(480,Math.round(w*.82));h=Math.max(480,Math.round(h*.82));}
   }
   if(!blob||blob.size>limit)throw Error("This image could not be reduced below "+limitMB+" MB. Please choose a smaller image.");
   return new File([blob],extName(file.name)+".webp",{type:"image/webp",lastModified:Date.now()});
  }finally{bitmap.close?.();}
 }
 const videoMeta=file=>new Promise((resolve,reject)=>{const v=document.createElement("video"),url=URL.createObjectURL(file);v.preload="metadata";v.onloadedmetadata=()=>{const d=v.duration;URL.revokeObjectURL(url);resolve(d);};v.onerror=()=>{URL.revokeObjectURL(url);reject(Error("The video could not be opened by this browser."));};v.src=url;});
 async function video(file,limitMB=25,maxSeconds=60,onProgress=()=>{}){
  const limit=limitMB*MB;if(!/^video\/(mp4|webm)$/.test(file.type))throw Error("Choose an MP4 or WebM video.");
  const duration=await videoMeta(file);if(!Number.isFinite(duration)||duration<=0)throw Error("Could not read the video duration.");
  if(duration>maxSeconds)throw Error("Videos must be "+maxSeconds+" seconds or shorter.");
  if(file.size<=limit)return {file,duration};
  if(!window.MediaRecorder||!HTMLCanvasElement.prototype.captureStream)throw Error("This browser cannot compress video automatically. Please use an MP4 or WebM video under "+limitMB+" MB.");
  const url=URL.createObjectURL(file),v=document.createElement("video");v.preload="auto";v.playsInline=true;v.volume=0;v.src=url;
  await new Promise((resolve,reject)=>{v.onloadedmetadata=resolve;v.onerror=()=>reject(Error("Could not load this video for compression."));});
  const maxW=1280,scale=Math.min(1,maxW/(v.videoWidth||maxW));const canvas=document.createElement("canvas");canvas.width=Math.max(2,Math.round((v.videoWidth||1280)*scale/2)*2);canvas.height=Math.max(2,Math.round((v.videoHeight||720)*scale/2)*2);
  const ctx=canvas.getContext("2d");const visual=canvas.captureStream(24);let source;
  try{source=v.captureStream?v.captureStream():v.mozCaptureStream?.();}catch{}
  const tracks=[...visual.getVideoTracks(),...(source?.getAudioTracks?.()||[])];const stream=new MediaStream(tracks);
  const candidates=["video/webm;codecs=vp9,opus","video/webm;codecs=vp8,opus","video/mp4"];
  const mime=candidates.find(t=>MediaRecorder.isTypeSupported(t));if(!mime){URL.revokeObjectURL(url);throw Error("This browser does not support a compatible video compressor. Please upload a smaller MP4 or WebM.");}
  const targetTotal=Math.max(300000,Math.floor((limit*8*.82)/duration));const videoRate=Math.max(200000,targetTotal-96000);
  const recorder=new MediaRecorder(stream,{mimeType:mime,videoBitsPerSecond:videoRate,audioBitsPerSecond:96000});const chunks=[];
  const finished=new Promise((resolve,reject)=>{recorder.ondataavailable=e=>{if(e.data?.size)chunks.push(e.data);};recorder.onerror=()=>reject(Error("Video compression failed. Please try a shorter or smaller video."));recorder.onstop=()=>resolve();});
  let raf=0;const draw=()=>{if(v.ended||v.paused)return;ctx.drawImage(v,0,0,canvas.width,canvas.height);raf=requestAnimationFrame(draw);};
  try{
   recorder.start(1000);await v.play();draw();onProgress("Compressing video in your browser… keep this tab open.");
   await new Promise(resolve=>{v.onended=resolve;v.onerror=resolve;});
   cancelAnimationFrame(raf);if(recorder.state!=="inactive")recorder.stop();await finished;
   const outType=recorder.mimeType.startsWith("video/mp4")?"video/mp4":"video/webm";const blob=new Blob(chunks,{type:outType});
   if(blob.size>limit)throw Error("The video is still larger than "+limitMB+" MB after compression. Please use a shorter or lower-resolution video.");
   const suffix=outType==="video/mp4"?".mp4":".webm";return {file:new File([blob],extName(file.name)+suffix,{type:outType,lastModified:Date.now()}),duration};
  }finally{cancelAnimationFrame(raf);tracks.forEach(t=>t.stop());URL.revokeObjectURL(url);v.pause();v.removeAttribute("src");}
 }
 window.BISAMedia={image,video};
})();