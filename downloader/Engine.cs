using System;
using System.IO;
using System.Security.Cryptography;
using System.Threading;

namespace Win11Pro {
    internal sealed class Segment {
        public readonly string Name, Digest;
        public readonly long Size;
        public readonly bool SystemImage;
        public Segment(string name, long size, string digest, bool systemImage) {
            Name = name; Size = size; Digest = digest; SystemImage = systemImage;
        }
    }
    internal static class Engine {
        internal delegate void Fetch(Segment item, string temp, Action<long> progress, CancellationToken cancel);
        internal delegate void Report(string stage, long bytes, long total);

        internal static string Hash(string path) {
            using (var f = File.OpenRead(path)) using (var sha = SHA256.Create())
                return Hex(sha.ComputeHash(f));
        }
        static string Hex(byte[] b) { return BitConverter.ToString(b).Replace("-", ""); }

        // Read only the indicated extent, leaving the stream at the start of the next one.
        static string Digest(Stream src, long length, Action<long> progress, CancellationToken cancel) {
            byte[] buf = new byte[1024 * 1024];
            using (var sha = SHA256.Create()) {
                long done = 0;
                while (done < length) {
                    cancel.ThrowIfCancellationRequested();
                    int n = src.Read(buf, 0, (int)Math.Min(length - done, buf.Length));
                    if (n <= 0) throw new EndOfStreamException("文件长度不足。");
                    sha.TransformBlock(buf, 0, n, buf, 0);
                    done += n;
                    if (progress != null) progress(done);
                }
                sha.TransformFinalBlock(buf, 0, 0);
                return Hex(sha.Hash);
            }
        }
        public static void Save(Segment[] all, bool wim, string dest, long size, string expected,
                                Fetch fetch, Report report, CancellationToken cancel) {
            var items = Array.FindAll(all, x => !wim || x.SystemImage);
            long check = 0;
            foreach (var it in items) check += it.Size;
            if (check != size || size <= 0) throw new InvalidDataException("内置文件清单有误。");
            string partial = dest + "." + expected.Substring(0, 12) + ".partial";
            if (File.Exists(dest)) {
                using (var existing = File.OpenRead(dest)) {
                    if (existing.Length == size && Digest(existing, size, n => report("核对已有文件", n, size), cancel) == expected)
                        return;
                }
                throw new IOException("目标文件已存在且内容不符。请选择另一个文件夹，原文件将保留。");
            }
            using (var dst = new FileStream(partial, FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None)) {
                long offset = 0;
                for (int i = 0; i < items.Length; i++) {
                    Segment item = items[i];
                    cancel.ThrowIfCancellationRequested();
                    if (dst.Length >= offset + item.Size) {
                        dst.Position = offset;
                        string hash = Digest(dst, item.Size, n => report("检查上次下载进度",offset+n,size),cancel);
                        if (hash == item.Digest) { offset += item.Size; continue; }
                    }
                    if (dst.Length != offset) dst.SetLength(offset);
                    dst.Position = offset;
                    string stage = String.Format("正在下载  {0} / {1}", i+1, items.Length);
                    string temp = partial + "." + Guid.NewGuid().ToString("N") + ".tmp";
                    try {
                        report(stage, offset, size);
                        fetch(item, temp, n => report(stage, offset + Math.Min(item.Size, n), size), cancel);
                        using (var src = File.OpenRead(temp)) {
                            report("校验下载数据", offset + item.Size, size);
                            if (src.Length != item.Size || Digest(src, item.Size, null, cancel) != item.Digest)
                                throw new InvalidDataException("数据校验失败，请重新点击下载以续传。");
                            cancel.ThrowIfCancellationRequested();
                            src.Position = 0;
                            src.CopyTo(dst, 1024*1024);
                            dst.Flush(true);
                        }
                    } finally {
                        if (File.Exists(temp)) File.Delete(temp);
                    }
                    offset += item.Size;
                }
                if (dst.Length != size) throw new InvalidDataException("合并后的文件大小不符。");
                dst.Position = 0;
                if (Digest(dst, size, n => report("最终 SHA-256 校验",n,size), cancel) != expected)
                    throw new InvalidDataException("整文件校验未通过。请勿使用未完成的文件。");
            }
            File.Move(partial, dest);
        }
    }
}
