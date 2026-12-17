package it.alessandria.reader;

import java.text.Normalizer;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.regex.Pattern;

/** Local forced alignment of overlapping text and 20 ms CTC frames.
 * Both ends can be cropped. A printed word alone is never evidence. */
final class TextAlignment {
    private static final String VOCAB = " aienoutsrmkldghybpwcvjzf'qx?";
    private static final Pattern WORD = Pattern.compile("[\\p{L}\\p{N}\\p{M}]+(?:['’-][\\p{L}\\p{N}\\p{M}]+)*");
    private record Token(int offset, String spelling, int first, int end) {}
    record Cue(int offset, String word, int startMs, int endMs) {}

    // Far from the last cue the book-wide speech rate can miss by pages.
    // Vote with unique, ordered seven-letter fragments from the unforced
    // audio decode, then run the same narrow alignment at the winning offset.
    static List<Cue> locate(float[][] scores, int origin, String text) {
        if (text.length() > 65536 || scores.length > 1300) return java.util.Collections.emptyList();
        var heard = new StringBuilder();
        int last = 0;
        for (float[] row : scores) {
            if (row.length != 29) return java.util.Collections.emptyList();
            int k = 0;
            for (int j = 1; j < row.length; j++) if (row[j] > row[k]) k = j;
            if (k != last && k > 0 && k < 28) heard.append(VOCAB.charAt(k));
            last = k;
        }
        var print = new StringBuilder();
        var offsets = new int[text.length()];
        for (int i = 0; i < text.length(); i++) {
            char ch = Character.toLowerCase(text.charAt(i));
            if (ch == '’') ch = '\'';
            if (ch > 127) ch = Normalizer.normalize(String.valueOf(ch), Normalizer.Form.NFD).charAt(0);
            if (VOCAB.indexOf(ch) <= 0 || ch == '?') continue;
            offsets[print.length()] = i;
            print.append(ch);
        }
        var votes = new ArrayList<Integer>();
        int next = 0;
        for (int i = 0; i+7 <= heard.length(); i++) {
            String fragment = heard.substring(i,i+7);
            int k = print.indexOf(fragment);
            if (k < 0 || k != print.lastIndexOf(fragment) || i < next) continue;
            votes.add(k-i);
            next = i+7;
        }
        int peak = 0, pos = -1;
        for (int v : votes) {
            int support = 0;
            for (int u : votes) if (Math.abs(u-v) <= 24) support++;
            if (support > peak) { peak = support; pos = v; }
        }
        if (peak < 6 || peak * 3 <= votes.size() * 2) return java.util.Collections.emptyList();
        int start = offsets[Math.max(0, pos-90)];
        int stop = offsets[Math.min(print.length()-1, pos+heard.length()+90)] + 1;
        while (start > 0 && !Character.isWhitespace(text.charAt(start-1))) start--;
        while (stop < text.length() && !Character.isWhitespace(text.charAt(stop))) stop++;
        var cues = align(scores,origin,text.substring(start,stop));
        if (cues.size() < 12) return java.util.Collections.emptyList();
        var result = new ArrayList<Cue>();
        for (var c : cues) result.add(new Cue(start+c.offset, c.word, c.startMs, c.endMs));
        return result;
    }

    static List<Cue> align(float[][] scores, int origin, String text) {
        if (scores.length == 0 || scores.length > 1300 || text.length() > 1600) return java.util.Collections.emptyList();
        var tokens = new ArrayList<Token>();
        var chars = new StringBuilder();
        var words = WORD.matcher(text);
        while (words.find()) {
            int first = chars.length();
            String normalized = Normalizer.normalize(words.group().toLowerCase(Locale.ROOT), Normalizer.Form.NFD);
            for (int i = 0; i < normalized.length(); i++) {
                char ch = normalized.charAt(i);
                if (Character.getType(ch) == Character.NON_SPACING_MARK || ch == '-') continue;
                int label = VOCAB.indexOf(ch == '’' ? '\'' : ch);
                chars.append((char) (label > 0 ? label : 28));
            }
            tokens.add(new Token(words.start(), words.group(), first, chars.length()));
        }
        int n = chars.length();
        if (n < 12 || n > 850) return java.util.Collections.emptyList();
        // Two rolling rows of Viterbi scores and one byte per predecessor.
        // Blank states can skip a printed letter at a penalty. A repeat of
        // the same letter requires a blank between the two occurrences.
        int states = 2 * n + 1;
        float[] prev = new float[states], next = new float[states];
        byte[] trace = new byte[scores.length * states];
        int bestFrame = 0, bestState = 0;
        float best = 0;
        for (int f = 0; f < scores.length; f++) {
            float[] row = scores[f];
            if (row.length != 29) return java.util.Collections.emptyList();
            float peak = row[0];
            for (float p : row) peak = Math.max(peak, p);
            float blank = Math.max(-3, row[0] - peak);
            for (int j = 1; j < states; j++) {
                float cost = prev[j];
                int step = 0;
                if (prev[j - 1] > cost) { cost = prev[j - 1]; step = 1; }
                if ((j & 1) != 0) {
                    int symbol = chars.charAt(j / 2);
                    if (j >= 3 && symbol != chars.charAt(j / 2 - 1) && prev[j - 2] > cost) {
                        cost = prev[j - 2]; step = 2;
                    }
                    if (step != 0 || cost == 0) cost += 2.5f;
                    cost += row[symbol] - peak;
                } else {
                    cost += blank;
                    if (next[j - 2] - 3 > cost) {
                        cost = next[j - 2] - 3; step = 3;
                    }
                }
                next[j] = Math.max(0, cost);
                trace[f * states + j] = cost <= 0 ? -1 : (byte)step;
                if (cost > best) { best = cost; bestFrame = f; bestState = j; }
            }
            float[] swap = prev; prev = next; next = swap;
        }
        if (best < 24) return java.util.Collections.emptyList();
        int[] first = new int[n], last = new int[n];
        Arrays.fill(first, -1);
        for (int f = bestFrame, j = bestState; f >= 0 && j > 0;) {
            int step = trace[f * states + j];
            if (step < 0) break;
            if (step == 3) { j -= 2; continue; }
            if ((j & 1) != 0) {
                int k = j / 2, symbol = chars.charAt(k);
                if (symbol != 28 && scores[f][symbol] >= -1.2f) {
                    first[k] = f;
                    last[k] = Math.max(last[k], f + 1);
                }
            }
            j -= step;
            f--;
        }
        var result = new ArrayList<Cue>();
        var distinct = new HashSet<String>();
        int supported = 0;
        for (Token token : tokens) {
            int a = token.first, b = token.end, hits = 0;
            if (b <= a || first[a] < 0) continue;
            int stop = 0;
            for (int k = a; k < b; k++) {
                if (first[k] >= 0) { hits++; stop = last[k]; }
            }
            if (hits * 4 < 3 * (b - a) || stop - first[a] > 85 ||
                first[a] < 5 || stop > scores.length - 5) continue;
            if (b - a >= 4) distinct.add(chars.substring(a, b));
            supported += hits;
            result.add(new Cue(token.offset, token.spelling, origin + first[a] * 20,
                origin + stop * 20));
        }
        if (distinct.size() < 3 || result.size() < 6 || supported < 24) return java.util.Collections.emptyList();
        int start = result.get(0).offset, end = result.get(result.size() - 1).offset;
        int span = 0;
        for (Token token : tokens)
            if (token.offset >= start && token.offset <= end) span += token.end - token.first;
        if (supported * 2 < span) return java.util.Collections.emptyList();
        // Repeated verses are indistinguishable without a unique context.
        int a = -1, b = 0;
        for (Token token : tokens) {
            if (token.offset == start) a = token.first;
            if (token.offset == end) b = token.end;
        }
        String passage = chars.substring(a, b);
        if (chars.indexOf(passage) != chars.lastIndexOf(passage)) return java.util.Collections.emptyList();
        return result;
    }
}
