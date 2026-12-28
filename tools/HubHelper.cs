// add-demos.ps1 的輔助類別：本機靜態伺服器 + 用 DevTools Protocol 控制 Edge / Chrome。
// 由 Windows 內建的 PowerShell 5.1 即時編譯，所以只使用 C# 5 語法。
using System;
using System.Collections.Generic;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Net.WebSockets;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

public class HubServer : IDisposable
{
    HttpListener listener;
    readonly string root;
    readonly string prefix;
    readonly object gate = new object();
    readonly SortedSet<string> apis = new SortedSet<string>(StringComparer.Ordinal);
    int active;
    long lastTicks = DateTime.UtcNow.Ticks;
    volatile bool wasmServed;

    public int Port { get; private set; }

    // true：試跑用，未知的 API 回傳 {} 並記錄。false：預覽用，與 GitHub Pages 一樣回傳 404
    public bool AnswerApis = true;

    // prefix 模擬 GitHub Pages 的子路徑，例如 /VzDevDemo/
    // fixedPort 為 0 時使用任意可用的連接埠；指定的連接埠被占用時丟出例外
    public HubServer(string rootFolder, string urlPrefix, int fixedPort)
    {
        root = Path.GetFullPath(rootFolder);
        prefix = urlPrefix;
        if (fixedPort > 0)
        {
            if (!TryStart(fixedPort)) throw new Exception("連接埠 " + fixedPort + " 已被其他程式使用");
        }
        else
        {
            TcpListener probe = new TcpListener(IPAddress.Loopback, 0);
            probe.Start();
            int free = ((IPEndPoint)probe.LocalEndpoint).Port;
            probe.Stop();
            if (!TryStart(free)) throw new Exception("無法啟動本機伺服器");
        }
        Thread t = new Thread(Loop);
        t.IsBackground = true;
        t.Start();
    }

    bool TryStart(int port)
    {
        HttpListener l = new HttpListener();
        l.Prefixes.Add("http://localhost:" + port + "/");
        try { l.Start(); }
        catch (HttpListenerException) { return false; }
        listener = l;
        Port = port;
        return true;
    }

    public string[] Apis { get { lock (gate) { string[] a = new string[apis.Count]; apis.CopyTo(a); return a; } } }

    // 主程式已送出，而且一段時間沒有新的請求
    public bool IsIdle(int seconds)
    {
        return wasmServed && Volatile.Read(ref active) == 0
            && (DateTime.UtcNow.Ticks - Interlocked.Read(ref lastTicks)) > seconds * TimeSpan.TicksPerSecond;
    }

    void Loop()
    {
        while (listener.IsListening)
        {
            HttpListenerContext c;
            try { c = listener.GetContext(); }
            catch { return; }
            ThreadPool.QueueUserWorkItem(delegate(object o) { Handle((HttpListenerContext)o); }, c);
        }
    }

    void Handle(HttpListenerContext c)
    {
        Interlocked.Increment(ref active);
        try
        {
            string path = Uri.UnescapeDataString(c.Request.Url.AbsolutePath);
            string file = null;
            c.Response.Headers["Cache-Control"] = "no-store";
            if (path == "/") { c.Response.Redirect(prefix); return; }
            if (path == prefix) path += "index.html";
            if (path.StartsWith(prefix, StringComparison.Ordinal) && !path.Contains("/."))
            {
                file = Path.GetFullPath(Path.Combine(root, path.Substring(prefix.Length)));
                if (!file.StartsWith(root + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase)) file = null;
            }
            if (file != null && File.Exists(file))
            {
                using (FileStream s = new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
                {
                    c.Response.ContentType = Mime(file);
                    c.Response.ContentLength64 = s.Length;
                    if (c.Request.HttpMethod != "HEAD") s.CopyTo(c.Response.OutputStream);
                }
                if (Regex.IsMatch(file, @"\.wasm(\.|$)")) wasmServed = true;
            }
            else if (AnswerApis && file == null && Path.GetExtension(path) == "")
            {
                // 網站以外、沒有副檔名的路徑視為後端 API：記錄下來並回傳空物件
                lock (gate) apis.Add(c.Request.Url.AbsolutePath);
                byte[] b = Encoding.UTF8.GetBytes("{}");
                c.Response.ContentType = "application/json";
                c.Response.OutputStream.Write(b, 0, b.Length);
            }
            else c.Response.StatusCode = 404;
        }
        catch { }
        finally
        {
            try { c.Response.Close(); } catch { }
            Interlocked.Exchange(ref lastTicks, DateTime.UtcNow.Ticks);
            Interlocked.Decrement(ref active);
        }
    }

    static string Mime(string f)
    {
        switch (Path.GetExtension(f).ToLowerInvariant())
        {
            case ".html": return "text/html; charset=utf-8";
            case ".js": return "text/javascript; charset=utf-8";
            case ".css": return "text/css; charset=utf-8";
            case ".json": case ".webmanifest": return "application/json";
            case ".wasm": return "application/wasm";
            case ".svg": return "image/svg+xml";
            case ".png": return "image/png";
            case ".jpg": case ".jpeg": return "image/jpeg";
            case ".webp": return "image/webp";
            default: return "application/octet-stream";
        }
    }

    public void Dispose() { try { listener.Close(); } catch { } }
}

public class HubBrowser : IDisposable
{
    readonly ClientWebSocket ws = new ClientWebSocket();
    readonly Dictionary<int, string> replies = new Dictionary<int, string>();
    readonly SortedSet<string> hosts = new SortedSet<string>();
    readonly object gate = new object();
    int nextId;
    volatile bool closed;

    public volatile bool TokenSeen;
    public volatile bool DialogSeen;
    public volatile string DialogText = "";
    public string[] ExternalHosts { get { lock (gate) { string[] a = new string[hosts.Count]; hosts.CopyTo(a); return a; } } }

    public HubBrowser(string url)
    {
        ws.Options.Proxy = null;
        if (!ws.ConnectAsync(new Uri(url), CancellationToken.None).Wait(10000)) throw new Exception("DevTools timeout");
        Thread t = new Thread(Receive);
        t.IsBackground = true;
        t.Start();
    }

    void Receive()
    {
        byte[] buf = new byte[65536];
        MemoryStream ms = new MemoryStream();
        try
        {
            while (true)
            {
                WebSocketReceiveResult r = ws.ReceiveAsync(new ArraySegment<byte>(buf), CancellationToken.None).Result;
                if (r.MessageType == WebSocketMessageType.Close) break;
                ms.Write(buf, 0, r.Count);
                if (!r.EndOfMessage) continue;
                string m = Encoding.UTF8.GetString(ms.ToArray());
                ms.SetLength(0);
                OnMessage(m);
            }
        }
        catch { }
        closed = true;
    }

    void OnMessage(string m)
    {
        Match id = Regex.Match(m, "^\\{\"id\":(\\d+)");
        if (id.Success)
        {
            lock (gate) replies[int.Parse(id.Groups[1].Value)] = m;
            return;
        }
        if (m.StartsWith("{\"method\":\"Runtime.consoleAPICalled\"", StringComparison.Ordinal))
        {
            if (Regex.IsMatch(m, @"eyJ[\w-]{8,}\.eyJ[\w-]{8,}")) TokenSeen = true;
        }
        else if (m.StartsWith("{\"method\":\"Network.requestWillBeSent\"", StringComparison.Ordinal))
        {
            Match u = Regex.Match(m, "\"request\":\\{\"url\":\"((?:https?)://([^/\":]+)[^/\"]*)");
            if (u.Success && u.Groups[2].Value != "localhost") lock (gate) hosts.Add(u.Groups[1].Value);
        }
        else if (m.StartsWith("{\"method\":\"Page.javascriptDialogOpening\"", StringComparison.Ordinal))
        {
            Match t = Regex.Match(m, "\"message\":\"((?:\\\\.|[^\"\\\\])*)");
            if (t.Success) DialogText = Regex.Unescape(t.Groups[1].Value.Replace("\\/", "/"));
            DialogSeen = true;
            Post("Page.handleJavaScriptDialog", "{\"accept\":true}");
        }
    }

    int Post(string method, string args)
    {
        lock (ws)
        {
            int id = ++nextId;
            byte[] b = Encoding.UTF8.GetBytes("{\"id\":" + id + ",\"method\":\"" + method + "\",\"params\":" + args + "}");
            ws.SendAsync(new ArraySegment<byte>(b), WebSocketMessageType.Text, true, CancellationToken.None).Wait(10000);
            return id;
        }
    }

    public string Send(string method, string args, int timeoutSeconds)
    {
        int id = Post(method, args);
        DateTime end = DateTime.UtcNow.AddSeconds(timeoutSeconds);
        while (DateTime.UtcNow < end && !closed)
        {
            lock (gate)
            {
                string r;
                if (replies.TryGetValue(id, out r)) { replies.Remove(id); return r; }
            }
            Thread.Sleep(30);
        }
        throw new Exception(method + " timeout");
    }

    public void Capture(string file, double scale)
    {
        string s = scale.ToString(System.Globalization.CultureInfo.InvariantCulture);
        string r = Send("Page.captureScreenshot", "{\"format\":\"webp\",\"quality\":80,\"clip\":{\"x\":0,\"y\":0,\"width\":1920,\"height\":1080,\"scale\":" + s + "}}", 60);
        Match d = Regex.Match(r, "\"data\":\"([^\"]+)\"");
        if (!d.Success) throw new Exception("screenshot failed");
        File.WriteAllBytes(file, Convert.FromBase64String(d.Groups[1].Value));
    }

    public void Dispose() { try { ws.Abort(); ws.Dispose(); } catch { } }
}

// 關閉主控台的「快速編輯」：否則滑鼠點到視窗就會讓程式暫停
public static class HubConsole
{
    [DllImport("kernel32.dll")] static extern IntPtr GetStdHandle(int id);
    [DllImport("kernel32.dll")] static extern bool GetConsoleMode(IntPtr h, out uint mode);
    [DllImport("kernel32.dll")] static extern bool SetConsoleMode(IntPtr h, uint mode);

    public static void DisableQuickEdit()
    {
        IntPtr h = GetStdHandle(-10);
        uint mode;
        if (GetConsoleMode(h, out mode)) SetConsoleMode(h, (mode & ~0x0040u) | 0x0080u);
    }
}
