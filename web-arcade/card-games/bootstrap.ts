import {installGame} from './index'; import type {Kind,Transport} from './model';
declare global {interface Window {voiceUpGameTransport?:Transport;mountVoiceUpGame?:typeof installGame}}
window.mountVoiceUpGame=installGame;
const url=new URL(location.href);
const kind=url.searchParams.get('game')??url.pathname.match(/^\/g\/(uno|domino)(?:\/|$)/)?.[1];
if(window.voiceUpGameTransport && (kind==='uno'||kind==='domino'))installGame(kind as Kind,window.voiceUpGameTransport,document.querySelector('main')!);
window.dispatchEvent(new Event('voiceup:card-games-ready'));
