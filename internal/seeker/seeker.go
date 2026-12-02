package seeker

import (
 "sort"
 "audiobook-player/internal/model"
)

func Active(items []model.Entry, t float64) int {
 if len(items)==0{return -1}
 i:=sort.Search(len(items),func(i int)bool{return items[i].Start>t})-1
 if i<0{return -1}; if t>=items[i].End{return -1}; return i
}
func Step(items []model.Entry, t float64, direction int) float64 {
 if len(items)==0{return t}
 i:=sort.Search(len(items),func(i int)bool{return items[i].Start>t+0.025})-1
 if direction>0 {i++} else if i>=0 {i--} else {i=0}
 if i<0{i=0}; if i>=len(items){i=len(items)-1}
 return items[i].Start
}
