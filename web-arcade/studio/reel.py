from pathlib import Path
import subprocess,json,base64,io,wave,sys,math
from array import array
out=Path(sys.argv[1])
folder=Path('studio/out')
rate=32000
video=subprocess.Popen(['ffmpeg','-loglevel','error','-y','-f','image2pipe','-r','30','-vcodec','mjpeg','-i','-','-vf','scale=390:844','-pix_fmt','yuv420p','-c:v','libx264','-threads','3','-preset','veryfast','-crf','17',str(folder/'silent.mp4')],stdin=subprocess.PIPE)
n=0
track=array('h')
for game in ['chess','ludo','domino','uno','carrom']:
 report=json.loads(Path('evidence/motion',game+'.json').read_text())
 frames=json.loads((folder/(game+'-capture.json')).read_text())
 assert report['effects'] and not report['errors']
 start=n/30;origin=frames[0][0]
 for j,(t,raw) in enumerate(frames):
  end=frames[j+1][0] if j+1<len(frames) else t+.55
  data=base64.b64decode(raw)
  while n<round((start+end-origin)*30):
   video.stdin.write(data);n+=1
 track.extend([0]*(round(n/30*rate)-len(track)))
 with wave.open('studio/royal/'+game+'.wav','rb') as w:
  assert w.getframerate()==rate and w.getnchannels()==1
  sample=array('h',w.readframes(w.getnframes()))
 for e in report['effects']:
  at=round((start+(report['epoch']+e['time'])/1000-origin)*rate)
  print(game,round(at/rate,2),round(start,2),round(n/30,2))
  assert start*rate-800<=at<len(track)
  for i in range(min(int(len(sample)/e['rate']),len(track)-at)):
   val=track[at+i]+int(sample[int(i*e['rate'])]*.7)
   track[at+i]=min(32767,max(-32768,val))
video.stdin.close();assert video.wait()==0
with wave.open(str(folder/'mix.wav'),'wb') as w:
 w.setparams((1,2,rate,0,'NONE','not compressed'));w.writeframes(track.tobytes())
subprocess.run(['ffmpeg','-y','-loglevel','error','-i',folder/'silent.mp4','-i',folder/'mix.wav','-c:v','copy','-c:a','aac','-b:a','128k','-movflags','+faststart',out/'VoiceUp-Gameplay.mp4'],check=True)
