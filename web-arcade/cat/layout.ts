export const GW=576,GH=1024;
export const foods=['chicken','tomato','cow','pepper','fish','carrot','shrimp','corn'] as const;
export const values=[10,50,100,500,1000,5000];
export const chipNames=['chip-10','chip-50','chip-100','chip-500','chip-1k','chip-5k'];
// The approved source wheel is deeper than the wireframe. Preserve its roundness and register food to its bowls.
export const wheelScale=.57, wheelOX=288-511.5*wheelScale,wheelOY=415-456.5*wheelScale;
export const bowlCoords=[[512,134],[751,229],[850,457],[752,696],[512,803],[273,696],[173,457],[273,229]]
 .map(([x,y])=>[wheelOX+x!*wheelScale,wheelOY+y!*wheelScale] as [number,number]);
export const chipXs=[126,192,256,320,383,448];
