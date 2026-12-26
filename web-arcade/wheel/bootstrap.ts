import { installWheel } from "./view";
import type { WheelTransport } from "./model";
declare global {
  interface Window {
    voiceUpWheelTransport?: WheelTransport;
    mountVoiceUpWheel?: typeof installWheel;
  }
}
window.mountVoiceUpWheel=installWheel;
if(window.voiceUpWheelTransport)installWheel(window.voiceUpWheelTransport);
window.dispatchEvent(new Event("voiceup:wheel-ready"));
