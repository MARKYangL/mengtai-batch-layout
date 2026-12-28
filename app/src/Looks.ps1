# 外观 (looks): how the window is painted when another look than the original one is picked in 设置 → 外观.
# The C# half is compiled together with UiKit.ps1 (dot-source this file before it); the PowerShell half is at the end and
# is called from Main.ps1. With the original look nothing in here draws anything.
# Quiet on purpose: no light, no gradients, nothing moves. One solid button in a window, one roundness, thin grey lines,
# numbers set in columns. The colours and some sizes come from public design systems and were changed; the licences are in
# app\licenses.txt: 浅色 = GitHub Primer (MIT), 深色 = Radix Colors (MIT), 工单 = IBM Carbon (Apache-2.0).

$script:LooksCode = @'
// Colours of a look. The names say what they are for. Within one look no two are the same, not even two whites: when the look
// of the open window changes, every colour is exchanged for the one with the same part, see Set-Look.
public class MtSkin {
    public string Id, Name; public bool Dark, Ticket;
    public float R;                                   // how round corners are
    public Color Btn, BtnHover, BtnLine, Box, On;     // ordinary buttons, the edge of a tick box, the chosen part of a switch with parts
    public Color Bg, Card, Card2, Text, Secondary, Separator, Accent, AccentHover, AccentDown, OnAccent, Green, Orange, Red, RowAlt, GroupRow, Selected, Line, Lo;
    static Color C(int rgb) { return Color.FromArgb(255, Color.FromArgb(rgb)); }
    public static readonly MtSkin Classic = new MtSkin { Id = "classic", Name = "原来的样子",
        Bg = C(0xECECF0), Card = Color.FromArgb(255, 255, 255), Card2 = C(0xFFFFFF), Text = C(0x1D1D1F), Secondary = C(0x86868B), Separator = C(0xE5E5EA),
        Accent = C(0x007AFF), AccentHover = C(0x0A84FF), AccentDown = C(0x0062CC), OnAccent = C(0xFFFFFF), Green = C(0x34C759), Orange = C(0xC97800), Red = C(0xFF3B30),
        RowAlt = C(0xFAFAFC), GroupRow = C(0xF2F4F8), Selected = C(0xDCE9FF), Line = C(0xD6D6DC), Lo = C(0xD1D1D6) };
    public static readonly MtSkin Light = new MtSkin { Id = "light", Name = "浅色", R = 6, Btn = C(0xF6F8FA), BtnHover = C(0xEFF2F5), BtnLine = C(0xD1D9E0), Box = C(0x818B98), On = C(0xE6EAEF),
        Bg = C(0xFFFFFF), Card = C(0xFEFFFF), Card2 = C(0xFFFFFE), Text = C(0x1F2328), Secondary = C(0x59636E), Separator = C(0xE4E8EC),
        Accent = C(0x0969DA), AccentHover = C(0x0860CA), AccentDown = C(0x0757BA), OnAccent = C(0xFFFEFF), Green = C(0x1A7F37), Orange = C(0x8F5F00), Red = C(0xCF222E),
        RowAlt = C(0xFEFFFE), GroupRow = C(0xF6F8FA), Selected = C(0xDDF4FF), Line = C(0xD1D9E0), Lo = C(0xFFFFFF) };
    public static readonly MtSkin Night = new MtSkin { Id = "dark", Name = "深色", Dark = true, R = 6, Btn = C(0x212225), BtnHover = C(0x2E3135), BtnLine = C(0x363A3F), Box = C(0x696E77), On = C(0x363A3F),
        Bg = C(0x111113), Card = C(0x18191B), Card2 = C(0x212225), Text = C(0xEDEEF0), Secondary = C(0xB0B4BA), Separator = C(0x272A2D),
        Accent = C(0x70B8FF), AccentHover = C(0x9CCEFF), AccentDown = C(0x4FA3F5), OnAccent = C(0x111114), Green = C(0x3DD68C), Orange = C(0xFFCA16), Red = C(0xFF9592),
        RowAlt = C(0x18191C), GroupRow = C(0x212226), Selected = C(0x1D3A57), Line = C(0x363A3F), Lo = C(0x212225) };
    public static readonly MtSkin TicketLook = new MtSkin { Id = "ticket", Name = "工单", Ticket = true, R = 0, Btn = C(0xF4F4F4), BtnHover = C(0xE8E8E8), BtnLine = C(0xF4F4F4), Box = C(0x161616), On = C(0xE0E0E0),
        Bg = C(0xFFFFFF), Card = C(0xFEFFFF), Card2 = C(0xFFFFFE), Text = C(0x161616), Secondary = C(0x525252), Separator = C(0xE0E0E0),
        Accent = C(0x161617), AccentHover = C(0x393939), AccentDown = C(0x000000), OnAccent = C(0xFFFEFF), Green = C(0x198038), Orange = C(0x7D5D00), Red = C(0xC81B25),
        RowAlt = C(0xFEFFFE), GroupRow = C(0xFFFEFE), Selected = C(0xE8E8E9), Line = C(0x8D8D8D), Lo = C(0xFFFFFF) };
    public static readonly MtSkin[] All = { Classic, Light, Night, TicketLook };
    // The moving dark looks that there were until 2026-12-28.4 are the quiet dark one now.
    public static MtSkin Find(string id) { foreach (var s in All) if (s.Id == id) return s; return id == "cockpit" || id == "aurora" || id == "molten" ? Night : Classic; }
    public Color[] Roles() { return new Color[] { Bg, Card, Text, Secondary, Separator, Accent, AccentDown, OnAccent, Green, Orange, Red, RowAlt, GroupRow, Selected }; }
    // A small picture of the look for the menu: its ground, its solid button and a line of words.
    public Bitmap Sample(int w, int h) {
        var b = new Bitmap(w, h); bool own = this != Classic; Color solid = Dark ? Text : Accent; float k = h / 16f;
        using (var g = Graphics.FromImage(b)) {
            g.SmoothingMode = R > 0 || !own ? SmoothingMode.AntiAlias : SmoothingMode.None;
            using (var p = MtUi.Round(new RectangleF(.5f, .5f, w - 1.5f, h - 1.5f), own ? Math.Min(R, 3) * k : 3 * k)) { using (var f = new SolidBrush(Bg)) g.FillPath(f, p); using (var q = new Pen(Dark ? Box : Color.FromArgb(150, 156, 164), 1f)) g.DrawPath(q, p); }
            g.SmoothingMode = SmoothingMode.None;
            using (var f = new SolidBrush(Ticket ? Text : Secondary)) g.FillRectangle(f, (int)(4 * k), (int)(4 * k), w - 2 * (int)(4 * k), Math.Max(1, (int)((Ticket ? 2 : 1) * k)));
            using (var f = new SolidBrush(solid)) g.FillRectangle(f, w - (int)(4 * k) - (int)(10 * k), h - (int)(4 * k) - (int)(4 * k), (int)(10 * k), (int)(4 * k));
        }
        return b;
    }
}

public static class MtLook {
    public static MtSkin Now = MtSkin.Classic;
    public static bool On { get { return Now != MtSkin.Classic; } }
    static readonly System.Collections.Generic.Dictionary<string, string> fonts = new System.Collections.Generic.Dictionary<string, string>();

    public static void Use(string id) {
        Now = MtSkin.Find(id);
        MtUi.Bg = Now.Bg; MtUi.Card = Now.Card; MtUi.Text = Now.Text; MtUi.Secondary = Now.Secondary; MtUi.Separator = Now.Separator;
        MtUi.Blue = Now.Accent; MtUi.BlueHover = Now.AccentHover; MtUi.BluePressed = Now.AccentDown; MtUi.Green = Now.Green; MtUi.Orange = Now.Orange; MtUi.Red = Now.Red;
        MtUi.RowAlt = Now.RowAlt; MtUi.GroupRow = Now.GroupRow; MtUi.Selected = Now.Selected;
    }

    // ---------- small helpers ----------
    static Color Mix(Color a, Color b, double t) { return Color.FromArgb((int)(a.R + (b.R - a.R) * t), (int)(a.G + (b.G - a.G) * t), (int)(a.B + (b.B - a.B) * t)); }
    // A font by name when the PC has it, else the one given.
    public static Font Face(string name, Font or, float size, FontStyle style) {
        string use;
        if (!fonts.TryGetValue(name, out use)) { try { using (var f = new FontFamily(name)) use = f.Name; } catch { use = ""; } fonts[name] = use; }
        try { return new Font(use == "" ? or.FontFamily.Name : use, size, style, GraphicsUnit.Point); } catch { return new Font(or.FontFamily, size, style); }
    }
    // The numerals of the look.
    public static Font Digits(Font or, float size) {
        if (!On) return new Font(or.FontFamily, size, FontStyle.Bold);
        return Face(Now.Ticket ? "Segoe UI" : "Segoe UI Semibold", or, size, FontStyle.Regular);
    }
    // What lies under a control, for its round corners.
    static Color Ground(Control c) { return c.Parent == null || c.Parent is Form || c.Parent is MtStrip ? Now.Bg : c.Parent is MtCard ? Now.Card : c.Parent.BackColor; }
    // How much larger than at 100% a control is drawn. Lines thinner than a real dot would blur.
    static float K(Control c) { return Math.Max(1f, c.Font.Height / 17f); }
    static float Thin(float k) { return k > 1.4f ? k : 1f; }
    static Color Solid { get { return Now.Dark ? Now.Text : Now.Accent; } }      // in the dark look light grey, blue is for links there
    static Color OnSolid { get { return Now.Dark ? Now.Bg : Now.OnAccent; } }
    // A box with the roundness of the look, filled and with an edge.
    static void Box(Graphics g, RectangleF r, float round, Color fill, Color edge, float pen) {
        g.SmoothingMode = round > 0 ? SmoothingMode.AntiAlias : SmoothingMode.None;
        using (var p = MtUi.Round(r, round)) { using (var b = new SolidBrush(fill)) g.FillPath(b, p); using (var q = new Pen(edge, pen)) g.DrawPath(q, p); }
    }
    static RectangleF Whole(Control c) { return new RectangleF(.5f, .5f, c.Width - 1.5f, c.Height - 1.5f); }

    // Zeros in the columns of what is wrong are only grey, so that the numbers that say something stand out. $plain: the ordinary letters.
    public static void QuietZeros(DataGridView grid, Font plain, params string[] columns) {
        grid.CellFormatting += delegate(object o, DataGridViewCellFormattingEventArgs e) {
            if (!On || e.RowIndex < 0 || e.Value == null || Array.IndexOf(columns, grid.Columns[e.ColumnIndex].Name) < 0 || e.Value.ToString() != "0") return;
            e.CellStyle.ForeColor = Now.Secondary; e.CellStyle.SelectionForeColor = Now.Secondary; e.CellStyle.Font = plain;
        };
    }
    // 工单 has a thin line under every row, like a printed form. Drawn here in one go: the grid's own lines have gaps between the columns.
    static void RowLine(object o, DataGridViewRowPostPaintEventArgs e) {
        if (Now.Ticket) using (var b = new SolidBrush(Now.Separator)) e.Graphics.FillRectangle(b, e.RowBounds.Left, e.RowBounds.Bottom - 1, e.RowBounds.Width, 1);
    }
    public static void RowLines(DataGridView grid) { grid.RowPostPaint -= RowLine; grid.RowPostPaint += RowLine; }
    // A plain list with the chosen line in the colour of the look instead of the bright blue of Windows.
    public static void QuietList(ListBox list) {
        list.DrawMode = DrawMode.OwnerDrawFixed; list.ItemHeight = list.Font.Height * 3 / 2;
        list.DrawItem += delegate(object o, DrawItemEventArgs e) {
            if (e.Index < 0) return; bool on = (e.State & DrawItemState.Selected) != 0;
            using (var b = new SolidBrush(on ? Now.Selected : Now.Card)) e.Graphics.FillRectangle(b, e.Bounds);
            if (on) using (var b = new SolidBrush(Solid)) e.Graphics.FillRectangle(b, e.Bounds.X, e.Bounds.Y, 3, e.Bounds.Height);
            TextRenderer.DrawText(e.Graphics, list.GetItemText(list.Items[e.Index]), list.Font, new Rectangle(e.Bounds.X + 8, e.Bounds.Y, e.Bounds.Width - 8, e.Bounds.Height), Now.Text, TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPrefix | TextFormatFlags.EndEllipsis);
        };
    }
    public static void Dress(Form f) { f.HandleCreated += delegate { Caption(f); }; if (f.IsHandleCreated) Caption(f); }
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
    public static void PaintCard(Graphics g, Control c) {
        float k = K(c);
        if (Now.Ticket) { g.Clear(Now.Card); using (var b = new SolidBrush(Now.Text)) g.FillRectangle(b, 0, 0, c.Width, 2 * k); return; }     // like the lines of a printed form
        g.Clear(Ground(c)); Box(g, Whole(c), Now.R * k, Now.Card, Now.Dark ? Now.Card : Now.Line, Thin(k));
    }
    public static void PaintButton(Graphics g, MtButton c, bool hover, bool down) {
        float k = K(c); bool can = c.Enabled, solid = c.Primary && can; g.Clear(Ground(c));
        Color fill = solid ? (down ? Mix(Solid, Now.Bg, .22) : hover ? Mix(Solid, Now.Bg, .12) : Solid) : !can ? Now.Btn : down ? Mix(Now.BtnHover, Now.Text, .08) : hover ? Now.BtnHover : Now.Btn;
        Box(g, Whole(c), Now.R * k, fill, solid ? fill : Now.BtnLine, Thin(k));
        TextRenderer.DrawText(g, c.Text, c.Font, new Rectangle(0, 0, c.Width, c.Height), !can ? Now.Secondary : solid ? OnSolid : Now.Text, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis);
    }
    // A plain tick box says the same as a switch, with less to look at.
    public static void PaintSwitch(Graphics g, CheckBox c) {
        // As large as the box: at 125% the letters grow, the box does not, and the text would run into the next switch.
        float k = Math.Min(K(c), Math.Max(1f, c.Height / 26f)); int x = (int)(24 * k); g.Clear(Ground(c)); Tick(g, 9 * k, c.Height / 2f, k, c.Checked ? 1 : 0, !c.Enabled);
        TextRenderer.DrawText(g, c.Text, c.Font, new Rectangle(x, 0, c.Width - x, c.Height), c.Enabled ? Now.Text : Now.Secondary, TextFormatFlags.Left | TextFormatFlags.VerticalCenter);
    }
    // state: 0 off, 1 on, 2 part of it
    public static void PaintCheck(Graphics g, Rectangle cell, int state, bool locked) {
        Tick(g, cell.X + cell.Width / 2f, cell.Y + cell.Height / 2f, Math.Max(1f, Math.Min(cell.Height / 36f, cell.Width / 24f)), state, locked);
    }
    static void Tick(Graphics g, float x, float y, float k, int state, bool locked) {
        var s = g.Save(); g.TranslateTransform((int)x, (int)y); g.ScaleTransform(k, k); Color full = locked ? Now.Secondary : Solid;
        Box(g, new RectangleF(-8, -8, 16, 16), Now.R > 0 ? 3 : 0, state > 0 ? full : Now.Card, state > 0 ? full : locked ? Now.Separator : Now.Box, 1f);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        if (state > 0) using (var q = new Pen(OnSolid, 1.9f)) { if (state == 2) g.DrawLine(q, -4, 0, 4, 0); else g.DrawLines(q, new PointF[] { new PointF(-4.4f, .3f), new PointF(-1.4f, 3.2f), new PointF(4.4f, -3.2f) }); }
        g.Restore(s);
    }
    public static void PaintProgress(Graphics g, Control c, double v) {
        g.Clear(Now.Separator); if (v > 0) using (var b = new SolidBrush(Now.Accent)) g.FillRectangle(b, 0, 0, Math.Max(2, (int)(c.Width * v)), c.Height);
    }
    public static void PaintField(Graphics g, Control c, bool focus) {
        float k = K(c); g.Clear(Ground(c)); Box(g, Whole(c), Now.R * k, Now.Lo, focus ? Now.Accent : Now.Dark ? Now.BtnLine : Now.Ticket ? Now.Line : Now.Box, focus ? 1.8f : Thin(k));
    }
    public static void PaintSegment(Graphics g, MtSegment c) {
        int n = c.Items.Length; float k = K(c), w = c.Width / (float)Math.Max(1, n); var how = TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis;
        g.Clear(Ground(c)); g.SmoothingMode = SmoothingMode.AntiAlias;
        using (var p = MtUi.Round(Whole(c), Now.R * k)) {
            using (var b = new SolidBrush(Now.Card)) g.FillPath(b, p);
            var s = g.Save(); g.SetClip(p); if (n > 0) using (var b = new SolidBrush(Now.On)) g.FillRectangle(b, c.SelectedIndex * w, 0, w, c.Height); g.Restore(s);
            using (var q = new Pen(Now.Ticket ? Now.Line : Now.BtnLine, Thin(k))) { g.DrawPath(q, p); for (int i = 1; i < n; i++) g.DrawLine(q, i * w, 1, i * w, c.Height - 2); }
        }
        for (int i = 0; i < n; i++) TextRenderer.DrawText(g, c.Items[i], c.Font, Rectangle.Round(new RectangleF(i * w, 0, w, c.Height)), i == c.SelectedIndex ? Now.Text : Now.Secondary, how);
    }
    // A big number in the numerals of the look, right aligned at x, standing on the line; returns where it begins.
    public static float PaintNumber(Graphics g, string s, Font f, float right, float baseline) {
        var how = TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix; int w = TextRenderer.MeasureText(g, s, f, new Size(9999, 9999), how).Width;
        float up = f.FontFamily.GetCellAscent(f.Style) * f.SizeInPoints * g.DpiY / 72f / f.FontFamily.GetEmHeight(f.Style);
        TextRenderer.DrawText(g, s, f, new Point((int)(right - w), (int)(baseline - up)), Now.Text, how); return right - w;
    }
}

// The strip at the top of the window: the name and place of the open folder, and the version.
public class MtStrip : Control {
    public string Place = "", Version = ""; public Font Small; public int TextRight, Low;   // Low: the small line on the right never starts higher, below the buttons
    public MtStrip() { SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true); TabStop = false; }
    protected override void OnPaint(PaintEventArgs e) {
        var g = e.Graphics; g.Clear(MtUi.Bg); if (Small == null) return;
        float k = Math.Max(1f, Small.Height / 16f); int x = (int)(26 * k), w = Math.Max(40, TextRight - x); var how = TextFormatFlags.Left | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix | TextFormatFlags.VerticalCenter;
        TextRenderer.DrawText(g, Text, Font, new Rectangle(x, (int)(14 * k), w, (int)(40 * k)), MtLook.Now.Text, how);
        TextRenderer.DrawText(g, Place, Small, new Rectangle(x + 1, (int)(50 * k), w, (int)(20 * k)), MtLook.Now.Secondary, how);
        TextRenderer.DrawText(g, Version, Small, new Rectangle(Width - (int)(200 * k), Math.Max(Low, (int)(57 * k)), (int)(174 * k), (int)(18 * k)), MtLook.Now.Secondary, TextFormatFlags.Right | TextFormatFlags.NoPrefix);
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
    public override Color ImageMarginGradientBegin { get { return MtLook.Now.Card2; } } public override Color ImageMarginGradientMiddle { get { return MtLook.Now.Card2; } } public override Color ImageMarginGradientEnd { get { return MtLook.Now.Card2; } }
    public override Color MenuBorder { get { return MtLook.Now.Line; } } public override Color MenuItemBorder { get { return MtLook.Now.Selected; } }
    public override Color MenuItemSelected { get { return MtLook.Now.Selected; } } public override Color MenuItemSelectedGradientBegin { get { return MtLook.Now.Selected; } } public override Color MenuItemSelectedGradientEnd { get { return MtLook.Now.Selected; } }
    public override Color SeparatorDark { get { return MtLook.Now.Separator; } } public override Color SeparatorLight { get { return MtLook.Now.Card2; } }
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
# Kept in %APPDATA%\mengtai_batch\look.json. A name this version does not know is the original look, the old moving ones are 深色.
$script:LookChoice = 'classic'
function Read-Look {
    try {
        $s = ConvertFrom-Json ([System.IO.File]::ReadAllText((Join-Path $script:DataDir 'look.json')))
        $script:LookChoice = [MtSkin]::Find([string]$s.look).Id
    } catch { }
}
function Save-Look { try { Write-DataFile 'look.json' (ConvertTo-Json @{ look = $script:LookChoice }) } catch { } }

# Colours that say something (red, orange, ticked) keep saying it: every colour is exchanged for the one with the same part.
function Convert-LookColor($map, $c) { if ($c.IsEmpty -or $c.A -lt 255) { return $c }; $n = $map[$c.ToArgb()]; if ($null -eq $n) { return $c }; return $n }
function Convert-LookStyle($map, $style, $font) {
    $style.BackColor = Convert-LookColor $map $style.BackColor; $style.ForeColor = Convert-LookColor $map $style.ForeColor
    $style.SelectionBackColor = Convert-LookColor $map $style.SelectionBackColor; $style.SelectionForeColor = Convert-LookColor $map $style.SelectionForeColor
    if ($font -and $style.Font) { $style.Font = $font }
}
# In 工单 links are as black as the text, so there they always have their line.
function Get-LinkLine { if ([MtLook]::Now.Ticket) { return 'AlwaysUnderline' }; return 'HoverUnderline' }
function Convert-LookControls($map, $parent, $font) {
    foreach ($c in $parent.Controls) {
        if ($c -is [MtField]) { $c.Box.BackColor = $(if ([MtLook]::On) { [MtLook]::Now.Lo } else { [System.Drawing.Color]::White }); $c.Box.ForeColor = Convert-LookColor $map $c.Box.ForeColor; $c.Invalidate(); continue }
        $c.BackColor = Convert-LookColor $map $c.BackColor; $c.ForeColor = Convert-LookColor $map $c.ForeColor
        if ($c -is [System.Windows.Forms.LinkLabel]) { $c.LinkBehavior = Get-LinkLine; $c.LinkColor = Convert-LookColor $map $c.LinkColor; $c.ActiveLinkColor = Convert-LookColor $map $c.ActiveLinkColor }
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
    $script:countFont = $(if ([MtLook]::On) { [MtLook]::Digits($boldFont, 10) } else { $boldFont })
}

# A window made with the colours above gets its ground, title bar and scroll bars. Called once for every window.
function Set-WindowLook($f) {
    [MtLook]::Dress($f)
    if (-not [MtLook]::On) { return }
    $todo = @($f); while ($todo.Count) { $c = $todo[0]; $todo = @($todo | Select-Object -Skip 1) + @($c.Controls)
        [MtLook]::Bars($c)
        if ($c -is [MtField]) { $c.Box.BackColor = [MtLook]::Now.Lo; $c.Box.ForeColor = $ink }
        if ($c -is [System.Windows.Forms.LinkLabel]) { $c.LinkBehavior = Get-LinkLine }
        if ($c -is [System.Windows.Forms.DataGridView]) { [MtLook]::RowLines($c) }
        if ($c -is [System.Windows.Forms.ListBox]) { $c.BackColor = $paper; $c.ForeColor = $ink; [MtLook]::QuietList($c) }
        if ($c -is [System.Windows.Forms.ComboBox]) { if ([MtLook]::Now.Dark) { $c.FlatStyle = 'Flat' }; $c.BackColor = [MtLook]::Now.Card2; $c.ForeColor = $ink } }
}

# Changes the look of the open main window. Places and sizes stay as they are.
function Set-Look([string]$id) {
    if ([System.Windows.Forms.SystemInformation]::HighContrast) { $id = 'classic' }
    $old = [MtLook]::Now.Roles(); [MtLook]::Use($id); $new = [MtLook]::Now.Roles(); $map = @{}
    for ($i = 0; $i -lt $old.Count; $i++) { if (-not $map.ContainsKey($old[$i].ToArgb())) { $map[$old[$i].ToArgb()] = $new[$i] } }
    Set-LookNames; $on = [MtLook]::On
    foreach ($f in $form, $mini) { $f.SuspendLayout(); $f.BackColor = Convert-LookColor $map $f.BackColor; $f.ForeColor = Convert-LookColor $map $f.ForeColor; Convert-LookControls $map $f $script:countFont; [MtLook]::Caption($f); [MtLook]::Bars($grid); $f.ResumeLayout() }
    $grid.Columns['num'].DefaultCellStyle.Font = $script:countFont
    foreach ($n in 'psd', 'left', 'miss') { $grid.Columns[$n].DefaultCellStyle.Font = $(if ($on) { $script:countFont } else { $null }) }
    foreach ($l in $lblDir, $txtDir, $lblVer) { $l.Visible = -not $on }
    [MtLook]::RowLines($grid)
    if ($on -and -not $script:ZerosQuiet) { $script:ZerosQuiet = $true; [MtLook]::QuietZeros($grid, $uiFont, [string[]]@('left', 'miss')) }
    $strip.TextRight = $btnSort.Left - 14; $strip.Low = $btnSettings.Bottom + 2; $strip.Visible = $on; $strip.SendToBack(); Show-Readout
    foreach ($m in $menu, $menuLook.DropDown) { if ($on) { $m.Renderer = New-Object MtMenuPaint } else { $m.RenderMode = 'ManagerRenderMode' } }
    $form.Invalidate($true)
    try { Show-OtherLine } catch { }   # it stands on the strip at the top
}
# The large number: only with a look, and only where the window is wide enough for it.
function Show-Readout { $readout.Visible = ([MtLook]::On -and $readout.Left -gt $cmbMethod.Right + 12) }

function New-LookMenu {
    $m = New-Object System.Windows.Forms.ToolStripMenuItem '外观'; $k = [Math]::Max(1.0, $uiFont.Height / 17.0)
    $m.DropDown.ShowCheckMargin = $true; $m.DropDown.ShowImageMargin = $true; $m.DropDown.ImageScalingSize = New-Object System.Drawing.Size ([int](28 * $k)), ([int](18 * $k))
    foreach ($s in [MtSkin]::All) {
        $i = New-Object System.Windows.Forms.ToolStripMenuItem $s.Name; $i.Tag = $s.Id; $i.Image = $s.Sample([int](28 * $k), [int](18 * $k))
        $i.Add_Click({ $script:LookChoice = [string]$this.Tag; Save-Look; Set-Look $script:LookChoice })
        [void]$m.DropDownItems.Add($i)
    }
    return $m
}
function Update-LookMenu { foreach ($i in $menuLook.DropDownItems) { $i.Checked = ($i.Tag -eq [MtLook]::Now.Id) } }
