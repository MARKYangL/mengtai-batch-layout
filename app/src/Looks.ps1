# 外观 (looks): how the window is painted when another look than the original one is picked in 设置 → 外观.
# The C# half is compiled together with UiKit.ps1 (dot-source this file before it); the PowerShell half is at the end and
# is called from Main.ps1. With the original look nothing in here draws anything.
# Four looks, each with its own way of setting out the main window: 航显屏 like the board in an airport, 账本 like a clean
# statement, 机台面板 like the face of a machine, 轨道 like the tracks of a music program. No light, no gradients, nothing
# moves; only fonts that Windows has. Nothing of any product is in here, no logo, name, font or picture.

$script:LooksCode = @'
// Colours of a look. The names say what they are for. Within one look no two of the parts in Roles() are the same, not even
// two whites: when the look of the open window changes, every colour is exchanged for the one with the same part, see Set-Look.
public class MtSkin {
    public string Id, Name; public bool Dark;
    public float R;                                   // how round corners are
    public int Head = 92;                             // height of the part above the list, at 100%
    public Color Panel, Btn, BtnHover, BtnLine, Box, On, Solid, OnSolid, Tick, OnTick, Bar, Zebra;   // the ground of the part below the list, ordinary buttons, the edge of a tick box, the chosen half of a switch, the one main button, a tick, the progress, every second row
    public Color Bg, Card, Card2, Text, Secondary, Separator, Accent, AccentHover, AccentDown, OnAccent, Green, Orange, Red, RowAlt, GroupRow, Selected, Line, Lo;
    static Color C(int rgb) { return Color.FromArgb(255, Color.FromArgb(rgb)); }
    public static readonly MtSkin Classic = new MtSkin { Id = "classic", Name = "原来的样子",
        Bg = C(0xECECF0), Card = Color.FromArgb(255, 255, 255), Card2 = C(0xFFFFFF), Text = C(0x1D1D1F), Secondary = C(0x86868B), Separator = C(0xE5E5EA),
        Accent = C(0x007AFF), AccentHover = C(0x0A84FF), AccentDown = C(0x0062CC), OnAccent = C(0xFFFFFF), Green = C(0x34C759), Orange = C(0xC97800), Red = C(0xFF3B30),
        RowAlt = C(0xFAFAFC), GroupRow = C(0xF2F4F8), Selected = C(0xDCE9FF), Line = C(0xD6D6DC), Lo = C(0xD1D1D6) };
    public static readonly MtSkin Board = new MtSkin { Id = "board", Name = "航显屏", Dark = true, R = 4, Head = 84, Panel = C(0x191B1E), Btn = C(0x26292D), BtnHover = C(0x363A40), BtnLine = C(0x26292D), Box = C(0x7C8087), On = C(0x3A3E45),
        Solid = C(0xF5F6F7), OnSolid = C(0x101113), Tick = C(0xF5F6F7), OnTick = C(0x101113), Bar = C(0xF5F6F7), Zebra = C(0x191B1E),
        Bg = C(0x0E0F11), Card = C(0x0E0F12), Card2 = C(0x191B1E), Text = C(0xF5F6F7), Secondary = C(0xA0A4AB), Separator = C(0x2C2F34),
        Accent = C(0xF5F6F8), AccentHover = C(0xFFFFFF), AccentDown = C(0xD5D7DB), OnAccent = C(0x101113), Green = C(0x5FD19A), Orange = C(0xFFC928), Red = C(0xFF8A80),
        RowAlt = C(0x0E1012), GroupRow = C(0x0F0F12), Selected = C(0x30353D), Line = C(0x3A3E45), Lo = C(0x0E0F11) };
    public static readonly MtSkin Ledger = new MtSkin { Id = "ledger", Name = "账本", R = 8, Head = 84, Panel = C(0xF4F4F6), Btn = C(0xF0F0F2), BtnHover = C(0xE4E4E8), BtnLine = C(0xF0F0F2), Box = C(0x898B95), On = C(0xFFFFFF),
        Solid = C(0x134B63), OnSolid = C(0xFFFFFF), Tick = C(0x134B63), OnTick = C(0xFFFFFF), Bar = C(0x134B63), Zebra = C(0xFEFFFF),
        Bg = C(0xFFFFFF), Card = C(0xFEFFFF), Card2 = C(0xFFFFFE), Text = C(0x1A1C22), Secondary = C(0x62656E), Separator = C(0xE4E4E8),
        Accent = C(0x134B64), AccentHover = C(0x1B6180), AccentDown = C(0x0E3A4D), OnAccent = C(0xFFFEFF), Green = C(0x1C6B45), Orange = C(0x875800), Red = C(0xB42318),
        RowAlt = C(0xFEFFFE), GroupRow = C(0xFFFEFE), Selected = C(0xE2EDF1), Line = C(0xC9CAD1), Lo = C(0xFFFFFF) };
    public static readonly MtSkin Device = new MtSkin { Id = "device", Name = "机台面板", R = 3, Head = 148, Panel = C(0xCFCDC8), Btn = C(0xFCFCFB), BtnHover = C(0xF2F1EE), BtnLine = C(0xB9B7B2), Box = C(0x6E6C66), On = C(0x1B1B1B),
        Solid = C(0xF4581C), OnSolid = C(0x1B1B1B), Tick = C(0x1B1B1B), OnTick = C(0xFFFFFF), Bar = C(0xFFFFFF), Zebra = C(0xE6E4E0),
        Bg = C(0xCFCDC8), Card = C(0xE6E4E0), Card2 = C(0xFCFCFB), Text = C(0x1B1B1B), Secondary = C(0x4F4D48), Separator = C(0xD3D1CC),
        Accent = C(0x1B1B1C), AccentHover = C(0x4A4843), AccentDown = C(0x000000), OnAccent = C(0xFFFFFF), Green = C(0x1C5535), Orange = C(0x6E3B00), Red = C(0x9A1C14),
        RowAlt = C(0xE6E4E1), GroupRow = C(0xE6E4DF), Selected = C(0xF6F4EF), Line = C(0xB9B7B2), Lo = C(0xFCFCFB) };
    public static readonly MtSkin Tracks = new MtSkin { Id = "tracks", Name = "轨道", Dark = true, R = 2, Head = 130, Panel = C(0x383838), Btn = C(0x505050), BtnHover = C(0x626262), BtnLine = C(0x505050), Box = C(0x949494), On = C(0xE9D66B),
        Solid = C(0xF0F0F0), OnSolid = C(0x1A1A1A), Tick = C(0xF0F0F0), OnTick = C(0x1A1A1A), Bar = C(0xE9D66B), Zebra = C(0x3E3E3E),
        Bg = C(0x1F1F1F), Card = C(0x2B2B2B), Card2 = C(0x383838), Text = C(0xF0F0F0), Secondary = C(0xB8B8B8), Separator = C(0x484848),
        Accent = C(0xF0F0F1), AccentHover = C(0xFFFFFF), AccentDown = C(0xD0D0D0), OnAccent = C(0x1A1A1A), Green = C(0x7FD6B3), Orange = C(0xE9D66B), Red = C(0xFFA197),
        RowAlt = C(0x2B2B2C), GroupRow = C(0x2B2C2B), Selected = C(0x464646), Line = C(0x5A5A5A), Lo = C(0x161616) };
    public static readonly MtSkin[] All = { Classic, Board, Ledger, Device, Tracks };
    // The three looks that there were until 2026-12-28.4 are 航显屏 now.
    public static MtSkin Find(string id) { foreach (var s in All) if (s.Id == id) return s; return id == "cockpit" || id == "aurora" || id == "molten" ? Board : Classic; }
    public Color[] Roles() { return new Color[] { Bg, Card, Text, Secondary, Separator, Accent, AccentDown, OnAccent, Green, Orange, Red, RowAlt, GroupRow, Selected }; }
    // A small picture of the look for the menu: how its window is laid out, in a few blocks.
    public Bitmap Sample(int w, int h) {
        var b = new Bitmap(w, h); float x = w / 28f, y = h / 18f;
        using (var g = Graphics.FromImage(b)) {
            Action<Color, float, float, float, float> box = delegate(Color c, float l, float t, float r, float d) { using (var f = new SolidBrush(c)) g.FillRectangle(f, (int)(l * x), (int)(t * y), Math.Max(1, (int)(r * x) - (int)(l * x)), Math.Max(1, (int)(d * y) - (int)(t * y))); };
            g.Clear(Bg);
            if (this == Classic) { box(Card, 2, 5, 26, 11); box(Card, 2, 12, 26, 17); box(Accent, 19, 13, 25, 15); }
            if (this == Board) { box(Text, 2, 2, 11, 4); box(Zebra, 2, 6, 26, 8); box(Text, 3, 6, 6, 8); box(Orange, 3, 9, 6, 11); box(Panel, 0, 12, 28, 18); box(Text, 17, 14, 26, 17); }
            if (this == Ledger) { box(Text, 2, 2, 11, 3); box(Line, 2, 6, 26, 7); box(Line, 2, 9, 26, 10); box(Panel, 0, 12, 28, 18); box(Solid, 17, 14, 26, 17); }
            if (this == Device) { box(Btn, 2, 0, 6, 2); box(Text, 7, 0, 11, 2); box(Text, 2, 3, 26, 8); box(Btn, 18, 4, 24, 7); box(Card, 2, 9, 26, 13); box(Solid, 18, 14, 26, 18); }
            if (this == Tracks) { box(Panel, 0, 0, 28, 3); box(MtLook.GroupColor("九组"), 2, 4, 15, 7); box(MtLook.GroupColor("红组"), 16, 4, 26, 7); box(Zebra, 2, 8, 26, 10); box(MtLook.GroupColor("八组"), 2, 11, 26, 13); box(Solid, 18, 14, 26, 17); }
            using (var q = new Pen(Color.FromArgb(150, 156, 164), 1f)) g.DrawRectangle(q, 0, 0, w - 1, h - 1);
        }
        return b;
    }
}

// One ticked order: what it is called, its group and how many PSD it has.
public class MtPiece { public string Label = "", Group = ""; public int Count; }

public static class MtLook {
    public static MtSkin Now = MtSkin.Classic;
    public static bool On { get { return Now != MtSkin.Classic; } }
    public static float Scale = 1f;                   // the display scaling, 1.5 = 150%
    static readonly System.Collections.Generic.Dictionary<string, string> fonts = new System.Collections.Generic.Dictionary<string, string>();

    public static void Use(string id) {
        Now = MtSkin.Find(id);
        MtUi.Bg = Now.Bg; MtUi.Card = Now.Card; MtUi.Text = Now.Text; MtUi.Secondary = Now.Secondary; MtUi.Separator = Now.Separator;
        MtUi.Blue = Now.Accent; MtUi.BlueHover = Now.AccentHover; MtUi.BluePressed = Now.AccentDown; MtUi.Green = Now.Green; MtUi.Orange = Now.Orange; MtUi.Red = Now.Red;
        MtUi.RowAlt = Now.RowAlt; MtUi.GroupRow = Now.GroupRow; MtUi.Selected = Now.Selected;
    }

    // ---------- small helpers ----------
    static Color Mix(Color a, Color b, double t) { return Color.FromArgb((int)(a.R + (b.R - a.R) * t), (int)(a.G + (b.G - a.G) * t), (int)(a.B + (b.B - a.B) * t)); }
    // The first of these fonts that the PC has, else the family of the one given.
    public static Font Face(string names, Font or, float size, FontStyle style) {
        string use;
        if (!fonts.TryGetValue(names, out use)) { use = ""; foreach (string n in names.Split('|')) { try { using (var f = new FontFamily(n)) use = f.Name; break; } catch { } } fonts[names] = use; }
        try { return new Font(use == "" ? or.FontFamily.Name : use, size, style, GraphicsUnit.Point); } catch { return new Font(or.FontFamily, size, style); }
    }
    // The numerals of the look for a column of numbers.
    public static Font Digits(Font or, float size) {
        if (!On) return new Font(or.FontFamily, size, FontStyle.Bold);
        if (Now == MtSkin.Board) return Face("Bahnschrift SemiBold SemiConden|Bahnschrift SemiBold|Segoe UI Semibold", or, size * 1.55f, FontStyle.Regular);
        if (Now == MtSkin.Device) return Face("Bahnschrift SemiCondensed|Bahnschrift|Segoe UI", or, size * 1.3f, FontStyle.Regular);
        return Face("Segoe UI Semibold", or, size * 1.05f, FontStyle.Regular);
    }
    static Font Big(Font or, float size) { return Now == MtSkin.Ledger ? Face("Segoe UI Light|Segoe UI", or, size, FontStyle.Regular) : Face("Bahnschrift SemiBold SemiConden|Bahnschrift SemiBold|Segoe UI Semibold", or, size, FontStyle.Regular); }
    // The colour of a group. The usual names always have the same one, any other name gets its own from its letters, the same every
    // day. The stats page and the plugin use the same table. The colour only helps to find a group, its name is always written too.
    static readonly string[] named = { "一组", "二组", "三组", "四组", "五组", "六组", "七组", "八组", "九组", "十组", "大组", "小组", "红组", "白组", "黑组", "蓝组", "绿组", "黄组" };
    static readonly int[] namedRgb = { 0xF2C14E, 0x8FC9F0, 0x7FB2E5, 0xB7D66B, 0xF09BB8, 0x6FCFCF, 0xF2A541, 0x62BE9E, 0x98A4F0, 0xD9A8E8, 0xC9A27C, 0xE8D9A0, 0xEC7063, 0xD8D4C8, 0xA9ADB5, 0x5FA8F5, 0x7CCF6F, 0xF5DC5B };
    static readonly int[] restRgb = { 0xE58F6A, 0x9FD8B8, 0xC3B6F2, 0xD6C25A, 0x7EC4D9, 0xF0A8A0, 0xA8C7A0, 0xD79AC8, 0xB5C4E8, 0xE3B98F };
    public static Color GroupColor(string g) {
        g = (g ?? "").Trim(); int rgb = 0xC4C4C4;
        if (g != "") { int i = Array.FindIndex(named, delegate(string n) { return g.StartsWith(n, StringComparison.Ordinal); }); if (i >= 0) rgb = namedRgb[i]; else { uint h = 7; foreach (char c in g) h = unchecked(h * 31 + c); rgb = restRgb[h % (uint)restRgb.Length]; } }
        return Color.FromArgb(255, Color.FromArgb(rgb));
    }
    static readonly Color Ink = Color.FromArgb(26, 26, 26), Display = Color.FromArgb(27, 27, 27), Unlit = Color.FromArgb(44, 43, 42);
    // What lies under a control, for its corners.
    static Color Ground(Control c) {
        var b = c as MtButton; if (b != null) { Color u = b.Under; if (!u.IsEmpty) return u; }
        var m = c.Parent as MtCard; if (m != null) return m.Bare ? Now.Bg : m.Panel ? Now.Panel : Now.Card;
        return c.Parent == null || c.Parent is Form || c.Parent is MtStrip ? Now.Bg : c.Parent.BackColor;
    }
    static float Thin { get { return Scale > 1.4f ? Scale : 1f; } }     // lines thinner than a real dot would blur
    static void Fill(Graphics g, Color c, float x, float y, float w, float h) { using (var b = new SolidBrush(c)) g.FillRectangle(b, x, y, w, h); }
    // A box with the roundness of the look, filled and with an edge.
    static void Box(Graphics g, RectangleF r, float round, Color fill, Color edge, float pen) {
        g.SmoothingMode = round > 0 ? SmoothingMode.AntiAlias : SmoothingMode.None;
        using (var p = MtUi.Round(r, round)) { using (var b = new SolidBrush(fill)) g.FillPath(b, p); if (edge != fill) using (var q = new Pen(edge, pen)) g.DrawPath(q, p); }
    }
    static RectangleF Whole(Control c) { return new RectangleF(0, 0, c.Width - 1, c.Height - 1); }
    static void Say(Graphics g, string s, Font f, Rectangle r, Color c, TextFormatFlags how) { TextRenderer.DrawText(g, s, f, r, c, how | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix); }
    static int Wide(string s, Font f) { return TextRenderer.MeasureText(s, f, new Size(9999, 9999), TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix).Width; }

    // ---------- lists ----------
    static bool Ticked(DataGridView g, int row, out bool part) { var c = g.Rows[row].Cells[0]; part = c.Tag as string == "part"; return part || (c.Value is bool && (bool)c.Value); }
    static string GroupOf(DataGridView g, int row) { return g.Rows[row].Cells["name"].Tag as string; }
    static bool IsHead(DataGridView g, int row) { var t = g.Rows[row].Cells["num"].Tag as string; return t == "open" || t == "closed"; }
    static bool Odd(DataGridView g, int row) { int n = 0; for (int i = 0; i < row; i++) if ((g.Rows.GetRowState(i) & DataGridViewElementStates.Visible) != 0) n++; return n % 2 == 0; }     // every second row that is shown
    static bool Lit(DataGridView g, int row) { bool part; return Now == MtSkin.Tracks && Ticked(g, row, out part); }      // the rows that are filled with the colour of their group
    // The list of the main window: grounds, tiles and quiet zeros are decided here for every cell just before it is drawn.
    public static void DressMain(DataGridView grid, Font plain, Font bold) {
        grid.CellFormatting += delegate(object o, DataGridViewCellFormattingEventArgs e) {
            if (!On || e.RowIndex < 0) return; string col = grid.Columns[e.ColumnIndex].Name; var s = e.CellStyle; Color back = Now.Card;
            if (Now == MtSkin.Board && Odd(grid, e.RowIndex)) back = Now.Zebra;
            if (Now == MtSkin.Tracks) back = Lit(grid, e.RowIndex) ? GroupColor(GroupOf(grid, e.RowIndex)) : Now.Zebra;
            s.BackColor = back; s.SelectionBackColor = Now == MtSkin.Tracks ? back : Now.Selected;
            bool zero = (col == "left" || col == "miss") && e.Value != null && e.Value.ToString() == "0";
            if (zero) { s.ForeColor = Now.Secondary; s.Font = plain; }
            if (Lit(grid, e.RowIndex)) s.ForeColor = Ink;
            s.SelectionForeColor = s.ForeColor;
        };
        grid.CellPainting += delegate(object o, DataGridViewCellPaintingEventArgs e) {
            if (!On || e.RowIndex < 0 || e.ColumnIndex < 0) return; string col = grid.Columns[e.ColumnIndex].Name, text = Convert.ToString(e.FormattedValue);
            var r = e.CellBounds; float k = Scale; string group = GroupOf(grid, e.RowIndex); var g = e.Graphics;
            if (col == "name" && IsHead(grid, e.RowIndex) && !string.IsNullOrEmpty(group) && text.StartsWith(group, StringComparison.Ordinal)) {
                e.PaintBackground(r, true); bool part, on = Ticked(grid, e.RowIndex, out part); int w = Wide(group, bold), x = r.X + (int)(6 * k), pad = (int)(8 * k), h = Math.Min(r.Height - (int)(8 * k), (int)(26 * k));
                var tile = new RectangleF(x, r.Y + (r.Height - h) / 2, w + 2 * pad, h); Color ink = Lit(grid, e.RowIndex) ? Ink : Now.Text;
                if (Now == MtSkin.Board) { Box(g, tile, 3 * k, on ? Now.Text : e.CellStyle.BackColor, on ? Now.Text : Now.Box, Thin); ink = on ? Now.OnTick : Now.Text; }
                else if (Now == MtSkin.Device) { Box(g, tile, 3 * k, Now.Line, Now.Line, 1); tile.Height -= 2 * k; Box(g, tile, 3 * k, Now.Btn, Now.Btn, 1); }
                else { pad = 0; tile.Width = w; }
                TextRenderer.DrawText(g, group, bold, new Rectangle((int)tile.X, (int)tile.Y, (int)tile.Width + 2, (int)tile.Height), ink, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPrefix | TextFormatFlags.NoPadding);
                int at = (int)tile.Right + (int)(8 * k); Say(g, text.Substring(group.Length).Trim('（', '）'), plain, new Rectangle(at, r.Y, r.Right - at, r.Height), Lit(grid, e.RowIndex) ? Ink : Now.Secondary, TextFormatFlags.Left); e.Handled = true; return;
            }
            // What is wrong with an order stands on a small plate where the row itself has a colour, and on the grey of 机台面板.
            if (col != "state" && col != "miss") return; Color own = Color.Empty; bool lit = Lit(grid, e.RowIndex);
            var st = grid.Rows[e.RowIndex].Cells[e.ColumnIndex].HasStyle ? grid.Rows[e.RowIndex].Cells[e.ColumnIndex].Style.ForeColor : Color.Empty;
            if (col == "miss" && (text == "0" || text == "" || !lit)) return;
            if (st == Now.Red || st == Now.Orange) own = st; if (own.IsEmpty || text == "" || (Now != MtSkin.Device && !lit)) return;
            e.PaintBackground(r, true); int tw = Wide(text, e.CellStyle.Font), th = Math.Min(r.Height - (int)(8 * k), (int)(22 * k)), px = (int)(7 * k);
            float left = col == "miss" ? r.Right - 6 * k - tw - px : r.X + 6 * k - px * .3f; var plate = new RectangleF(left, r.Y + (r.Height - th) / 2, Math.Min(tw + 2 * px, r.Right - left), th);
            Color fill = lit ? Ink : own == Now.Red ? Now.Red : Color.FromArgb(242, 181, 29), fore = lit ? own : own == Now.Red ? Color.White : Ink; Box(g, plate, 2 * k, fill, fill, 1);
            TextRenderer.DrawText(g, text, e.CellStyle.Font, Rectangle.Round(plate), fore, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPrefix | TextFormatFlags.NoPadding); e.Handled = true;
        };
        grid.RowPostPaint += delegate(object o, DataGridViewRowPostPaintEventArgs e) {
            if (!On) return; float k = Scale; var r = e.RowBounds; var g = e.Graphics; bool sel = grid.Rows[e.RowIndex].Selected; int w = Math.Min(r.Width, grid.ClientSize.Width);
            if (Now == MtSkin.Ledger) { int x = IsHead(grid, e.RowIndex) ? 0 : grid.Columns[0].Width; Fill(g, Now.Separator, r.X + x, r.Y, w - x, Thin); }
            if (Now == MtSkin.Tracks) {
                if (!Lit(grid, e.RowIndex)) Fill(g, GroupColor(GroupOf(grid, e.RowIndex)), r.X, r.Y, 5 * k, r.Height);
                Fill(g, Now.Bg, r.X, r.Bottom - 2 * Thin, w, 2 * Thin); if (sel && grid.Focused) using (var q = new Pen(Now.Text, 2 * Thin)) g.DrawRectangle(q, r.X + Thin, r.Y + Thin, w - 2 * Thin, r.Height - 4 * Thin);
            }
        };
    }
    // The other lists have a thin line under every row, drawn in one go: the grid's own lines have gaps between the columns.
    static void RowLine(object o, DataGridViewRowPostPaintEventArgs e) { if (On) Fill(e.Graphics, Now.Separator, e.RowBounds.Left, e.RowBounds.Bottom - 1, e.RowBounds.Width, 1); }
    public static void RowLines(DataGridView grid) { grid.RowPostPaint -= RowLine; grid.RowPostPaint += RowLine; }
    public static Color ArrowColor(DataGridView grid, int row) { return On && Lit(grid, row) ? Ink : MtUi.Secondary; }
    // A plain list with the chosen line in the colour of the look instead of the bright blue of Windows.
    public static void QuietList(ListBox list) {
        list.DrawMode = DrawMode.OwnerDrawFixed; list.ItemHeight = list.Font.Height * 3 / 2;
        list.DrawItem += delegate(object o, DrawItemEventArgs e) {
            if (e.Index < 0) return; bool on = (e.State & DrawItemState.Selected) != 0;
            Fill(e.Graphics, on ? Now.Selected : Now.Card, e.Bounds.X, e.Bounds.Y, e.Bounds.Width, e.Bounds.Height);
            if (on) Fill(e.Graphics, Now.Tick, e.Bounds.X, e.Bounds.Y, 3, e.Bounds.Height);
            Say(e.Graphics, list.GetItemText(list.Items[e.Index]), list.Font, new Rectangle(e.Bounds.X + 8, e.Bounds.Y, e.Bounds.Width - 8, e.Bounds.Height), Now.Text, TextFormatFlags.Left);
        };
    }
    // Windows draws a white edge and a grey button around a drop-down box, whatever its colours. Both are drawn over.
    class ComboPaint : NativeWindow {
        readonly ComboBox box; public ComboPaint(ComboBox c) { box = c; if (c.IsHandleCreated) AssignHandle(c.Handle); c.HandleCreated += delegate { AssignHandle(c.Handle); }; c.HandleDestroyed += delegate { ReleaseHandle(); }; }
        protected override void WndProc(ref Message m) {
            base.WndProc(ref m); if (m.Msg != 0xF || !On) return;
            using (var g = Graphics.FromHwnd(Handle)) {
                float k = Scale; int b = SystemInformation.VerticalScrollBarWidth + 3, w = box.Width, h = box.Height; Color back = box.Enabled ? Now.Card2 : Now.Btn;
                Fill(g, back, w - b, 0, b, h); using (var q = new Pen(back, 3)) g.DrawRectangle(q, 1, 1, w - 3, h - 3); using (var q = new Pen(Now.Box, 1)) g.DrawRectangle(q, 0, 0, w - 1, h - 1);
                g.SmoothingMode = SmoothingMode.AntiAlias; float x = w - b / 2f, y = h / 2f, a = 4 * k; using (var q = new Pen(Now.Text, 1.5f * k)) g.DrawLines(q, new PointF[] { new PointF(x - a, y - a / 2), new PointF(x, y + a / 2), new PointF(x + a, y - a / 2) });
            }
        }
    }
    public static void Combo(ComboBox c) { c.FlatStyle = FlatStyle.Flat; c.Tag = c.Tag ?? new ComboPaint(c); }
    public static void Dress(Form f) { f.HandleCreated += delegate { Caption(f); }; if (f.IsHandleCreated) Caption(f); }
    [System.Runtime.InteropServices.DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int what, ref int v, int size);
    [System.Runtime.InteropServices.DllImport("uxtheme.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)] static extern int SetWindowTheme(IntPtr h, string app, string ids);
    // Title bar and scroll bars go dark too, where Windows can do it (Windows 10 1809 and later).
    public static void Caption(Form f) {
        try { int v = Now.Dark ? 1 : 0; if (DwmSetWindowAttribute(f.Handle, 20, ref v, 4) != 0) DwmSetWindowAttribute(f.Handle, 19, ref v, 4);
              int c = Now.Dark ? ColorTranslator.ToWin32(Now == MtSkin.Tracks ? Now.Panel : Now.Bg) : -1; DwmSetWindowAttribute(f.Handle, 35, ref c, 4); } catch { }
    }
    public static void Bars(Control c) {
        foreach (Control s in c.Controls) if (s is ScrollBar) { var b = s; if (b.IsHandleCreated) Bar(b); else b.HandleCreated += delegate { Bar(b); }; }
        if (c is ListBox || c is ComboBox) { if (c.IsHandleCreated) Bar(c); else c.HandleCreated += delegate { Bar(c); }; }
    }
    static void Bar(Control c) { try { SetWindowTheme(c.Handle, Now.Dark ? (c is ComboBox ? "DarkMode_CFD" : "DarkMode_Explorer") : null, null); } catch { } }

    // ---------- the parts ----------
    public static void PaintCard(Graphics g, MtCard c) {
        if (c.Bare || c.Panel) { g.Clear(c.Bare ? Now.Bg : Now.Panel); return; }
        g.Clear(c.Parent == null || c.Parent is Form ? Now.Bg : c.Parent.BackColor); Box(g, Whole(c), Now.R * Scale, Now.Card, Now == MtSkin.Device ? Now.Card : Now.Line, Thin);
    }
    public static void PaintButton(Graphics g, MtButton c, bool hover, bool down) {
        bool can = c.Enabled, solid = c.Primary && can, dev = Now == MtSkin.Device; g.Clear(Ground(c));
        Color fill = solid ? Now.Solid : Now.Btn, fore = !can ? Now.Secondary : solid ? Now.OnSolid : Now.Text;
        if (dev && can && !solid && c.Tone == 1) { fill = Display; fore = Color.FromArgb(242, 241, 238); } if (dev && !solid && c.Tone == 2) fill = Color.FromArgb(163, 161, 155);
        if (Now == MtSkin.Ledger && !solid && c.Parent is MtCard && ((MtCard)c.Parent).Panel) fill = Color.White;
        if (dev && !can) fill = Now.Selected;
        if (can && (hover || down)) fill = solid || fill.GetBrightness() < .2 ? Mix(fill, fill.GetBrightness() < .5 ? Color.White : Color.Black, down ? .2 : .1) : fill == Color.White ? Now.Btn : fill == Now.Btn ? (down ? Mix(Now.BtnHover, Now.Text, .08) : Now.BtnHover) : Mix(fill, Color.Black, down ? .16 : .08);
        var r = Whole(c); int drop = 0;
        if (dev && !c.Socket) {     // a key: its lower edge is darker, pressed it goes down
            drop = Math.Max(2, (int)Math.Min(c.Height * .06f + 1, 6 * Scale)); r.Width++; r.Height++; Color edge = Mix(fill, Color.Black, fill.GetBrightness() < .2 ? 1 : .28); Box(g, r, Now.R * Scale, edge, edge, 1);
            if (down) { r.Y += drop / 2; r.Height -= drop / 2 + 1; } else r.Height -= drop; Box(g, r, Now.R * Scale, fill, fill, 1);
        } else if (c.Socket) g.Clear(fill); else Box(g, r, Now.R * Scale, fill, fill, Thin);
        if (c.Focused && can && c.ShowsFocus) using (var q = new Pen(fore, 1) { DashStyle = DashStyle.Dot }) { g.SmoothingMode = SmoothingMode.None; g.DrawRectangle(q, 3, 3, c.Width - 7, c.Height - 7 - drop); }
        TextRenderer.DrawText(g, c.Text, c.Font, Rectangle.Round(r), fore, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis);
    }
    // A plain tick box says the same as a switch, with less to look at.
    public static void PaintSwitch(Graphics g, CheckBox c) {
        float k = Math.Min(Scale, Math.Max(1f, c.Height / 24f)); int x = (int)(24 * k); g.Clear(Ground(c)); Tick(g, 9 * k, c.Height / 2f, k, c.Checked ? 1 : 0, !c.Enabled, Now.Tick, Now.OnTick, Now.Box);
        TextRenderer.DrawText(g, c.Text, c.Font, new Rectangle(x, 0, c.Width - x, c.Height), c.Enabled ? Now.Text : Now.Secondary, TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis);
    }
    // state: 0 off, 1 on, 2 part of it
    public static void PaintCheck(Graphics g, DataGridView grid, int row, Rectangle cell, int state, bool locked) {
        bool lit = grid.Columns.Contains("num") && Lit(grid, row); float k = Math.Max(1f, Math.Min(Scale, Math.Min(cell.Height / 22f, cell.Width / 22f)));
        Tick(g, cell.X + cell.Width / 2f, cell.Y + cell.Height / 2f, k, state, locked, lit ? Ink : Now.Tick, lit ? GroupColor(GroupOf(grid, row)) : Now.OnTick, lit ? Ink : Now.Box);
    }
    static void Tick(Graphics g, float x, float y, float k, int state, bool locked, Color full, Color mark, Color edge) {
        var s = g.Save(); g.TranslateTransform((int)x, (int)y); g.ScaleTransform(k, k); if (locked) full = Now.Secondary;
        var r = new RectangleF(-8, -8, 16, 16); float round = Math.Min(3, Now.R);
        if (state > 0) Box(g, r, round, full, full, 1f); else { g.SmoothingMode = SmoothingMode.AntiAlias; using (var p = MtUi.Round(r, round)) using (var q = new Pen(locked ? Now.Line : edge, 1.4f)) g.DrawPath(q, p); }
        g.SmoothingMode = SmoothingMode.AntiAlias;
        if (state > 0) using (var q = new Pen(mark, 1.9f)) { if (state == 2) g.DrawLine(q, -4, 0, 4, 0); else g.DrawLines(q, new PointF[] { new PointF(-4.4f, .3f), new PointF(-1.4f, 3.2f), new PointF(4.4f, -3.2f) }); }
        g.Restore(s);
    }
    public static void PaintProgress(Graphics g, Control c, double v) {
        if (Now == MtSkin.Device) {     // a black display with small blocks
            g.Clear(Display); float step = Math.Max(5, c.Height * .9f), w = Math.Max(3, step - Math.Max(2, 2 * Scale)), pad = Math.Max(1, c.Height / 5f); int n = (int)((c.Width - 2 * pad) / step), on = v <= 0 ? 0 : Math.Max(1, (int)Math.Round(n * v));
            for (int i = 0; i < n; i++) Fill(g, i < on ? Now.Bar : Unlit, (float)Math.Round(pad + i * step), pad, w, c.Height - 2 * pad); return;
        }
        g.Clear(Now == MtSkin.Ledger ? Now.Separator : Now.Line); if (v > 0) Fill(g, Now.Bar, 0, 0, Math.Max(2, (int)(c.Width * v)), c.Height);
    }
    public static void PaintField(Graphics g, Control c, bool focus) { g.Clear(Ground(c)); Box(g, Whole(c), Now.R * Scale, Now.Lo, focus ? Now.Tick : Now == MtSkin.Tracks ? Now.Lo : Now.Dark ? Now.Line : Now.Box, focus ? 2f : Thin); }
    public static void PaintSegment(Graphics g, MtSegment c) {
        int n = c.Items.Length; float k = Scale, w = c.Width / (float)Math.Max(1, n); g.Clear(Ground(c)); bool dev = Now == MtSkin.Device, tr = Now == MtSkin.Tracks; float gap = dev || tr ? 2 * Thin : 0; int drop = dev ? (int)Math.Max(2, 3 * k) : 0;
        if (!dev && !tr) Box(g, Whole(c), Now.R * k, Now == MtSkin.Ledger ? Now.Separator : c.Parent is MtCard && ((MtCard)c.Parent).Panel ? Now.Bg : Now.Panel, Now == MtSkin.Ledger ? Now.Separator : Color.Empty, Thin);
        for (int i = 0; i < n; i++) {
            bool on = i == c.SelectedIndex; var r = new RectangleF(i * w + (i > 0 ? gap : 0), 0, w - (i > 0 ? gap : 0) - 1, c.Height - 1); Color fill = dev || tr ? (on ? Now.On : Now.Btn) : Now.On, fore = on ? (dev ? Color.FromArgb(242, 241, 238) : tr ? Ink : Now.Text) : dev || tr ? Now.Text : Now.Secondary;
            if (dev) { Color edge = Mix(fill, Color.Black, on ? 1 : .28); Box(g, r, Now.R * k, edge, edge, 1); r.Height -= drop; Box(g, r, Now.R * k, fill, fill, 1); }
            else if (tr) Box(g, r, Now.R * k, fill, fill, 1);
            else if (on) { if (Now == MtSkin.Ledger) r.Inflate(-2 * k, -2 * k); Box(g, r, (Now == MtSkin.Ledger ? 6 : Now.R) * k, fill, fill, 1); }
            TextRenderer.DrawText(g, c.Items[i], c.Font, Rectangle.Round(r), fore, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis);
        }
        if (c.Focused) using (var q = new Pen(Now.Text, 1) { DashStyle = DashStyle.Dot }) { g.SmoothingMode = SmoothingMode.None; g.DrawRectangle(q, 2, 2, c.Width - 6, c.Height - 6 - drop); }
    }
    // A big number, right aligned at x, standing on the line; returns where it begins.
    static float Number(Graphics g, string s, Font f, float right, float baseline, Color c) {
        var how = TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix; int w = TextRenderer.MeasureText(g, s, f, new Size(9999, 9999), how).Width;
        float up = f.FontFamily.GetCellAscent(f.Style) * f.SizeInPoints * g.DpiY / 72f / f.FontFamily.GetEmHeight(f.Style);
        TextRenderer.DrawText(g, s, f, new Point((int)(right - w), (int)(baseline - up)), c, how); return right - w;
    }
    // ---------- seven parts per figure, like the display of a machine ----------
    static readonly string[] parts = { "abcdef", "bc", "abged", "abgcd", "fgbc", "afgcd", "afgedc", "abc", "abcdefg", "abcdfg" };
    static readonly float[][] shape = { new float[] { 5, 1, 25, 1, 21, 6, 9, 6 }, new float[] { 26, 2, 26, 25, 22, 22, 22, 7 }, new float[] { 26, 29, 26, 52, 22, 47, 22, 32 }, new float[] { 5, 53, 25, 53, 21, 48, 9, 48 }, new float[] { 4, 29, 4, 52, 8, 47, 8, 32 }, new float[] { 4, 2, 4, 25, 8, 22, 8, 7 }, new float[] { 5, 27, 9, 24, 21, 24, 25, 27, 21, 30, 9, 30 } };
    // Right aligned at x, $high tall, at least three places; returns where it begins.
    static float Segments(Graphics g, string s, float right, float top, float high, Color lit) {
        float k = high / 54f, x = right; s = s.PadLeft(3); g.SmoothingMode = SmoothingMode.AntiAlias;
        for (int i = s.Length - 1; i >= 0; i--) { x -= 34 * k; string on = s[i] >= '0' && s[i] <= '9' ? parts[s[i] - '0'] : "";
            for (int p = 0; p < 7; p++) { var q = shape[p]; var pts = new PointF[q.Length / 2]; for (int j = 0; j < pts.Length; j++) pts[j] = new PointF(x + (q[2 * j] - (q[2 * j + 1] - 54) * .07f) * k, top + q[2 * j + 1] * k); using (var b = new SolidBrush(on.IndexOf("abcdefg"[p]) >= 0 ? lit : Unlit)) g.FillPolygon(b, pts); } }
        return x;
    }

    // ---------- the top of the main window ----------
    public static void PaintHead(Graphics g, MtStrip c) {
        float k = Scale; int W = c.Width; Func<float, int> n = delegate(float v) { return (int)Math.Round(v * k); }; g.Clear(Now.Bg); var left = TextFormatFlags.Left; string say = c.Value.ToString();
        Color soft = Color.FromArgb(181, 179, 173);
        if (Now == MtSkin.Board || Now == MtSkin.Ledger) {
            int x = n(24); bool b = Now == MtSkin.Board; using (var f = b ? new Font(c.Font.FontFamily, 19, FontStyle.Bold) : Face("Microsoft YaHei UI Light|Microsoft YaHei Light|Segoe UI Light", c.Font, 18, FontStyle.Regular)) Say(g, c.Text, f, new Rectangle(x - n(3), n(11), c.TextRight - x, n(44)), Now.Text, left);
            Say(g, c.Place, c.Small, new Rectangle(x, n(55), c.LineRight - x, n(22)), Now.Secondary, left); Say(g, c.Version, c.Small, new Rectangle(W - n(224), n(55), n(200), n(22)), Now.Secondary, TextFormatFlags.Right); return;
        }
        if (Now == MtSkin.Device) {
            Say(g, c.Version, c.Small, new Rectangle(W - n(224), n(7), n(200), n(24)), Now.Secondary, TextFormatFlags.Right); bool t = c.Tight; Box(g, new RectangleF(n(24), n(t ? 44 : 48), W - n(48), n(t ? 56 : 92)), 3 * k, Display, Display, 1);
            bool room = W > 760 * k; float right = W - n(room ? 190 : 100), x = Segments(g, say, right, n(t ? 53 : 64), n(t ? 38 : 60), Color.White); int ask = Wide("要排", c.Small); Say(g, "个 PSD", c.Small, new Rectangle((int)right + n(6), n(t ? 74 : 104), n(70), n(22)), Color.White, left); Say(g, "要排", c.Small, new Rectangle((int)x - ask - n(12), n(t ? 50 : 62), ask + n(8), n(22)), soft, left);
            using (var f = Face("Microsoft YaHei UI Light|Microsoft YaHei Light|Segoe UI Light", c.Font, t ? 12 : 17, FontStyle.Regular)) Say(g, c.Text, f, new Rectangle(n(40), n(t ? 46 : 58), (int)x - ask - n(60), n(t ? 28 : 44)), Color.FromArgb(244, 243, 239), left); Say(g, c.Place, c.Small, new Rectangle(n(42), n(t ? 74 : 104), (int)x - n(60), n(22)), soft, left);
            if (!room) return; int unit = 1; foreach (int u in new int[] { 1, 2, 5, 10, 20, 50, 100, 200, 500 }) { unit = u; if (c.Value <= 20 * u) break; }
            int on = c.Value == 0 ? 0 : Math.Min(20, Math.Max(1, (int)Math.Round(c.Value / (double)unit))); g.SmoothingMode = SmoothingMode.None; for (int i = 0; i < 20; i++) Fill(g, i < on ? Color.White : Unlit, W - n(148) + n(i % 10 * 11), n((t ? 51 : 64) + i / 10 * (t ? 12 : 19)), n(8), n(t ? 9 : 14)); Say(g, "一格 " + unit + " 个", c.Small, new Rectangle(W - n(148), n(t ? 76 : 104), n(107), n(22)), soft, TextFormatFlags.Right); return;
        }
        // 轨道: a bar with the name, below it what is ticked as one lane, in the order it will be laid out; as long as it has PSD
        Fill(g, Now.Panel, 0, 0, W, n(58)); using (var f = new Font(c.Font.FontFamily, 12, FontStyle.Bold)) Say(g, c.Text, f, new Rectangle(n(13), n(5), c.TextRight - n(16), n(28)), Now.Text, left); Say(g, c.Place, c.Small, new Rectangle(n(14), n(32), c.LineRight - n(16), n(20)), Now.Secondary, left); Say(g, c.Version, c.Small, new Rectangle(W - n(212), n(34), n(200), n(20)), Now.Secondary, TextFormatFlags.Right);
        if (c.Tight) return; Fill(g, Now.Panel, n(8), n(64), W - n(16), n(62)); using (var f = Face("Segoe UI Semibold", c.Font, 19, FontStyle.Regular)) Say(g, say, f, new Rectangle(n(16), n(66), n(84), n(36)), Now.Text, left); Say(g, "个 PSD 要排", c.Small, new Rectangle(n(18), n(100), n(86), n(20)), Now.Secondary, left);
        float at = n(108), wide = W - n(20) - at; int all = 0; foreach (var p in c.Pieces) all += p.Count; g.SmoothingMode = SmoothingMode.None;
        if (all == 0) { Fill(g, Now.Lo, at, n(72), wide, n(46)); Say(g, "勾上的单会排在这里，长短是 PSD 的张数，颜色是组", c.Small, new Rectangle((int)at + n(10), n(72), (int)wide - n(16), n(46)), Now.Secondary, left); return; }
        using (var bold = new Font(c.Small, FontStyle.Bold)) foreach (var p in c.Pieces) {
            float w = wide * p.Count / all; int l = (int)Math.Round(at), r = (int)Math.Round(at + w); at += w; if (p.Count == 0) continue; int gap = r - l > n(6) ? Math.Max(1, n(2)) : r - l > 2 ? 1 : 0; Fill(g, GroupColor(p.Group), l, n(72), Math.Max(1, r - l - gap), n(46)); string t = p.Count.ToString(); int tw = Wide(t, c.Small), lw = Wide(p.Label, bold);
            if (r - l > lw + n(14)) Say(g, p.Label, bold, new Rectangle(l + n(5), n(72), lw + n(8), n(46)), Ink, left); if (r - l > lw + tw + n(26)) Say(g, t, c.Small, new Rectangle(r - tw - n(14), n(72), tw + n(10), n(46)), Ink, left);
        }
    }
    // The number beside the start button: 航显屏 large and heavy, 账本 large and thin with a bar of the ticked orders.
    public static void PaintReadout(Graphics g, MtReadout c) {
        float k = Scale; g.Clear(Now.Panel); bool bar = Now == MtSkin.Ledger; int w = Wide("个 PSD", c.Small) + (int)(4 * k), v = Wide("要排", c.Small); float line = c.Height - (bar ? 28 : 10) * k, x;
        var how = TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix; float up = c.Small.FontFamily.GetCellAscent(c.Small.Style) * c.Small.SizeInPoints * g.DpiY / 72f / c.Small.FontFamily.GetEmHeight(c.Small.Style);
        using (var f = Big(c.Font, bar ? 36 : 50)) x = Number(g, c.Value.ToString(), f, c.Width - w - 6 * k, line, Now.Text);
        TextRenderer.DrawText(g, "个 PSD", c.Small, new Point(c.Width - w, (int)(line - up)), Now.Secondary, how); if (x - v - 8 * k > 0) TextRenderer.DrawText(g, "要排", c.Small, new Point((int)(x - v - 8 * k), (int)(line - up)), Now.Secondary, how);
        if (!bar) return; int all = 0; foreach (var p in c.Pieces) all += p.Count; float at = 0; string last = null; bool odd = true; g.SmoothingMode = SmoothingMode.None; if (all == 0) Fill(g, Now.Separator, 0, c.Height - 12 * k, c.Width, 10 * k);
        foreach (var p in c.Pieces) { if (p.Group != last) { odd = !odd; last = p.Group; } float pw = c.Width * (float)p.Count / all; int l = (int)Math.Round(at), r = (int)Math.Round(at + pw); at += pw; Fill(g, odd ? Color.FromArgb(134, 179, 195) : Now.Solid, l, c.Height - 12 * k, Math.Max(1, r - l - (r - l > 5 ? 2 : 0)), 10 * k); }
    }
}

// The top of the main window in the other looks: the name and place of the open folder, the version, and what is ticked.
public class MtStrip : Control {
    public string Place = "", Version = ""; public Font Small; public int TextRight, LineRight;   // how far the name and the small line may go
    public bool Tight;     // a low window: 机台面板 and 轨道 take less room
    int n; public int Value { get { return n; } set { n = value; Invalidate(); } } public MtPiece[] Pieces = new MtPiece[0];
    public MtStrip() { SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true); TabStop = false; }
    protected override void OnPaint(PaintEventArgs e) { if (MtLook.On && Small != null) MtLook.PaintHead(e.Graphics, this); else e.Graphics.Clear(MtUi.Bg); }
}

// How many PSD are ticked, large, beside the start button.
public class MtReadout : Control {
    int n; public int Value { get { return n; } set { n = value; Invalidate(); } } public MtPiece[] Pieces = new MtPiece[0]; public Font Small;
    public MtReadout() { SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true); TabStop = false; }
    protected override void OnPaint(PaintEventArgs e) { if (MtLook.On && Small != null) MtLook.PaintReadout(e.Graphics, this); else e.Graphics.Clear(MtUi.Card); }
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
# Kept in %APPDATA%\mengtai_batch\look.json. A name this version does not know is the original look, the old moving ones are 航显屏.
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
# Links that are as black or as white as the text always have their line.
function Get-LinkLine { if ([MtLook]::On -and [MtLook]::Now.Id -ne 'ledger') { return 'AlwaysUnderline' }; return 'HoverUnderline' }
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
        if ($c -is [System.Windows.Forms.ComboBox]) { [MtLook]::Combo($c); $c.BackColor = [MtLook]::Now.Card2; $c.ForeColor = $ink } }
}

# ---------- where everything stands in the main window ----------
# Every look sets out the window in its own way. Before the first change the places of the original look are written down, so
# that it can be put back to the dot. They go with the size of the window, by the edges each part is tied to.
function Save-Places {
    if ($script:OldPlaces) { return }
    $script:OldColumns = @{ state = $grid.Columns['state'].Width; name = $grid.Columns['name'].Width }
    $script:OldPlaces = @(foreach ($c in @($cardList, $cardRun, $btnSort, $btnPick, $btnRefresh, $btnSettings, $lblSummary, $lnkAll, $lnkNone, $lnkUnsent, $grid, $lblEmpty, $btnEmptyPick, $lblEmptyHint, $lblName, $nameField, $btnCopy, $lblMethod, $cmbMethod, $lblSave, $btnSave, $chkTpf, $chkPrn, $progress, $lblStatus, $btnStart, $readout, $miniText, $miniBar)) {
        @{ C = $c; B = $c.Bounds; P = $c.Parent.ClientSize; A = $c.Anchor; F = $c.Font } })
}
function Restore-Places {
    foreach ($n in $script:OldColumns.Keys) { $grid.Columns[$n].Width = $script:OldColumns[$n] }
    foreach ($o in $script:OldPlaces) {
        $c = $o.C; $b = $o.B; $p = $c.Parent.ClientSize; $dw = $p.Width - $o.P.Width; $dh = $p.Height - $o.P.Height; $a = [string]$o.A
        $x = $b.X; $y = $b.Y; $w = $b.Width; $h = $b.Height
        if ($a -eq 'None') { $x += [int][Math]::Floor($dw / 2); $y += [int][Math]::Floor($dh / 2) } else {
            if ($a -match 'Right') { if ($a -match 'Left') { $w += $dw } else { $x += $dw } }
            if ($a -match 'Bottom') { if ($a -match 'Top') { $h += $dh } else { $y += $dh } }
        }
        if (-not $c.Font.Equals($o.F)) { $c.Font = $o.F }
        $c.Anchor = $o.A; $c.SetBounds($x, $y, $w, $h)
    }
    foreach ($b in $btnSort, $btnPick, $btnRefresh, $btnSettings, $btnStart) { $b.Tone = 0; $b.Socket = $false; $b.Under = [System.Drawing.Color]::Empty }
}
# The bottom part without the extra height a long text has given it, see Set-StatusRoom.
function Reset-StatusRoom {
    $d = $script:StatusRoom; if (-not $d) { return }; $script:StatusRoom = 0
    $cardList.Height += $d; $cardRun.SetBounds($cardRun.Left, $cardRun.Top + $d, $cardRun.Width, $cardRun.Height - $d); $lblStatus.SetBounds($lblStatus.Left, $lblStatus.Top + $d, $lblStatus.Width, $lblStatus.Height - $d); $progress.Top += $d
}
function Set-Places {
    if (-not $script:OldPlaces -or $form.WindowState -eq 'Minimized') { return }
    $id = [MtLook]::Now.Id; Reset-StatusRoom; $cardList.Bare = [MtLook]::On; $cardRun.Panel = [MtLook]::On
    if (-not [MtLook]::On) { Restore-Places; $script:StatusHeight = $lblStatus.Height; Set-StatusRoomNow; return }
    $k = $uiScale; $W = $form.ClientSize.Width / $k; $H = $form.ClientSize.Height / $k   # all numbers below are at 100%
    $at = { param($c, $x, $y, $w, $h, $a) $c.Anchor = $a; $c.SetBounds([int][Math]::Round($x * $k), [int][Math]::Round($y * $k), [int][Math]::Round($w * $k), [int][Math]::Round($h * $k)) }
    $board = $id -eq 'board'; $ledger = $id -eq 'ledger'; $device = $id -eq 'device'; $tracks = $id -eq 'tracks'
    $tight = $H -lt 560; $flat = $H -lt 480; $wide = $W -ge 1000; $script:PlacesFor = "$tight $flat $wide"; $strip.Tight = $(if ($tracks) { $flat } else { $tight })
    $head = $(if ($device -and $tight) { 106 } elseif ($tracks -and $flat) { 60 } else { [MtLook]::Now.Head }); $low = $(if ($tight) { 150 } else { 174 })

    & $at $strip 0 0 $W $head 'Top,Left,Right'
    $buttons = @(@($btnSort, 92, 0), @($btnPick, 108, 0), @($btnRefresh, 72, 1), @($btnSettings, 72, 2))
    if ($device) { $x = 24; foreach ($b in $buttons) { $b[0].Socket = $true; $b[0].Tone = $b[2]; & $at $b[0] $x 0 ($b[1] + 6) 36 'Top,Left'; $x += $b[1] + 6 + $(if ($b[0] -eq $btnSort) { 4 } else { 16 }) } }
    else {
        $x = $W - $(if ($tracks) { 12 } else { 24 }); $gap = $(if ($tracks) { 4 } else { 6 })
        foreach ($b in $buttons[3..0]) { $x -= $b[1]; $b[0].Socket = $false; $b[0].Tone = 0; $b[0].Under = $(if ($tracks) { [MtLook]::Now.Panel } else { [System.Drawing.Color]::Empty }); & $at $b[0] $x $(if ($tracks) { 6 } else { 14 }) $b[1] $(if ($tracks) { 27 } else { 34 }) 'Top,Right'; $x -= $gap }
        $strip.TextRight = [int](($x - 8) * $k)
    }

    & $at $cardList 0 $head $W ($H - $head - $low) 'Top,Bottom,Left,Right'
    $side = $(if ($tracks) { 8 } else { 24 }); $lh = $H - $head - $low
    $lblSummary.Anchor = 'Top,Left'; $lblSummary.Location = New-Object System.Drawing.Point ([int](($side + $(if ($tracks) { 6 } else { 0 })) * $k)), ([int](7 * $k))
    $x = [int](($W - $side - 4) * $k); foreach ($l in $lnkUnsent, $lnkNone, $lnkAll) { $l.Anchor = 'Top,Right'; $x -= $l.PreferredSize.Width; $l.Location = New-Object System.Drawing.Point $x, ([int](7 * $k)); $x -= [int](14 * $k) }
    foreach ($c in $grid, $lblEmpty) { & $at $c $side 34 ($W - 2 * $side) ($lh - 40) 'Top,Bottom,Left,Right' }
    $btnEmptyPick.SetBounds([int](($lblEmpty.Width - 180 * $k) / 2), [int]($lblEmpty.Height * 0.36), [int](180 * $k), [int](42 * $k)); $lblEmptyHint.SetBounds([int](($lblEmpty.Width - 460 * $k) / 2), $btnEmptyPick.Bottom + [int](10 * $k), [int](460 * $k), [int](24 * $k))

    # 「有残留图片」needs more room when the letters are larger than the window (125%); the name of the folder can give some.
    $more = [int](104 * $k) - $script:OldColumns.state; if ($more -gt 0) { $grid.Columns['state'].Width = $script:OldColumns.state + $more; $grid.Columns['name'].Width = [Math]::Max([int](150 * $k), $script:OldColumns.name - $more) }
    & $at $cardRun 0 ($H - $low) $W $low 'Bottom,Left,Right'
    $r = $(if ($tracks) { 16 } else { 24 }); $sw = $(if ($wide) { 228 } else { 196 }); $big = $device -and $wide
    $cx = $(if ($wide) { 540 } else { $W - $r - $sw }); $limit = $cx - 16      # the tick boxes; the parts left of them end here
    $sh = $(if ($big) { $low - 26 } elseif ($tracks -and $wide) { 66 } else { 44 }); $sy = $low - $(if ($big) { 13 } else { 14 }) - $sh
    $y1 = $(if ($tight) { 10 } else { 16 }); $y2 = $(if ($tight) { 52 } else { 64 })
    & $at $btnStart ($W - $r - $sw) $sy $sw $sh 'Bottom,Right'
    $btnStart.Font = Get-LookFont $(if ($board) { 14 } elseif ($big) { 17 } elseif ($tracks -and $wide) { 14 } else { 12 })
    & $at $readout ($W - $r - $sw) 4 $sw ($sy - 10) 'Bottom,Right'
    $tx = 84; $lblName.Anchor = 'Top,Left'; $lblName.Location = New-Object System.Drawing.Point ([int](20 * $k)), ([int](($y1 + 17) * $k - $lblName.Height / 2))
    $fw = [Math]::Min(372, $limit - $tx - 48); & $at $nameField $tx $y1 $fw 34 'Top,Left'
    $btnCopy.Location = New-Object System.Drawing.Point ([int](($tx + $fw + 8) * $k)), ([int](($y1 + 17) * $k - $btnCopy.Height / 2))
    $lblMethod.Location = New-Object System.Drawing.Point ([int](20 * $k)), ([int](($y2 + 16) * $k - $lblMethod.Height / 2)); $mw = $(if ($W -lt 780) { 168 } else { 200 }); & $at $cmbMethod $tx $y2 $mw 32 'Top,Left'
    $lblSave.Location = New-Object System.Drawing.Point ([int](($tx + $mw + 12) * $k)), ([int](($y2 + 16) * $k - $lblSave.Height / 2)); $sx = $tx + $mw + 50; & $at $btnSave $sx $y2 ($limit - $sx) 32 'Top,Left'; $script:SaveRight = [int]($limit * $k)
    & $at $chkTpf $cx $(if ($wide) { $y1 + 4 } else { $y1 - 2 }) $(if ($wide) { 212 } else { $sw }) 26 'Top,Left'; & $at $chkPrn $cx $(if ($wide) { $y2 + 3 } else { $y1 + 26 }) $(if ($wide) { 212 } else { $sw }) 26 'Top,Left'
    $sr = $W - $r - $sw - 20; $py = $y2 + 42; & $at $progress 24 $py ($sr - 24) $(if ($device) { 12 } else { 8 }) 'Bottom,Left,Right'; & $at $lblStatus 22 ($py + 16) ($sr - 22) ($low - $py - 20) 'Bottom,Left,Right'
    $script:StatusHeight = $lblStatus.Height; $m = $script:LookScale; $miniText.SetBounds([int](16 * $m), [int](8 * $m), $miniText.Width, [int](28 * $m)); $miniBar.SetBounds([int](16 * $m), [int](41 * $m), $miniBar.Width, [int]($(if ($device) { 12 } else { 8 }) * $m))
    Show-Readout; Set-StatusRoomNow; Set-SaveText; try { Show-OtherLine } catch { }
}
$script:LookFonts = @{}
function Get-LookFont([single]$size) { if (-not $script:LookFonts[$size]) { $script:LookFonts[$size] = New-Object System.Drawing.Font $boldFont.FontFamily, $size, ([System.Drawing.FontStyle]::Bold) }; return $script:LookFonts[$size] }

# Changes the look of the open main window. What is entered, ticked or running stays as it is.
function Set-Look([string]$id) {
    if ([System.Windows.Forms.SystemInformation]::HighContrast) { $id = 'classic' }
    [MtLook]::Scale = $uiScale; Save-Places
    $old = [MtLook]::Now.Roles(); [MtLook]::Use($id); $new = [MtLook]::Now.Roles(); $map = @{}
    for ($i = 0; $i -lt $old.Count; $i++) { if (-not $map.ContainsKey($old[$i].ToArgb())) { $map[$old[$i].ToArgb()] = $new[$i] } }
    Set-LookNames; $on = [MtLook]::On
    foreach ($f in $form, $mini) { $f.SuspendLayout(); $f.BackColor = Convert-LookColor $map $f.BackColor; $f.ForeColor = Convert-LookColor $map $f.ForeColor; Convert-LookControls $map $f $script:countFont; [MtLook]::Caption($f); [MtLook]::Bars($grid); $f.ResumeLayout() }
    $grid.Columns['num'].DefaultCellStyle.Font = $script:countFont
    foreach ($n in 'psd', 'left', 'miss') { $grid.Columns[$n].DefaultCellStyle.Font = $(if ($on) { $script:countFont } else { $null }) }
    if ($on -and -not $script:GridDressed) { $script:GridDressed = $true; [MtLook]::DressMain($grid, $uiFont, $boldFont) }
    foreach ($l in $lblDir, $txtDir, $lblVer) { $l.Visible = -not $on }
    $strip.Visible = $on; $strip.SendToBack()
    foreach ($l in $lnkAll, $lnkNone, $lnkUnsent, $btnCopy) { $l.LinkBehavior = 'HoverUnderline' }
    Set-Places; try { Show-Ticked @(Get-CheckedRows) } catch { }
    foreach ($m in $menu, $menuLook.DropDown) { if ($on) { $m.Renderer = New-Object MtMenuPaint } else { $m.RenderMode = 'ManagerRenderMode' } }
    $form.Invalidate($true)
    try { Show-OtherLine } catch { }   # it stands on the strip at the top
}
# The window got wider, narrower or lower: some parts change places.
function Step-Places {
    if (-not [MtLook]::On -or $form.WindowState -eq 'Minimized' -or -not $script:OldPlaces) { return }
    if ("$($form.ClientSize.Height / $uiScale -lt 560) $($form.ClientSize.Height / $uiScale -lt 480) $($form.ClientSize.Width / $uiScale -ge 1000)" -ne $script:PlacesFor -or $form.ClientSize.Width / $uiScale -lt 1000) { Set-Places } elseif ([MtLook]::Now.Id -ne 'device') { $strip.TextRight = $btnSort.Left - [int](14 * $uiScale) }
}
# The large number beside the start button: 机台面板 and 轨道 have it at the top, and it needs a wide window.
function Show-Readout { $readout.Visible = ([MtLook]::Now.Id -in 'board', 'ledger' -and $form.ClientSize.Width / $uiScale -ge 1000) }
# What is ticked, in the order it will be laid out.
function Show-Ticked($rows) {
    if (-not [MtLook]::On) { return }
    $list = @($rows | ForEach-Object { $_.Tag } | Sort-Object { [int]$_.Number }); $psd = 0
    $pieces = @(foreach ($f in $list) { $psd += $f.PsdCount; $p = New-Object MtPiece; $p.Group = Get-RowGroup $f; $p.Label = "$($p.Group) $($f.Number)".Trim(); $p.Count = $f.PsdCount; $p })
    foreach ($c in $strip, $readout) { $c.Pieces = [MtPiece[]]$pieces; $c.Value = $psd }
}
function Get-RowGroup($f) { if ($f.Group -and $f.Group.Label) { return [string]$f.Group.Label }; $g = Get-OrderGroup $f.Name; if ($g) { return $g }; return $(if ($script:GroupDir) { Split-Path -Leaf $script:GroupDir } else { '' }) }

function New-LookMenu {
    $m = New-Object System.Windows.Forms.ToolStripMenuItem '外观'; $k = [Math]::Max(1.0, $uiFont.Height / 17.0)
    $m.DropDown.ShowCheckMargin = $true; $m.DropDown.ShowImageMargin = $true; $m.DropDown.ImageScalingSize = New-Object System.Drawing.Size ([int](42 * $k)), ([int](27 * $k))
    foreach ($s in [MtSkin]::All) {
        $i = New-Object System.Windows.Forms.ToolStripMenuItem $s.Name; $i.Tag = $s.Id; $i.ImageScaling = 'None'; $i.Image = $s.Sample([int](42 * $k), [int](27 * $k))
        $i.Add_Click({ $script:LookChoice = [string]$this.Tag; Save-Look; Set-Look $script:LookChoice })
        [void]$m.DropDownItems.Add($i)
    }
    return $m
}
function Update-LookMenu { foreach ($i in $menuLook.DropDownItems) { $i.Checked = ($i.Tag -eq [MtLook]::Now.Id) } }
