using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Reflection;
using System.Threading;

namespace Ltsc {
    internal sealed class GitHub {
        public const string Repo = "onsjkqufrtxcxmob-lgtm/win-10-ltsc";
        public const string Tag = "v2026.12.13";
        const string CliDigest = "76F889FFBBAE5EA459B92E11208BCF1D88A60F915655B5C39100E4033D900CF3";
        readonly string cli;
        public bool Anonymous { get { return cli == null; } }

        static HttpWebRequest Request(string name, string method) {
            var req = (HttpWebRequest)WebRequest.Create("https://github.com/" + Repo +
                "/releases/download/" + Tag + "/" + name);
            req.Method = method;
            req.UserAgent = "LTSC-Downloader/1.1";
            req.Timeout = 30000;
            req.ReadWriteTimeout = 45000;
            req.MaximumAutomaticRedirections = 5;
            req.UseDefaultCredentials = false;
            return req;
        }

        // No API token, CLI installation or saved credentials for public releases.
        public static GitHub ForDownload(CancellationToken token) {
            ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
            var probe = Request("data-system-19.bin", "HEAD");
            using (token.Register(probe.Abort)) {
                try {
                    using (var response = (HttpWebResponse)probe.GetResponse()) {
                        token.ThrowIfCancellationRequested();
                        if (response.StatusCode != HttpStatusCode.OK || response.ResponseUri.Scheme != "https")
                            throw new IOException("GitHub 下载地址响应异常，请检查网络。");
                        return new GitHub(null);
                    }
                } catch (WebException ex) {
                    using (var response = ex.Response as HttpWebResponse) {
                        token.ThrowIfCancellationRequested();
                        if (response != null && response.StatusCode == HttpStatusCode.NotFound)
                            return Open();
                        throw new IOException("无法连接 GitHub 发布页，请检查网络后重试。", ex);
                    }
                }
            }
        }

        static void DownloadPublic(Segment item, string temp, Action<long> progress, CancellationToken token) {
            var request = Request(item.Name, "GET");
            using (token.Register(request.Abort))
            using (var response = (HttpWebResponse)request.GetResponse()) {
                if (response.StatusCode != HttpStatusCode.OK || response.ResponseUri.Scheme != "https" ||
                    (response.ContentLength >= 0 && response.ContentLength != item.Size))
                    throw new IOException("GitHub 返回的文件大小或地址异常。");
                using (var source = response.GetResponseStream())
                using (var target = new FileStream(temp,FileMode.CreateNew,FileAccess.Write,FileShare.None)) {
                    var buffer = new byte[256*1024];
                    int n;
                    while ((n=source.Read(buffer,0,buffer.Length)) > 0) {
                        token.ThrowIfCancellationRequested();
                        if (target.Position+n > item.Size) throw new IOException("下载数据过长。");
                        target.Write(buffer,0,n);
                        progress(target.Position);
                    }
                    if (target.Position != item.Size) throw new EndOfStreamException();
                }
            }
        }

        // Only the unmodified, pinned GitHub CLI handles authentication.
        public static GitHub Open() {
            string dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                                      "LTSC-Downloader", "gh-2.107.0");
            Directory.CreateDirectory(dir);
            string path = Path.Combine(dir, "gh.exe");
            if (!File.Exists(path)) {
                string tmp = Path.Combine(dir, Guid.NewGuid().ToString("N") + ".tmp");
                try {
                    using (Stream zip = Assembly.GetExecutingAssembly().GetManifestResourceStream("gh.zip"))
                    using (var archive = new ZipArchive(zip, ZipArchiveMode.Read))
                    using (Stream source = archive.GetEntry("bin/gh.exe").Open())
                    using (Stream file = new FileStream(tmp,FileMode.CreateNew,FileAccess.Write))
                        source.CopyTo(file);
                    if (Engine.Hash(tmp) != CliDigest) throw new InvalidDataException("GitHub CLI 校验失败。");
                    File.Move(tmp, path);
                } finally { if (File.Exists(tmp)) File.Delete(tmp); }
            }
            if (Engine.Hash(path) != CliDigest) throw new InvalidDataException("本地 GitHub CLI 校验失败，请核实文件 " + path);
            return new GitHub(path);
        }
        internal GitHub(string executable) { cli = executable; }

        private bool Run(string args, string progressPath, Action<long> progress, CancellationToken token) {
            var si = new ProcessStartInfo(cli, args);
            si.UseShellExecute = false;
            si.CreateNoWindow = true;
            si.RedirectStandardOutput = si.RedirectStandardError = true;
            si.EnvironmentVariables["GH_PROMPT_DISABLED"] = "1";
            si.EnvironmentVariables["GH_NO_UPDATE_NOTIFIER"] = "1";
            si.EnvironmentVariables["GH_PAGER"] = "";
            using (Process proc = Process.Start(si)) {
                proc.BeginOutputReadLine(); proc.BeginErrorReadLine();
                var elapsed = Stopwatch.StartNew();
                while (!proc.WaitForExit(250)) {
                    if (token.IsCancellationRequested || elapsed.Elapsed.TotalSeconds > (progressPath == null ? 75 : 3600)) {
                        try { proc.Kill(); } catch (InvalidOperationException) { }
                        proc.WaitForExit();
                        token.ThrowIfCancellationRequested();
                        return false;
                    }
                    if (progress != null && progressPath != null) {
                        try { var f = new FileInfo(progressPath); if (f.Exists) progress(f.Length); }
                        catch (IOException) { }
                    }
                }
                token.ThrowIfCancellationRequested();
                return proc.ExitCode == 0;
            }
        }

        public bool Ready(CancellationToken token) {
            return Anonymous || Run("release view " + Tag + " --repo " + Repo + " --json tagName", null, null, token);
        }
        public void Login() {
            var si = new ProcessStartInfo(cli, "auth login --hostname github.com --git-protocol https --web");
            si.UseShellExecute = true;
            si.WindowStyle = ProcessWindowStyle.Normal;
            using (Process p = Process.Start(si)) {
                p.WaitForExit();
                if (p.ExitCode != 0) throw new IOException("GitHub 登录未完成。请检查网络并按官方窗口提示登录。");
            }
        }

        public void Download(Segment item, string temp, Action<long> progress, CancellationToken token) {
            string args = "release download " + Tag + " --repo " + Repo + " --pattern " + item.Name + " --output \"" + temp + "\"";
            for (int n=0; n<3; n++) {
                token.ThrowIfCancellationRequested();
                if (n > 0) {
                    if (File.Exists(temp)) File.Delete(temp);
                    if (token.WaitHandle.WaitOne(2000*n)) token.ThrowIfCancellationRequested();
                }
                if (Anonymous) {
                    try {
                        DownloadPublic(item, temp, progress, token);
                        return;
                    } catch (WebException ex) {
                        if (ex.Response != null) ex.Response.Close();
                        token.ThrowIfCancellationRequested();
                    } catch (IOException) {
                        token.ThrowIfCancellationRequested();
                        if (n == 2) throw;
                    }
                } else if (Run(args, temp, progress, token) && File.Exists(temp) && new FileInfo(temp).Length == item.Size) return;
            }
            throw new IOException("下载中断，请确认网络及 GitHub 仓库权限，再选原位置继续下载。");
        }
    }
}
