# Windows PowerShell, with the offline Microsoft voices installed.
$ErrorActionPreference='Stop'
$root = Join-Path (Resolve-Path "$PSScriptRoot/../..") '.reader-npm-cache/live/fixture/flutter_assets'
New-Item -ItemType Directory -Force -Path $root | Out-Null
Add-Type -AssemblyName System.Speech
Add-Type -ReferencedAssemblies System.Speech -TypeDefinition @'
using System;
using System.IO;
using System.Speech.AudioFormat;
using System.Speech.Synthesis;
public static class Narrator {
  public static void Read(string root, string text) {
    using(var engine = new SpeechSynthesizer())
    using(var clock = File.CreateText(Path.Combine(root,"reference.csv"))) {
      engine.SelectVoice("Microsoft David Desktop");
      engine.Rate=0;
      engine.SetOutputToWaveFile(Path.Combine(root,"live.wav"),new SpeechAudioFormatInfo(16000,AudioBitsPerSample.Sixteen,AudioChannel.Mono));
      engine.SpeakProgress += (s,e) => clock.WriteLine("{0},{1},{2}",e.CharacterPosition,e.CharacterCount,(long)e.AudioPosition.TotalMilliseconds);
      engine.Speak(text);
      engine.SetOutputToNull();
    }
  }
}
'@
$story=@'
When the fishing boat returned to the harbor, the street lights were still on. A thin line of yellow appeared above the mountains. We waited by the wooden gate with a basket of bread and three small bottles of water. The captain waved at us from the upper deck. He looked tired, but his voice was clear and strong.

My sister ran down the narrow path to meet him. She had been waiting all winter to hear about his journey to the northern islands. On the first night at sea, he told us, there was so much fog that nobody could see the stars. A young sailor heard the distant sound of a bell and pointed toward the coast.

They dropped the anchor in a quiet bay and slept until morning. When the sun came up, a family of gray birds was sitting on the railing. Far away on the beach a man was building a small fire. His daughter carried dry branches from the forest and laid them in a pile on the sand.

The captain took a little green notebook out of his pocket and opened it at the middle. There was a picture of a red house with a round window and a blue door. Behind the house a steep road climbed toward an old stone tower. He had drawn the picture while the crew repaired a broken rope.

We walked past the market and stopped to buy some apples. A woman in a white dress was arranging flowers in glass jars. The smell of coffee drifted from a shop on the corner. Inside the shop a boy was trying to teach his dog to sit still while he played the piano.

By noon we had reached the station. Our train was late, so we found a bench under a tall tree and shared the last of the bread. The captain put his bag on the ground and began another story. This time he spoke about the night the wind changed and carried the boat far out into the open ocean.

Every wave seemed higher than the last. The rain was so heavy that the men could barely hear each other. Then a flash of lightning revealed the shape of another ship. Its engines had stopped and a single lamp was swinging above the empty deck. They turned around and went back to help.

A loud whistle interrupted the story. We picked up our bags and hurried across the platform. From the train we could see the river winding between the fields. My sister opened the little notebook and began to draw the bridge as we crossed it. The captain smiled and closed his eyes.

At the next town a baker climbed aboard with a box of warm rolls. He offered one to each of us and asked where we were going. We told him that our grandmother lived in a village near the lake. He knew the village well and remembered the cherry trees in her garden.

The afternoon passed slowly. Dark clouds gathered over the hills and a few drops of rain touched the glass. We watched the sheep move across a green meadow. In the distance the silver roof of a church shone through the mist. Soon we would be home again, with another story to tell.
'@
$story=$story.Replace([string][char]13,'').Trim()
[IO.File]::WriteAllText((Join-Path $root 'live.txt'), $story, [Text.UTF8Encoding]::new($false))
[Narrator]::Read($root,$story)
"Generated $($story.Split(' ').Length) words"
Get-Content "$root/reference.csv" -First 4
Get-Content "$root/reference.csv" -Tail 4
Get-Item "$root/live.wav"|Select-Object Name,Length
