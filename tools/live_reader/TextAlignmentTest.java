package it.alessandria.reader;

import java.util.Arrays;

/** Synthetic CTC frames only. Run with the JDK, no model or device needed. */
public final class TextAlignmentTest {
    private static final String VOCAB = " aienoutsrmkldghybpwcvjzf'qx?";
    private static float[][] speak(String alphabet) {
        float[][] result = new float[alphabet.length()*2+24][29];
        int i = 0;
        for (var row : result) {
            Arrays.fill(row, -19f);
            int k = (i-12)/2;
            row[i >= 12 && i%2 == 0 && k<alphabet.length() ? VOCAB.indexOf(alphabet.charAt(k)) : 0] = 0;
            i++;
        }
        return result;
    }

    private static void require(boolean value) {
        if (!value) throw new AssertionError();
    }

    public static void main(String[] args) {
        String phrase = "Mattina, fiume cielo paese città mente porto";
        String letters = "mattinafiumecielopaesecittamenteporto";
        float[][] frames = speak("intro"+letters+"fine");
        String text = "Premessa. "+phrase+".";
        var cues = TextAlignment.align(frames,12000,text);
        require(cues.size() == 7);
        require(cues.get(0).offset() == text.indexOf("Mattina"));
        require(cues.get(0).startMs() == 12000+(12+10)*20);
        require(cues.get(4).word().equals("città"));
        require(cues.get(6).endMs() > cues.get(6).startMs());
        require(TextAlignment.align(speak(""), 0, phrase).isEmpty());
        require(TextAlignment.align(frames,0,phrase+" "+phrase).isEmpty());
        require(TextAlignment.align(frames,0,"Una finestra buia sulla collina oltre le nuvole").isEmpty());
        require(TextAlignment.align(frames,0,"cielo paese").isEmpty());
        require(TextAlignment.align(new float[300][4],0,phrase).isEmpty());
        require(TextAlignment.align(frames,0,phrase.repeat(100)).isEmpty());
        // A distant paragraph can only be relocated by a cluster of
        // independent fragments, including material beyond the first phrase.
        String spoken = phrase + " luna vento stella verde grande bosco campo";
        float[][] longFrames = speak(letters + "lunaventostellaverdegrandeboscocampo");
        String far = "Altra pagina. ".repeat(1200) + spoken + " Nuovo testo.".repeat(80);
        var found = TextAlignment.locate(longFrames, 0, far);
        require(found.size() >= 12);
        require(found.get(0).offset() == far.indexOf("Mattina"));
        require(TextAlignment.locate(longFrames, 0, far+" "+spoken).isEmpty());
        require(TextAlignment.locate(longFrames, 0, "Cielo mare terra".repeat(900)).isEmpty());
        require(TextAlignment.locate(longFrames, 0, far.repeat(5)).isEmpty());
        System.out.println("CTC alignment checks passed");
    }
}
