import test from 'node:test';
import assert from 'node:assert/strict';
import {rebaseEpub} from '../src/epub-anchors.js';
import {narrationBuffer} from '../src/audiobook-alignment.js';

test('EPUB recovery moves bookmarks, resume, ink, erasures and verified word offsets together',()=>{
  const b={page:0,pageOffset:7,marks:{'0:7':true},edits:{},ink:{0:[{anchor:7,ranges:[[7,11]],erasedRanges:[[7,8]]}]}};
  const cue={offset:7,endOffset:11,start:1,end:3};
  const links=[{ebookLink:{repairWindows:[{cues:[cue]}]}}];
  rebaseEpub(b,[{text:'first\n\nlast'}],[{text:'first\n\nverse\n\nlast'}],links);
  assert.equal(b.pageOffset,14);
  assert.deepEqual(b.marks,{'0:14':true});
  assert.deepEqual(b.ink[0],[{anchor:14,ranges:[[14,18]],erasedRanges:[[14,15]]}]);
  assert.deepEqual(cue,{offset:14,endOffset:18,start:1,end:3});
});
test('an ambiguous edit never gets reassigned to guessed text',()=>{
  const b={page:0,marks:{},edits:{0:'my edit'},ink:{}};
  const original=structuredClone(b);
  assert.equal(rebaseEpub(b,[{text:'hello'}],[{text:'hello\n\nverse'}]),null);
  assert.deepEqual(b,original);
});
test('a failed migration keeps the original measured words and annotations',()=>{
  const b={page:0,pageOffset:7,marks:{'0:7':true},edits:{},ink:{}};
  const audio={ebookLink:{repairWindows:[{cues:[{offset:0,endOffset:5},{offset:7,endOffset:11}]}]}};
  const copy=structuredClone([b,audio]);
  assert.equal(rebaseEpub(b,[{text:'first\n\nlast'}],[{text:'first\n\nverse'}],[audio]),null);
  assert.deepEqual([b,audio],copy);
});
test('bounded refill skips covered windows and can retry after expiry or seek',()=>{
  const b=narrationBuffer();
  assert.equal(b.next(40,400,90,t=>t>60),70);
  assert.equal(b.next(40,400,90,t=>t>150),undefined);
  assert.equal(b.next(40,42,90,()=>true),41.99);
  assert.equal(b.next(42,42,90,()=>true),undefined);
  for(let i=0;i<99;i++)b.record(i,i);
  assert.equal(b.attempts(101).length,12);
  assert.deepEqual(b.attempts(45100),[]);
  b.record(10,50000);b.clear();
  assert.deepEqual(b.attempts(50001),[]);
});
