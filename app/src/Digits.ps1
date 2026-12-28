# Reads the numbers in the title bar by the shape of the digits, without text recognition. Needs Locate.ps1 (Get-BitmapBytes) first. Dot-source this file.
#
# Text recognition takes "100" for "IOO" and "44" for letters, because next to Chinese text it does not know that a number
# must come there. Here the place of each number is found by the colon in front of it, and every digit is compared with
# pictures of 0 to 9 drawn in the fonts of this PC. A number only counts when each digit is clearly nearer to one of the ten
# than to all the others; anything else gives no number at all.
Add-Type -AssemblyName System.Drawing
if (-not ('MtDigits' -as [type])) {
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
public static class MtDigits {
    const int H = 16;            // height of a digit after it is brought to one size
    const int Pad = 2;           // empty rows kept above and below
    const int Rows = H + 2 * Pad;
    const int Fine = 4;          // steps per column when a digit is moved sideways

    public class Face {          // the ten digits of one font
        public string Name; public double Advance; public float[][] Big; public int BigW, BigH; public double Top, Bottom, Lead; public bool Exact;
        public Dictionary<int, float[][]> Ready = new Dictionary<int, float[][]>();   // by blur
    }
    public class Reading { public string Digits = ""; public double Fit, Lead, Behind, Gap, Room; /* Gap, Room: empty place before and behind it, in digit heights */ public string Face = ""; public int X, Y, W, High; public bool First, Sure; }

    // How much each point differs from the background next to it, 0 to 1, so light text on dark works like dark on light.
    public static float[] Ink(byte[] p, int w, int h) {
        var grey = new int[w * h];
        for (int i = 0; i < w * h; i++) grey[i] = (p[i * 4 + 2] * 299 + p[i * 4 + 1] * 587 + p[i * 4] * 114) / 1000;
        var ink = new float[w * h];
        int half = Math.Max(60, 3 * h);
        for (int y = 0; y < h; y++) {
            var hist = new int[256];
            for (int x = 0; x < Math.Min(w, half); x++) hist[grey[y * w + x]]++;
            for (int x = 0; x < w; x++) {
                if (x + half < w) hist[grey[y * w + x + half]]++;
                if (x - half - 1 >= 0) hist[grey[y * w + x - half - 1]]--;
                int m = 0, most = -1;   // the background is the shade most of the row has around here
                for (int v = 2; v < 254; v++) { int sum = hist[v - 2] + hist[v - 1] + 2 * hist[v] + hist[v + 1] + hist[v + 2]; if (sum > most) { most = sum; m = v; } }
                ink[y * w + x] = Math.Abs(grey[y * w + x] - m);
            }
        }
        var all = (float[])ink.Clone(); Array.Sort(all);
        float top = all[(int)(all.Length * 0.985)];
        if (top < 25) return new float[w * h];   // nothing but background
        for (int i = 0; i < ink.Length; i++) ink[i] = Math.Min(1f, ink[i] / top);
        return ink;
    }

    // Runs of columns with ink in them, from one column on: left, right, top, bottom.
    static List<int[]> Runs(float[] ink, int w, int h, float min, int from) {
        var runs = new List<int[]>(); int[] r = null;
        for (int x = from; x < w; x++) {
            int t = -1, b = -1;
            for (int y = 0; y < h; y++) if (ink[y * w + x] >= min) { if (t < 0) t = y; b = y; }
            if (t < 0) { r = null; continue; }
            if (r == null) { r = new int[] { x, x, t, b }; runs.Add(r); }
            else { r[1] = x; r[2] = Math.Min(r[2], t); r[3] = Math.Max(r[3], b); }
        }
        return runs;
    }
    // Connected spots of ink no larger than a dot can be: left, right, top, bottom.
    static List<int[]> Dots(float[] ink, int w, int h, float min) {
        var seen = new bool[w * h]; var stack = new Stack<int>(); var found = new List<int[]>(); int most = Math.Max(3, h / 5);
        for (int start = 0; start < w * h; start++) {
            if (seen[start] || ink[start] < min) continue;
            int l = w, r = 0, t = h, b = 0; seen[start] = true; stack.Push(start);
            while (stack.Count > 0) {
                int at = stack.Pop(), x = at % w, y = at / w;
                if (x < l) l = x; if (x > r) r = x; if (y < t) t = y; if (y > b) b = y;
                for (int dy = -1; dy <= 1; dy++) for (int dx = -1; dx <= 1; dx++) {
                    int nx = x + dx, ny = y + dy; if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
                    int q = ny * w + nx; if (seen[q] || ink[q] < min) continue;
                    seen[q] = true; stack.Push(q);
                }
            }
            if (r - l < most && b - t < most) found.Add(new int[] { l, r, t, b });
        }
        return found;
    }
    // Two equal dots, one above the other with nothing between them: left, right, top, bottom of each pair.
    static List<int[]> Colons(float[] ink, int w, int h, float min) {
        var dots = Dots(ink, w, h, min); var found = new List<int[]>();
        foreach (var a in dots) foreach (var c in dots) {
            int gap = c[2] - a[3] - 1, high = c[3] - a[2] + 1, one = a[3] - a[2] + 1, two = c[3] - c[2] + 1;
            if (gap < 0.25 * high || high < 5 || one > 0.4 * high || two > 0.4 * high || Math.Abs(one - two) > Math.Max(1, 0.12 * high)) continue;
            if (Math.Abs(a[0] - c[0]) > Math.Max(1, 0.1 * high) || Math.Abs(a[1] - c[1]) > Math.Max(1, 0.1 * high) || Math.Max(a[1] - a[0], c[1] - c[0]) + 1 > 2.2 * Math.Max(one, two)) continue;
            int l = Math.Min(a[0], c[0]), r = Math.Max(a[1], c[1]); bool clear = true;
            for (int y = a[3] + 2; y < c[2] - 1 && clear; y++) for (int x = Math.Max(0, l - 1); x <= Math.Min(w - 1, r + 1); x++) if (ink[y * w + x] >= 0.3f) clear = false;
            if (clear) found.Add(new int[] { l, r, a[2], c[3] });
        }
        return found;
    }
    // The numbers that stand right behind a colon: left, right, top, bottom, how far the text
    // goes on behind them, and where the colon starts and ends.
    public static List<int[]> Numbers(float[] ink, int w, int h, float min) {
        var found = new List<int[]>();
        foreach (var colon in Colons(ink, w, h, min)) {
            var runs = Runs(ink, w, h, min, colon[1] + 1);
            int baseLine = colon[3], dots = colon[3] - colon[2] + 1, high = 0;
            int[] box = null, more = null;
            for (int j = 0; j < runs.Count; j++) {
                var r = runs[j];
                if (box == null) {
                    high = r[3] - r[2] + 1;
                    if (high < 0.35 * dots && r[0] - colon[1] < 0.6 * dots) continue;   // the end of a stroke of the character before the colon
                    if (high < 6 || high < 0.8 * dots || high > 2.8 * dots || Math.Abs(r[3] - baseLine) > Math.Max(1, 0.25 * high) || r[0] - colon[1] > 1.3 * high) break;
                    box = new int[] { r[0], r[1], r[2], r[3], 0, colon[0], colon[1] };
                } else {   // every digit is as high as the first one and stands on the same line; a bracket or a Chinese character is not
                    if (r[0] - box[1] - 1 > 0.9 * high) break;
                    if (Math.Abs(r[2] - box[2]) + Math.Abs(r[3] - box[3]) <= Slack(high)) { box[1] = r[1]; continue; }
                    int part = DigitPart(ink, w, r, box, min, Slack(high));   // a digit that touches the bracket behind it
                    if (part >= 0) more = new int[] { box[0], part, box[2], box[3], 0, colon[0], colon[1] };
                    break;
                }
            }
            foreach (var b in new int[][] { box, more }) {
                if (b == null || b[1] - b[0] + 1 > 5.5 * high) continue;
                b[4] = Last(runs, high) - b[1];
                found.Add(b);
            }
        }
        return found;
    }
    // The left part of a run that is as high as the digits before it, up to where something higher or lower begins. -1: none.
    static int DigitPart(float[] ink, int w, int[] r, int[] box, float min, int slack) {
        int t = int.MaxValue, b = -1, end = -1;
        for (int x = r[0]; x <= r[1]; x++) {
            for (int y = r[2]; y <= r[3]; y++) if (ink[y * w + x] >= min) { t = Math.Min(t, y); b = Math.Max(b, y); }
            if (t < box[2] - slack || b > box[3] + slack) break;
            if (Math.Abs(t - box[2]) + Math.Abs(b - box[3]) <= slack) end = x;
        }
        return end;
    }
    // True when the number ends where the box ends: next to it is nothing, or something higher and lower than digits are, which is
    // a bracket or a Chinese character. Ink of the height of digits there would mean that part of the number was missed.
    static bool Alone(float[] ink, int w, int h, int[] box) {
        const float min = 0.3f;
        int high = box[3] - box[2] + 1, start = -1, top, bottom, t, b;
        Extent(ink, w, h, box[0], box[1], min, out top, out bottom);
        int more = Math.Max(1, (int)Math.Round(0.12 * high));
        for (int x = box[1] + 1; x < w && x <= box[1] + 0.9 * high && start < 0; x++) for (int y = top; y <= bottom; y++) if (ink[y * w + x] >= min) { start = x; break; }
        if (start >= 0) { Extent(ink, w, h, start, start + high, min, out t, out b); if (Math.Max(0, top - t) + Math.Max(0, b - bottom) < more) return false; }
        Extent(ink, w, h, box[5] - (int)(1.3 * high), box[5] - 1, min, out t, out b);   // before the colon stands a Chinese character
        return b >= 0 && Math.Max(0, top - t) + Math.Max(0, b - bottom) >= more;
    }
    // First and last row with ink in some columns.
    static void Extent(float[] ink, int w, int h, int from, int to, float min, out int top, out int bottom) {
        top = h; bottom = -1;
        for (int x = Math.Max(0, from); x <= Math.Min(w - 1, to); x++) for (int y = 0; y < h; y++) if (ink[y * w + x] >= min) { top = Math.Min(top, y); bottom = Math.Max(bottom, y); }
    }
    // Empty columns between the box and the next ink behind it.
    static int Behind(float[] ink, int w, int h, int[] box) {
        for (int x = box[1] + 1; x < w; x++) for (int y = box[2]; y <= box[3]; y++) if (ink[y * w + x] >= 0.3f) return x - box[1] - 1;
        return w;
    }
    static int Slack(int high) { return Math.Max(1, (int)(0.1 * high)); }
    // Right end of the text behind a colon; a wide empty place ends it.
    static int Last(List<int[]> runs, int high) {
        int j = 0; while (j + 1 < runs.Count && runs[j + 1][0] - runs[j][1] < 3 * high) j++;
        return runs[j][1];
    }

    // sheet: the digits 0 to 9 drawn black on white, each in its own cell of cellW x cellH, starting lead points from its left edge.
    // zoom 1: drawn large, fits any size. More: drawn just as small as they are on the screen, and only good for that size.
    public static Face MakeFace(string name, byte[] sheet, int cellW, int cellH, int lead, double advance, int zoom) {
        var f = new Face(); f.Name = name; f.BigW = cellW * zoom; f.BigH = cellH * zoom; f.Lead = lead * zoom; f.Exact = zoom > 1; f.Big = new float[10][];
        int top = f.BigH, bottom = -1;
        for (int d = 0; d < 10; d++) {
            var g = new float[f.BigW * f.BigH]; int t = f.BigH, b = -1;
            for (int y = 0; y < f.BigH; y++) for (int x = 0; x < f.BigW; x++) {
                int i = ((y / zoom) * cellW * 10 + d * cellW + x / zoom) * 4;
                float v = (255 - (sheet[i + 2] * 299 + sheet[i + 1] * 587 + sheet[i] * 114) / 1000) / 255f; g[y * f.BigW + x] = v;
                if (v > 0.35f) { if (y < t) t = y; if (y > b) b = y; }
            }
            if (b < 0) return null;
            for (int e = 0; e < d; e++) if (Same(g, f.Big[e])) return null;   // no such digits in this font
            f.Big[d] = g; top = Math.Min(top, t); bottom = Math.Max(bottom, b);
        }
        f.Top = top; f.Bottom = bottom + 1; f.Advance = advance * zoom * H / (f.Bottom - f.Top);
        return f.Advance < 0.35 * H || f.Advance > 1.1 * H ? null : f;
    }
    static bool Same(float[] a, float[] b) { for (int i = 0; i < a.Length; i++) if (Math.Abs(a[i] - b[i]) > 0.2f) return false; return true; }
    // The digits brought to height H, as soft as a picture in which they are seen points high. Fine columns, plain rows.
    // Column 0 is Fine * H/4 fine columns left of where the digit's own cell starts.
    static float[][] Small(Face f, int seen) {
        float[][] res;
        if (f.Ready.TryGetValue(seen, out res)) return res;
        double k = (f.Bottom - f.Top) / H;                       // big points per row
        double soft = k * H / Math.Max(6, Math.Min(seen, 40));   // one point of the picture, in big points
        int cols = FineCols(f);
        res = new float[10][];
        for (int d = 0; d < 10; d++) {
            var sum = new double[(f.BigW + 1) * (f.BigH + 1)]; int sw = f.BigW + 1;
            for (int y = 0; y < f.BigH; y++) { double row = 0; for (int x = 0; x < f.BigW; x++) { row += f.Big[d][y * f.BigW + x]; sum[(y + 1) * sw + x + 1] = sum[y * sw + x + 1] + row; } }
            var g = new float[Rows * cols]; double half = 0.65 * soft + 0.25 * k;
            for (int r = 0; r < Rows; r++) for (int c = 0; c < cols; c++) {
                double cy = f.Top + (r - Pad + 0.5) * k, cx = f.Lead + ((double)c / Fine - H / 4.0 + 0.5) * k;
                g[r * cols + c] = (float)Box(sum, sw, f.BigW, f.BigH, cx - half, cy - half, cx + half, cy + half);
            }
            res[d] = g;
        }
        f.Ready[seen] = res;
        return res;
    }
    static int FineCols(Face f) { return (int)Math.Ceiling((f.Advance + H / 2.0) * Fine) + 1; }
    static double Box(double[] s, int sw, int w, int h, double x0, double y0, double x1, double y1) {
        double area = (x1 - x0) * (y1 - y0);
        int a = Clip((int)Math.Round(x0), w), b = Clip((int)Math.Round(x1), w), c = Clip((int)Math.Round(y0), h), d = Clip((int)Math.Round(y1), h);
        return Math.Min(1, (s[d * sw + b] - s[c * sw + b] - s[d * sw + a] + s[c * sw + a]) / area);
    }
    static int Clip(int v, int max) { return v < 0 ? 0 : (v > max ? max : v); }

    // The number in box, compared with one font. Null when its width does not fit any count of digits.
    static Reading Match(float[] ink, int w, int h, int[] box, Face f, double beat) {
        int seen = box[3] - box[2] + 1;
        var small = Small(f, seen); int fc = FineCols(f), before = 3 * H / 2;
        // Windows rounds the step from digit to digit to whole points, so it can differ from the font's own by some percent.
        double[] steps = f.Exact ? new double[] { 1 } : new double[] { 1, 0.94, 1.06, 0.88, 1.12, 1.18 };
        Reading best = null; double bestAdv = 0, bestShift = 0;
        foreach (double grow in f.Exact ? new double[] { 0 } : new double[] { 0, 0.6, -0.6 }) {   // the edge of a digit can lie inside a point
            double k = (seen + grow) / H, top = box[2] - grow / 2;       // picture points per row
            double left = box[0] / k, wide = (box[1] - box[0] + 1) / k;
            // strip of the picture at height H, with the place before the number and the one behind it
            int cols = (int)Math.Ceiling(wide) + before + 2 * H;
            var strip = new float[Rows * cols];
            for (int r = 0; r < Rows; r++) for (int c = 0; c < cols; c++)
                strip[r * cols + c] = Sample(ink, w, h, (left - before + c + 0.5) * k - 0.5, top + (r - Pad + 0.5) * k - 0.5);
            if (grow == 0) {
                foreach (double step in steps) {
                    double adv = f.Advance * step; int guess = (int)Math.Round(wide / adv);
                    for (int n = Math.Max(1, guess); n <= Math.Min(5, guess + 1); n++) {
                        double room = n * adv - wide;                      // empty edges left and right of the ink
                        if (room < -0.15 * adv || room > 0.75 * adv) continue;
                        for (double shift = -0.12 * adv; shift <= Math.Max(0, room) + 0.05 * adv; shift += 1)
                            Try(strip, cols, before, shift, adv, n, small, fc, f, ref best, ref bestAdv, ref bestShift);
                    }
                }
                if (best == null) return null;
                if (best.Fit < beat - 0.06) { best.Face = f.Name; return best; }   // another font fits far better
            }
            double from = bestShift; int count = best.Digits.Length; double stay = bestAdv;
            for (double shift = from - 0.75; shift <= from + 0.76; shift += 0.25) Try(strip, cols, before, shift, stay, count, small, fc, f, ref best, ref bestAdv, ref bestShift);
        }
        best.Face = f.Name;
        return best;
    }
    static void Try(float[] strip, int cols, int before, double shift, double adv, int n, float[][] small, int fc, Face f, ref Reading best, ref double bestAdv, ref double bestShift) {
        var one = Score(strip, cols, before - shift, adv, n, small, fc, f.Advance);
        if (best != null && one.Fit <= best.Fit) return;
        one.Behind = Neighbour(strip, cols, before - shift + n * adv, adv, small, fc, f.Advance);
        best = one; bestAdv = adv; bestShift = shift;
    }
    static Reading Score(float[] strip, int cols, double x0, double adv, int n, float[][] small, int fc, double plainAdv) {
        var res = new Reading(); res.Fit = 1; res.Lead = 1;
        var digits = new char[n]; double total = 0;
        for (int i = 0; i < n; i++) {
            double first = -1, second = -1; int which = 0;
            for (int d = 0; d < 10; d++) {
                double q = Like(strip, cols, x0 + i * adv, adv, small[d], fc, plainAdv);
                if (q > first) { second = first; first = q; which = d; } else if (q > second) second = q;
            }
            digits[i] = (char)('0' + which); total += first;
            res.Fit = Math.Min(res.Fit, first); res.Lead = Math.Min(res.Lead, first - second);
        }
        res.Fit = (res.Fit + total / n) / 2;
        res.Digits = new string(digits);
        return res;
    }
    // How like a digit the place behind the number looks. High means that the number may go on there.
    static double Neighbour(float[] strip, int cols, double x, double adv, float[][] small, int fc, double plainAdv) {
        double most = -1;
        for (double move = -0.1; move <= 0.11; move += 0.05)
            for (int d = 0; d < 10; d++) most = Math.Max(most, Like(strip, cols, x + move * adv, adv, small[d], fc, plainAdv));
        return most;
    }
    // Likeness of one place in the strip to one digit: 1 the same, 0 nothing in common.
    static double Like(float[] strip, int cols, double start, double adv, float[] digit, int fc, double plainAdv) {
        int c0 = (int)Math.Round(start), c1 = (int)Math.Round(start + adv), m = 0;
        double sa = 0, sb = 0, saa = 0, sbb = 0, sab = 0;
        for (int c = c0; c < c1; c++) {
            int fine = (int)Math.Round((c - start - (adv - plainAdv) / 2 + H / 4.0) * Fine);
            for (int r = 0; r < Rows; r++) {
                double a = (c >= 0 && c < cols) ? strip[r * cols + c] : 0, b = (fine >= 0 && fine < fc) ? digit[r * fc + fine] : 0;
                sa += a; sb += b; saa += a * a; sbb += b * b; sab += a * b; m++;
            }
        }
        double va = saa - sa * sa / m, vb = sbb - sb * sb / m;
        return (va <= 0.02 * m || vb <= 1e-6) ? -1 : (sab - sa * sb / m) / Math.Sqrt(va * vb);
    }
    static float Sample(float[] ink, int w, int h, double x, double y) {
        int x0 = (int)Math.Floor(x), y0 = (int)Math.Floor(y); double fx = x - x0, fy = y - y0;
        return (float)((At(ink, w, h, x0, y0) * (1 - fx) + At(ink, w, h, x0 + 1, y0) * fx) * (1 - fy) + (At(ink, w, h, x0, y0 + 1) * (1 - fx) + At(ink, w, h, x0 + 1, y0 + 1) * fx) * fy);
    }
    static float At(float[] ink, int w, int h, int x, int y) { return x < 0 || y < 0 || x >= w || y >= h ? 0 : ink[y * w + x]; }

    // A reading only counts when every digit fits one of the ten well and the next best one clearly less,
    // and when nothing next to it could be one more digit.
    const double MinFit = 0.88, MinLead = 0.10, MaxNeighbour = 0.6;

    public static Dictionary<int, Face[]> NoFaces() { return new Dictionary<int, Face[]>(); }
    static readonly float[] Strengths = { 0.35f, 0.5f, 0.65f };
    // Heights of the digits in a title, to have pictures of that size ready.
    public static int[] Heights(byte[] picture, int w, int h) {
        var ink = Ink(picture, w, h); var all = new List<int>();
        foreach (float min in Strengths) foreach (var box in Numbers(ink, w, h, min)) if (!all.Contains(box[3] - box[2] + 1)) all.Add(box[3] - box[2] + 1);
        return all.ToArray();
    }
    // How well each font fits what stands in the title, 0 to 1, whatever the number is.
    public static double[] Fits(byte[] picture, int w, int h, Face[] faces) {
        var ink = Ink(picture, w, h); var res = new double[faces.Length];
        foreach (var box in Numbers(ink, w, h, Strengths[1])) if (Alone(ink, w, h, box))
            for (int i = 0; i < faces.Length; i++) { var r = Match(ink, w, h, box, faces[i], 0); if (r != null) res[i] = Math.Max(res[i], r.Fit); }
        return res;
    }
    // Everything that could be the first number (pictures) and the second (copies), best first; Sure marks the ones that count.
    // The place is looked for at several strengths of ink, because at one strength digits can break up or touch their neighbours.
    public static List<Reading> ReadAll(byte[] picture, int w, int h, Dictionary<int, Face[]> faces) {
        var ink = Ink(picture, w, h); var all = new List<Reading>(); var done = new Dictionary<string, bool>();
        foreach (float min in Strengths) foreach (var box in Numbers(ink, w, h, min)) {
            bool first = box[4] > 3 * (box[3] - box[2] + 1);          // more text behind it: the first number
            string where = box[0] + "," + box[1] + "," + box[2] + "," + box[3];
            if (done.ContainsKey(where)) continue;
            done[where] = true;
            Reading best = null; bool same = true; var list = new List<Reading>();
            foreach (var f in faces[box[3] - box[2] + 1]) {                 // those of just this size come first
                if (!f.Exact && best != null && best.Fit >= 0.93) break;
                var r = Match(ink, w, h, box, f, best == null ? 0 : best.Fit); if (r != null) { list.Add(r); if (best == null || r.Fit > best.Fit) best = r; }
            }
            if (best == null) continue;
            foreach (var r in list) if (r.Fit >= best.Fit - 0.02 && r.Digits != best.Digits) same = false;   // two fonts that fit alike must agree
            best.X = box[0]; best.Y = box[2]; best.W = box[1] - box[0] + 1; best.High = box[3] - box[2] + 1; best.First = first;
            best.Gap = (double)(box[0] - box[6]) / best.High; best.Room = (double)Behind(ink, w, h, box) / best.High;
            best.Sure = same && best.Fit >= MinFit && best.Lead >= MinLead && (best.Behind < MaxNeighbour || !first) && Alone(ink, w, h, box);
            all.Add(best);
        }
        all.Sort((a, b) => a.Sure != b.Sure ? (a.Sure ? -1 : 1) : b.Fit.CompareTo(a.Fit));
        return all;
    }
    // The number that all sure readings agree on; null when there is none or they differ.
    static Reading Agreed(List<Reading> all, bool first) {
        Reading best = null;
        foreach (var r in all) {
            if (!r.Sure || r.First != first) continue;
            if (best != null && best.Digits != r.Digits) return null;
            if (best == null || r.Fit > best.Fit) best = r;
            foreach (var q in all)   // a longer number at the same place, or a shorter one that fits better, leaves a doubt even when it is not sure
                if (q.First == first && q.Digits != r.Digits && q.Fit >= 0.8 && q.X <= r.X + 1 && (q.X + q.W >= r.X + r.W - 1 || q.Fit > r.Fit + 0.04)) return null;
        }
        return best != null && best.Digits.Length > 1 && best.Digits[0] == '0' ? null : best;
    }
    // The second number (copies) as something to hold the first one against: the longest sure reading, whole and not a part of it.
    static Reading Copies(List<Reading> all) {
        foreach (bool whole in new bool[] { true, false }) {
            Reading best = null; bool same = true;
            foreach (var r in all) {
                if (r.First || !r.Sure || (whole && r.Behind >= MaxNeighbour)) continue;
                if (best == null || r.Digits.Length > best.Digits.Length) { best = r; same = true; }
                else if (r.Digits.Length == best.Digits.Length) { if (r.Digits != best.Digits) same = false; else if (r.Fit > best.Fit) best = r; }
            }
            if (best != null) return same ? best : null;
        }
        return null;
    }
    // Both numbers are written in the same font and size, so an undamaged one looks just as clear as the other. When the first
    // number (pictures) is less clear, lower, or stands further from its neighbours, a stroke or a digit is missing: a 4 with its
    // left side gone looks like a 1. Then it does not count, however well it seems to fit.
    static bool Whole(List<Reading> all, Reading r) {
        if (r.Room > 1.25) return false;                          // a digit is missing between the number and the text behind it
        var copies = Copies(all);
        foreach (var q in all) {
            if (q.First) continue;
            // 68 pictures but 168 copies: more likely a digit that could not be seen
            if (q.Fit >= MinFit && q.Digits.Length > r.Digits.Length && (q.Digits.EndsWith(r.Digits) || q.Digits.StartsWith(r.Digits))) return false;
            if (copies == null && (q.W > r.W + 0.5 * r.High || (q.Fit >= 0.85 && q.Digits != r.Digits))) return false;
        }
        if (copies == null) return r.Fit >= 0.93 && r.Gap <= 0.9;   // nothing to hold it against
        if (r.Digits != copies.Digits && r.Lead < 0.15) return false;   // an 8 with its left side gone is close to a 3, but not as clearly as a real 3
        return r.Fit >= copies.Fit - 0.025 && Math.Abs(r.High - copies.High) <= Slack(copies.High) && r.Gap <= copies.Gap + 0.3;
    }
    // The first number (pictures) or the second (copies); -1 when it cannot be told for sure.
    public static int Number(List<Reading> all, bool first) {
        var r = Agreed(all, first);
        return r == null || (first && !Whole(all, r)) ? -1 : int.Parse(r.Digits);
    }
}
"@
}

# The fonts a title bar can have. The one Windows itself uses for titles comes first.
$script:DigitFonts = @('Microsoft YaHei UI', 'Microsoft YaHei', 'Segoe UI', 'SimSun', 'SimHei', 'Tahoma', 'Arial', 'Microsoft Sans Serif', 'DengXian', 'Verdana')
$script:DigitFaces = @{}
$script:FontSearches = 0

# One font's digits. $px: size of the letters; $way: how they are drawn, 'Large' for the big picture that fits any size.
function New-DigitFace([string]$name, [string]$style, [int]$px, [string]$way) {
    $font = $null; $bmp = $null; $g = $null
    try {
        $family = New-Object System.Drawing.FontFamily $name   # fails when the font is not on this PC
        $font = New-Object System.Drawing.Font $family, $px, ([System.Drawing.FontStyle]$style), ([System.Drawing.GraphicsUnit]::Pixel)
        $cellW = [int](1.2 * $px); $cellH = [int](1.6 * $px); $lead = [int](0.2 * $px)
        $bmp = New-Object System.Drawing.Bitmap ($cellW * 10), $cellH
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.Clear([System.Drawing.Color]::White)
        if ($way -eq 'Gdi') {
            $flags = [System.Windows.Forms.TextFormatFlags]'NoPadding, NoPrefix'
            for ($d = 0; $d -lt 10; $d++) { [System.Windows.Forms.TextRenderer]::DrawText($g, [string]$d, $font, (New-Object System.Drawing.Point ($d * $cellW + $lead), 1), [System.Drawing.Color]::Black, [System.Drawing.Color]::White, $flags) }
            $wide = [System.Windows.Forms.TextRenderer]::MeasureText($g, '0000000000', $font, (New-Object System.Drawing.Size 9999, 999), $flags).Width / 10
        } else {
            $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]$(if ($way -eq 'Large') { 'AntiAlias' } else { $way })
            $format = [System.Drawing.StringFormat]::GenericTypographic
            for ($d = 0; $d -lt 10; $d++) { $g.DrawString([string]$d, $font, [System.Drawing.Brushes]::Black, ($d * $cellW + $lead), 1, $format) }
            $wide = $g.MeasureString('0000000000', $font, 9999, $format).Width / 10
        }
        return [MtDigits]::MakeFace("$name $style $way", (Get-BitmapBytes $bmp), $cellW, $cellH, $lead, $wide, $(if ($way -eq 'Large') { 1 } else { 6 }))
    } catch { return $null }
    finally { if ($g) { $g.Dispose() }; if ($bmp) { $bmp.Dispose() }; if ($font) { $font.Dispose() } }
}

# Pictures of 0 to 9 for digits that are $high points high on the screen. Drawn once and kept.
function Get-DigitFaces([int]$high) {
    if (-not $script:DigitFaces.ContainsKey(0)) {
        $names = $script:DigitFonts
        try { $names = @([System.Drawing.SystemFonts]::CaptionFont.Name) + $names } catch { }
        $script:DigitFaces[0] = @(foreach ($name in ($names | Select-Object -Unique)) { foreach ($style in 'Regular', 'Bold') { $f = New-DigitFace $name $style 80 'Large'; if ($f) { @{ Name = $name; Style = $style; Face = $f } } } })
    }
    if (-not $script:DigitFaces.ContainsKey($high)) {
        # Small letters are not just smaller: Windows moves their lines onto whole points. So they are also drawn at the size seen.
        $script:DigitFaces[$high] = @(foreach ($one in $script:DigitFaces[0]) {
            $px = [int][Math]::Round($high * 80 / ($one.Face.Bottom - $one.Face.Top))
            foreach ($size in ($px - 1), $px, ($px + 1)) { foreach ($way in 'Gdi', 'ClearTypeGridFit') {
                $f = New-DigitFace $one.Name $one.Style $size $way
                if ($f -and [Math]::Abs(($f.Bottom - $f.Top) / 6 - $high) -lt 0.5) { $f }
            } }
        }) + @($script:DigitFaces[0] | ForEach-Object { $_.Face })
    }
    return , [MtDigits+Face[]]$script:DigitFaces[$high]
}

# When none of the usual fonts fits: looks through all fonts of this PC and adds the three that fit the title best.
# Returns $true when it added some, so that the title can be read again.
function Add-DigitFonts([System.Drawing.Bitmap]$bmp) {
    if ($script:FontSearches -ge 3) { return $false }   # takes a second or two, so not again and again
    $script:FontSearches++
    $names = @((New-Object System.Drawing.Text.InstalledFontCollection).Families | ForEach-Object { $_.Name } | Where-Object { $script:DigitFonts -notcontains $_ })
    $names = @($names | Where-Object { $_ -notlike '@*' } | Select-Object -First 400)
    $faces = @(foreach ($name in $names) { $f = New-DigitFace $name 'Regular' 80 'Large'; if ($f) { @{ Name = $name; Face = $f } } })
    if ($faces.Count -eq 0) { return $false }
    $fits = [MtDigits]::Fits((Get-BitmapBytes $bmp), $bmp.Width, $bmp.Height, [MtDigits+Face[]]@($faces | ForEach-Object { $_.Face }))
    $good = @(for ($i = 0; $i -lt $faces.Count; $i++) { if ($fits[$i] -ge 0.75) { [PSCustomObject]@{ Name = $faces[$i].Name; Fit = $fits[$i] } } })
    if ($good.Count -eq 0) { return $false }
    $script:DigitFonts = @($good | Sort-Object Fit -Descending | Select-Object -First 3 | ForEach-Object { $_.Name }) + $script:DigitFonts
    $script:DigitFaces = @{}
    return $true
}

# Reads both numbers of a title picture. Images and Copies are $null when they cannot be told for sure.
function Read-TitleDigits([System.Drawing.Bitmap]$bmp) {
    $bytes = Get-BitmapBytes $bmp
    $faces = [MtDigits]::NoFaces()
    foreach ($high in [MtDigits]::Heights($bytes, $bmp.Width, $bmp.Height)) { $faces[$high] = Get-DigitFaces $high }
    $all = [MtDigits]::ReadAll($bytes, $bmp.Width, $bmp.Height, $faces)
    $images = [MtDigits]::Number($all, $true); $copies = [MtDigits]::Number($all, $false)
    return @{
        Images = $(if ($images -ge 0) { $images }); Copies = $(if ($copies -ge 0) { $copies })
        Seen = ($all.Count -gt 0)   # there is a number, whether it could be told or not
        Text = (@($all | Select-Object -First 4 | ForEach-Object { '{0}{1}={2}({3:0.00},{4:0.00},{5})' -f $(if ($_.Sure) { '' } else { '?' }), $(if ($_.First) { '图片' } else { '份' }), $_.Digits, $_.Fit, $_.Lead, $_.Face }) -join ' ')
    }
}
