package player

import (
 "errors"
 "fmt"
 "os"
 "sync"
 "time"

 "github.com/gopxl/beep"
 "github.com/gopxl/beep/mp3"
 "github.com/gopxl/beep/speaker"
)

type Player struct {mu sync.Mutex; stream beep.StreamSeekCloser; format beep.Format; ctrl *beep.Ctrl; initialized bool; sampleRate beep.SampleRate}
func New() *Player {return &Player{}}
func (p *Player) Load(path string) (float64,error) {
 f,err:=os.Open(path); if err!=nil{return 0,err}
 stream,format,err:=mp3.Decode(f); if err!=nil{f.Close();return 0,fmt.Errorf("decodifica MP3: %w",err)}
 p.mu.Lock();defer p.mu.Unlock()
 if p.initialized && format.SampleRate!=p.sampleRate {stream.Close();return 0,errors.New("MVP 0.1: per cambiare MP3 con sample rate diverso, riavvia l'app")}
 if !p.initialized {if err:=speaker.Init(format.SampleRate,format.SampleRate.N(time.Second/10));err!=nil{stream.Close();return 0,err};p.initialized=true;p.sampleRate=format.SampleRate}
 speaker.Clear()
 if p.stream!=nil {p.stream.Close()}
 p.stream=stream;p.format=format;p.ctrl=&beep.Ctrl{Streamer:stream,Paused:true}
 speaker.Play(p.ctrl)
 return format.SampleRate.D(stream.Len()).Seconds(),nil
}
func(p *Player) Seek(t float64) error {
 p.mu.Lock();defer p.mu.Unlock()
 if p.stream==nil{return errors.New("nessun audio caricato")}
 sample:=p.format.SampleRate.N(time.Duration(t*float64(time.Second)))
 if sample<0{sample=0};if sample>=p.stream.Len(){sample=p.stream.Len()-1};if sample<0{sample=0}
 speaker.Lock();defer speaker.Unlock();return p.stream.Seek(sample)
}
func(p *Player) Position()float64{p.mu.Lock();defer p.mu.Unlock();if p.stream==nil{return 0};speaker.Lock();defer speaker.Unlock();return p.format.SampleRate.D(p.stream.Position()).Seconds()}
func(p *Player) Pause(paused bool){p.mu.Lock();defer p.mu.Unlock();if p.ctrl!=nil{speaker.Lock();p.ctrl.Paused=paused;speaker.Unlock()}}
func(p *Player) Close(){p.mu.Lock();defer p.mu.Unlock();if p.initialized{speaker.Clear()};if p.stream!=nil{p.stream.Close();p.stream=nil}}
