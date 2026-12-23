'use strict';
const $=id=>document.getElementById(id);
const langs=[
['en','English','eng','en-US'],['es','Spanish','spa','es-ES'],['fr','French','fra','fr-FR'],['de','German','deu','de-DE'],['it','Italian','ita','it-IT'],['pt','Portuguese','por','pt-BR'],['zh-CN','Chinese (Simplified)','chi_sim','zh-CN'],['zh-TW','Chinese (Traditional)','chi_tra','zh-TW'],['ja','Japanese','jpn','ja-JP'],['ko','Korean','kor','ko-KR'],['ar','Arabic','ara','ar-SA'],['hi','Hindi','hin','hi-IN'],['ru','Russian','rus','ru-RU'],['uk','Ukrainian','ukr','uk-UA'],['nl','Dutch','nld','nl-NL'],['pl','Polish','pol','pl-PL'],['tr','Turkish','tur','tr-TR'],['vi','Vietnamese','vie','vi-VN'],['th','Thai','tha','th-TH'],['id','Indonesian','ind','id-ID'],['sv','Swedish','swe','sv-SE'],['da','Danish','dan','da-DK'],['no','Norwegian','nor','nb-NO'],['fi','Finnish','fin','fi-FI'],['el','Greek','ell','el-GR'],['he','Hebrew','heb','he-IL'],['ro','Romanian','ron','ro-RO'],['cs','Czech','ces','cs-CZ'],['hu','Hungarian','hun','hu-HU'],['bn','Bengali','ben','bn-BD'],['ta','Tamil','tam','ta-IN'],['te','Telugu','tel','te-IN'],['ur','Urdu','urd','ur-PK'],['fa','Persian','fas','fa-IR'],['sw','Swahili','swa','sw-KE'],['ms','Malay','msa','ms-MY'],['fil','Filipino','fil','fil-PH'],['sk','Slovak','slk','sk-SK'],['bg','Bulgarian','bul','bg-BG'],['hr','Croatian','hrv','hr-HR'],['sr','Serbian','srp','sr-RS'],['et','Estonian','est','et-EE'],['lt','Lithuanian','lit','lt-LT'],['lv','Latvian','lav','lv-LV']];
const language=code=>langs.find(l=>l[0]===code)||langs[0];
for(const id of ['source','target'])for(const l of langs){const o=new Option(l[1],l[0]);$(id).add(o);}
$('source').insertBefore(new Option('Auto-detect','auto'),$('source').firstChild);
$('target').value='en';$('source').value='auto';
let detectedLanguage=null;
const scriptTests=[['ja',/[\u3040-\u30ff]/u],['ko',/[\uac00-\ud7af]/u],['zh-CN',/[\u3400-\u9fff]/u],['ar',/[\u0600-\u06ff]/u],['hi',/[\u0900-\u097f]/u],['ru',/[\u0400-\u04ff]/u],['el',/[\u0370-\u03ff]/u],['he',/[\u0590-\u05ff]/u],['th',/[\u0e00-\u0e7f]/u],['bn',/[\u0980-\u09ff]/u],['ta',/[\u0b80-\u0bff]/u],['te',/[\u0c00-\u0c7f]/u]];
const wordHints={en:'the and is are you your hello this that with from for have good day welcome please we hope wonderful',es:'el la los las de que para por con una un y hola gracias bienvenido esperamos día buenos tienes usted',fr:'le la les des du de et est vous votre nous bonjour merci une un journée avec pour dans souhaitez merveilleuse souhaitons',de:'der die das und ist sind ihr sie guten tag bitte danke ein eine mit für wir',it:'il lo la gli le di che e un una ciao grazie buongiorno con per giorno',pt:'o a os as de que para com uma um você olá obrigado bom dia bem-vindo',nl:'de het een en van voor met niet zijn hallo bedankt',pl:'jest nie się na oraz dzień dobry dziękuję',tr:'bir ve için ile merhaba teşekkür gün',vi:'xin chào cảm ơn bạn và một của',id:'dan yang untuk dengan selamat terima kasih',sv:'och det en är tack hej',fi:'ja on että sekä kiitos hei'};
function detectText(text){
if(!text.trim())return null;
for(const [id,re] of scriptTests)if(re.test(text))return id;
const words=text.toLowerCase().normalize('NFC').match(/\p{L}+/gu)||[];
const ranks=Object.entries(wordHints).map(([id,h])=>[id,words.filter(w=>h.split(' ').includes(w)).length]).sort((a,b)=>b[1]-a[1]);
if(ranks[0][1]>=2&&ranks[0][1]>ranks[1][1])return ranks[0][0];
if(ranks[0][1]===1&&ranks[1][1]===0&&words.length<=3)return ranks[0][0];
return null;
}
function effectiveSource(){return $('source').value==='auto'?detectedLanguage:$('source').value;}
function updateDetection(){
detectedLanguage=detectText($('original').value);
$('detected').textContent=$('source').value==='auto'?(detectedLanguage?'Detected language: '+language(detectedLanguage)[1]+' (estimate)':'Language: unclear — select manually if needed'):'Selected language: '+language($('source').value)[1];
}
function recognitionLanguage(){return $('source').value==='auto'?['eng','spa','fra']:language($('source').value)[2];}
let liveStream=null,liveWorker=null,liveToken=0,liveActive=false,livePending=false,liveLast='',liveCandidate='',liveSpoken='';

let currentFile=null, photoUrl=null, ocrRunning=false, tesseractPromise=null, translationJob=0, speaking=null, paused=false, selectedSpeech='original', voices=[];
try{$('auto-read').checked=localStorage.getItem('snapspeakAutoRead')!=='off';}catch{}
$('auto-read').onchange=()=>{try{localStorage.setItem('snapspeakAutoRead',$('auto-read').checked?'on':'off')}catch{};if(!$('auto-read').checked&&speaking)stopSpeech();};
const autoRead=which=>{if($('auto-read').checked)play(which,true);};
// Give mobile Safari a direct gesture to activate its speech engine before async scans or translation.
function primeSpeech(){if(!$('auto-read').checked||!('speechSynthesis'in window))return;stopSpeech();try{const u=new SpeechSynthesisUtterance('Ready');u.volume=0;window.speechSynthesis.speak(u);}catch{}}
const sampleText='Bonjour ! Nous vous souhaitons une merveilleuse journée.';
const sampleTranslations={en:'Hello! We wish you a wonderful day.',es:'¡Hola! Te deseamos un día maravilloso.',fr:sampleText,de:'Hallo! Wir wünschen Ihnen einen wunderschönen Tag.',it:'Ciao! Ti auguriamo una splendida giornata.',pt:'Olá! Desejamos a você um dia maravilhoso.',ja:'こんにちは！素晴らしい一日をお過ごしください。',ko:'안녕하세요! 멋진 하루 보내세요.',ar:'مرحبًا! نتمنى لك يومًا رائعًا.', 'zh-CN':'你好！祝你度过美好的一天。','zh-TW':'你好！祝你度過美好的一天。',hi:'नमस्ते! हम आपके लिए एक शानदार दिन की कामना करते हैं।',ru:'Здравствуйте! Желаем вам прекрасного дня.'};
function status(id,msg,error=false){$(id).textContent=msg;$(id).classList.toggle('error',error);}
function updateCount(){$('count').textContent=$('original').value.length+' characters';updateDetection();renderParts('original');}
function invalidateTranslation(){translationJob++;$('translate').disabled=false;$('translate').textContent='Translate';$('translated-pane').hidden=true;$('translated').value='';renderParts('translated');status('translate-status','');}
function clearPhoto(){if(photoUrl)URL.revokeObjectURL(photoUrl);photoUrl=null;currentFile=null;$('photo').removeAttribute('src');$('photo').hidden=true;$('preview').classList.remove('has-photo');$('rescan').hidden=true;}
function busy(on){ocrRunning=on;for(const id of ['camera','upload','rescan','sample','clear','source','live','prepare-ocr'])$(id).disabled=on;$('progress').hidden=!on;}
function loadOCR(){if(window.Tesseract)return Promise.resolve(window.Tesseract);if(tesseractPromise)return tesseractPromise;tesseractPromise=new Promise((resolve,reject)=>{const script=document.createElement('script');script.src='https://cdn.jsdelivr.net/npm/tesseract.js@5.1.1/dist/tesseract.min.js';script.onload=()=>window.Tesseract?resolve(window.Tesseract):reject(new Error('OCR script unavailable'));script.onerror=()=>reject(new Error('OCR download failed'));document.head.append(script);}).catch(e=>{tesseractPromise=null;throw e;});return tesseractPromise;}
async function scan(file){if(ocrRunning||!file)return;currentFile=file;busy(true);$('progress').value=0;status('scan-status','Preparing photo…');let worker;
try{
const img=$('photo');await img.decode();
const scale=Math.min(1,2000/Math.max(img.naturalWidth,img.naturalHeight));const canvas=document.createElement('canvas');canvas.width=Math.max(1,Math.round(img.naturalWidth*scale));canvas.height=Math.max(1,Math.round(img.naturalHeight*scale));canvas.getContext('2d').drawImage(img,0,0,canvas.width,canvas.height);
status('scan-status','Loading recognition engine and language model…');
const engine=await loadOCR();
worker=await engine.createWorker(recognitionLanguage(),1,{logger:m=>{if(m.status==='recognizing text'){status('scan-status','Recognizing words… '+Math.round(m.progress*100)+'%');$('progress').value=m.progress;}else if(m.status){status('scan-status','Preparing language model…');}}});
const result=await worker.recognize(canvas);
const text=(result.data.text||'').trim();if(!text){status('scan-status','No text found. Try a sharper, brighter photo or enter the words manually.',true);return;}
$('original').value=text;updateCount();invalidateTranslation();status('scan-status','Scan complete. Review the recognized words below.');autoRead('original');
}catch(e){console.error(e);status('scan-status','Could not scan this photo. Check your connection, try a JPEG or PNG, or type the words below.',true);}
finally{if(worker)try{await worker.terminate()}catch{}busy(false);$('rescan').hidden=!currentFile;}
}
async function choose(file){if(!file||ocrRunning)return;if(file.size>35*1024*1024){status('scan-status','Choose a photo smaller than 35 MB.',true);return;}clearPhoto();photoUrl=URL.createObjectURL(file);$('photo').src=photoUrl;$('photo').hidden=false;$('preview').classList.add('has-photo');await scan(file);}
$('camera').onclick=()=>{primeSpeech();$('camera-file').click();};
$('upload').onclick=()=>{primeSpeech();$('upload-file').click();};
for(const id of ['camera-file','upload-file'])$(id).onchange=e=>{const file=e.target.files[0];e.target.value='';choose(file);};
$('rescan').onclick=()=>{primeSpeech();scan(currentFile);};
$('sample').onclick=()=>{clearPhoto();stopSpeech();$('source').value='auto';$('target').value='en';$('original').value=sampleText;updateCount();invalidateTranslation();status('scan-status','Sample French text loaded. Try reading or translating it.');refreshVoices();autoRead('original');};
$('clear').onclick=()=>{stopSpeech();clearPhoto();$('original').value='';updateCount();invalidateTranslation();status('scan-status','Auto-detect scans English, Spanish and French; choose another language when needed.');};
$('original').addEventListener('input',()=>{updateCount();invalidateTranslation();});
$('translated').addEventListener('input',()=>renderParts('translated'));
$('source').onchange=()=>{updateDetection();invalidateTranslation();if(currentFile)status('scan-status','Language changed. Tap Scan again to recognize with the new language.');refreshVoices();};
$('target').onchange=()=>{invalidateTranslation();refreshVoices();};
function splitBytes(text){const encoder=new TextEncoder();let out=[],chunk='';for(const c of text){if(encoder.encode(chunk+c).length>430){let i=Math.max(chunk.lastIndexOf(' '),chunk.lastIndexOf('\n'));if(i>chunk.length/2){out.push(chunk.slice(0,i));chunk=chunk.slice(i+1)+c;}else{out.push(chunk);chunk=c;}}else chunk+=c;}if(chunk)out.push(chunk);return out;}
const decodeEntities=s=>s.replace(/&(?:#(\d+)|#x([\da-f]+)|([a-z]+));/gi,(m,n,h,name)=>{if(n||h){try{return String.fromCodePoint(n?Number(n):parseInt(h,16))}catch{return m}}return {amp:'&',lt:'<',gt:'>',quot:'"',apos:"'",nbsp:' '}[name]||m;});
$('translate').onclick=async()=>{
const text=$('original').value.trim(),src=effectiveSource(),tgt=$('target').value;if(!text){status('translate-status','Scan or enter text first.',true);return;}
if(!src){status('translate-status','Language is unclear. Select the original text language first.',true);return;}
if(text.length>4500){status('translate-status','This prototype translates up to 4,500 characters at a time. Shorten your text or translate it in sections.',true);return;}
primeSpeech();const job=++translationJob;$('translate').disabled=true;$('translate').textContent='Translating…';$('translated-pane').hidden=true;status('translate-status','Translating…');
try{let result;
if(src===tgt)result=text;
else if(src==='fr'&&text===sampleText&&sampleTranslations[tgt])result=sampleTranslations[tgt];
else{
const chunks=splitBytes(text),results=[];
for(let i=0;i<chunks.length;i++){
if(job!==translationJob)return;
status('translate-status','Translating part '+(i+1)+' of '+chunks.length+'…');
const u=new URL('https://api.mymemory.translated.net/get');u.searchParams.set('q',chunks[i]);u.searchParams.set('langpair',src+'|'+tgt);
const controller=new AbortController(),timer=setTimeout(()=>controller.abort(),25000);
let response;try{response=await fetch(u,{signal:controller.signal});}finally{clearTimeout(timer);}
if(!response.ok)throw Error('Service unavailable');const data=await response.json();
if(Number(data.responseStatus)!==200||!data.responseData?.translatedText)throw Error('Translation unavailable');
results.push(decodeEntities(data.responseData.translatedText));
}result=results.join(' ');}
if(job!==translationJob)return;
$('translated').value=result;renderParts('translated');$('translated-pane').hidden=false;status('translate-status',src===tgt?'Both languages are the same.':'Translation ready.');selectedSpeech='translated';refreshVoices();autoRead('translated');
}catch(e){if(job===translationJob)status('translate-status','Translation unavailable. Check your connection or try another language later. You can still read the original.',true);}
finally{if(job===translationJob){$('translate').disabled=false;$('translate').textContent='Translate';}}
};
function readVoices(){if(!('speechSynthesis'in window))return;voices=window.speechSynthesis.getVoices();refreshVoices();}
function refreshVoices(){const code=language(selectedSpeech==='translated'?$('target').value:effectiveSource())[3].split('-')[0];const old=$('voice').value;$('voice').replaceChildren(new Option('Default device voice',''));for(const v of voices.filter(v=>v.lang.split('-')[0]===code))$('voice').add(new Option(v.name+' ('+v.lang+')',v.voiceURI));if([...$('voice').options].some(x=>x.value===old))$('voice').value=old;}
// Short utterances help mobile speech engines handle long passages.
let speechCheckpoint=null, speechTimer=null;
const partsCache={original:{raw:null,parts:[]},translated:{raw:null,parts:[]}};
let activePart=null;
function spokenText(text){
return text.replace(/(?:[+\-−$€£¥₹]\s*)?\p{N}+(?:[.,:/\u066B\u066C-]\p{N}+)*(?:\s*[%‰])?/gu,' ').replace(/\s+/gu,' ').trim();
}
function splitSpeech(text){
const chars=Array.from(text), chunks=[];let start=0;
while(start<chars.length){
let end=Math.min(start+90,chars.length);
if(end<chars.length){
let sentence=-1,word=-1;
for(let i=start+35;i<end;i++){if(/[.!?。！？؛؟]/u.test(chars[i]))sentence=i+1;if(/\s/u.test(chars[i]))word=i+1;}
if(sentence>start)end=sentence;else if(word>start)end=word;
}
const chunk=chars.slice(start,end).join('').trim();if(chunk)chunks.push(chunk);start=end;
}
return chunks;
}
// Preserve displayed sentence/line boundaries; each button is short enough for mobile speech.
function readingParts(raw){
 const result=[];
 for(const line of raw.split(/\r?\n/u)){
  const trimmed=line.trim();if(!trimmed)continue;
  const sentences=typeof Intl.Segmenter==='function'?Array.from(new Intl.Segmenter(undefined,{granularity:'sentence'}).segment(trimmed),item=>item.segment):[trimmed];
  // Keep punctuation-only text and numeric-only text visible, even when not spoken.
  for(const sentence of sentences)for(const part of splitSpeech(sentence.trim()))if(part)result.push(part);
 }
 return result.length?result:(raw.trim()?[raw.trim()]:[]);
}
function renderParts(which){
 const raw=$(which).value.trim(),cache=partsCache[which];
 if(cache.raw===raw)return;
 cache.raw=raw;cache.parts=readingParts(raw);
 const container=$(which+'-parts');container.replaceChildren();
 $(which+'-tap-panel').hidden=!cache.parts.length;
 status(which+'-tap-status','');
 if(activePart?.which===which)activePart=null;
 for(const [index,part] of cache.parts.entries()){
  const button=document.createElement('button');button.type='button';button.className='tap-part';
  button.dataset.index=String(index);button.setAttribute('aria-label','Read section '+(index+1)+': '+part);
  const icon=document.createElement('span');icon.className='part-play';icon.setAttribute('aria-hidden','true');icon.textContent='▶';
  const words=document.createElement('span');words.className='part-text';words.textContent=part;
  button.append(icon,words);button.onclick=()=>play(which,false,index);
  container.append(button);
 }
}
function selectPart(which,index,raw){
 if(partsCache[which].raw!==raw)return;
 if(activePart){const previous=$(activePart.which+'-parts').children[activePart.index];if(previous){previous.classList.remove('current');previous.removeAttribute('aria-current');}if(activePart.which!==which)status(activePart.which+'-tap-status','');}
 activePart={which,index};
 const selected=$(which+'-parts').children[index];
 if(selected){selected.classList.add('current');selected.setAttribute('aria-current','true');}
 status(which+'-tap-status','Selected section '+(index+1)+' of '+partsCache[which].parts.length+'.');
}
function partFeedback(message,error=false){
 if(activePart)status(activePart.which+'-tap-status',message,error);
}
function clearSpeechTimer(){clearTimeout(speechTimer);speechTimer=null;}
function resetPlayer(message,error=false){clearSpeechTimer();speaking=null;paused=false;$('pause').disabled=true;$('stop').disabled=true;$('pause').textContent='Pause';status('speech-status',message,error);}
function cancelCurrentSpeech(){resetPlayer('Ready when you are');if('speechSynthesis'in window){window.speechSynthesis.cancel();if(window.speechSynthesis.paused)window.speechSynthesis.resume();}}
function stopSpeech(){speechCheckpoint=null;cancelCurrentSpeech();partFeedback('Tap any section to listen.');}
function interrupted(session,utterance,message){
if(speaking!==utterance||speechCheckpoint!==session)return;
resetPlayer(message,true);partFeedback('Playback stopped. Tap the highlighted section again, or choose another section.',true);window.speechSynthesis.cancel();$('stop').disabled=false;
}
function readPart(session,automatic=false){
if(speechCheckpoint!==session)return;
if(session.index>=session.chunks.length){speechCheckpoint=null;resetPlayer('Finished reading');partFeedback('Finished reading. Tap any section to hear it again.');return;}
const part=session.chunks[session.index],offset=session.offset;
selectPart(session.which,session.partIndices[session.index],session.raw);
const utterance=new SpeechSynthesisUtterance(part.slice(offset));utterance.lang=session.code;utterance.rate=Number($('speed').value);
const v=voices.find(v=>v.voiceURI===$('voice').value);
if(v)utterance.voice=v;else{const exact=voices.find(v=>v.lang===session.code)||voices.find(v=>v.lang.split('-')[0]===session.code.split('-')[0]);if(exact)utterance.voice=exact;}
speaking=utterance;paused=false;$('stop').disabled=false;$('pause').disabled=true;$('pause').textContent='Pause';
status('speech-status','Starting audio…');
let began=false;
const resumeMessage='Reading interrupted. Tap a highlighted text section to resume.';
const armTimer=ms=>{clearSpeechTimer();speechTimer=setTimeout(()=>interrupted(session,utterance,began?resumeMessage:(automatic?'Automatic playback may be blocked. Tap a text section to listen.':'Audio did not start. Tap a text section to listen.')),ms);};
const armWatchdog=()=>armTimer(Math.max(30000,utterance.text.length*350/utterance.rate+10000));
utterance.onstart=()=>{if(speaking!==utterance||speechCheckpoint!==session)return;began=true;$('pause').disabled=false;status('speech-status','Reading '+(session.which==='original'?'original text':'translation')+' · section '+(session.partIndices[session.index]+1)+' of '+session.totalParts);partFeedback('Reading section '+(session.partIndices[session.index]+1)+' of '+session.totalParts+'…');armWatchdog();};
utterance.onboundary=e=>{if(speaking!==utterance||speechCheckpoint!==session)return;if(Number.isInteger(e.charIndex)&&e.charIndex>=0&&e.charIndex<utterance.text.length)session.offset=Math.max(session.offset,offset+e.charIndex);if(!paused)armWatchdog();};
utterance.onpause=()=>{if(speaking===utterance){paused=true;clearSpeechTimer();}};
utterance.onresume=()=>{if(speaking===utterance){paused=false;armWatchdog();}};
utterance.onend=()=>{if(speaking!==utterance||speechCheckpoint!==session)return;clearSpeechTimer();session.index++;session.offset=0;readPart(session);};
utterance.onerror=()=>interrupted(session,utterance,began?resumeMessage:(automatic?'Automatic playback may be blocked. Tap a text section to listen.':resumeMessage));
armTimer(10000);
try{window.speechSynthesis.speak(utterance);}catch{interrupted(session,utterance,resumeMessage);}
}
function play(which,automatic=false,partIndex=null){
if(!('speechSynthesis'in window)){status('speech-status','Speech is unavailable here. Open SnapSpeak in Safari.',true);return;}
const raw=$(which).value.trim();renderParts(which);const parts=partsCache[which].parts,text=spokenText(raw);
if(!text){stopSpeech();status('speech-status',raw?'No words to read. Numbers are skipped.':'Enter or scan text first.',true);return;}
if(which==='original'&&!effectiveSource()){status('speech-status','Select the text language before reading.',true);return;}
const code=language(which==='original'?effectiveSource():$('target').value)[3];
const checkpoint=speechCheckpoint;
const resume=partIndex===null&&checkpoint&&!checkpoint.onlyPart&&checkpoint.which===which&&checkpoint.raw===raw&&checkpoint.code===code;
if(automatic)stopSpeech();else cancelCurrentSpeech();
selectedSpeech=which;refreshVoices();
const onlyPart=partIndex!==null&&!$('continue-'+which).checked;
const start=partIndex??0,end=onlyPart?start+1:parts.length;
const units=[];
for(let i=start;i<end;i++)for(const chunk of splitSpeech(spokenText(parts[i]||'')))units.push({chunk,partIndex:i});
if(!units.length){stopSpeech();if(partIndex!==null)selectPart(which,partIndex,raw);partFeedback('This section contains no words to read. Numbers are skipped.',true);return;}
speechCheckpoint=!automatic&&resume?checkpoint:{which,raw,code,chunks:units.map(u=>u.chunk),partIndices:units.map(u=>u.partIndex),totalParts:parts.length,index:0,offset:0,onlyPart};
readPart(speechCheckpoint,automatic);
}
$('listen-original').onclick=()=>play('original');$('listen-translated').onclick=()=>play('translated');$('stop').onclick=stopSpeech;
$('pause').onclick=()=>{if(!speaking)return;if(paused){window.speechSynthesis.resume();paused=false;$('pause').textContent='Pause';status('speech-status','Reading aloud…');}else{window.speechSynthesis.pause();paused=true;clearSpeechTimer();$('pause').textContent='Resume';status('speech-status','Paused');}};
$('speed').oninput=()=>{$('speed-value').value=Number($('speed').value)+'×';if(speaking)status('speech-status','New speed applies the next time you tap Read.');};
$('voice').onchange=()=>{if(speaking)status('speech-status','New voice applies the next time you tap Read.');};
if('speechSynthesis'in window){readVoices();window.speechSynthesis.onvoiceschanged=readVoices;}else status('speech-status','Speech is unavailable in this browser.',true);
for(const which of ['original','translated'])$('copy-'+which).onclick=async()=>{const text=$(which).value;if(!text)return;try{await navigator.clipboard.writeText(text);$('copy-'+which).textContent='Copied';setTimeout(()=>$('copy-'+which).textContent='Copy',1500);}catch{$(which).focus();$(which).select();}};
$('help').onclick=$('help-bottom').onclick=()=>$('help-dialog').showModal();
$('close-help').onclick=$('done-help').onclick=()=>$('help-dialog').close();
updateCount();


function updateConnection(){ $('connection-status').textContent=navigator.onLine?'Connected · ready to download':'Offline · browser capabilities may be limited'; }
window.addEventListener('online',updateConnection);window.addEventListener('offline',updateConnection);updateConnection();
function resetLiveUI(){
 $('live').classList.remove('active');$('live').innerHTML='<span aria-hidden="true">⌗</span> Live camera reading';
 $('live-video').hidden=true;$('live-video').srcObject=null;$('live-frame').hidden=true;$('preview').classList.remove('is-live');
 for(const id of ['camera','upload','sample','rescan','clear','source','prepare-ocr'])$(id).disabled=false;
}
async function stopLive(message='Live scan stopped. Your captured text is ready.'){
 const stoppedWorker=liveWorker;liveActive=false;liveToken++;liveWorker=null;livePending=false;
 if(liveStream)liveStream.getTracks().forEach(t=>t.stop());liveStream=null;
 resetLiveUI();status('scan-status',message);
 if(stoppedWorker)try{await stoppedWorker.terminate()}catch{}
}
async function liveLoop(token){
 if(!liveActive||token!==liveToken||!liveWorker||livePending)return;
 const video=$('live-video');if(!video.videoWidth){setTimeout(()=>liveLoop(token),500);return;}
 livePending=true;
 try {
  const c=document.createElement('canvas');const scale=Math.min(1,1280/video.videoWidth);
  c.width=Math.round(video.videoWidth*scale);c.height=Math.round(video.videoHeight*scale);
  c.getContext('2d').drawImage(video,0,0,c.width,c.height);
  const result=await liveWorker.recognize(c);
  if(!liveActive||token!==liveToken)return;
  const t=(result.data.text||'').trim(),normalized=t.replace(/\s+/g,' ').toLowerCase();
  if(t.length>3&&normalized===liveCandidate){
   if(normalized!==liveLast){liveLast=normalized;$('original').value=t;updateCount();invalidateTranslation();status('scan-status','Live text found. Hold on the words or move to new text.');}
   if(!speaking&&liveSpoken!==normalized&&$('auto-read').checked&&effectiveSource()){liveSpoken=normalized;autoRead('original');}
  }else if(!t)status('scan-status','Looking for clear printed words…');
  liveCandidate=normalized;
 }catch(e){if(liveActive&&token===liveToken){await stopLive('Live recognition stopped. Try a still photo.');return;}}
 finally{if(token===liveToken){livePending=false;if(liveActive)setTimeout(()=>liveLoop(token),1400);}}
}
$('live').onclick=async()=>{
 if(liveActive){await stopLive();return;}
 if(ocrRunning)return;
 if(!navigator.mediaDevices?.getUserMedia){status('scan-status','Live camera is unavailable. Open this app in Safari over HTTPS or use Take photo.',true);return;}
 primeSpeech();clearPhoto();liveActive=true;liveLast='';liveCandidate='';liveSpoken='';const token=++liveToken;
 $('live').classList.add('active');$('live').textContent='Stop live camera';
 for(const id of ['camera','upload','sample','rescan','clear','source','prepare-ocr'])$(id).disabled=true;
 status('scan-status','Waiting for camera permission…');
 try{
  const stream=await navigator.mediaDevices.getUserMedia({video:{facingMode:{ideal:'environment'},width:{ideal:1280}},audio:false});
  if(token!==liveToken){stream.getTracks().forEach(t=>t.stop());return;}
  liveStream=stream;$('live-video').srcObject=stream;$('live-video').hidden=false;$('live-frame').hidden=false;$('preview').classList.add('is-live');await $('live-video').play();
  status('scan-status','Loading text recognition model…');
  const engine=await loadOCR();
  const worker=await engine.createWorker(recognitionLanguage(),1);
  if(token!==liveToken){await worker.terminate();return;}
  liveWorker=worker;status('scan-status','Live camera ready. Hold the camera steady.');liveLoop(token);
 }catch(e){if(token===liveToken)await stopLive('Camera or recognition unavailable. Allow camera access in Safari, or try a photo.');}
};
$('prepare-ocr').onclick=async()=>{
 if(ocrRunning||liveActive)return;
 busy(true);let worker;
 status('offline-status','Downloading the selected recognition model…');
 try{const engine=await loadOCR();worker=await engine.createWorker(recognitionLanguage(),1);status('offline-status','Recognition model prepared. The browser may retain it for future scans; full offline operation is not guaranteed.');}
 catch{status('offline-status','Unable to prepare recognition. Connect to the internet and retry.',true);}
 finally{if(worker)try{await worker.terminate()}catch{}busy(false);}
};
window.addEventListener('pagehide',()=>{if(liveActive)stopLive();});
document.addEventListener('visibilitychange',()=>{if(document.hidden&&liveActive)stopLive();});
