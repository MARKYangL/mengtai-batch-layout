# 外观 (looks): how the window is painted when another look than the original one is picked in 设置 → 外观.
# The C# half is compiled together with UiKit.ps1 (dot-source this file before it); the PowerShell half is at the end and
# is called from Main.ps1. With the original look nothing in here draws anything.
# Movement: only the strip at the top and the start button, ten pictures a second, only while this window is the active one
# and never during a run, so a run is as fast as before and nothing moves while the program looks at pictures of 蒙泰.

$script:LooksCode = @'
// Colours of a look. The names say what they are for.
public class MtSkin {
    public string Id, Name; public bool Dark;
    public Color Bg, Card, Card2, Text, Secondary, Separator, Accent, AccentHover, AccentDown, OnAccent, Green, Orange, Red, RowAlt, GroupRow, Selected, Line, Hi, Lo;
    static Color C(int rgb) { return Color.FromArgb(255, Color.FromArgb(rgb)); }
    public static readonly MtSkin Classic = new MtSkin { Id = "classic", Name = "原来的样子",
        Bg = C(0xECECF0), Card = Color.FromArgb(255, 255, 255), Card2 = C(0xFFFFFF), Text = C(0x1D1D1F), Secondary = C(0x86868B), Separator = C(0xE5E5EA),
        Accent = C(0x007AFF), AccentHover = C(0x0A84FF), AccentDown = C(0x0062CC), OnAccent = C(0xFFFFFF), Green = C(0x34C759), Orange = C(0xC97800), Red = C(0xFF3B30),
        RowAlt = C(0xFAFAFC), GroupRow = C(0xF2F4F8), Selected = C(0xDCE9FF), Line = C(0xD6D6DC), Hi = C(0xFFFFFF), Lo = C(0xD1D1D6) };
    public static readonly MtSkin Cockpit = new MtSkin { Id = "cockpit", Name = "星舰座舱", Dark = true,
        Bg = C(0x050B13), Card = C(0x0A1826), Card2 = C(0x0E2234), Text = C(0xE4F4FC), Secondary = C(0x92B6C9), Separator = C(0x1B3A50),
        Accent = C(0x35D6FF), AccentHover = C(0x8CEBFF), AccentDown = C(0x18AEDB), OnAccent = C(0x021018), Green = C(0x3EE6A2), Orange = C(0xFFB648), Red = C(0xFF7F7A),
        RowAlt = C(0x0C1C2C), GroupRow = C(0x10273B), Selected = C(0x113E57), Line = C(0x2A6482), Hi = C(0x7FE6FF), Lo = C(0x04090F) };
    public static readonly MtSkin Aurora = new MtSkin { Id = "aurora", Name = "极光流体", Dark = true,
        Bg = C(0x080A20), Card = C(0x13163A), Card2 = C(0x1D2150), Text = C(0xF4F3FF), Secondary = C(0xB9BBE6), Separator = C(0x2D3168),
        Accent = C(0x8FB4FF), AccentHover = C(0xB9D0FF), AccentDown = C(0x6C95F0), OnAccent = C(0x0A0A28), Green = C(0x4BEFB2), Orange = C(0xFFC876), Red = C(0xFF8FA3),
        RowAlt = C(0x161A42), GroupRow = C(0x1B1F4C), Selected = C(0x2B357C), Line = C(0x4A4F9A), Hi = C(0xDCE2FF), Lo = C(0x05061A) };
    public static readonly MtSkin Molten = new MtSkin { Id = "molten", Name = "熔岩黑金", Dark = true,
        Bg = C(0x0B0908), Card = C(0x1B1613), Card2 = C(0x2B231D), Text = C(0xFCF1E5), Secondary = C(0xCBB29C), Separator = C(0x3D3027),
        Accent = C(0xFFB23C), AccentHover = C(0xFFCF7A), AccentDown = C(0xE08818), OnAccent = C(0x220E00), Green = C(0x8FE58C), Orange = C(0xFFE27D), Red = C(0xFF7466),
        RowAlt = C(0x1F1916), GroupRow = C(0x29211B), Selected = C(0x4C2B16), Line = C(0x6B4E34), Hi = C(0xE7C08A), Lo = C(0x050403) };
    public static readonly MtSkin[] All = { Classic, Cockpit, Aurora, Molten };
    public static MtSkin Find(string id) { foreach (var s in All) if (s.Id == id) return s; return Classic; }
    public Color[] Roles() { return new Color[] { Bg, Card, Text, Secondary, Separator, Accent, AccentDown, OnAccent, Green, Orange, Red, RowAlt, GroupRow, Selected }; }
}

public static class MtLook {
    public static MtSkin Now = MtSkin.Classic;
    public static bool On { get { return Now != MtSkin.Classic; } }
    public static bool Moving = true;      // the switch 动态
    public static bool Hold;               // a run is going on: nothing moves
    public static double Clock = 11.0;     // seconds; stands still at a good looking moment
    static readonly System.Collections.Generic.Dictionary<string, Bitmap> kept = new System.Collections.Generic.Dictionary<string, Bitmap>();
    static readonly System.Collections.Generic.Dictionary<string, string> fonts = new System.Collections.Generic.Dictionary<string, string>();

    public static void Use(string id) {
        Now = MtSkin.Find(id);
        MtUi.Bg = Now.Bg; MtUi.Card = Now.Card; MtUi.Text = Now.Text; MtUi.Secondary = Now.Secondary; MtUi.Separator = Now.Separator;
        MtUi.Blue = Now.Accent; MtUi.BlueHover = Now.AccentHover; MtUi.BluePressed = Now.AccentDown; MtUi.Green = Now.Green; MtUi.Orange = Now.Orange; MtUi.Red = Now.Red;
        MtUi.RowAlt = Now.RowAlt; MtUi.GroupRow = Now.GroupRow; MtUi.Selected = Now.Selected;
        foreach (var b in kept.Values) b.Dispose(); kept.Clear();
    }

    // ---------- small helpers ----------
    static double Cl(double v) { return v < 0 ? 0 : v > 1 ? 1 : v; }
    static double Step(double a, double b, double x) { double t = Cl((x - a) / (b - a)); return t * t * (3 - 2 * t); }
    static byte By(double v) { return (byte)(v < 0 ? 0 : v > 255 ? 255 : v); }
    public static Color Mix(Color a, Color b, double t) { t = Cl(t); return Color.FromArgb((int)(a.A + (b.A - a.A) * t), (int)(a.R + (b.R - a.R) * t), (int)(a.G + (b.G - a.G) * t), (int)(a.B + (b.B - a.B) * t)); }
    public static Color Fade(Color c, int alpha) { return Color.FromArgb(alpha, c.R, c.G, c.B); }
    static double Hash(int x, int y, int k) { unchecked { uint h = (uint)(x * 374761393 + y * 668265263 + k * 1442695041); h = (h ^ (h >> 13)) * 1274126177u; h ^= h >> 16; return (h & 0xFFFFFF) / 16777216.0; } }
    // A font by name when the PC has it, else the one given.
    public static Font Face(string name, Font or, float size, FontStyle style) {
        string use;
        if (!fonts.TryGetValue(name, out use)) { try { using (var f = new FontFamily(name)) use = f.Name; } catch { use = ""; } fonts[name] = use; }
        try { return new Font(use == "" ? or.FontFamily.Name : use, size, style, GraphicsUnit.Point); } catch { return new Font(or.FontFamily, size, style); }
    }
    // The numerals of the look: narrow technical ones, thin ones, heavy ones.
    public static Font Digits(Font or, float size) {
        if (Now == MtSkin.Cockpit) return Face("Bahnschrift", or, size, FontStyle.Regular);
        if (Now == MtSkin.Aurora) return Face("Segoe UI Light", or, size, FontStyle.Regular);
        if (Now == MtSkin.Molten) return Face("Segoe UI Black", or, size, FontStyle.Regular);
        return new Font(or.FontFamily, size, FontStyle.Bold);
    }
    // Two opposite corners cut off.
    public static GraphicsPath Cut(RectangleF r, float c) {
        var p = new GraphicsPath(); c = Math.Min(c, Math.Min(r.Width, r.Height) / 2);
        p.AddLines(new PointF[] { new PointF(r.X + c, r.Y), new PointF(r.Right, r.Y), new PointF(r.Right, r.Bottom - c), new PointF(r.Right - c, r.Bottom), new PointF(r.X, r.Bottom), new PointF(r.X, r.Y + c) });
        p.CloseFigure(); return p;
    }
    public static GraphicsPath Shape(RectangleF r, float size) {
        if (Now == MtSkin.Cockpit) return Cut(r, size);
        return MtUi.Round(r, Now == MtSkin.Molten ? Math.Min(size, 4) : size);
    }
    static LinearGradientBrush Down(RectangleF r, Color a, Color b) { return new LinearGradientBrush(new RectangleF(r.X, r.Y - 1, Math.Max(1, r.Width), Math.Max(1, r.Height + 2)), a, b, 90f); }
    static LinearGradientBrush Across(RectangleF r, Color[] c, float shift) {
        var b = new LinearGradientBrush(new RectangleF(r.X - 1, r.Y, Math.Max(1, r.Width + 2), Math.Max(1, r.Height)), c[0], c[c.Length - 1], 0f);
        var m = new ColorBlend(c.Length); for (int i = 0; i < c.Length; i++) { m.Colors[i] = c[i]; m.Positions[i] = i / (float)(c.Length - 1); }
        b.InterpolationColors = m; b.WrapMode = WrapMode.TileFlipX; if (shift != 0) b.TranslateTransform(shift, 0); return b;
    }
    static Color Rgb(int rgb) { return Color.FromArgb(255, Color.FromArgb(rgb)); }
    static readonly Color[] Flow = { Rgb(0x35F0B4), Rgb(0x36C8FF), Rgb(0x8E86FF), Rgb(0xE77BE6), Rgb(0xFF9FB8) };
    static readonly Color[] Heat = { Rgb(0xFF7A1E), Rgb(0xFFA62E), Rgb(0xFFD268), Rgb(0xFFF0BE) };

    // ---------- the picture behind everything ----------
    delegate void Pixel(double u, double v, double t, double[] rgb);
    // Worked out small and drawn large: soft light at next to no cost.
    static Bitmap Soft(int w, int h, Pixel f, double t, double aspect) {
        var bmp = new Bitmap(w, h, System.Drawing.Imaging.PixelFormat.Format32bppRgb); var data = new byte[w * h * 4]; var c = new double[3];
        for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
            f((x + .5) / w * aspect, (y + .5) / h, t, c); int i = (y * w + x) * 4;
            double n = Hash(x, y, 7) - .5;   // breaks up the bands
            data[i] = By(c[2] + n); data[i + 1] = By(c[1] + n); data[i + 2] = By(c[0] + n); data[i + 3] = 255;
        }
        var d = bmp.LockBits(new Rectangle(0, 0, w, h), System.Drawing.Imaging.ImageLockMode.WriteOnly, bmp.PixelFormat);
        System.Runtime.InteropServices.Marshal.Copy(data, 0, d.Scan0, data.Length); bmp.UnlockBits(d); return bmp;
    }
    static void Lay(Graphics g, Bitmap b, Rectangle to) {
        var old = g.InterpolationMode; var off = g.PixelOffsetMode; g.InterpolationMode = InterpolationMode.HighQualityBilinear; g.PixelOffsetMode = PixelOffsetMode.Half;
        using (var a = new System.Drawing.Imaging.ImageAttributes()) { a.SetWrapMode(WrapMode.TileFlipXY); g.DrawImage(b, to, 0, 0, b.Width, b.Height, GraphicsUnit.Pixel, a); }
        g.InterpolationMode = old; g.PixelOffsetMode = off;
    }
    // u: width in heights of the strip. v: 0 at the top of the strip, 1 at its lower edge, where every look has reached the plain ground.
    // Where words stand (the title and place on the left, the version at the right edge) the light ends higher up and is softer.
    static double span = 11, quietL = .56, quietR = .87;
    static double Quiet(double x) { return Math.Max(1 - Step(quietL, quietL + .09, x), Step(quietR - .06, quietR, x)); }
    static void AuroraAt(double u, double v, double t, double[] c) { double x = u / span, m = Quiet(x); Curtain(x, v + .27 * m, t, (1 - Step(.70 - .30 * m, 1 - .42 * m, v)) * (1 - .48 * m), c); }
    // Curtains of light: a bright lower hem that wanders, rays going up from it, colours running along.
    static void Curtain(double x, double v, double t, double end, double[] c) {
        double r = 0, g = 0, b = 0;
        for (int k = 0; k < 3; k++) {
            double hem = .74 - .13 * k + .15 * Math.Sin(6.1 * x + t * (.40 + .09 * k) + k * 2.1) + .06 * Math.Sin(15 * x - t * .6 + k), d = hem - v; if (d < -.10) continue;
            double veil = d < 0 ? Math.Pow(1 + d / .10, 2) : .42 * Math.Exp(-d * 1.5) + .75 * Math.Exp(-d * 9);
            double fold = x * 70 + 5 * Math.Sin(7 * x + t * .5 + k) + 2.2 * Math.Sin(23 * x - t * .8), ray = .60 + .28 * Math.Sin(fold) + .16 * Math.Sin(fold * 2.7 + k);
            double swell = .50 + .50 * Math.Sin(4.1 * x - t * .33 + k * 2.2), a = veil * ray * (.25 + .95 * swell) * (k == 0 ? 1 : .72);
            double h = Cl(x * .95 + .16 * Math.Sin(t * .23 + k) + (d > 0 ? d * .45 : 0)); int i = Math.Min(3, (int)(h * 4)); double m = h * 4 - i; Color p = Flow[i], q = Flow[i + 1];
            r += a * (p.R + (q.R - p.R) * m); g += a * (p.G + (q.G - p.G) * m); b += a * (p.B + (q.B - p.B) * m);
        }
        c[0] = 8 + 232 * (1 - Math.Exp(-r * end / 190)); c[1] = 10 + 235 * (1 - Math.Exp(-g * end / 190)); c[2] = 32 + 218 * (1 - Math.Exp(-b * end / 175));
    }
    static void AuroraLow(double u, double v, double t, double[] c) {
        double l = Math.Exp(-Math.Pow(u * 1.25, 2) - Math.Pow((v - .78) * 1.9, 2)), r = Math.Exp(-Math.Pow((u - 1.55) * 1.2, 2) - Math.Pow((v - .55) * 1.7, 2)), m = Math.Exp(-Math.Pow((u - .8) * 1.1, 2) - Math.Pow((v - 1.1) * 2.6, 2)), e = Step(0, .22, v);
        c[0] = 8 + e * (10 * l + 120 * r + 60 * m); c[1] = 10 + e * (120 * l + 34 * r + 44 * m); c[2] = 32 + e * (112 * l + 118 * r + 150 * m);
    }
    static void CockpitAt(double u, double v, double t, double[] c) {
        double x = u / span, m = Quiet(x), end = (1 - Step(.70 - .34 * m, 1 - .44 * m, v)) * (1 - .30 * m);
        double core = Math.Exp(-Math.Pow((x - .70) * 2.6, 2) - Math.Pow((v - .30) * 1.6, 2));
        double left = Math.Exp(-Math.Pow((x - .05) * 3.4, 2) - Math.Pow((v - .1) * 1.5, 2));
        double s = (t * .105) % 1.5 - .25, beam = Math.Exp(-Math.Pow((x - s) * (x < s ? 5 : 26), 2));
        c[0] = 5 + end * (10 * core + 4 * left + 22 * beam); c[1] = 11 + end * (74 * core + 34 * left + 120 * beam); c[2] = 19 + end * (112 * core + 60 * left + 158 * beam);
    }
    static void MoltenAt(double u, double v, double t, double[] c) {
        double a = .5 + .5 * Math.Sin(2.3 * u + 1.4 * Math.Sin(3.1 * v + t * .5) - t * .62), b = .5 + .5 * Math.Sin(3.9 * u - 4 * v + t * .85 + 1.1 * Math.Sin(1.3 * u - t * .3));
        double h = Cl(.25 + .5 * a * b + .4 * a * a - .15 * v); h *= 1 - .72 * Step(.45, 1.0, v);
        double q = Quiet(u / span), dim = (1 - .62 * q * Step(.05, .26, v)) * (1 - .86 * q * Step(.36, .56, v)); h *= 1 - .35 * q * Step(.05, .26, v);
        c[0] = 11 + dim * (59 + 185 * Math.Pow(h, .55)); c[1] = 9 + dim * (3 + 205 * Math.Pow(h, 1.35)); c[2] = 8 + dim * 112 * Math.Pow(h, 3.2);
    }
    // Slabs of black rock with open seams between them; what lies below shows through the seams.
    static Bitmap Slabs(int w, int h, int cell, double open) {
        var bmp = new Bitmap(w, h, System.Drawing.Imaging.PixelFormat.Format32bppPArgb); var d = new byte[w * h * 4];
        for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
            double px = x / (double)cell + .10 * Math.Sin(y * .11), py = y / (double)cell * 1.25 + .10 * Math.Sin(x * .083); int cx = (int)Math.Floor(px), cy = (int)Math.Floor(py);
            double f1 = 9, f2 = 9, ax = 0, ay = 0, bx = 0, by = 0; int id = 0;
            for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
                double qx = cx + i + .12 + .76 * Hash(cx + i, cy + j, 1) - px, qy = cy + j + .12 + .76 * Hash(cx + i, cy + j, 2) - py, q = Math.Sqrt(qx * qx + qy * qy);
                if (q < f1) { f2 = f1; bx = ax; by = ay; f1 = q; ax = qx; ay = qy; id = (cx + i) * 31 + cy + j; } else if (q < f2) { f2 = q; bx = qx; by = qy; }
            }
            double edge = (f2 - f1) * cell * .5, len = Math.Max(.001, Math.Sqrt((ax - bx) * (ax - bx) + (ay - by) * (ay - by)));
            double nx = (ax - bx) / len, ny = (ay - by) / len;                 // from the seam into the slab
            double seam = open * (.55 + .9 * Hash(id, 3, 4)), alpha = Step(seam * .35, seam * 1.25 + .8, edge), rim = Math.Exp(-(edge - seam) / 2.6);
            double tone = 20 + 15 * Hash(id, 1, 9) + 5 * (Hash(x, y, 5) - .5) + 5 * (Hash(x / 2, y / 2, 6) - .5);
            double lit = rim * (ny > 0 ? -10 : 30) * Math.Abs(ny) + rim * nx * -8;    // light from above
            int k = (y * w + x) * 4; double warm = rim * 34;
            d[k] = By(alpha * Math.Max(0, tone * .82 + lit * .7)); d[k + 1] = By(alpha * Math.Max(0, tone * .90 + lit * .85 + warm * .30)); d[k + 2] = By(alpha * Math.Max(0, tone + lit + warm)); d[k + 3] = By(255 * alpha);
        }
        var l = bmp.LockBits(new Rectangle(0, 0, w, h), System.Drawing.Imaging.ImageLockMode.WriteOnly, bmp.PixelFormat);
        System.Runtime.InteropServices.Marshal.Copy(d, 0, l.Scan0, d.Length); bmp.UnlockBits(l); return bmp;
    }
    static Bitmap Keep(string key, Func<Bitmap> make) { Bitmap b; if (!kept.TryGetValue(key, out b)) { if (kept.Count > 12) { foreach (var o in kept.Values) o.Dispose(); kept.Clear(); } b = make(); kept[key] = b; } return b; }

    // One picture of the strip at the top. words: where the title and the place end.
    public static void PaintStrip(Graphics g, int w, int h, float k, int words) {
        var all = new Rectangle(0, 0, w, h); double t = Clock, asp = w / (double)Math.Max(1, h); span = asp; quietL = Math.Min(.9, (words + 8 * k) / w); quietR = Math.Max(.5, 1 - 136 * k / w);
        if (Now == MtSkin.Aurora) { using (var b = Soft(Math.Max(8, (int)(w / 4 / k)), Math.Max(4, (int)(h / 4 / k)), AuroraAt, t, asp)) Lay(g, b, all); return; }
        if (Now == MtSkin.Molten) {
            using (var b = Soft(Math.Max(8, (int)(w / 14 / k)), Math.Max(4, (int)(h / 9 / k)), MoltenAt, t, asp)) Lay(g, b, all);
            var rock = Keep("slab" + w + "x" + h, delegate { return Slabs(w, h, (int)(46 * k), 1.9 * k); }); g.DrawImage(rock, 0, 0, w, h);
            using (var b = Down(new RectangleF(0, h - 26 * k, w, 26 * k), Color.FromArgb(0, 11, 9, 8), Now.Bg)) g.FillRectangle(b, 0, h - 26 * k, w, 26 * k + 1);
            return;
        }
        using (var b = Soft(Math.Max(8, (int)(w / 6 / k)), Math.Max(4, (int)(h / 5 / k)), CockpitAt, t, asp)) Lay(g, b, all);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        // dial behind the buttons
        float cx = w * .70f, cy = h * .34f;
        for (int i = 0; i < 4; i++) { float r = (54 + i * 34) * k; using (var p = new Pen(Color.FromArgb(60 - i * 11, 120, 220, 255), (i == 1 ? 5f : 1f) * k)) { if (i == 1) p.DashPattern = new float[] { .25f, .55f }; g.DrawArc(p, cx - r, cy - r, r * 2, r * 2, (float)(i % 2 == 0 ? t * 9 : -t * 7) + i * 40, 250 - i * 30); } }
        // a tape of ticks that runs past a mark
        float y = h - 14 * k, gap = 9 * k; double run = t * 14 * k; int first = (int)Math.Floor(run / gap);
        for (int i = 0; i * gap < w + gap; i++) {
            int n = first + i; float x = (float)(n * gap - run); bool big = ((n % 10) + 10) % 10 == 0, mid = ((n % 5) + 5) % 5 == 0;
            double near = Math.Exp(-Math.Pow((x / w - .5) * 3.2, 2));
            using (var p = new Pen(Color.FromArgb((int)((big ? 210 : mid ? 130 : 70) * (.35 + .65 * near)), big ? Now.Hi : Now.Accent), 1f)) g.DrawLine(p, x, y, x, y + (big ? 10 : mid ? 7 : 4) * k);
        }
        using (var p = new Pen(Color.FromArgb(120, Now.Accent), 1f)) g.DrawLine(p, 0, y, w, y);
        using (var b = new SolidBrush(Now.Orange)) g.FillPolygon(b, new PointF[] { new PointF(w * .5f - 5 * k, y - 6 * k), new PointF(w * .5f + 5 * k, y - 6 * k), new PointF(w * .5f, y + 1) });
    }
    // What lies below and beside the panels. Stands still.
    public static void PaintGround(Graphics g, int w, int h, int strip, float k) {
        using (var b = new SolidBrush(Now.Bg)) g.FillRectangle(b, 0, 0, w, h);
        int left = Math.Max(1, h - strip); var low = new Rectangle(0, strip, w, left);
        if (Now == MtSkin.Aurora) {
            using (var b = Soft(Math.Max(8, w / 10), Math.Max(8, left / 10), AuroraLow, 0, w / (double)left)) Lay(g, b, low);
        } else if (Now == MtSkin.Molten) {
            using (var b = new LinearGradientBrush(new Rectangle(0, strip - 1, w, left + 2), Color.FromArgb(40, 14, 4), Color.FromArgb(226, 92, 20), 90f)) g.FillRectangle(b, low);
            var rock = Keep("ground" + w + "x" + left, delegate { return Slabs(w, left, (int)(46 * k), 1.25 * k); }); g.DrawImage(rock, 0, strip, w, left);
            using (var b = Down(new RectangleF(0, strip, w, 60 * k), Now.Bg, Fade(Now.Bg, 0))) g.FillRectangle(b, 0, strip, w, 60 * k);
        } else if (Now == MtSkin.Cockpit) {
            using (var p = new SolidBrush(Color.FromArgb(40, 110, 200, 240))) for (float y = strip + 4 * k; y < h; y += 10 * k) for (float x = 5 * k; x < w; x += 10 * k) g.FillRectangle(p, x, y, 1, 1);
        }
        // A window without the strip has words right on the ground: only a hint of the picture there.
        if (strip == 0 && Now != MtSkin.Cockpit) using (var b = new SolidBrush(Fade(Now.Bg, Now == MtSkin.Molten ? 218 : 165))) g.FillRectangle(b, 0, 0, w, h);
    }
    // The part of the ground (or strip) that lies under a control, for its cut off or round corners.
    public static void Under(Graphics g, Control c) {
        if (!On || c.Parent == null) { g.Clear(c.Parent != null ? c.Parent.BackColor : MtUi.Bg); return; }
        var f = c.Parent as Form; Bitmap b = null;
        if (f != null && c.Top >= 0) { foreach (Control s in f.Controls) { var st = s as MtStrip; if (st != null && st.Visible && c.Bottom <= st.Bottom + 4) b = st.Frame; } }
        if (b == null && f != null) b = Ground(f);
        if (b == null) { g.Clear(c.Parent is MtCard ? Now.Card : c.Parent.BackColor); return; }
        g.DrawImage(b, new Rectangle(0, 0, c.Width, c.Height), c.Left, c.Top, c.Width, c.Height, GraphicsUnit.Pixel);
    }
    public static int StripOf(Form f) { foreach (Control s in f.Controls) if (s is MtStrip && s.Visible) return s.Height; return 0; }
    static float K(Control c) { return Math.Max(1f, c.Font.Height / 17f); }
    public static Bitmap Ground(Form f) {
        int w = f.ClientSize.Width, h = f.ClientSize.Height, s = StripOf(f); if (w < 1 || h < 1) return null; float k = K(f);
        return Keep("form" + w + "x" + h + "s" + s, delegate { var b = new Bitmap(w, h, System.Drawing.Imaging.PixelFormat.Format32bppPArgb); using (var g = Graphics.FromImage(b)) PaintGround(g, w, h, s, k); return b; });
    }
    public static void Dress(Form f) {
        f.Paint += delegate(object o, PaintEventArgs e) { if (!On) return; var b = Ground(f); if (b != null) e.Graphics.DrawImage(b, e.ClipRectangle, e.ClipRectangle, GraphicsUnit.Pixel); };
        f.Resize += delegate { if (On) f.Invalidate(); };
        f.HandleCreated += delegate { Caption(f); }; if (f.IsHandleCreated) Caption(f);
    }
    [System.Runtime.InteropServices.DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int what, ref int v, int size);
    [System.Runtime.InteropServices.DllImport("uxtheme.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)] static extern int SetWindowTheme(IntPtr h, string app, string ids);
    // Title bar and scroll bars go dark too, where Windows can do it (Windows 10 1809 and later).
    public static void Caption(Form f) {
        try { int v = Now.Dark ? 1 : 0; if (DwmSetWindowAttribute(f.Handle, 20, ref v, 4) != 0) DwmSetWindowAttribute(f.Handle, 19, ref v, 4);
              int c = Now.Dark ? ColorTranslator.ToWin32(Now.Bg) : -1; DwmSetWindowAttribute(f.Handle, 35, ref c, 4); } catch { }
    }
    public static void Bars(Control c) {
        foreach (Control s in c.Controls) if (s is ScrollBar) { var b = s; if (b.IsHandleCreated) Bar(b); else b.HandleCreated += delegate { Bar(b); }; }
        if (c is ListBox || c is ComboBox) { if (c.IsHandleCreated) Bar(c); else c.HandleCreated += delegate { Bar(c); }; }
    }
    static void Bar(Control c) { try { SetWindowTheme(c.Handle, Now.Dark ? (c is ComboBox ? "DarkMode_CFD" : "DarkMode_Explorer") : null, null); } catch { } }

    // ---------- the parts ----------
    public static void PaintCard(Graphics g, Control c, int radius) {
        Under(g, c); g.SmoothingMode = SmoothingMode.AntiAlias; float k = K(c); var r = new RectangleF(.5f, .5f, c.Width - 1.5f, c.Height - 1.5f);
        if (Now == MtSkin.Cockpit) {
            float n = 14 * k;
            using (var p = Cut(r, n)) { using (var b = new SolidBrush(Now.Card)) g.FillPath(b, p); using (var q = new Pen(Color.FromArgb(150, Now.Line), 1f)) g.DrawPath(q, p); }
            for (int i = 3; i >= 0; i--) using (var q = new Pen(i == 0 ? Now.Accent : Color.FromArgb(26, Now.Accent), (1.6f + i * 2.2f) * k)) {     // bright at the corners, a short bar at the top
                g.DrawLines(q, new PointF[] { new PointF(r.X, r.Y + n + 16 * k), new PointF(r.X, r.Y + n), new PointF(r.X + n, r.Y), new PointF(r.X + n + 60 * k, r.Y) });
                g.DrawLines(q, new PointF[] { new PointF(r.Right, r.Bottom - n - 16 * k), new PointF(r.Right, r.Bottom - n), new PointF(r.Right - n, r.Bottom), new PointF(r.Right - n - 60 * k, r.Bottom) });
            }
            using (var b = new SolidBrush(Now.Accent)) g.FillRectangle(b, r.X + n + 2 * k, r.Y, 30 * k, 3 * k);
            using (var q = new Pen(Color.FromArgb(170, Now.Accent), 1f)) { g.DrawLine(q, r.Right - 14 * k, r.Y, r.Right, r.Y); g.DrawLine(q, r.Right, r.Y, r.Right, r.Y + 14 * k); g.DrawLine(q, r.X, r.Bottom, r.X + 14 * k, r.Bottom); g.DrawLine(q, r.X, r.Bottom - 14 * k, r.X, r.Bottom); }
        } else if (Now == MtSkin.Aurora) {
            using (var p = MtUi.Round(r, 18 * k)) {
                using (var b = new SolidBrush(Now.Card)) g.FillPath(b, p);
                using (var b = Down(new RectangleF(r.X, r.Y, r.Width, 9 * k), Color.FromArgb(46, 190, 200, 255), Color.FromArgb(0, 190, 200, 255))) { var s = g.Save(); g.SetClip(p); g.FillRectangle(b, r.X, r.Y, r.Width, 9 * k); g.Restore(s); }
                using (var b = Across(r, new Color[] { Color.FromArgb(230, 120, 255, 214), Color.FromArgb(190, 120, 190, 255), Color.FromArgb(190, 180, 150, 255), Color.FromArgb(210, 240, 150, 230) }, 0)) using (var q = new Pen(b, 1.3f * k)) g.DrawPath(q, p);
            }
        } else {
            using (var p = MtUi.Round(r, 5 * k)) { using (var b = new SolidBrush(Now.Lo)) g.FillPath(b, p); }
            var i = new RectangleF(r.X + 1.5f * k, r.Y + 1.5f * k, r.Width - 3 * k, r.Height - 3 * k);
            using (var p = MtUi.Round(i, 4 * k)) { using (var b = Down(i, Color.FromArgb(150, 116, 80), Color.FromArgb(48, 36, 28))) g.FillPath(b, p); }   // the turned edge
            var j = new RectangleF(i.X + 1.6f * k, i.Y + 1.6f * k, i.Width - 3.2f * k, i.Height - 3.2f * k);
            using (var p = MtUi.Round(j, 3 * k)) { using (var b = new SolidBrush(Now.Card)) g.FillPath(b, p); }
            float e = 9 * k; foreach (var q in new PointF[] { new PointF(j.X + e, j.Y + e), new PointF(j.Right - e, j.Y + e), new PointF(j.X + e, j.Bottom - e), new PointF(j.Right - e, j.Bottom - e) }) {   // rivets
                var o = new RectangleF(q.X - 3.2f * k, q.Y - 3.2f * k, 6.4f * k, 6.4f * k); using (var b = new LinearGradientBrush(o, Color.FromArgb(214, 176, 124), Color.FromArgb(52, 36, 24), 60f)) g.FillEllipse(b, o);
            }
        }
    }

    public static void PaintButton(Graphics g, MtButton c, bool hover, bool down) {
        Under(g, c); g.SmoothingMode = SmoothingMode.AntiAlias; float k = K(c); bool on = c.Enabled; var r = new RectangleF(.5f, .5f, c.Width - 1.5f, c.Height - 1.5f); var text = Now.Text; int sink = 0;
        if (Now == MtSkin.Cockpit) {
            using (var p = Cut(r, 8 * k)) {
                if (c.Primary) {
                    using (var b = Down(r, on ? (hover ? Now.AccentHover : Rgb(0x6BE4FF)) : Rgb(0x1C3B4C), on ? (down ? Now.AccentDown : Rgb(0x1FB4E0)) : Rgb(0x16303F))) g.FillPath(b, p);
                    var s = g.Save(); g.SetClip(p); if (on) { float x = (float)((Clock * 62 * k) % (c.Width + 220 * k)) - 60 * k; using (var b = new SolidBrush(Color.FromArgb(70, 255, 255, 255))) g.FillPolygon(b, new PointF[] { new PointF(x, 0), new PointF(x + 26 * k, 0), new PointF(x + 8 * k, c.Height), new PointF(x - 18 * k, c.Height) }); }
                    using (var b = new SolidBrush(Color.FromArgb(90, 2, 16, 24))) { g.FillRectangle(b, 0, c.Height - 4 * k, c.Width, 4 * k); } g.Restore(s);
                    text = on ? Now.OnAccent : Now.Secondary;
                } else {
                    using (var b = new SolidBrush(down ? Rgb(0x16506C) : hover ? Rgb(0x123A50) : Rgb(0x0B1E2E))) g.FillPath(b, p);
                    using (var q = new Pen(hover && on ? Now.Accent : Now.Line, 1f)) g.DrawPath(q, p);
                    using (var b = new SolidBrush(on ? Now.Accent : Now.Line)) g.FillRectangle(b, r.X, r.Bottom - 12 * k, 2.4f * k, 12 * k);
                    if (!on) text = Now.Secondary;
                }
            }
        } else if (Now == MtSkin.Aurora) {
            using (var p = MtUi.Round(r, r.Height / 2)) {
                if (c.Primary) {
                    if (on) using (var b = Across(r, Flow, (float)(Clock * 26 * k))) g.FillPath(b, p); else using (var b = new SolidBrush(Now.Card2)) g.FillPath(b, p);
                    if (down) using (var b = new SolidBrush(Color.FromArgb(60, 10, 10, 40))) g.FillPath(b, p);
                    using (var gl = MtUi.Round(new RectangleF(r.X + 5 * k, r.Y + 2 * k, r.Width - 10 * k, r.Height * .44f), r.Height * .22f)) using (var b = Down(new RectangleF(0, r.Y, r.Width, r.Height * .48f), Color.FromArgb(on ? (hover ? 190 : 140) : 20, 255, 255, 255), Color.FromArgb(10, 255, 255, 255))) g.FillPath(b, gl);
                    text = on ? Now.OnAccent : Now.Secondary;
                } else {
                    using (var b = Down(r, down ? Rgb(0x2A2F70) : hover ? Rgb(0x3A4090) : Rgb(0x2A2F6A), down ? Rgb(0x2A2F70) : hover ? Rgb(0x262B66) : Rgb(0x191D49))) g.FillPath(b, p);
                    using (var b = Down(r, Color.FromArgb(210, 220, 228, 255), Color.FromArgb(50, 150, 150, 255))) using (var q = new Pen(b, 1f)) g.DrawPath(q, p);
                    if (!on) text = Now.Secondary;
                }
            }
        } else {
            sink = down ? (int)(2 * k) : 0; float lift = 3 * k; var face = new RectangleF(r.X, r.Y + sink, r.Width, r.Height - lift);
            using (var p = MtUi.Round(r, 4 * k)) using (var b = new SolidBrush(c.Primary && on ? Rgb(0x7A3606) : Rgb(0x070504))) g.FillPath(b, p);
            using (var p = MtUi.Round(face, 4 * k)) {
                Color a = Rgb(0x4A3B30), z = Rgb(0x261E19); if (hover) { a = Rgb(0x62503F); z = Rgb(0x322720); } if (!on) { a = Rgb(0x2A221D); z = Rgb(0x211A16); }
                if (c.Primary && on) using (var b = Across(face, Heat, (float)(Clock * 34 * k))) g.FillPath(b, p); else using (var b = Down(face, a, z)) g.FillPath(b, p);
                if (c.Primary && on) using (var b = Down(face, Color.FromArgb(hover ? 120 : 70, 255, 255, 240), Color.FromArgb(90, 170, 60, 0))) g.FillPath(b, p);
                using (var b = Down(face, c.Primary && on ? Color.FromArgb(230, 255, 246, 214) : Color.FromArgb(190, 178, 146, 112), Color.FromArgb(30, 0, 0, 0))) using (var q = new Pen(b, 1f)) g.DrawPath(q, p);
            }
            text = c.Primary && on ? Now.OnAccent : on ? Now.Text : Now.Secondary; sink -= (int)Math.Round(lift / 2);
        }
        TextRenderer.DrawText(g, c.Text, c.Font, new Rectangle(0, sink, c.Width, c.Height), text, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis);
    }

    public static void PaintSwitch(Graphics g, CheckBox c) {
        // As large as the box: at 125% the letters grow, the box does not, and the text would run into the next switch.
        float k = Math.Min(K(c), Math.Max(1f, c.Height / 26f)); g.Clear(Now.Card); g.SmoothingMode = SmoothingMode.AntiAlias; g.ScaleTransform(k, k); bool on = c.Checked; var t = new RectangleF(.5f, (c.Height / k - 22) / 2f, 38, 21);
        float kx = on ? t.Right - 19 : t.X + 3; var knob = new RectangleF(kx, t.Y + 3, 16, 15);
        if (Now == MtSkin.Cockpit) {
            using (var p = Cut(t, 6)) { using (var b = new SolidBrush(on ? Rgb(0x0C4A5E) : Rgb(0x08131E))) g.FillPath(b, p); using (var q = new Pen(on ? Now.Accent : Rgb(0x5E8298), 1.2f)) g.DrawPath(q, p); }
            using (var p = Cut(knob, 4)) using (var b = new SolidBrush(on ? Now.Hi : Rgb(0x7D9DB0))) g.FillPath(b, p);
        } else if (Now == MtSkin.Aurora) {
            using (var p = MtUi.Round(t, 11)) { if (on) using (var b = Across(t, new Color[] { Flow[0], Flow[1] }, 0)) g.FillPath(b, p); else using (var b = new SolidBrush(Rgb(0x2B2F62))) g.FillPath(b, p); using (var q = new Pen(on ? Color.FromArgb(120, 255, 255, 255) : Rgb(0x7B80C0), 1f)) g.DrawPath(q, p); }
            using (var b = new SolidBrush(Color.White)) g.FillEllipse(b, on ? t.Right - 19 : t.X + 2, t.Y + 2, 17, 17);
        } else {
            using (var p = MtUi.Round(t, 3)) { using (var b = new SolidBrush(Rgb(0x060403))) g.FillPath(b, p); using (var q = new Pen(on ? Now.Accent : Rgb(0x8A6C50), 1.2f)) g.DrawPath(q, p); }
            if (on) using (var b = Across(new RectangleF(t.X + 3, 0, 18, 1), Heat, 0)) g.FillRectangle(b, t.X + 4, t.Y + 8, 16, 5);
            using (var p = MtUi.Round(knob, 2)) using (var b = Down(knob, Rgb(0xE8CDA4), Rgb(0x7C5C3C))) g.FillPath(b, p);
            using (var q = new Pen(Color.FromArgb(150, 40, 24, 10), 1f)) for (int i = 0; i < 3; i++) g.DrawLine(q, knob.X + 5 + i * 3, knob.Y + 4, knob.X + 5 + i * 3, knob.Bottom - 4);
        }
        g.ResetTransform(); TextRenderer.DrawText(g, c.Text, c.Font, new Rectangle((int)(48 * k), 0, c.Width - (int)(48 * k), c.Height), c.Enabled ? Now.Text : Now.Secondary, TextFormatFlags.Left | TextFormatFlags.VerticalCenter);
    }

    // state: 0 off, 1 on, 2 part of it
    public static void PaintCheck(Graphics g, Rectangle cell, int state, bool locked) {
        float k = Math.Max(1f, Math.Min(cell.Height / 36f, cell.Width / 24f)); var b = new RectangleF(-9, -9, 18, 18); var s0 = g.Save();
        g.TranslateTransform(cell.X + (int)(cell.Width / 2f), cell.Y + (int)(cell.Height / 2f)); g.ScaleTransform(k, k); g.SmoothingMode = SmoothingMode.AntiAlias;
        bool on = state > 0; GraphicsPath p; if (Now == MtSkin.Aurora) { p = new GraphicsPath(); p.AddEllipse(b); } else p = Now == MtSkin.Cockpit ? Cut(b, 5) : MtUi.Round(b, 2);
        using (p) {
            if (on) { using (var f = Now == MtSkin.Aurora ? (Brush)Across(b, new Color[] { Flow[0], Flow[1] }, 0) : Now == MtSkin.Molten ? (Brush)Down(b, Rgb(0xFFD880), Rgb(0xF08A1C)) : new SolidBrush(Now.Accent)) { if (locked) using (var s = new SolidBrush(Now.Secondary)) g.FillPath(s, p); else g.FillPath(f, p); } }
            else { using (var f = new SolidBrush(locked ? Now.Card : Now.Lo)) g.FillPath(f, p); using (var q = new Pen(locked ? Now.Separator : Now == MtSkin.Cockpit ? Rgb(0x6FA3BD) : Now == MtSkin.Aurora ? Rgb(0x9094D6) : Rgb(0xA9865F), 1.4f)) g.DrawPath(q, p); }
        }
        if (on) using (var q = new Pen(Now.OnAccent, 2.4f)) {
            q.StartCap = LineCap.Round; q.EndCap = LineCap.Round; q.LineJoin = LineJoin.Round;
            if (state == 2) g.DrawLine(q, b.X + 5f, b.Y + 9f, b.X + 13f, b.Y + 9f);
            else g.DrawLines(q, new PointF[] { new PointF(b.X + 4.5f, b.Y + 9.5f), new PointF(b.X + 7.8f, b.Y + 12.6f), new PointF(b.X + 13.5f, b.Y + 5.8f) });
        }
        g.Restore(s0);
    }

    public static void PaintProgress(Graphics g, Control c, double v) {
        g.Clear(c.Parent != null ? c.Parent.BackColor : Now.Card); g.SmoothingMode = SmoothingMode.AntiAlias; float w = c.Width - 1, h = c.Height - 1; var r = new RectangleF(0, 0, w, h); float x = (float)(w * v);
        if (Now == MtSkin.Cockpit) {      // a row of lamps, the last one white hot
            g.SmoothingMode = SmoothingMode.None; float s = 9, n = (float)Math.Floor(w / s); int lit = v <= 0 ? 0 : Math.Max(1, (int)Math.Round(n * v));
            for (int i = 0; i < n; i++) {
                Color a = i >= lit ? Rgb(0x15303F) : i == lit - 1 && v < 1 ? Color.White : Mix(Rgb(0x1497C4), Rgb(0x8DF2FF), i / (double)Math.Max(1, lit - 1));
                using (var b = new SolidBrush(a)) g.FillPolygon(b, new PointF[] { new PointF(i * s + 3, 0), new PointF(i * s + 9, 0), new PointF(i * s + 6, h + 1), new PointF(i * s, h + 1) });
            }
            return;
        }
        if (Now == MtSkin.Aurora) {
            using (var p = MtUi.Round(r, h / 2)) { using (var b = new SolidBrush(Now.Lo)) g.FillPath(b, p); }
            if (v > 0) using (var p = MtUi.Round(new RectangleF(1, 1, Math.Max(h - 2, x - 2), h - 2), (h - 2) / 2)) {
                using (var b = Across(r, Flow, 0)) g.FillPath(b, p);
                var s = g.Save(); g.SetClip(p); using (var b = Down(new RectangleF(0, 0, w, h * .5f), Color.FromArgb(170, 255, 255, 255), Color.FromArgb(20, 255, 255, 255))) g.FillRectangle(b, 0, 0, w, h * .45f);
                using (var b = new LinearGradientBrush(new RectangleF(x - 30, 0, 31, h), Color.FromArgb(0, 255, 255, 255), Color.FromArgb(230, 255, 255, 255), 0f)) g.FillRectangle(b, x - 29, 0, 30, h); g.Restore(s);
            }
            using (var p = MtUi.Round(r, h / 2)) using (var q = new Pen(Color.FromArgb(150, 170, 180, 255), 1f)) g.DrawPath(q, p); return;
        }
        using (var p = MtUi.Round(r, 2)) { using (var b = new SolidBrush(Now.Lo)) g.FillPath(b, p); using (var b = Down(r, Color.FromArgb(200, 0, 0, 0), Color.FromArgb(200, 122, 92, 62))) using (var q = new Pen(b, 1f)) g.DrawPath(q, p); }
        if (v > 0) {
            var f = new RectangleF(2, 2, Math.Max(3, x - 4), h - 4);
            using (var b = Across(f, new Color[] { Rgb(0x8E1C04), Rgb(0xE8480C), Rgb(0xFF9A24), Rgb(0xFFF3C4) }, 0)) g.FillRectangle(b, f);
            using (var b = Down(f, Color.FromArgb(80, 255, 255, 220), Color.FromArgb(110, 70, 10, 0))) g.FillRectangle(b, f);
        }
    }
    public static void PaintField(Graphics g, Control c, bool focus) {
        g.Clear(Now.Card); g.SmoothingMode = SmoothingMode.AntiAlias; var r = new RectangleF(.5f, .5f, c.Width - 1.5f, c.Height - 1.5f);
        using (var p = Shape(r, Now == MtSkin.Aurora ? 16 : 8)) { using (var b = new SolidBrush(Now.Lo)) g.FillPath(b, p); using (var q = new Pen(focus ? Now.Accent : Now.Line, focus ? 1.8f : 1f)) g.DrawPath(q, p); }
    }
    public static void PaintSegment(Graphics g, MtSegment c) {
        Under(g, c); g.SmoothingMode = SmoothingMode.AntiAlias; var r = new RectangleF(.5f, .5f, c.Width - 1.5f, c.Height - 1.5f); float big = Now == MtSkin.Aurora ? 16 : 8;
        using (var p = Shape(r, big)) { using (var b = new SolidBrush(Now.Lo)) g.FillPath(b, p); using (var q = new Pen(Now.Line, 1f)) g.DrawPath(q, p); }
        if (c.Items.Length == 0) return; float w = (c.Width - 5f) / c.Items.Length;
        for (int i = 0; i < c.Items.Length; i++) {
            var cell = new RectangleF(2.5f + i * w, 2.5f, w, c.Height - 6f); bool on = i == c.SelectedIndex;
            if (on) using (var p = Shape(cell, big - 2)) { using (var b = Now == MtSkin.Molten ? Down(cell, Rgb(0x6B5442), Rgb(0x3B2E25)) : Now == MtSkin.Aurora ? Down(cell, Rgb(0x565CC4), Rgb(0x363B8C)) : Down(cell, Rgb(0x14506A), Rgb(0x0F3D53))) g.FillPath(b, p); using (var q = new Pen(Now == MtSkin.Aurora ? Color.FromArgb(150, Now.Hi) : Now.Accent, 1f)) g.DrawPath(q, p); }
            TextRenderer.DrawText(g, c.Items[i], c.Font, Rectangle.Round(cell), on ? Now.Text : Now.Secondary, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis);
        }
    }
    // A big number in the numerals of the look, right aligned at x; returns where it begins.
    public static float PaintNumber(Graphics g, string s, Font f, float right, float baseline) {
        using (var p = new GraphicsPath()) {
            float em = f.SizeInPoints * g.DpiY / 72f; p.AddString(s, f.FontFamily, (int)f.Style, em, new PointF(0, 0), StringFormat.GenericTypographic); var b = p.GetBounds(); if (b.Width < 1) return right;
            using (var m = new Matrix()) { m.Translate(right - b.Right, baseline - b.Bottom); p.Transform(m); } b = p.GetBounds(); g.SmoothingMode = SmoothingMode.AntiAlias;
            if (Now == MtSkin.Molten) { using (var m = new Matrix()) { m.Translate(0, 2); using (var q = (GraphicsPath)p.Clone()) { q.Transform(m); using (var z = new SolidBrush(Color.Black)) g.FillPath(z, q); } } using (var z = Down(b, Rgb(0xFFF1C6), Rgb(0xE58A1E))) g.FillPath(z, p); }
            else if (Now == MtSkin.Aurora) using (var z = Across(b, new Color[] { Rgb(0x7CFFD8), Rgb(0x9ED0FF), Rgb(0xF0B4FF) }, 0)) g.FillPath(z, p);
            else { for (int i = 3; i > 0; i--) using (var q = new Pen(Color.FromArgb(22, Now.Accent), i * 3f)) { q.LineJoin = LineJoin.Round; g.DrawPath(q, p); } using (var z = new SolidBrush(Rgb(0xDDF8FF))) g.FillPath(z, p); }
            return b.X;
        }
    }
}

// The strip at the top of the window: moves, and shows the name and place of the open folder.
public class MtStrip : Control {
    public string Place = "", Version = ""; public Font Small; public int TextRight, Low;   // Low: the small line on the right never starts higher, below the buttons
    Bitmap frame; readonly Timer timer = new Timer(); DateTime last;
    public MtStrip() {
        SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true); TabStop = false;
        timer.Interval = 100; timer.Tick += delegate { Tick(); };
    }
    public Bitmap Frame { get { if (frame == null || frame.Width != Width || frame.Height != Height) Draw(); return frame; } }
    public int Frames;   // pictures made, for the tests
    void Draw() {
        if (Width < 1 || Height < 1 || !MtLook.On) return;
        if (frame == null || frame.Width != Width || frame.Height != Height) { if (frame != null) frame.Dispose(); frame = new Bitmap(Width, Height, System.Drawing.Imaging.PixelFormat.Format32bppPArgb); }
        float k = Math.Max(1f, Small == null ? 1f : Small.Height / 16f); int words = 0;
        if (Small != null) words = Math.Min(TextRight, (int)(26 * k) + Math.Max(TextRenderer.MeasureText(Text, Font).Width, TextRenderer.MeasureText(Place, Small).Width));
        using (var g = Graphics.FromImage(frame)) { MtLook.PaintStrip(g, Width, Height, k, words); } Frames++;
    }
    public void Restart() { timer.Enabled = MtLook.On && MtLook.Moving; last = DateTime.MinValue; Renew(); }
    public void Renew() { if (frame != null) { frame.Dispose(); frame = null; } Draw(); Spread(); }
    void Spread() { Invalidate(); foreach (Control c in Controls) c.Invalidate(); if (Parent == null) return; foreach (Control c in Parent.Controls) if (c is MtButton && c.Top < Bottom) c.Invalidate(); Primary(Parent); }
    static void Primary(Control p) { foreach (Control c in p.Controls) { var b = c as MtButton; if (b != null) { if (b.Primary && b.Visible && b.Enabled) b.Invalidate(); } else if (c is Panel) Primary(c); } }
    void Tick() {
        var f = FindForm();
        if (MtLook.Hold || f == null || !Visible || f.WindowState == FormWindowState.Minimized || Form.ActiveForm != f) { last = DateTime.MinValue; return; }
        var now = DateTime.UtcNow; if (last != DateTime.MinValue) MtLook.Clock += Math.Min(.3, (now - last).TotalSeconds); last = now;
        var watch = System.Diagnostics.Stopwatch.StartNew(); Draw(); Spread(); if (Parent != null) Parent.Update();
        int rest = (int)Math.Min(400, Math.Max(100, watch.ElapsedMilliseconds * 6)); if (Math.Abs(rest - timer.Interval) > 20) timer.Interval = rest;   // a slow PC gets fewer pictures instead of more work
    }
    protected override void OnVisibleChanged(EventArgs e) { base.OnVisibleChanged(e); if (!Visible) timer.Stop(); }
    protected override void Dispose(bool all) { if (all) { timer.Dispose(); if (frame != null) frame.Dispose(); } base.Dispose(all); }
    protected override void OnPaint(PaintEventArgs e) {
        var b = Frame; if (b == null) { e.Graphics.Clear(MtUi.Bg); return; } e.Graphics.DrawImageUnscaled(b, 0, 0); if (Small == null) return;
        float k = Math.Max(1f, Small.Height / 16f); int x = (int)(26 * k), w = Math.Max(40, TextRight - x); var how = TextFormatFlags.Left | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix | TextFormatFlags.VerticalCenter;
        if (MtLook.Now == MtSkin.Molten || MtLook.Now == MtSkin.Aurora) for (int i = 2; i > 0; i--) TextRenderer.DrawText(e.Graphics, Text, Font, new Rectangle(x + (i == 2 ? 1 : 0), (int)(14 * k) + i, w, (int)(40 * k)), MtLook.Now.Lo, how);
        TextRenderer.DrawText(e.Graphics, Text, Font, new Rectangle(x, (int)(14 * k), w, (int)(40 * k)), MtLook.Now.Text, how);
        TextRenderer.DrawText(e.Graphics, Place, Small, new Rectangle(x + 1, (int)(50 * k), w, (int)(20 * k)), MtLook.Now.Secondary, how);
        TextRenderer.DrawText(e.Graphics, Version, Small, new Rectangle(Width - (int)(200 * k), Math.Max(Low, (int)(57 * k)), (int)(174 * k), (int)(18 * k)), MtLook.Now.Secondary, TextFormatFlags.Right | TextFormatFlags.NoPrefix);
    }
}

// How many PSD are ticked, large. Only shown by the looks, and only where there is room for it.
public class MtReadout : Control {
    int n; public int Value { get { return n; } set { if (n != value) { n = value; Invalidate(); } } }
    public Font Small;
    public MtReadout() { SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true); TabStop = false; }
    protected override void OnPaint(PaintEventArgs e) {
        var g = e.Graphics; g.Clear(MtLook.Now.Card); if (Small == null) return; float k = Math.Max(1f, Small.Height / 16f);
        int w = TextRenderer.MeasureText("个 PSD", Small).Width; float x;
        using (var f = MtLook.Digits(Font, 40f)) x = MtLook.PaintNumber(g, n.ToString(), f, Width - w - 6 * k, Height - 12 * k);
        TextRenderer.DrawText(g, "个 PSD", Small, new Point(Width - w, Height - (int)(28 * k)), MtLook.Now.Secondary); int v = TextRenderer.MeasureText("要排", Small).Width;
        if (x - v - 4 * k > 0) TextRenderer.DrawText(g, "要排", Small, new Point((int)(x - v - 4 * k), Height - (int)(28 * k)), MtLook.Now.Secondary);
    }
}

// Menus in the colours of the look.
public class MtMenuColors : ProfessionalColorTable {
    public override Color ToolStripDropDownBackground { get { return MtLook.Now.Card2; } }
    public override Color ImageMarginGradientBegin { get { return MtLook.Now.Card; } } public override Color ImageMarginGradientMiddle { get { return MtLook.Now.Card; } } public override Color ImageMarginGradientEnd { get { return MtLook.Now.Card; } }
    public override Color MenuBorder { get { return MtLook.Now.Line; } } public override Color MenuItemBorder { get { return MtLook.Now.Accent; } }
    public override Color MenuItemSelected { get { return MtLook.Now.Selected; } } public override Color MenuItemSelectedGradientBegin { get { return MtLook.Now.Selected; } } public override Color MenuItemSelectedGradientEnd { get { return MtLook.Now.Selected; } }
    public override Color SeparatorDark { get { return MtLook.Now.Line; } } public override Color SeparatorLight { get { return MtLook.Now.Card2; } }
}
public class MtMenuPaint : ToolStripProfessionalRenderer {
    public MtMenuPaint() : base(new MtMenuColors()) { RoundedEdges = false; }
    protected override void OnRenderItemText(ToolStripItemTextRenderEventArgs e) { e.TextColor = e.Item.Enabled ? MtLook.Now.Text : MtLook.Now.Secondary; if (e.Item.Enabled) { base.OnRenderItemText(e); return; } TextRenderer.DrawText(e.Graphics, e.Text, e.TextFont, e.TextRectangle, e.TextColor, e.TextFormat); }
    protected override void OnRenderArrow(ToolStripArrowRenderEventArgs e) { e.ArrowColor = MtLook.Now.Text; base.OnRenderArrow(e); }
    protected override void OnRenderItemCheck(ToolStripItemImageRenderEventArgs e) {
        var r = e.ImageRectangle; e.Graphics.SmoothingMode = SmoothingMode.AntiAlias; float s = Math.Min(r.Width, r.Height), x = r.X + (r.Width - s) / 2f, y = r.Y + (r.Height - s) / 2f;
        using (var p = new Pen(MtLook.Now.Accent, Math.Max(2f, s / 8f))) { p.StartCap = LineCap.Round; p.EndCap = LineCap.Round; p.LineJoin = LineJoin.Round; e.Graphics.DrawLines(p, new PointF[] { new PointF(x + s * .2f, y + s * .52f), new PointF(x + s * .42f, y + s * .74f), new PointF(x + s * .8f, y + s * .28f) }); }
    }
}
'@

# ---------- choosing a look ----------
# Kept in %APPDATA%\mengtai_batch\look.json. A name this version does not know is the original look.
$script:LookChoice = 'classic'
$script:LookMotion = $true
function Read-Look {
    try {
        $s = ConvertFrom-Json ([System.IO.File]::ReadAllText((Join-Path $script:DataDir 'look.json')))
        $script:LookChoice = [MtSkin]::Find([string]$s.look).Id; $script:LookMotion = ($s.motion -ne $false)
    } catch { }
}
function Save-Look { try { Write-DataFile 'look.json' (ConvertTo-Json @{ look = $script:LookChoice; motion = $script:LookMotion }) } catch { } }

# Colours that say something (red, orange, ticked) keep saying it: every colour is exchanged for the one with the same part.
function Convert-LookColor($map, $c) { if ($c.IsEmpty -or $c.A -lt 255) { return $c }; $n = $map[$c.ToArgb()]; if ($null -eq $n) { return $c }; return $n }
function Convert-LookStyle($map, $style, $font) {
    $style.BackColor = Convert-LookColor $map $style.BackColor; $style.ForeColor = Convert-LookColor $map $style.ForeColor
    $style.SelectionBackColor = Convert-LookColor $map $style.SelectionBackColor; $style.SelectionForeColor = Convert-LookColor $map $style.SelectionForeColor
    if ($font -and $style.Font) { $style.Font = $font }
}
function Convert-LookControls($map, $parent, $font) {
    foreach ($c in $parent.Controls) {
        if ($c -is [MtField]) { $c.Box.BackColor = $(if ([MtLook]::On) { [MtLook]::Now.Lo } else { [System.Drawing.Color]::White }); $c.Box.ForeColor = Convert-LookColor $map $c.Box.ForeColor; $c.Invalidate(); continue }
        $c.BackColor = Convert-LookColor $map $c.BackColor; $c.ForeColor = Convert-LookColor $map $c.ForeColor
        if ($c -is [System.Windows.Forms.LinkLabel]) { $c.LinkColor = Convert-LookColor $map $c.LinkColor; $c.ActiveLinkColor = Convert-LookColor $map $c.ActiveLinkColor }
        if ($c -is [System.Windows.Forms.DataGridView]) {
            $c.BackgroundColor = Convert-LookColor $map $c.BackgroundColor; $c.GridColor = Convert-LookColor $map $c.GridColor
            Convert-LookStyle $map $c.ColumnHeadersDefaultCellStyle; Convert-LookStyle $map $c.DefaultCellStyle; Convert-LookStyle $map $c.AlternatingRowsDefaultCellStyle
            foreach ($r in $c.Rows) {
                if ($r.HasDefaultCellStyle) { Convert-LookStyle $map $r.DefaultCellStyle }
                foreach ($cell in $r.Cells) { if ($cell.HasStyle) { Convert-LookStyle $map $cell.Style $(if ($cell.OwningColumn.Name -in 'psd', 'left', 'miss') { $font }) } }
            }
        }
        Convert-LookControls $map $c $font; $c.Invalidate()
    }
}

# The colours and fonts the other files use by name.
function Set-LookNames {
    $script:ink = [MtUi]::Text; $script:paper = [MtUi]::Card; $script:grey = [MtUi]::Secondary; $script:rule = [MtUi]::Separator
    $script:warnInk = [MtUi]::Orange; $script:errInk = [MtUi]::Red; $script:groupPaper = [MtUi]::GroupRow
    $script:countFont = $(if ([MtLook]::On) { [MtLook]::Digits($boldFont, $(if ([MtLook]::Now.Id -eq 'cockpit') { 11.5 } elseif ([MtLook]::Now.Id -eq 'aurora') { 11.5 } else { 10 })) } else { $boldFont })
}

# A window made with the colours above gets its ground, title bar and scroll bars. Called once for every window.
function Set-WindowLook($f) {
    [MtLook]::Dress($f)
    if (-not [MtLook]::On) { return }
    $todo = @($f); while ($todo.Count) { $c = $todo[0]; $todo = @($todo | Select-Object -Skip 1) + @($c.Controls)
        [MtLook]::Bars($c)
        if ($c -is [MtField]) { $c.Box.BackColor = [MtLook]::Now.Lo; $c.Box.ForeColor = $ink }
        if ($c -is [System.Windows.Forms.ListBox]) { $c.BackColor = $paper; $c.ForeColor = $ink }
        if ($c -is [System.Windows.Forms.ComboBox]) { $c.FlatStyle = 'Flat'; $c.BackColor = [MtLook]::Now.Card2; $c.ForeColor = $ink } }
}

# Changes the look of the open main window. Places and sizes stay as they are; only the thin progress bars get thicker.
function Set-Look([string]$id) {
    if ([System.Windows.Forms.SystemInformation]::HighContrast) { $id = 'classic' }
    $old = [MtLook]::Now.Roles(); [MtLook]::Use($id); $new = [MtLook]::Now.Roles(); $map = @{}
    for ($i = 0; $i -lt $old.Count; $i++) { if (-not $map.ContainsKey($old[$i].ToArgb())) { $map[$old[$i].ToArgb()] = $new[$i] } }
    Set-LookNames; $on = [MtLook]::On
    foreach ($f in $form, $mini) { $f.SuspendLayout(); $f.BackColor = Convert-LookColor $map $f.BackColor; $f.ForeColor = Convert-LookColor $map $f.ForeColor; Convert-LookControls $map $f $script:countFont; [MtLook]::Caption($f); [MtLook]::Bars($grid); $f.ResumeLayout() }
    $grid.Columns['num'].DefaultCellStyle.Font = $script:countFont
    foreach ($n in 'psd', 'left', 'miss') { $grid.Columns[$n].DefaultCellStyle.Font = $(if ($on) { $script:countFont } else { $null }) }
    foreach ($l in $lblDir, $txtDir, $lblVer) { $l.Visible = -not $on }
    foreach ($b in @(@($progress, 6, 12), @($miniBar, 6, 14))) {
        $h = [int]($(if ($on) { $b[2] } else { $b[1] }) * $script:LookScale); if ($b[0].Height -ne $h) { $b[0].Top += [int](($b[0].Height - $h) / 2); $b[0].Height = $h }
    }
    $strip.TextRight = $btnSort.Left - 14; $strip.Low = $btnSettings.Bottom + 2; $strip.Visible = $on; $strip.SendToBack(); Show-Readout
    foreach ($m in $menu, $menuLook.DropDown) { if ($on) { $m.Renderer = New-Object MtMenuPaint } else { $m.RenderMode = 'ManagerRenderMode' } }
    [MtLook]::Moving = $script:LookMotion; $strip.Restart(); $form.Invalidate($true)
    try { Show-OtherLine } catch { }   # it stands on the picture at the top
}
# The large number: only with a look, and only where the window is wide enough for it.
function Show-Readout { $readout.Visible = ([MtLook]::On -and $readout.Left -gt $cmbMethod.Right + 12) }

function New-LookMenu {
    $m = New-Object System.Windows.Forms.ToolStripMenuItem '外观'
    foreach ($s in [MtSkin]::All) {
        $i = New-Object System.Windows.Forms.ToolStripMenuItem $s.Name; $i.Tag = $s.Id
        $i.Add_Click({ $script:LookChoice = [string]$this.Tag; Save-Look; Set-Look $script:LookChoice })
        [void]$m.DropDownItems.Add($i)
    }
    [void]$m.DropDownItems.Add('-')
    $i = New-Object System.Windows.Forms.ToolStripMenuItem '动态（排版时自己停下）'; $i.Tag = 'motion'
    $i.Add_Click({ $script:LookMotion = -not $script:LookMotion; Save-Look; [MtLook]::Moving = $script:LookMotion; $strip.Restart() })
    [void]$m.DropDownItems.Add($i)
    return $m
}
function Update-LookMenu {
    foreach ($i in $menuLook.DropDownItems) {
        if ($i.Tag -eq 'motion') { $i.Checked = $script:LookMotion; $i.Enabled = [MtLook]::On } elseif ($i.Tag) { $i.Checked = ($i.Tag -eq [MtLook]::Now.Id) }
    }
}
