package main

import (
 "context"
 "encoding/json"
 "errors"
 "fmt"
 "os"
 "path/filepath"
 "sync"

 "audiobook-player/internal/model"
 "audiobook-player/internal/player"
 "audiobook-player/internal/seeker"
 "github.com/wailsapp/wails/v2/pkg/runtime"
)

type State struct {Loaded bool `json:"loaded"`; Name string `json:"name"`; Duration float64 `json:"duration"`; Position float64 `json:"position"`; Playing bool `json:"playing"`; HasAlignment bool `json:"hasAlignment"`}
type App struct {ctx context.Context; mu sync.Mutex; audio *player.Player; state State; index model.Index}
func NewApp()*App{return &App{audio:player.New()}}
func(a *App)startup(ctx context.Context){a.ctx=ctx}
func(a *App)shutdown(ctx context.Context){a.audio.Close()}
func(a *App)OpenAudio()(State,error){
 path,err:=runtime.OpenFileDialog(a.ctx,runtime.OpenDialogOptions{Title:"Apri audiolibro MP3",Filters:[]runtime.FileFilter{{DisplayName:"MP3",Pattern:"*.mp3"}}});if err!=nil{return State{},err};if path==""{return a.GetState(),nil}
 duration,err:=a.audio.Load(path);if err!=nil{return State{},err}
 a.mu.Lock();a.state=State{Loaded:true,Name:filepath.Base(path),Duration:duration};a.index=model.Index{};a.mu.Unlock();return a.GetState(),nil
}
func(a *App)OpenAlignment()(model.Index,error){
 path,err:=runtime.OpenFileDialog(a.ctx,runtime.OpenDialogOptions{Title:"Apri sincronizzazione JSON",Filters:[]runtime.FileFilter{{DisplayName:"JSON",Pattern:"*.json"}}});if err!=nil{return model.Index{},err};if path==""{return a.GetIndex(),nil}
 return a.LoadAlignment(path)
}
func(a *App)LoadAlignment(path string)(model.Index,error){
 data,err:=os.ReadFile(path);if err!=nil{return model.Index{},err}
 var align model.Alignment;if err:=json.Unmarshal(data,&align);err!=nil{return model.Index{},fmt.Errorf("JSON non valido: %w",err)}
 index,err:=model.BuildIndex(align);if err!=nil{return model.Index{},err}
 a.mu.Lock();a.index=index;a.state.HasAlignment=true;a.mu.Unlock();return index,nil
}
func(a *App)GetIndex()model.Index{a.mu.Lock();defer a.mu.Unlock();return a.index}
func(a *App)GetState()State{a.mu.Lock();s:=a.state;a.mu.Unlock();if s.Loaded{s.Position=a.audio.Position();if s.Position>=s.Duration-0.05 && s.Playing{s.Playing=false;a.mu.Lock();a.state.Playing=false;a.mu.Unlock()}};return s}
func(a *App)SetPlaying(playing bool)(State,error){a.mu.Lock();if !a.state.Loaded{a.mu.Unlock();return State{},errors.New("carica prima un MP3")};a.state.Playing=playing;a.mu.Unlock();a.audio.Pause(!playing);return a.GetState(),nil}
func(a *App)SeekTo(seconds float64)(State,error){a.mu.Lock();s:=a.state;a.mu.Unlock();if !s.Loaded{return State{},errors.New("carica prima un MP3")};if seconds<0{seconds=0};if seconds>s.Duration{seconds=s.Duration};if err:=a.audio.Seek(seconds);err!=nil{return State{},err};return a.GetState(),nil}
func(a *App)Step(level string,direction int)(State,error){
 a.mu.Lock();index:=a.index;has:=a.state.HasAlignment;a.mu.Unlock();if !has{return State{},errors.New("carica prima il JSON di sincronizzazione")}
 var entries []model.Entry;switch level{case "word":entries=index.Words;case "phrase":entries=index.Phrases;case "paragraph":entries=index.Paragraphs;default:return State{},errors.New("livello sconosciuto")}
 t:=seeker.Step(entries,a.audio.Position(),direction);return a.SeekTo(t)
}
