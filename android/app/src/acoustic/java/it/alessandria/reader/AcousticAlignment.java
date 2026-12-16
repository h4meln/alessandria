package it.alessandria.reader;

import ai.onnxruntime.OnnxTensor;
import ai.onnxruntime.OrtEnvironment;
import ai.onnxruntime.OrtSession;
import java.io.File;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.StandardCopyOption;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.FloatBuffer;
import java.util.Arrays;
import java.util.Collections;
import java.util.ArrayList;
import java.util.Locale;
import java.util.regex.Pattern;
import java.util.regex.Matcher;
import org.json.JSONArray;
import org.json.JSONObject;

/** Italian wav2vec2 word alignment for the optional offline model pack. */
public final class AcousticAlignment {
    private static final String LETTERS = "'-abcdefghijklmnopqrstuvwxyzàáèéìíòóùúš";
    private static final Pattern WORD = Pattern.compile("[\\p{L}\\p{N}]+(?:['’-][\\p{L}\\p{N}]+)*");
    private record Word(int start, int end, int first, int stop) {}

    public static String align(File model, File cache, byte[] pcm, double origin, String reference) throws Exception {
        String key = android.util.Base64.encodeToString(
            java.security.MessageDigest.getInstance("SHA-256").digest(pcm),
            android.util.Base64.NO_WRAP | android.util.Base64.URL_SAFE | android.util.Base64.NO_PADDING);
        File directory = new File(cache, "ctc-v1-" + model.getName());
        File entry = new File(directory, key + ".frames");
        float[][] scores = emissions.get(key);
        if (scores == null) {
            scores = readScores(entry, pcm.length / 2);
            if (scores == null) {
                scores = infer(model, pcm);
                storeScores(directory, entry, scores);
            }
            emissions.put(key, scores);
        }
        JSONArray best = new JSONArray();
        double bestQuality = 0;
        for (boolean separators : new boolean[]{true,false}) {
          // Punctuation within an ebook word may be silent in the narration.
          boolean hasJoiner = reference.matches("(?s).*['’-].*");
          for (int spelling = 0; spelling <= (hasJoiner ? 1 : 0); spelling++) {
            JSONArray cues = path(scores, origin, reference, separators, spelling == 1);
            double quality = 0;
            for (int i=0;i<cues.length();i++) {
                double confidence=cues.getJSONObject(i).getDouble("confidence");
                quality += confidence + (confidence >= .7 ? 1000 : 0);
            }
            if (quality > bestQuality) { best=cues; bestQuality=quality; }
          }
        }
        return new JSONObject().put("format","alessandria-ctc-v1").put("reference",reference)
            .put("cues",best).put("heard",greedyWords(scores, origin)).toString();
    }

    // Decode without the ebook so a forced spelling cannot supply its own evidence.
    private static JSONArray greedyWords(float[][] scores, double origin) throws Exception {
        JSONArray words = new JSONArray();
        StringBuilder text = new StringBuilder();
        JSONArray onsets = new JSONArray();
        int previous = -1, first = 0, last = 0;
        double confidence = 1, peak = 0;
        for (int frame = 0; frame <= scores.length; frame++) {
            int symbol = 4;
            if (frame < scores.length) {
                float[] row = scores[frame];
                symbol = 0;
                for (int i = 1; i < row.length; i++) if (row[i] > row[symbol]) symbol = i;
            }
            if (symbol != previous && previous >= 5) confidence = Math.min(confidence, peak);
            if (symbol == 4 && text.length() > 0) {
                words.put(new JSONObject().put("word", text.toString())
                    .put("start", origin + (320 * first + 200) / 16000.0)
                    .put("end", origin + (320 * (last + 1) + 200) / 16000.0)
                    .put("confidence", confidence).put("onsets", onsets));
                text.setLength(0);
                onsets = new JSONArray();
                confidence = 1;
            } else if (symbol >= 5) {
                if (text.length() == 0) first = frame;
                if (previous != symbol) {
                    text.append(LETTERS.charAt(symbol - 5));
                    onsets.put(origin + (320 * frame + 200) / 16000.0);
                    peak = 0;
                }
                peak = Math.max(peak, Math.exp(scores[frame][symbol]));
                last = frame;
            } else if (symbol > 0 && symbol < 4) {
                confidence = 0;
            }
            previous = symbol;
        }
        return words;
    }

    private static float[][] readScores(File entry, int samples) {
        int frames = (samples - 400) / 320 + 1;
        if (frames <= 0 || entry.length() != (long) frames * 44 * Float.BYTES) return null;
        try {
            FloatBuffer data = ByteBuffer.wrap(Files.readAllBytes(entry.toPath())).asFloatBuffer();
            float[][] scores = new float[frames][44];
            for (float[] row : scores) data.get(row);
            entry.setLastModified(System.currentTimeMillis());
            return scores;
        } catch (IOException failure) { return null; }
    }

    private static void storeScores(File directory, File entry, float[][] scores) {
        if (!directory.isDirectory() && !directory.mkdirs()) return;
        File pending = new File(directory, "pending");
        try {
            ByteBuffer bytes = ByteBuffer.allocate(scores.length * 44 * Float.BYTES);
            FloatBuffer data = bytes.asFloatBuffer();
            for (float[] row : scores) data.put(row);
            Files.write(pending.toPath(), bytes.array());
            Files.move(pending.toPath(), entry.toPath(), StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE);
            File[] entries = directory.listFiles((dir, name) -> name.endsWith(".frames"));
            if (entries == null || entries.length <= 48) return;
            Arrays.sort(entries, java.util.Comparator.comparingLong(File::lastModified));
            for (int i = 0; i < entries.length - 48; i++) Files.deleteIfExists(entries[i].toPath());
        } catch (IOException failure) {
            // A full or evicted cache must never stop live alignment.
            pending.delete();
        }
    }

    // A nearby grey word can reuse the same recording with a shorter reference.
    // Only acoustic scores are retained, bounded to about five MiB.
    private static final java.util.Map<String,float[][]> emissions =
        java.util.Collections.synchronizedMap(new java.util.LinkedHashMap<>(32,.75f,true) {
            @Override protected boolean removeEldestEntry(java.util.Map.Entry<String,float[][]> entry) {
                return size() > 24;
            }
        });

    private static float[][] infer(File model, byte[] pcm) throws Exception {
        ByteBuffer input = ByteBuffer.wrap(pcm).order(ByteOrder.LITTLE_ENDIAN);
        float[] values = new float[pcm.length / 2];
        double mean = 0, variance = 0;
        for (int i = 0; i < values.length; i++) { values[i] = input.getShort(); mean += values[i]; }
        mean /= values.length;
        for (float sample : values) variance += (sample - mean) * (sample - mean);
        double deviation = Math.max(1e-7, Math.sqrt(variance / values.length));
        for (int i = 0; i < values.length; i++) values[i] = (float)((values[i] - mean) / deviation);
        OrtEnvironment env = OrtEnvironment.getEnvironment();
        float[][] scores;
        try (OrtSession.SessionOptions opts = new OrtSession.SessionOptions()) {
            opts.setIntraOpNumThreads(Runtime.getRuntime().availableProcessors() >= 6 ? 2 : 1);
            opts.setInterOpNumThreads(1);
            try (OrtSession session = env.createSession(model.getAbsolutePath(), opts);
                 OnnxTensor tensor = OnnxTensor.createTensor(env, FloatBuffer.wrap(values), new long[]{1,values.length});
                 OrtSession.Result result = session.run(Collections.singletonMap("input_values", tensor))) {
                scores = ((float[][][]) result.get(0).getValue())[0];
            }
        }
        for (float[] row : scores) {
            if (row.length != 44) throw new IllegalArgumentException("Unexpected Italian model vocabulary");
            float max = Float.NEGATIVE_INFINITY;
            for (float x : row) max = Math.max(max,x);
            double sum = 0;
            for (float x : row) sum += Math.exp(x-max);
            double norm = max + Math.log(sum);
            for (int i=0;i<row.length;i++) row[i] -= norm;
        }
        return scores;
    }

    private static JSONArray path(float[][] scores,double origin,String reference,boolean separators,boolean silentJoiners) throws Exception {
        ArrayList<Integer> labels=new ArrayList<>();
        ArrayList<Word> words=new ArrayList<>();
        Matcher matcher=WORD.matcher(reference);
        while (matcher.find()) {
            String letters=switch(matcher.group()) {
                case "II" -> "secondo"; case "III" -> "terzo"; case "IV" -> "quarto";
                case "VI" -> "sesto"; case "VII" -> "settimo"; case "VIII" -> "ottavo";
                case "IX" -> "nono"; case "XI" -> "undicesimo";
                default -> matcher.group().toLowerCase(Locale.ITALIAN).replace('’','\'');
            };
            if (!labels.isEmpty() && separators) labels.add(4);
            int first=labels.size();
            for (char ch:letters.toCharArray()) {
                if (silentJoiners && (ch == '\'' || ch == '-')) continue;
                int index=LETTERS.indexOf(ch);
                if(index<0) return new JSONArray();
                labels.add(5+index);
            }
            words.add(new Word(matcher.start(),matcher.end(),first,labels.size()));
        }
        if(labels.isEmpty()) return new JSONArray();
        int states=2*labels.size()+1, terminal=states-2;
        int[] symbols=new int[states];
        for(int i=0;i<labels.size();i++) symbols[2*i+1]=labels.get(i);
        float[] prev=new float[states], next=new float[states];
        Arrays.fill(prev,Float.NEGATIVE_INFINITY); prev[0]=0;
        byte[][] trace=new byte[scores.length][states];
        float best=Float.NEGATIVE_INFINITY;
        int lastFrame=0;
        for(int f=0;f<scores.length;f++) {
            next[0]=0;
            for(int j=1;j<states;j++) {
                int step=0;
                if(prev[j-1]>prev[j]) step=1;
                if(j>1 && (j&1)==1 && symbols[j]!=symbols[j-2] && prev[j-2]>prev[j-step]) step=2;
                trace[f][j]=(byte)step;
                next[j]=prev[j-step]+scores[f][symbols[j]];
            }
            if(next[terminal]>best){best=next[terminal];lastFrame=f;}
            float[] swap=prev; prev=next; next=swap;
        }
        if(!Float.isFinite(best)) return new JSONArray();
        int[] begin=new int[labels.size()],end=new int[labels.size()];
        float[] posterior=new float[labels.size()];
        for(int f=lastFrame,j=terminal; f>=0 && j>0;f--) {
            if((j&1)==1) {
                int k=j/2; begin[k]=f; end[k]=Math.max(end[k],f+1);
                posterior[k]=Math.max(posterior[k],(float)Math.exp(scores[f][symbols[j]]));
            }
            j-=trace[f][j];
        }
        JSONArray cues=new JSONArray();
        for(Word word:words) {
            double confidence=0;
            for(int k=word.first;k<word.stop;k++) confidence+=posterior[k];
            confidence/=word.stop-word.first;
            if(confidence<.42) continue;
            cues.put(new JSONObject().put("offset",word.start).put("endOffset",word.end)
                .put("start",origin+(320*begin[word.first]+200)/16000.0)
                .put("end",origin+(320*end[word.stop-1]+200)/16000.0).put("confidence",confidence));
        }
        return cues.length() >= Math.max(5,words.size()*.65) ? cues : new JSONArray();
    }
}
