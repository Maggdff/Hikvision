import { describe, it, expect } from 'vitest';
import { orbitEngine as engine, type OrbitState } from '../src/games/orbit.js';

const start = () => engine.init(['sun', 'moon'], () => .2);
const play = (s:OrbitState,column:number,type='drop') =>
  engine.act(s, s.players[s.turn]!, {column,type}, Math.random);

describe('Orbit', () => {
  it.each([
    [0,1,0,2,0,1,0],
    [0,0,1,1,2,2,3],
    [0,1,1,2,5,2,2,3,5,3,6,3,3],
    [6,5,5,4,1,4,4,3,1,3,0,3,3],
  ].map(moves=>({moves})))('scores lines including both diagonals $moves',({moves})=>{
    const s=start();
    for (const c of moves) play(s,c);
    expect(engine.winner(s)).toBe('sun');
    expect(s.lines.length).toBe(4);
    expect(()=>play(s,0)).toThrow('game_not_playing');
  });

  it('prevents extra pulls, illegal columns and out-of-turn moves without mutating',()=>{
    const s=start();
    expect(()=>engine.act(s,'moon',{type:'drop',column:0},Math.random)).toThrow('not_your_turn');
    expect(()=>engine.act(s,'guest',{type:'resign'},Math.random)).toThrow('not_a_player');
    for(const c of [-1,7,3.5]) expect(()=>play(s,c)).toThrow('invalid_move');
    for (let i=0;i<6;i++) play(s,0);
    expect(()=>play(s,0)).toThrow('illegal_move');
    play(s,0,'pull');
    expect(s.columns[0]).toEqual([1,0,1,0,1]);
    play(s,0,'pull');
    const saved=structuredClone(s);
    expect(()=>play(s,0,'pull')).toThrow('illegal_move');
    expect(s).toEqual(saved);
  });

  it('credits opponent and handles a simultaneous win as a draw',()=>{
    const s=start();
    s.columns=[[1],[1],[1],[0,1],[],[],[]];
    expect(()=>play(s,0,'pull')).toThrow('illegal_move');
    play(s,3,'pull');
    expect(s.winner).toBe('moon');
    const draw=start();
    draw.columns=[[1,0],[1,0],[1,0],[0,1,0],[],[],[]];
    play(draw,3,'pull');
    expect(draw.result).toBe('draw');
    expect(draw.winner).toBeNull();
    expect(draw.lines).toHaveLength(8);
  });

  it('ends once on resignation or timeout',()=>{
    const s=start();
    engine.act(s,'moon',{type:'resign'},Math.random);
    engine.timeout(s,Math.random);
    expect(s.winner).toBe('sun');
    const late=start();
    engine.timeout(late,Math.random);
    expect(late.winner).toBe('moon');
    expect(late.result).toBe('timeout');
  });
});
