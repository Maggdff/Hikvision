import {installGame} from './view';
import type {Kind,Transport} from './model';
declare global{interface Window{mountVoiceUpTabletop?:typeof installGame;voiceUpGameTransport?:Transport}}
window.mountVoiceUpTabletop=installGame;
const kind=new URL(location.href).searchParams.get('kind')??location.pathname.match(/\/g\/(ludo|carrom)(?:\/|$)/)?.[1];
if((kind==='ludo'||kind==='carrom')&&window.voiceUpGameTransport)installGame(kind as Kind,window.voiceUpGameTransport,document.getElementById('game')!);
window.dispatchEvent(new Event('voiceup:tabletop-ready'));
