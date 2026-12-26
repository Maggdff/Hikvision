export type Kind='ludo'|'carrom';
export type XY=[number,number];
export type Coin={id:number;k:'q'|'w'|'b';x:number;y:number};
export interface Shot {seq:number;ids:number[];frames:number[][];pocketed?:{f:number;id:number}[];events?:{f:number;p:number}[];foul?:boolean}
export interface Board {
 players:string[];you:number;turnUid:string|null;winnerUid?:string|null;over?:{reason:string}|null;
 colors?:number[];pos?:number[][];out?:boolean[];canRoll?:boolean;legal?:number[];dice?:number|null;roll?:{seq:number;value:number;by:number;skipped:boolean}|null;
 last?:{seq:number;by:number;piece:number;from:number;to:number;captured:{by:number;piece:number}[];bonus:boolean}|null;
 mySide?:number;coins?:Coin[];scores?:number[];teams?:('w'|'b'|null)[];shotSeq?:number;shot?:Shot|null;
 geo?:{board:number;baseY:number;x0:number;x1:number;rCoin:number;rStriker:number};
}
export interface Snapshot {viewerUid:string;connected:boolean;game:{id:string;version:number;kind:Kind;status:string;board:Board|null;serverTimeMs?:number;deadlineMs?:number|null}}
export interface Transport {subscribe:(fn:(s:Snapshot)=>void)=>()=>void;action:(a:Record<string,unknown>)=>unknown}
export const RING:XY[]=[];
for(let r=1;r<=5;r++)RING.push([r,8]);for(let c=9;c<=14;c++)RING.push([6,c]);RING.push([7,14],[8,14]);
for(let c=13;c>=9;c--)RING.push([8,c]);for(let r=9;r<=14;r++)RING.push([r,8]);RING.push([14,7],[14,6]);
for(let r=13;r>=9;r--)RING.push([r,6]);for(let c=5;c>=0;c--)RING.push([8,c]);RING.push([7,0],[6,0]);
for(let c=1;c<=5;c++)RING.push([6,c]);for(let r=5;r>=0;r--)RING.push([r,6]);RING.push([0,7],[0,8]);
const basesX=[[10.84,13.30],[10.85,13.28],[1.77,4.34],[1.74,4.33]];
const basesY=[[1.85,4.36],[10.84,13.28],[10.8,13.24],[1.80,4.36]];
export function piecePos(color:number,piece:number,p:number):XY {
 if(p<0)return [basesX[color][piece%2],basesY[color][Math.floor(piece/2)]];
 if(p<=50){const [r,c]=RING[(color*13+p)%52];return [c+.5,r+.5]}
 if(p<=55){const k=p-51;return ([[7.5,1.5+k],[13.5-k,7.5],[7.5,13.5-k],[1.5+k,7.5]] as XY[])[color]}
 const f=(piece-1.5)*.2;return ([[7.5+f,6.62],[8.38,7.5+f],[7.5+f,8.38],[6.62,7.5+f]] as XY[])[color];
}
export function rotateView(x:number,y:number,side:number):XY {for(let i=0;i<((4-side)%4+4)%4;i++)[x,y]=[1000-y,x];return [x,y]}
export function sampleShot(shot:Pick<Shot,'ids'|'frames'>,sample:number):{x:number;y:number;id:number;alpha:number}[] {
 const out:{x:number;y:number;id:number;alpha:number}[]=[]; if(!shot.frames.length)return out;
 const n=Math.min(shot.frames.length-1,Math.max(0,sample)),i=Math.floor(n),t=n-i;
 const a=shot.frames[i],b=shot.frames[Math.min(shot.frames.length-1,i+1)];
 for(let j=0;j<=shot.ids.length;j++){
 const x=a[2*j],y=a[2*j+1],xx=b[2*j],yy=b[2*j+1]; if(![x,y,xx,yy].every(Number.isFinite)||x<0||y<0)continue;
 const gone=xx<0||yy<0,endX=gone?(x<=5000?240:9760):xx,endY=gone?(y<=5000?240:9760):yy;
 out.push({id:j?shot.ids[j-1]:-1,x:(x+(endX-x)*t)/10,y:(y+(endY-y)*t)/10,alpha:gone?1-t:1});
 }return out;
}
export function canAct(s?:Snapshot){const g=s?.game,b=g?.board;return !!s?.connected&&g?.status==='playing'&&!!b&&!b.over&&b.you>=0&&b.players[b.you]===s.viewerUid&&!b.out?.[b.you]&&b.turnUid===s.viewerUid}
export function mayReplay(prev:Snapshot|undefined,s:Snapshot){return !!prev?.connected&&s.connected&&s.game.id===prev.game.id&&s.game.version===prev.game.version+1&&(s.game.board?.shotSeq??0)===(prev.game.board?.shotSeq??0)+1}
export function makeIntent(s:Snapshot|undefined,action:Record<string,unknown>):Record<string,unknown>|null{
 if(!s||!s.game.board||!s.connected||!Number.isSafeInteger(s.game.version)||s.game.status!=='playing')return null;
 const b=s.game.board, version=s.game.version;
 if(action.type==='resign'&&!b.over&&b.you>=0&&b.players[b.you]===s.viewerUid&&!b.out?.[b.you])return {type:'resign',version};
 if(!canAct(s))return null;
 if(s.game.kind==='ludo'){
 if(action.type==='roll'&&b.canRoll)return {type:'roll',version};
 if(action.type==='move'&&typeof action.piece==='number'&&b.legal?.includes(action.piece))return {type:'move',piece:action.piece,version};
 }else if(s.game.kind==='carrom'&&action.type==='shoot'){
 const {x,angle,power}=action;
 if(typeof x==='number'&&x>=0&&x<=1&&typeof angle==='number'&&Math.abs(angle)<=1.45&&typeof power==='number'&&power>=0&&power<=1)return {type:'shoot',x,angle,power,version};
 }return null;
}

/** Native angular/power ranges, with a downward pull and a touch-sized deadzone.
 * x/y are finger DELTAS from pointer down, in board units (not an absolute fingertip position).
 */
export function carromPull(dx:number,dy:number,boardUnitsPerPixel:number) {
 const distance=Math.hypot(dx,dy);
 if(!Number.isFinite(distance)||!Number.isFinite(boardUnitsPerPixel)||boardUnitsPerPixel<=0||
    dy<Math.max(24,5*boardUnitsPerPixel)||distance<Math.max(34,10*boardUnitsPerPixel))return null;
 return {angle:Math.min(1.45,Math.max(-1.45,Math.atan2(-dx,dy))),power:Math.min(1,Math.max(0,(distance-26)/214))};
}
