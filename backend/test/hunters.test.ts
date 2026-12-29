import {it,expect} from 'vitest'
import {advance,pose,shoot,spawn,type Field} from '../src/games/flight.js'

it('keeps the arena alive and pays only the killing shot',()=>{
 const s:Field={d:[],k:0,serial:0,boss:false}
 advance(s,10000)
 expect(s.d).toHaveLength(9)
 const d=spawn(s,1,10000,false,1,400)
 d.hp=2;s.d=[d]
 const {x,y}=pose(d,10000)
 expect(shoot(s,x,y,10000,10000).reward).toBe(0)
 expect(shoot(s,x,y,10000,10000).reward).toBe(d.reward)
 expect(shoot(s,x,y,10000,10000).reward).toBe(0)
 s.k=10;advance(s,10100)
 const boss=s.d[0]!
 expect(boss.b).toBe(true)
 boss.hp=1
 const pos=pose(boss,10100)
 expect(shoot(s,pos.x,pos.y,10100,10100).reward).toBe(40)
 expect(s.boss).toBe(false)
 expect(s.d).toHaveLength(9)
})
