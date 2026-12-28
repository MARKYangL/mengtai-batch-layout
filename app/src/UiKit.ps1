# Apple-like controls for WinForms: rounded buttons, switches, rounded panels, a progress bar, and a
# rounded check box in grid cells. Dot-source Looks.ps1 and then this file before building the window.

Add-Type -AssemblyName System.Drawing, System.Windows.Forms

if (-not ('MtUi' -as [type])) {
Add-Type -ReferencedAssemblies System.Drawing, System.Windows.Forms -TypeDefinition (@"
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;

public static class MtUi {
    public static Color Bg = Color.FromArgb(236, 236, 240);
    public static Color Card = Color.White;
    public static Color Text = Color.FromArgb(29, 29, 31);
    public static Color Secondary = Color.FromArgb(134, 134, 139);
    public static Color Separator = Color.FromArgb(229, 229, 234);
    public static Color Blue = Color.FromArgb(0, 122, 255);
    public static Color BlueHover = Color.FromArgb(10, 132, 255);
    public static Color BluePressed = Color.FromArgb(0, 98, 204);
    public static Color Green = Color.FromArgb(52, 199, 89);
    public static Color Orange = Color.FromArgb(201, 120, 0);
    public static Color Red = Color.FromArgb(255, 59, 48);
    public static Color RowAlt = Color.FromArgb(250, 250, 252);
    public static Color Selected = Color.FromArgb(220, 233, 255);
    public static Color GroupRow = Color.FromArgb(242, 244, 248);

    public static GraphicsPath Round(RectangleF r, float radius) {
        var p = new GraphicsPath();
        float d = Math.Min(radius * 2, Math.Min(r.Width, r.Height));
        if (d <= 0) { p.AddRectangle(r); return p; }
        p.AddArc(r.X, r.Y, d, d, 180, 90);
        p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
        p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
        p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        p.CloseFigure();
        return p;
    }

    // Rounded check box painted into the first column of a grid.
    public static void UseRoundChecks(DataGridView g, int column) {
        g.CellPainting += (s, e) => {
            if (e.ColumnIndex != column || e.RowIndex < 0) return;
            e.PaintBackground(e.CellBounds, true);
            bool on = e.Value is bool && (bool)e.Value;
            bool locked = g.Rows[e.RowIndex].ReadOnly;
            var box = new RectangleF(e.CellBounds.X + (e.CellBounds.Width - 18) / 2f, e.CellBounds.Y + (e.CellBounds.Height - 18) / 2f, 18, 18);
            var gr = e.Graphics; gr.SmoothingMode = SmoothingMode.AntiAlias;
            var mark = g.Rows[e.RowIndex].Cells[column].Tag as string;   // "part": some of the group; "none": nothing to tick
            if (mark == "none") { e.Handled = true; return; }
            if (MtLook.On) { MtLook.PaintCheck(gr, g, e.RowIndex, e.CellBounds, mark == "part" ? 2 : on ? 1 : 0, locked); e.Handled = true; return; }
            using (var path = Round(box, 5)) {
                if (mark == "part") {
                    using (var b = new SolidBrush(Blue)) gr.FillPath(b, path);
                    using (var pen = new Pen(Color.White, 2f)) { pen.StartCap = LineCap.Round; pen.EndCap = LineCap.Round; gr.DrawLine(pen, box.X + 5f, box.Y + 9f, box.X + 13f, box.Y + 9f); }
                } else if (on) {
                    using (var b = new SolidBrush(locked ? Secondary : Blue)) gr.FillPath(b, path);
                    using (var pen = new Pen(Color.White, 2f)) {
                        pen.StartCap = LineCap.Round; pen.EndCap = LineCap.Round; pen.LineJoin = LineJoin.Round;
                        gr.DrawLines(pen, new PointF[] { new PointF(box.X + 4.5f, box.Y + 9.5f), new PointF(box.X + 7.8f, box.Y + 12.6f), new PointF(box.X + 13.5f, box.Y + 5.8f) });
                    }
                } else {
                    using (var b = new SolidBrush(locked ? Bg : Color.White)) gr.FillPath(b, path);
                    using (var pen = new Pen(Color.FromArgb(199, 199, 204), 1.2f)) gr.DrawPath(pen, path);
                }
            }
            e.Handled = true;
        };
    }

    // A small arrow in cells tagged "open" (down) or "closed" (right): the orders of a group, shown or folded away.
    public static void UseFoldMarks(DataGridView g, int column) {
        g.CellPainting += (s, e) => {
            if (e.ColumnIndex != column || e.RowIndex < 0) return;
            var t = g.Rows[e.RowIndex].Cells[column].Tag as string;
            if (t != "open" && t != "closed") return;
            e.PaintBackground(e.CellBounds, true);
            var gr = e.Graphics; gr.SmoothingMode = SmoothingMode.AntiAlias;
            float k = Math.Max(1f, e.CellBounds.Height / 36f), x = e.CellBounds.X + 14 * k, y = e.CellBounds.Y + e.CellBounds.Height / 2f, a = 4.5f * k;
            using (var pen = new Pen(MtLook.ArrowColor(g, e.RowIndex), 1.8f * k)) {
                pen.StartCap = LineCap.Round; pen.EndCap = LineCap.Round; pen.LineJoin = LineJoin.Round;
                gr.DrawLines(pen, t == "open" ? new PointF[] { new PointF(x - a, y - a / 2), new PointF(x, y + a / 2), new PointF(x + a, y - a / 2) }
                                              : new PointF[] { new PointF(x - a / 2, y - a), new PointF(x + a / 2, y), new PointF(x - a / 2, y + a) });
            }
            e.Handled = true;
        };
    }
}

public class MtButton : Button {
    public bool Primary;
    public int Radius = 8;
    public int Tone; public bool Socket; public Color Under;   // only for the other looks, see MtLook.PaintButton
    public bool ShowsFocus { get { return ShowFocusCues; } }
    bool hover, down;
    public MtButton() {
        SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.SupportsTransparentBackColor, true);
        FlatStyle = FlatStyle.Flat; FlatAppearance.BorderSize = 0; Cursor = Cursors.Hand; Height = 32;
    }
    protected override void OnMouseEnter(EventArgs e) { hover = true; Invalidate(); base.OnMouseEnter(e); }
    protected override void OnMouseLeave(EventArgs e) { hover = false; down = false; Invalidate(); base.OnMouseLeave(e); }
    protected override void OnMouseDown(MouseEventArgs e) { down = true; Invalidate(); base.OnMouseDown(e); }
    protected override void OnMouseUp(MouseEventArgs e) { down = false; Invalidate(); base.OnMouseUp(e); }
    protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }
    protected override void OnPaint(PaintEventArgs e) {
        if (MtLook.On) { MtLook.PaintButton(e.Graphics, this, hover, down); return; }
        var g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias;
        g.Clear(Parent != null ? Parent.BackColor : MtUi.Bg);
        var r = new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f);
        Color fill, text, border;
        if (Primary) {
            fill = !Enabled ? Color.FromArgb(160, 196, 245) : down ? MtUi.BluePressed : hover ? MtUi.BlueHover : MtUi.Blue;
            text = Color.White; border = fill;
        } else {
            fill = down ? Color.FromArgb(232, 232, 237) : hover ? Color.FromArgb(242, 242, 245) : Color.White;
            text = Enabled ? MtUi.Text : MtUi.Secondary; border = Color.FromArgb(209, 209, 214);
        }
        using (var path = MtUi.Round(r, Radius)) {
            using (var b = new SolidBrush(fill)) g.FillPath(b, path);
            using (var p = new Pen(border, 1f)) g.DrawPath(p, path);
        }
        TextRenderer.DrawText(g, Text, Font, ClientRectangle, text, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis);
    }
}

// Switch with its label on the right; Checked works like a CheckBox.
public class MtSwitch : CheckBox {
    public MtSwitch() {
        SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer, true);
        Cursor = Cursors.Hand; AutoSize = false; Height = 26;
    }
    protected override void OnCheckedChanged(EventArgs e) { Invalidate(); base.OnCheckedChanged(e); }
    protected override void OnPaint(PaintEventArgs e) {
        if (MtLook.On) { MtLook.PaintSwitch(e.Graphics, this); return; }
        var g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias;
        g.Clear(Parent != null ? Parent.BackColor : MtUi.Card);
        var track = new RectangleF(0.5f, (Height - 22) / 2f, 38, 22);
        using (var path = MtUi.Round(track, 11))
        using (var b = new SolidBrush(Checked ? MtUi.Green : Color.FromArgb(229, 229, 234))) g.FillPath(b, path);
        float kx = Checked ? track.Right - 20 : track.X + 2;
        var knob = new RectangleF(kx, track.Y + 2, 18, 18);
        using (var b = new SolidBrush(Color.White)) g.FillEllipse(b, knob);
        using (var p = new Pen(Color.FromArgb(40, 0, 0, 0), 0.8f)) g.DrawEllipse(p, knob);
        var tr = new Rectangle(48, 0, Width - 48, Height);
        TextRenderer.DrawText(g, Text, Font, tr, Enabled ? MtUi.Text : MtUi.Secondary, TextFormatFlags.Left | TextFormatFlags.VerticalCenter);
    }
}

// White rounded panel with a hairline border.
public class MtCard : Panel {
    public int Radius = 12;
    public bool Bare, Panel;   // only for the other looks: the list and the bottom part of the main window
    public MtCard() {
        SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
        BackColor = MtUi.Card;
    }
    protected override void OnPaint(PaintEventArgs e) {
        if (MtLook.On) { MtLook.PaintCard(e.Graphics, this); return; }
        var g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias;
        g.Clear(Parent != null ? Parent.BackColor : MtUi.Bg);
        var r = new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f);
        using (var path = MtUi.Round(r, Radius)) {
            using (var b = new SolidBrush(MtUi.Card)) g.FillPath(b, path);
            using (var p = new Pen(Color.FromArgb(214, 214, 220), 1f)) g.DrawPath(p, path);
        }
    }
}

// Thin rounded progress bar; Value from 0 to 1.
public class MtProgress : Control {
    double v;
    public double Value { get { return v; } set { v = Math.Max(0, Math.Min(1, value)); Invalidate(); } }
    public MtProgress() {
        SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
        Height = 6;
    }
    protected override void OnPaint(PaintEventArgs e) {
        if (MtLook.On) { MtLook.PaintProgress(e.Graphics, this, v); return; }
        var g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias;
        g.Clear(Parent != null ? Parent.BackColor : MtUi.Card);
        var r = new RectangleF(0, 0, Width - 1, Height - 1);
        using (var path = MtUi.Round(r, Height / 2f)) using (var b = new SolidBrush(MtUi.Separator)) g.FillPath(b, path);
        if (v > 0) {
            var f = new RectangleF(0, 0, Math.Max(Height, (float)((Width - 1) * v)), Height - 1);
            using (var path = MtUi.Round(f, Height / 2f)) using (var b = new SolidBrush(MtUi.Blue)) g.FillPath(b, path);
        }
    }
}
// Rounded box around a borderless TextBox. Use .Box for the text.
public class MtField : Panel {
    public TextBox Box = new TextBox();
    bool focused;
    public MtField() {
        SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
        Height = 34; BackColor = Color.White;
        Box.BorderStyle = BorderStyle.None; Box.BackColor = Color.White;
        Box.GotFocus += (s, e) => { focused = true; Invalidate(); };
        Box.LostFocus += (s, e) => { focused = false; Invalidate(); };
        Controls.Add(Box);
    }
    protected override void OnLayout(LayoutEventArgs e) {
        base.OnLayout(e);
        Box.Location = new Point(10, (Height - Box.Height) / 2);
        Box.Width = Width - 20;
    }
    protected override void OnPaint(PaintEventArgs e) {
        if (MtLook.On) { MtLook.PaintField(e.Graphics, this, focused); return; }
        var g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias;
        g.Clear(Parent != null ? Parent.BackColor : Color.White);
        var r = new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f);
        using (var path = MtUi.Round(r, 8)) {
            using (var b = new SolidBrush(Color.White)) g.FillPath(b, path);
            using (var p = new Pen(focused ? MtUi.Blue : Color.FromArgb(209, 209, 214), focused ? 1.6f : 1f)) g.DrawPath(p, path);
        }
    }
}

// Two or more options side by side, one selected (like the macOS segmented control).
public class MtSegment : Control {
    public string[] Items = new string[0];
    int sel;
    public event EventHandler SelectedIndexChanged;
    public int SelectedIndex {
        get { return sel; }
        set { if (value != sel) { sel = value; Invalidate(); if (SelectedIndexChanged != null) SelectedIndexChanged(this, EventArgs.Empty); } }
    }
    public MtSegment() {
        SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
        Height = 32; Cursor = Cursors.Hand;
    }
    protected override void OnMouseClick(MouseEventArgs e) {
        if (Items.Length > 0) SelectedIndex = Math.Min(Items.Length - 1, Math.Max(0, e.X * Items.Length / Math.Max(1, Width)));
        base.OnMouseClick(e);
    }
    protected override void OnPaint(PaintEventArgs e) {
        if (MtLook.On) { MtLook.PaintSegment(e.Graphics, this); return; }
        var g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias;
        g.Clear(Parent != null ? Parent.BackColor : Color.White);
        var r = new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f);
        using (var path = MtUi.Round(r, 8)) using (var b = new SolidBrush(Color.FromArgb(232, 232, 237))) g.FillPath(b, path);
        if (Items.Length == 0) return;
        float w = (Width - 4f) / Items.Length;
        for (int i = 0; i < Items.Length; i++) {
            var cell = new RectangleF(2 + i * w, 2, w, Height - 4.5f);
            if (i == sel) {
                using (var path = MtUi.Round(cell, 6)) {
                    using (var b = new SolidBrush(Color.White)) g.FillPath(b, path);
                    using (var p = new Pen(Color.FromArgb(30, 0, 0, 0), 0.8f)) g.DrawPath(p, path);
                }
            }
            TextRenderer.DrawText(g, Items[i], Font, Rectangle.Round(cell), i == sel ? MtUi.Text : MtUi.Secondary,
                TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis);
        }
    }
}

"@ + $script:LooksCode)
}
