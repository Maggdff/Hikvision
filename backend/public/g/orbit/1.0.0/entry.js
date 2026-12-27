import { installGame } from './board.js';
window.mountVoiceUpBoardGame = installGame;
const route = new URL(location.href);
const value = route.searchParams.get('kind') ?? route.pathname.match(/^\/g\/(chess|orbit)(?:\/|$)/)?.[1];
if ((value === 'chess' || value === 'orbit') && window.voiceUpArcadeTransport)
    installGame(value, window.voiceUpArcadeTransport, document.querySelector('#game'));
window.dispatchEvent(new Event('voiceup:board-ready'));
