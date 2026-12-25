const {BASE,A,B,ROOM}=process.env;
function waitEvent(ws, test) {
  return new Promise((resolve,reject)=>{
    const timer=setTimeout(()=>reject(Error("Timed out waiting for match event")),12000);
    const handler=e=>{
      const p=JSON.parse(e.data);
      if(p.error) {clearTimeout(timer); ws.removeEventListener("message",handler); reject(Error(p.error.message)); return;}
      const data=p.match_data ? JSON.parse(Buffer.from(p.match_data.data,"base64").toString()) : p;
      if(test(data)) {clearTimeout(timer); ws.removeEventListener("message",handler); resolve(data);}
    };
    ws.addEventListener("message",handler);
  });
}
async function connect(token) {
  const ws=new WebSocket(BASE.replace("http","ws")+"/ws?format=json&token="+encodeURIComponent(token));
  await new Promise((resolve,reject)=>{ws.onopen=resolve; ws.onerror=()=>reject(Error("Socket failed"));});
  return ws;
}
async function rpc(token) {
  const res=await fetch(BASE+"/v2/rpc/stackem_arena?unwrap=true",{method:"POST",headers:{Authorization:"Bearer "+token,"Content-Type":"application/json"},body:JSON.stringify({action:"public",protocol:2,rules_version:1,mode:"coop"})});
  if(!res.ok) throw Error("Public RPC failed: "+res.status);
  return res.json();
}
let a,b;
try {
  a=await connect(A);
  let joined=waitEvent(a,x=>x.event==="joined");
  a.send(JSON.stringify({cid:"1",match_join:{match_id:ROOM}}));
  await joined;
  const second=await rpc(B);
  if(second.match_id!==ROOM) throw Error("Public matchmaking did not reuse the open room");
  b=await connect(B);
  joined=waitEvent(b,x=>x.event==="joined");
  const playing=waitEvent(a,x=>x.event==="state"&&x.phase==="playing");
  b.send(JSON.stringify({cid:"1",match_join:{match_id:ROOM}}));
  await joined;
  await playing;
  const next=await rpc(A);
  if(next.match_id===ROOM) throw Error("Full room was returned to a new search");
  console.log("PASS: two sockets joined the same public room and started automatically");
} finally {a?.close();b?.close();}
