import { createArcadeTransport } from './transport.mjs';

const loc=new URL(location.href);
const kind=loc.pathname.match(/^\/g\/([a-z][a-z0-9-]{0,47})\/[A-Za-z0-9][A-Za-z0-9._-]{0,63}\//)?.[1];
if(kind){
  const transport=createArcadeTransport(loc,kind);
  // Compatibility aliases during individual game ports. No native bridge or token.
  window.voiceUpArcadeTransport=transport;
  window.voiceUpGameTransport=transport;
  window.voiceUpWheelTransport=transport;
}
