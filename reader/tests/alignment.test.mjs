import test from 'node:test';
import assert from 'node:assert/strict';
import {corroborateAcousticWords} from '../src/audiobook-alignment.js';
import {verifyItalianReadings} from '../src/audiobook-alignment.js';
import {verifiedOmissions} from '../src/audiobook-alignment.js';
import {shortWordAttack, acousticPassage, sequentialNarrationWords, consistentWithNarration, scoredNarrationVariants} from '../src/audiobook-alignment.js';

test('confirm independently heard alternate wording only between timed neighbors', () => {
  const ref='quelle frasi nuove';
  const anchors=[{offset:0,start:2,end:2.3},{offset:13,start:2.8,end:3}];
  const heard=[{word:'quelle',start:2,end:2.3},{word:'parole',start:2.36,end:2.72,confidence:.98},
    {word:'nuove',start:2.8,end:3}];
  const clip={origin:0,result:{segments:[{words:heard.map(w=>({...w,text:w.word}))}]}};
  const match=()=>scoredNarrationVariants(ref,anchors,[],heard,[clip]);
  assert.equal(match()[0]?.spoken,'parole');
  assert.equal(match()[0]?.start,2.36);
  clip.result.segments[0].words[1].text='altro';
  assert.equal(match().length,0);
});

test('split joined narration only at measured acoustic letter onsets', () => {
  const anchors = [{offset:0,endOffset:4,start:4,end:4.22,confidence:.98},
    {offset:9,endOffset:15,start:4.58,end:5,confidence:.99}];
  const heard = [{word:'quelché',start:4,end:4.53,confidence:.97,onsets:[4,4.03,4.1,4.18,4.26,4.32,4.4]},
    {word:'pareva',start:4.58,end:5,confidence:.96}];
  assert.equal(verifyItalianReadings('quel che pareva',anchors,heard)[1].start,4.26);
  delete heard[0].onsets;
  assert.equal(verifyItalianReadings('quel che pareva',anchors,heard).length,2);
});

test('a printed omission requires independent adjacent flanks and no contrary speech', () => {
  const ref = 'qui è possibile';
  const anchors = [{offset:0,start:4,end:4.2},{offset:6,start:4.32,end:4.7}];
  const heard = ['qui','possibile'].map((word,i)=>({...anchors[i],word,confidence:.99}));
  const clip = {origin:4,result:{segments:[{words:heard.map(w=>({text:w.word,start:w.start-4,end:w.end-4}))}]}};
  assert.deepEqual(verifiedOmissions(ref,anchors,heard,[clip]).map(w=>w.word),['è']);
  assert.equal(verifiedOmissions(ref,anchors,heard,[]).length,0);
  clip.result.segments[0].words.splice(1,0,{text:'è',start:.22,end:.26});
  assert.equal(verifiedOmissions(ref,anchors,heard,[clip]).length,0);
});

test('Italian pronunciation variants require a measured vowel and both neighboring words', () => {
  const reference = 'vado ad aprire';
  const cues = [{offset:0,endOffset:4,start:1,end:1.3,confidence:.98},
    {offset:8,endOffset:14,start:1.5,end:2,confidence:.99}];
  const heard = [{word:'vado',...cues[0]}, {word:'a',start:1.32,end:1.41,confidence:.93},
    {word:'aprire',...cues[1]}];
  assert.equal(verifyItalianReadings(reference,cues,heard)[1].start,1.32);
  assert.equal(verifyItalianReadings(reference,cues,[heard[0],heard[2]]).length,2);
  assert.equal(verifyItalianReadings(reference,cues,[heard[0],{...heard[1],word:'e'},heard[2]]).length,2);
});

test('require both timed neighbors and independent speech before corroborating an uncertain word', () => {
  const words = ['da', 'Ro’sanna', 'qualcuno'];
  const cues = words.map((word, i) => ({word, offset:i*10, start:20+i, end:20.5+i, confidence:i===1?.57:.96}));
  const heard = ['da', 'Rosanna', 'qual', 'cuno'].map((text,i) => ({text, start:Math.min(i,2.2), end:Math.min(i+.5,2.7)}));
  const check = () => corroborateAcousticWords([{cues}], [{origin:20,result:{segments:[{words:heard}]}}]);
  assert.equal(check()[0]?.start,21);
  heard[1].text='domani';
  assert.equal(check().length,0);
  heard[1].text='Rosanna';
  heard[0].text='altro';
  assert.equal(check().length,0);
});
import {compatibleWordCorrection} from '../src/audiobook-alignment.js';
import {exactNarrationRuns, tokens, choosePreparationProbe, preparationComplete, nextPreparationProbe, calibrateWindow, mergeTimingEvidence, estimateNarrationGap, createTimedWordAligner} from '../src/audiobook-alignment.js';

test('retain a measured word across a small decoder boundary disagreement', () => {
  const anchors = [
    {offset:0, endOffset:2, start:1, end:1.32},
    {offset:7, endOffset:10, start:1.55, end:1.9},
  ];
  const word = {offset:3, endOffset:6, start:1.30, end:1.56};
  assert.deepEqual(mergeTimingEvidence(anchors, [word]), [
    anchors[0], {...word, start:1.32, end:1.55}, anchors[1],
  ]);
  assert.deepEqual(mergeTimingEvidence(anchors, [{...word, start:1.1}]), anchors);
});

test('an early partial-word tap cannot hide an acoustically verified preceding word', () => {
  const text = 'near semi-circle';
  const partial = {offset:5,endOffset:9,start:1.2,end:1.35};
  const other = {offset:0,endOffset:4,start:1,end:1.4,confidence:.98};
  assert.equal(compatibleWordCorrection(text, partial, [other]), false);
  assert.equal(compatibleWordCorrection(text, {...partial,start:1.5,end:1.65}, [other]), true);
  assert.equal(compatibleWordCorrection(text, {...partial,endOffset:16}, [other]), true);
});

test('repair overlapping decoder clocks without accepting a single repeated word', () => {
  const cues = Array.from({length: 8}, (_, i) => ({offset:i*8,endOffset:i*8+5,start:i+22,end:i+22.4}));
  const reference = cues.map(c => ({...c,start:c.start-18,end:c.end-18}));
  assert.equal(calibrateWindow(cues,reference,30),-18);
  assert.equal(calibrateWindow(cues.slice(0,1),reference,30),0);
  assert.deepEqual(mergeTimingEvidence(reference,cues),reference);
});

test('retain words around an omitted passage and avoid an ambiguous repeated phrase', () => {
  const script='the bell rang again the bell rang again beyond the narrow bridge a traveler found the quiet village';
  const words='beyond the narrow bridge traveler found the quiet village'.split(' ').map((text,i)=>({text,start:i,end:i+.4}));
  const align=createTimedWordAligner(script);
  const cues=align([{words}]);
  assert.ok(cues.length >= 4);
  assert.ok(cues.every(c=>c.offset>=script.indexOf('beyond')));
  assert.equal(align([{words:words.slice(0,4).map((w,i)=>({...w,text:['the','bell','rang','again'][i]}))}]).length,0);
});

test('following and seeking invert the same clock across overlapping measured pauses', () => {
  const clock = {unitsAt: x => x, offsetAt: x => x, unitsPerSecond: 2};
  const left = {end: 20, endOffset: 100};
  const right = {start: 31, offset: 116};
  const pauses = [[22, 24], [23, 25]];
  const at = t => estimateNarrationGap(clock, left, right, t, 'offset', pauses, true);
  assert.equal(at(22), at(24.9));
  for (const time of [20.5, 21.5, 25.5, 27, 29.5, 30.5]) {
    const sought = estimateNarrationGap(clock, left, right, at(time), 'time', pauses);
    assert.ok(Math.abs(sought - time) < 0.001);
  }
});

test('probe the full estimated reading buffer and require verified words to start', () => {
  const attempted = [6,18,30,42];
  assert.equal(nextPreparationProbe(0,72000,150,attempted),54);
  assert.equal(nextPreparationProbe(0,43,150,attempted),undefined);
  assert.equal(preparationComplete(900,1),false);
  assert.equal(preparationComplete(0,0),false);
  assert.equal(preparationComplete(undefined,undefined),false);
  assert.equal(preparationComplete(900,0),true);
});

test('prioritize useful overlap on the first repairable page', () => {
  const words = [0,24,34,44,86].map(center => ({center,page:8}));
  const attempts = [];
  assert.equal(choosePreparationProbe(words,attempts,0).center,34);
  assert.equal(choosePreparationProbe([...words,{center:2,page:7}],attempts,0).page,7);
  assert.equal(choosePreparationProbe(words,[0,24,34,44,86],0),undefined);
});

test('salvage exact timed phrases without confirming a missing word', () => {
  const text = 'many silent houses line the narrow street behind us';
  const script = tokens(text);
  const measured = script.map((word,i) => ({...word,start:i,end:i+.5}));
  const heard = measured.map(cue => ({text:cue.word,start:cue.start,end:cue.end}));
  const cues = measured.filter(cue => cue.word !== 'behind');
  assert.deepEqual(exactNarrationRuns(text,cues,[{words:heard}]).map(cue=>cue.word),
    ['many','silent','houses','line','the','narrow','street']);
});

test('confirm a matched compound from its measured acoustic interval', () => {
  const words = "camminava nella grande sala quando vide l'antico ritratto dietro la porta chiusa".split(' ');
  const text = words.join(' ').replace("l'antico","l’antico");
  const segments = [{words:words.map((text,i)=>({text,start:i,end:i+.8}))}];
  const cue = createTimedWordAligner(text)(segments).find(c=>c.word==='l’antico');
  assert.ok(cue && !cue.estimated);
  assert.equal(text.slice(cue.offset,cue.endOffset),'l’antico');
  assert.equal(cue.start,6);
});

test('reject old sample clocks that contradict a sequential phrase', () => {
  const phrase = Array.from({length:8}, (_, i) => ({offset:10*i, start:600+i*.3, end:600+i*.3+.24}));
  const sample = {offset:35, start:601, end:601.4};
  assert.equal(consistentWithNarration(sample, phrase), true);
  assert.equal(consistentWithNarration({...sample, start:490, end:490.3}, phrase), false);
  assert.equal(consistentWithNarration({...sample, start:680, end:680.4}, phrase), false);
  assert.equal(consistentWithNarration(sample, [{offset:30,start:700,end:701}]), true);
});

test('sequential recovery requires consecutive measured speech and printed words', () => {
  const text='sotto le stelle brillanti sulla strada';
  const cues=tokens(text).map((w,i)=>({...w,start:i,end:i+.5}));
  const heard=cues.map(c=>({...c,text:c.word}));
  heard[2].text='luci';
  cues[4].estimated=true;
  const matched=sequentialNarrationWords(text,cues,[{words:heard}]);
  assert.deepEqual(matched.map(c=>c.word),['sotto','le']);
});

test('acoustic timing places repeated short words between independent phrase anchors',()=>{
  const script=tokens('first in the lane in the last place');
  const heard=script.map((w,i)=>({word:w.word,start:i*.2,end:i*.2+.12,confidence:.95}));
  const anchors=[0,3,6,7].map(i=>({...script[i],start:heard[i].start+.2}));
  assert.deepEqual(acousticPassage(script,heard,anchors).map(w=>w.start),heard.map(w=>w.start));
  assert.equal(acousticPassage(script,heard,anchors.slice(0,2)).length,0);
});

test('split a joined free decode between acoustic anchors at measured letter onsets',()=>{
  const script=tokens('start small books stand together');
  const heard=['start','smallbooks','stand','together'].map((word,i)=>({
    word,start:i,end:i+.8,confidence:.96,onsets:Array.from(word,(_,j)=>i+.07*j)
  }));
  const known=[0,3,4].map((i,j)=>({...script[i],start:heard[[0,2,3][j]].start}));
  const split=acousticPassage(script,heard,known);
  assert.equal(split.find(c=>c.word==='books').start,1.35);
  delete heard[1].onsets;
  assert.ok(!acousticPassage(script,heard,known).some(c=>c.word==='books'));
});

test('short acoustic attacks respect the previous sound and leave uncertain words alone',()=>{
  const next={start:10,end:10.08,acousticRefined:true,confidence:.95};
  assert.equal(shortWordAttack({end:9.99},next),9.99);
  assert.equal(shortWordAttack({end:9},next),9.96);
  assert.equal(shortWordAttack({end:9},{...next,confidence:.5}),10);
  assert.equal(shortWordAttack({end:9},undefined),undefined);
});
