// Run against a disposable local Nakama only. No saved auth or player data.
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {setTimeout as wait} from "node:timers/promises";

const url = process.env.STACKEM_URL;
assert(/^http:\/\/127\.0\.0\.1:\d+$/.test(url));
const key = process.env.NAKAMA_SERVER_KEY || "stackem-local-server-key";
const pose = {origin:[0,1.3,0],quaternion:[0,0,0,1],basis:[1,0,0,0,1,0,0,0,1]};
async function connect(device=randomUUID()) {
  const response = await fetch(url+"/v2/account/authenticate/device?create=true",{
    method:"POST",headers:{Authorization:"Basic "+Buffer.from(key+":").toString("base64"),"Content-Type":"application/json"},
    body:JSON.stringify({id:device})});
  assert(response.ok);
  const ws = new WebSocket(url.replace("http","ws")+"/ws?format=json&token="+(await response.json()).token);
  const events=[];
  let cid=0;
  ws.onmessage = e => {
    const m=JSON.parse(e.data);
    if (m.rpc) events.push(JSON.parse(m.rpc.payload));
    if (m.error) events.push({event:"error"});
    if (m.match_data) events.push(JSON.parse(Buffer.from(m.match_data.data,"base64")));
  };
  await new Promise(resolve=>ws.onopen=resolve);
  const player = {
    close:()=>ws.close(),
    rejoin(match_id) {ws.send(JSON.stringify({match_join:{match_id}}));},
    send(action,fields={}) {
      const data=JSON.stringify({action,protocol:2,rules_version:1,...fields});
      const payload=["create","join","public","limits"].includes(action)?{rpc:{id:"stackem_arena",payload:data}}:
        {match_data_send:{match_id:player.room,op_code:1,data:Buffer.from(data).toString("base64"),reliable:true}};
      ws.send(JSON.stringify({...payload,cid:String(++cid)}));
    },
    async read(event="state",test=()=>true,seconds=6) {
      const end=Date.now()+seconds*1000;
      while(Date.now()<end) {
        while(events.length) {
          const value=events.shift();
          if(value.event===event && test(value)) return value;
          assert.notEqual(value.event,"error");
        }
        await wait(12);
      }
      throw Error("Timeout "+event+" "+test);
    },
    async join(action,args,name) {
      player.send(action,args);
      player.room=(await player.read("room")).match_id;
      ws.send(JSON.stringify({match_join:{match_id:player.room,metadata:{name}}}));
    }
  };
  return player;
}

async function room(mode,n,capacity=n) {
  const group=await Promise.all(Array.from({length:n},connect));
  const [host,b]=group;
  await host.join("create",{mode,capacity},"P0");
  const {code}=await host.read("joined");
  for (let i=1;i<n;i++) {
    await group[i].join("join",{code},"P"+i);
    await group[i].read("joined");
  }
  if(capacity===n){
    const extra=await connect();
    await extra.join("join",{code},"Extra");
    await extra.read("error");
    extra.close();
  }
  host.send("start");
  await host.read("error");
  group.forEach(c=>c.send("ready",{ready:true}));
  await host.read("state",s=>s.can_start);
  b.send("ready",{ready:false});
  await host.read("state",s=>!s.can_start);
  b.send("ready",{ready:true});
  await host.read("state",s=>s.can_start);
  host.send("start");
  const loaded=await Promise.all(group.map(c=>c.read("state",s=>s.phase==="loading")));
  for (const [i,c] of group.entries()) c.send("loaded",{epoch:loaded[i].epoch});
  const started=Date.now();
  for (const n of [3,2,1]) {
    const ticks=await Promise.all(group.map(c=>c.read("state",s=>s.countdown || s.start)));
    for (const tick of ticks) {
      assert.equal(tick.countdown,n);
      assert.equal(tick.phase,"loading");
      assert.equal(tick.can_start,false);
    }
  }
  const states=await Promise.all(group.map(c=>c.read("state",s=>s.start)));
  assert.ok(Date.now()-started>=2900);
  for (const s of states) assert.deepEqual(s.order,states[0].order);
  const extra=await connect();
  extra.send("join",{code});
  await extra.read("error");
  extra.close();
  return {group,state:states[0],close:()=>group.forEach(c=>c.close())};
}

function racer(ws) {
  let seq=0, frame=0;
  const act=(action,data)=>ws.send(action,{seq:++seq,...data});
  return {
    stack(id,count,height,fallen=[]) {
      act("pick",{id});
      act("release",{id});
      ws.send("motion",{frame:++frame,changes:[{...pose,id,origin:[0,(height-65)/100,0]}]});
      for(const i of fallen) act("fall",{id:i});
      act("rest",{count,height});
    },
    miss(id) {
      act("pick",{id});
      act("release",{id});
      act("fall",{id});
      act("rest",{count:0,height:0});
    },
    fall(ids) {
      for(const id of ids) act("fall",{id});
      act("rest",{count:0,height:0});
    },
    moving(){act("moving",{});},
    get seq(){return seq}
  };
}

async function timed(mode) {
  const {group:[a,b,c],state,close}=await room(mode,3,4);
  const sky=mode==="height";
  assert.equal(state.seconds,sky?60:180);
  const r=racer(a), t=racer(b), u=racer(c);
  r.stack(1,1,200);
  t.stack(1,1,170);
  u.stack(1,1,270);
  u.fall([1]); u.miss(1); u.miss(1);
  r.fall([1]);
  const mid=await b.read("state",s=>!s.players[2].lives && s.players[0].height===0 && s.players[0].peak===200);
  assert.equal(mid.players[0].lives,2);
  console.log(mode,"running expiry test");
  const result=await a.read("state",s=>s.phase==="finished",190);
  assert.equal(result.result,sky?"Winner: P1":"Winner: P0");
  assert.equal(result.seconds,0);
  close();console.log(mode,"expiry and survivor priority passed");
}

async function sprint(){
  const {group:[a,b],state,close}=await room("pieces",2);
  assert.equal(state.order.length,20);
  const r=racer(a);
  a.send("rest",{seq:1,count:20,height:2300});
  r.stack(20,1,200); await wait(400); r.stack(2,2,300);
  r.moving();
  const shaking=await b.read("state",s=>s.players[0].seq===r.seq);
  assert.equal(shaking.players[0].count,2);
  assert.equal(shaking.players[0].height,300);
  r.fall([20,2]);
  const lost=await b.read("state",s=>s.players[0].fallen===2);
  assert.equal(lost.players[0].lives,2);
  r.miss(2);
  const second=await b.read("state",s=>s.players[0].lives===1);
  assert.equal(second.players[0].fallen,2);
  for(let i=1;i<=20;i++) {await wait(400);r.stack(i,i,i*100+100);}
  assert.match((await b.read("state",s=>s.phase==="finished")).result,/P0 stacked/);
  close();console.log("Sprint recovery and 20 unique pieces passed");
}

async function sky(){
  const {group:[a,b,c,d],close}=await room("height",4);
  const r=racer(a), t=racer(b);
  for(let i=1;i<=22;i++) {await wait(400);r.stack(i,i,i*100+100);}
  for(let i=1;i<=3;i++) t.stack(i,i,i*100+100);
  const shapes={};
  await d.read("state",s=>{
    if(s.spawn) {
      const {id,piece}=s.spawn;
      if(shapes[id]) assert.equal(shapes[id],piece);
      shapes[id]=piece;
    }
    return s.players[0].count===22 && s.players[1].count===3;
  });
  assert.equal(Object.keys(shapes).length,22);
  r.fall(Array.from({length:22},(_,i)=>i+1));
  a.send("pick",{seq:r.seq+1,id:23});
  r.stack(2,1,200);
  await c.read("state",s=>s.players[0].fallen===21 && s.players[0].count===1);
  const recovery=[22,1,19,...Array.from({length:18},(_,i)=>i+3).filter(i=>i!==19),21];
  for(const [index,id] of recovery.entries()) r.stack(id,index+2,300+100*index);
  const recovered=await c.read("state",s=>s.players[0].fallen===0 && s.players[0].count===22);
  assert.equal(recovered.players[0].issued,23);
  r.stack(23,23,2400);
  const resumed=await c.read("state",s=>s.spawn?.id===24);
  assert.equal(resumed.players[0].lives,2);
  close();console.log("Sky sequence, >20, independent progress and recovery lock passed");
}

async function survival(n){
  const {group,state,close}=await room("survival",n);
  const [a,b]=group;
  const ids=state.players.map(p=>p.id);
  assert.equal(state.seconds,30);
  const drop={...pose,origin:[0,5,0]};
  if(n===2) {
    a.send("preview",{revision:0,pose:drop,poses:[]});
    await b.read("state",s=>s.seconds===5,33);
  } else a.send("drop",{revision:0,pose:drop,poses:[]});
  const good=await b.read("state",s=>s.drop,8);
  assert.equal(good.turn,ids[1]);
  assert.equal(good.seconds,30);
  assert.equal(good.responsible,ids[0]);
  assert.equal(good.revision,1);
  assert.deepEqual(good.drop.origin,drop.origin);
  assert.equal(good.tower.length,1);
  const moving={...drop,id:good.tower[0].id,linear:[0,-2,0],angular:[0,1,0],sleeping:false};
  a.send("drop",{revision:0,pose:drop,poses:[]});
  b.send("lost",{revision:0});
  if(n===2){
    b.send("lost",{revision:1});
    assert.equal((await a.read("state",s=>s.phase==="finished")).result,"Winner: P1");
  } else {
    b.send("drop",{revision:1,pose:drop,poses:[moving]});
    const second=await a.read("state",s=>s.revision===2);
    assert.equal(second.responsible,ids[1]);
    assert.deepEqual(second.tower[0].pose.linear,moving.linear);
    const c=group[2];
    if(n===4){
      c.send("impact",{revision:2,id:second.tower[1].id,impulse:[1,0,0]});
      c.send("lost",{revision:2,affected:second.tower[1].id});
      const restored=await a.read("state",s=>s.revision===3);
      assert.equal(restored.players[2].lives,0);
      assert.equal(restored.turn,ids[3]);
      assert.equal(restored.responsible,ids[1]);
      assert.deepEqual(restored.tower,second.tower);
    }
    const current=group[n-1];
    const held={...drop,origin:[2,7,1]};
    current.send("preview",{revision:n-1,pose:held,poses:second.tower.map(t=>({...t.pose,basis:pose.basis,id:t.id}))});
    const tick=await a.read("state",s=>s.revision===n-1&&s.seconds<=29);
    current.send("lost",{revision:n-1});
    current.send("lost",{revision:n-1});
    const restored=await a.read("state",s=>s.revision===n);
    assert.equal(restored.players[1].lives,0);
    assert.equal(restored.turn,ids[n-1]);
    assert.equal(restored.responsible,ids[0]);
    assert.equal(restored.tower.length,1);
    assert.deepEqual(restored.tower,good.tower);
    assert.deepEqual(restored.held.origin,held.origin);
    assert.ok(restored.seconds<=tick.seconds);
    current.send("lost",{revision:n});
    assert.equal((await a.read("state",s=>s.phase==="finished")).result,"Winner: P"+(n-1));
  }
  close();console.log("Survival",n,"passed");
}
async function eliminated(mode,tie) {
  const {group:[a,b],close}=await room(mode,2);
  for(const [i,c] of [a,b].entries()){
    const r=racer(c);
    r.stack(1,1,200);
    if(i && !tie) {await wait(400);r.stack(2,2,200);}
    r.fall(i && !tie?[1,2]:[1]);r.miss(1);r.miss(1);
  }
  assert.equal((await b.read("state",s=>s.phase==="finished")).result,tie?"Draw: P0, P1":"Winner: P1");
  close();console.log(mode,"all eliminated",tie?"draw":"tiebreak","passed");
}

async function disconnect() {
  const host=await connect(), id=randomUUID();
  const second=await connect(id), third=await connect();
  await host.join("create",{mode:"survival",capacity:3},"Host");
  const {code}=await host.read("joined");
  await second.join("join",{code},"B");
  await second.read("joined");
  await third.join("join",{code},"C");
  await third.read("joined");
  host.close();
  await second.read("state",s=>s.players.length===2 && s.players[0].name==="B");
  second.send("ready",{ready:true});
  third.send("ready",{ready:true});
  await second.read("state",s=>s.can_start);
  second.send("start");
  for(const c of [second,third]) {
    const state=await c.read("state",s=>s.phase==="loading");
    c.send("loaded",{epoch:state.epoch});
  }
  await second.read("state",s=>s.start);
  const fourth=await connect();
  fourth.rejoin(second.room);
  await fourth.read("error");
  second.close();
  const result=await third.read("state",s=>s.phase==="finished");
  assert.equal(result.result,"Winner: C");
  const retry=await connect(id);
  retry.rejoin(third.room);
  await retry.read("error");
  retry.close();third.close();fourth.close();
  console.log("Lobby host transfer, active join rejection and disconnect forfeit passed");
}

async function mixedParty() {
  const players=await Promise.all([connect(),connect(),connect()]);
  const [host,friend,solo]=players;
  try {
    await host.join("create",{mode:"height",capacity:3},"Host");
    const {code}=await host.read("joined");
    await friend.join("join",{code},"Friend");
    await friend.read("joined");
    friend.send("ready",{ready:true});
    await host.read("state",s=>s.players.length===2 && s.players[1].ready);
    host.send("queue");
    await host.read("state",s=>s.queued);
    await solo.join("public",{mode:"height",capacity:3},"Solo");
    await solo.read("joined");
    const target=await Promise.all(players.map(p=>p.read("travel")));
    const homes=players.map(p=>p.room);
    for (const [i,p] of players.entries()) {
      assert.equal(target[i].match_id,target[0].match_id);
      p.room=target[i].match_id;
      p.rejoin(p.room);
    }
    const loading=await Promise.all(players.map(c=>c.read("state",s=>s.phase==="loading")));
    assert.equal(loading[0].players.length,3);
    for (const [i,p] of players.entries()) p.send("loaded",{epoch:loading[i].epoch});
    await Promise.all(players.map(c=>c.read("state",s=>s.start)));
    solo.close();
    friend.close();
    host.room=homes[0];
    host.send("resume");
    await host.read("state",s=>s.code===code && s.phase==="lobby");
    console.log("Mixed party and solo queue passed");
  } finally {
    players.forEach(p=>p.close());
  }
}

const tests=process.argv.includes("--standing")?[survival(3),survival(4)]:process.argv.includes("--turn")?[survival(2)]:process.argv.includes("--expiry")?[timed("pieces"),timed("height"),survival(2)]:
  [mixedParty(),disconnect(),sprint(),sky(),survival(3),survival(4),...["pieces","height"].flatMap(m=>[eliminated(m,true),eliminated(m,false)])];
const results=await Promise.allSettled(tests);
for(const result of results) if(result.status==="rejected") console.error(result.reason);
process.exit(results.some(r=>r.status==="rejected")?1:0);
