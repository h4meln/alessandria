package model

import (
 "errors"
 "fmt"
 "math"
)

type Word struct { Text string `json:"text"`; Start float64 `json:"start"`; End float64 `json:"end"` }
type Phrase struct { Words []Word `json:"words"`; Start float64 `json:"start"`; End float64 `json:"end"` }
type Paragraph struct { Phrases []Phrase `json:"phrases"`; Start float64 `json:"start"`; End float64 `json:"end"` }
type Alignment struct { Paragraphs []Paragraph `json:"paragraphs"` }

type Entry struct { Text string `json:"text"`; Start float64 `json:"start"`; End float64 `json:"end"` }
type Index struct { Words []Entry `json:"words"`; Phrases []Entry `json:"phrases"`; Paragraphs []Entry `json:"paragraphs"` }

func BuildIndex(a Alignment) (Index, error) {
 var out Index
 valid := func(start,end float64) bool { return !math.IsNaN(start) && !math.IsNaN(end) && !math.IsInf(start,0) && !math.IsInf(end,0) && start>=0 && end>start }
 for pi,p := range a.Paragraphs {
  if !valid(p.Start,p.End) { return out,fmt.Errorf("paragrafo %d: intervallo non valido",pi+1) }
  out.Paragraphs=append(out.Paragraphs,Entry{Start:p.Start,End:p.End,Text:fmt.Sprintf("Paragrafo %d",pi+1)})
  for fi,f := range p.Phrases {
   if !valid(f.Start,f.End) || f.Start<p.Start || f.End>p.End {return out,fmt.Errorf("frase %d del paragrafo %d: intervallo non valido",fi+1,pi+1)}
   phraseText:=""
   for wi,w := range f.Words {
    if !valid(w.Start,w.End) || w.Start<f.Start || w.End>f.End {return out,fmt.Errorf("parola %d della frase %d: intervallo non valido",wi+1,fi+1)}
    if len(out.Words)>0 && w.Start<out.Words[len(out.Words)-1].Start {return out,errors.New("le parole devono essere ordinate per timestamp")}
    out.Words=append(out.Words,Entry{Text:w.Text,Start:w.Start,End:w.End})
    if phraseText!="" {phraseText+=" "}; phraseText+=w.Text
   }
   out.Phrases=append(out.Phrases,Entry{Text:phraseText,Start:f.Start,End:f.End})
  }
 }
 if len(out.Words)==0 {return out,errors.New("il JSON non contiene parole")}
 return out,nil
}
