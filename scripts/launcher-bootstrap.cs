using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Windows.Forms;

static class Program
{
    private const string BaseUrl = "https://pub-8a21da6dd2574e498ea380c25e6f6a17.r2.dev/launcher";
    private const string AppExeName = "PapucalipsisApp.exe";
    private const string VersionFileName = "launcher-version.txt";

    [STAThread]
    private static int Main(string[] args)
    {
        Application.EnableVisualStyles();
        string dir = AppDomain.CurrentDomain.BaseDirectory.TrimEnd(Path.DirectorySeparatorChar);

        try
        {
            string local = ReadLocalVersion(dir);
            string json = HttpGet(BaseUrl + "/version.json", 8000);
            if (json != null)
            {
                string remote = Match(json, "\"version\"\\s*:\\s*\"([^\"]+)\"");
                string sha = Match(json, "\"sha256\"\\s*:\\s*\"([^\"]+)\"");
                Log(dir, "local=" + local + " remoto=" + (remote == null ? "(sin datos)" : remote));
                if (remote != null && CompareVersions(remote, local) > 0)
                {
                    if (ApplyUpdate(dir, remote, sha))
                        WriteLocalVersion(dir, remote);
                }
            }
        }
        catch (Exception ex)
        {
            Log(dir, "error general: " + ex.Message);
        }

        string exe = Path.Combine(dir, AppExeName);
        try
        {
            ProcessStartInfo psi = new ProcessStartInfo(exe);
            psi.WorkingDirectory = dir;
            psi.Arguments = JoinArgs(args);
            psi.UseShellExecute = false;
            Process.Start(psi);
            return 0;
        }
        catch (Exception ex)
        {
            MessageBox.Show("No se pudo iniciar Papucalipsis.\n\n" + ex.Message,
                "Papucalipsis Launcher", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }

    private static void Log(string dir, string msg)
    {
        try
        {
            File.AppendAllText(Path.Combine(dir, "launcher-update.log"),
                DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + "  " + msg + Environment.NewLine);
        }
        catch { }
    }

    private static string JoinArgs(string[] args)
    {
        if (args == null || args.Length == 0) return "";
        StringBuilder sb = new StringBuilder();
        foreach (string a in args)
        {
            if (sb.Length > 0) sb.Append(' ');
            sb.Append('"').Append(a.Replace("\"", "\\\"")).Append('"');
        }
        return sb.ToString();
    }

    private static string ReadLocalVersion(string dir)
    {
        try
        {
            string p = Path.Combine(dir, VersionFileName);
            if (File.Exists(p)) return File.ReadAllText(p).Trim();
        }
        catch { }
        return "0.0.0";
    }

    private static void WriteLocalVersion(string dir, string version)
    {
        try { File.WriteAllText(Path.Combine(dir, VersionFileName), version); } catch { }
    }

    private static int CompareVersions(string a, string b)
    {
        Version va, vb;
        if (!Version.TryParse(Normalize(a), out va)) va = new Version(0, 0, 0);
        if (!Version.TryParse(Normalize(b), out vb)) vb = new Version(0, 0, 0);
        return va.CompareTo(vb);
    }

    private static string Normalize(string v)
    {
        if (string.IsNullOrEmpty(v)) return "0.0.0";
        int count = v.Split('.').Length;
        while (count < 3) { v += ".0"; count++; }
        return v;
    }

    private static string Match(string text, string pattern)
    {
        Match m = Regex.Match(text, pattern);
        return m.Success ? m.Groups[1].Value : null;
    }

    private static bool ApplyUpdate(string dir, string version, string expectedSha)
    {
        string tempRoot = Path.Combine(Path.GetTempPath(), "papus-update-" + Guid.NewGuid().ToString("N"));
        string zipPath = tempRoot + ".zip";
        Form ui = null;
        try
        {
            ui = MakeProgressWindow("Actualizando Papucalipsis a " + version + "...");
            ui.Show();
            Application.DoEvents();

            Directory.CreateDirectory(tempRoot);
            DownloadFile(BaseUrl + "/launcher-core.zip", zipPath, ui);

            if (!string.IsNullOrEmpty(expectedSha))
            {
                string actual = Sha256(zipPath);
                if (!string.Equals(actual, expectedSha, StringComparison.OrdinalIgnoreCase))
                    throw new Exception("Hash distinto");
            }

            ZipFile.ExtractToDirectory(zipPath, tempRoot);
            if (!File.Exists(Path.Combine(tempRoot, AppExeName)))
                throw new Exception("Falta el ejecutable en el paquete");

            CopyTree(tempRoot, dir);
            Log(dir, "actualizado a " + version);
            return true;
        }
        catch (Exception ex)
        {
            Log(dir, "update fallo: " + ex.Message);
            return false;
        }
        finally
        {
            if (ui != null) { try { ui.Close(); ui.Dispose(); } catch { } }
            try { if (File.Exists(zipPath)) File.Delete(zipPath); } catch { }
            try { if (Directory.Exists(tempRoot)) Directory.Delete(tempRoot, true); } catch { }
        }
    }

    private static void CopyTree(string from, string to)
    {
        foreach (string f in Directory.GetFiles(from, "*", SearchOption.AllDirectories))
        {
            string rel = f.Substring(from.Length).TrimStart(Path.DirectorySeparatorChar);
            string dst = Path.Combine(to, rel);
            string dstDir = Path.GetDirectoryName(dst);
            if (!Directory.Exists(dstDir)) Directory.CreateDirectory(dstDir);
            try { File.Copy(f, dst, true); } catch { }
        }
    }

    private static void DownloadFile(string url, string dest, Form ui)
    {
        HttpWebRequest req = (HttpWebRequest)WebRequest.Create(url);
        req.Timeout = 30000;
        req.ReadWriteTimeout = 60000;
        req.UserAgent = "PapucalipsisLauncher";
        using (HttpWebResponse resp = (HttpWebResponse)req.GetResponse())
        using (Stream input = resp.GetResponseStream())
        using (FileStream output = File.Create(dest))
        {
            byte[] buffer = new byte[81920];
            int read;
            while ((read = input.Read(buffer, 0, buffer.Length)) > 0)
            {
                output.Write(buffer, 0, read);
                if (ui != null) Application.DoEvents();
            }
        }
    }

    private static string HttpGet(string url, int timeoutMs)
    {
        try
        {
            HttpWebRequest req = (HttpWebRequest)WebRequest.Create(url);
            req.Timeout = timeoutMs;
            req.ReadWriteTimeout = timeoutMs;
            req.UserAgent = "PapucalipsisLauncher";
            req.CachePolicy = new System.Net.Cache.RequestCachePolicy(System.Net.Cache.RequestCacheLevel.NoCacheNoStore);
            using (HttpWebResponse resp = (HttpWebResponse)req.GetResponse())
            using (StreamReader sr = new StreamReader(resp.GetResponseStream(), Encoding.UTF8))
                return sr.ReadToEnd();
        }
        catch
        {
            return null;
        }
    }

    private static string Sha256(string path)
    {
        using (SHA256 sha = SHA256.Create())
        using (FileStream fs = File.OpenRead(path))
        {
            byte[] hash = sha.ComputeHash(fs);
            StringBuilder sb = new StringBuilder();
            foreach (byte b in hash) sb.Append(b.ToString("x2"));
            return sb.ToString();
        }
    }

    private static Form MakeProgressWindow(string text)
    {
        Form f = new Form();
        f.Text = "Papucalipsis Launcher";
        f.FormBorderStyle = FormBorderStyle.FixedDialog;
        f.StartPosition = FormStartPosition.CenterScreen;
        f.MinimizeBox = false;
        f.MaximizeBox = false;
        f.ClientSize = new Size(380, 90);
        f.TopMost = true;

        Label l = new Label();
        l.Text = text;
        l.AutoSize = false;
        l.SetBounds(14, 14, 350, 20);
        f.Controls.Add(l);

        ProgressBar p = new ProgressBar();
        p.Style = ProgressBarStyle.Marquee;
        p.MarqueeAnimationSpeed = 30;
        p.SetBounds(14, 44, 350, 18);
        f.Controls.Add(p);

        return f;
    }
}
