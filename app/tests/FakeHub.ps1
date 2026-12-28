# A stand-in for GitHub on this PC, as much of it as Others.ps1 asks for: folders, files, errors, slowness. Only for tests.
if (-not ('FakeHub' -as [type])) {
Add-Type -TypeDefinition @'
#pragma warning disable
using System;
using System.Collections.Generic;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Threading;
public class FakeHub {
    public Dictionary<string, string> Files = new Dictionary<string, string>(StringComparer.Ordinal);   // "data/<group>/<day>/x.json" -> text
    public int Fail, Delay; public string Token = "t"; public List<string> Log = new List<string>(); public string Url;
    TcpListener l;
    public FakeHub() {
        l = new TcpListener(IPAddress.Loopback, 0); l.Start(); Url = "http://127.0.0.1:" + ((IPEndPoint)l.LocalEndpoint).Port;
        var t = new Thread(() => { try { for (; ; ) { var c = l.AcceptTcpClient(); ThreadPool.QueueUserWorkItem(x => { try { Answer(c); } catch { } }); } } catch { } }); t.IsBackground = true; t.Start();
    }
    public void Close() { l.Stop(); }
    static string Sha(string s) { ulong h = 1469598103934665603; unchecked { foreach (char c in s) h = (h ^ c) * 1099511628211; } return h.ToString("x16"); }
    string ShaOf(string dir) { var b = new StringBuilder(); foreach (var f in Files) if (f.Key.StartsWith(dir + "/", StringComparison.Ordinal)) b.Append(f.Key).Append(Sha(f.Value)); return Sha(b.ToString()); }
    void Answer(TcpClient c) {
        using (c) using (var s = c.GetStream()) {
            var head = new StringBuilder(); int b; while (!head.ToString().EndsWith("\r\n\r\n", StringComparison.Ordinal) && (b = s.ReadByte()) >= 0) head.Append((char)b);
            var line = head.ToString().Split('\r')[0].Split(' '); string path = Uri.UnescapeDataString(line[1]), body = "{}"; int code = 200;
            lock (Log) Log.Add(line[0] + " " + path);
            if (Delay > 0) Thread.Sleep(Delay);
            if (Fail > 0) code = Fail;
            else if (head.ToString().IndexOf("Authorization: Bearer " + Token + "\r\n", StringComparison.Ordinal) < 0) code = 401;
            else if (path == "/repos/o/r") { }
            else if (!path.StartsWith("/repos/o/r/contents/", StringComparison.Ordinal)) code = 404;
            else lock (Files) {
                string p = path.Substring(20);
                if (Files.ContainsKey(p)) body = Files[p];
                else {
                    var seen = new List<string>(); var r = new StringBuilder("[");
                    foreach (var f in Files) {
                        if (!f.Key.StartsWith(p + "/", StringComparison.Ordinal)) continue;
                        string rest = f.Key.Substring(p.Length + 1); int i = rest.IndexOf('/'); string name = i < 0 ? rest : rest.Substring(0, i); if (seen.Contains(name)) continue; seen.Add(name);
                        r.Append(r.Length > 1 ? "," : "").Append("{\"name\":\"" + name + "\",\"type\":\"" + (i < 0 ? "file" : "dir") + "\",\"sha\":\"" + (i < 0 ? Sha(f.Value) : ShaOf(p + "/" + name)) + "\"}");
                    }
                    if (seen.Count == 0) code = 404; else body = r.Append("]").ToString();
                }
            }
            var data = Encoding.UTF8.GetBytes(body);
            var h = Encoding.ASCII.GetBytes("HTTP/1.1 " + code + " X\r\nContent-Type: application/json\r\nContent-Length: " + data.Length + "\r\nConnection: close\r\n\r\n");
            s.Write(h, 0, h.Length); s.Write(data, 0, data.Length);
        }
    }
}
'@
}
