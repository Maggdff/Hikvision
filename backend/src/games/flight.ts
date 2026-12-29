export type Target={i:number,id:number,b:boolean,hp:number,max:number,r:number,h:number,dir:number,a:number,born:number,speed:number,reward:number}
export type Field={d:Target[],k:number,serial:number,boss:boolean}
export function spawn(s:Field,i:number,now:number,b=false,dir=i%2?1:-1,offset=0){
 const size=Math.floor(Math.random()*4),speed=154-size*13+Math.random()*24
 const hp=b?46:[4,6,8,10][size]!
 return {i,b,id:++s.serial,hp,max:hp,r:b?85:24+size*7,h:b?43:Math.random()*360,a:Math.random()*6.28,dir,born:now-1000*offset/speed,speed,reward:b?40:2+size*2}
}
export function wave(s:Field,now:number){
 s.boss=false;s.k=0
 s.d=Array.from({length:9},(_,i)=>spawn(s,i,now,false,i%2?1:-1,[260,423,230,409,243,445,605,607,580][i]))
}
export function pose(d:Target,now:number){
 const t=(now-d.born)/1000,a=t*1.58+d.a
 if(d.b){
 const x=195+84*Math.sin(a),y=330+114*Math.sin(2*a)
 return {x,y,flip:false,tilt:Math.atan2(-228*Math.cos(2*a),84*Math.cos(a))}
 }
 const b=t*2.73+d.a*2,xx=43*Math.sin(a)+13*Math.sin(b)
 const x=84+111*(d.i%3)+xx,y=(d.dir>0?-80:780)+d.dir*(t*d.speed+12*(Math.sin(b)-Math.sin(2*d.a)))
 const vx=43*1.58*Math.cos(a)+13*2.73*Math.cos(b),vy=d.dir*(d.speed+12*2.73*Math.cos(b))
 return {x,y,flip:false,tilt:Math.atan2(-vy,vx)}
}
export function advance(s:Field,now:number){
 if(!s.d.length){wave(s,now);return}
 if(!s.boss&&s.k>=10){s.boss=true;s.d=[spawn(s,9,now,true),...s.d.slice(0,5)]}
 s.d=s.d.map(d=>{
 const {y}=pose(d,now)
 return y>780||y< -80?spawn(s,d.i,now,false,-d.dir):d
 })
}
export function shoot(s:Field,x:number,y:number,at:number,now:number){
 let target:Target|undefined,dist=1
 for(const d of s.d){
 const pos=pose(d,at)
 if(d.born>at||pos.y<45||pos.y>590)continue
 const dx=x-pos.x,dy=y-pos.y,cs=Math.cos(pos.tilt),sn=Math.sin(pos.tilt)
 const v=Math.hypot((dx*cs-dy*sn)/1.16,(dy*cs+dx*sn)/.82)/d.r
 if(v<dist){target=d;dist=v}
 }
 if(!target)return {hit:false,reward:0}
 if(--target.hp>0)return {hit:true,reward:0}
 if(target.b)wave(s,now)
 else{s.k++;s.d[s.d.indexOf(target)]=spawn(s,target.i,now,false,-target.dir)}
 return {hit:true,reward:target.reward}
}
