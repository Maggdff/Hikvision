import {mountGlobalCat} from './index';import type {Transport} from './model';
declare global {interface Window{voiceUpCatGlobalTransport?:Transport;mountGlobalCat?:typeof mountGlobalCat}}
window.mountGlobalCat=mountGlobalCat;
const inactive:Transport={subscribe(cb){cb(null);return()=>{}},async action(){throw Error('global_transport_unavailable')}};
const main=document.querySelector('main');if(main)mountGlobalCat(window.voiceUpCatGlobalTransport??inactive,main);
window.dispatchEvent(new Event('voiceup:cat-global-ready'));
