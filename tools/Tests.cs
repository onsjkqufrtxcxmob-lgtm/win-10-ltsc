using System;
using System.IO;
using System.Security.Cryptography;
using System.Threading;
using System.Linq;
using System.Text;
using Ltsc;
using System.Collections.Generic;
using System.Reflection;
using System.IO.Compression;

class Tests {
    static byte[][] source = new byte[][] { Encoding.UTF8.GetBytes("e"), Encoding.UTF8.GetBytes("middle1"), Encoding.UTF8.GetBytes("middle2"), Encoding.UTF8.GetBytes("tail") };
    static string Sha(byte[] bytes) { using(var h=SHA256.Create()) return BitConverter.ToString(h.ComputeHash(bytes)).Replace("-",""); }
    static void Assert(bool ok) { if(!ok) throw new Exception("test failed"); }
    [STAThread] static void Main(string[] args) {
        var folder = Path.Combine(Path.GetTempPath(), "ltsc-case-"+Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(folder);
        try {
            var parts = source.Select((x,i)=>new Segment(i.ToString(), x.Length, Sha(x), i==1||i==2)).ToArray();
            var iso = source.SelectMany(x=>x).ToArray();
            var wim = source.Skip(1).Take(2).SelectMany(x=>x).ToArray();
            string dest = Path.Combine(folder,"install.wim");
            var calls=new List<string>();
            Engine.Report report=(s,b,t)=>Assert(b<=t && b>=0);
            Engine.Fetch fetch=(item,tmp,progress,ct)=>{calls.Add(item.Name);File.WriteAllBytes(tmp,source[int.Parse(item.Name)]);};
            var token=CancellationToken.None;
            var interrupted=new CancellationTokenSource();
            try {
                Engine.Save(parts,true,dest,wim.Length,Sha(wim),(item,tmp,p,c)=>{
                    if(item.Name=="2")interrupted.Cancel();
                    fetch(item,tmp,p,c);}, report,interrupted.Token);
                Assert(false);
            } catch(OperationCanceledException) { Assert(!File.Exists(dest)); }
            calls.Clear();
            Engine.Save(parts,true,dest,wim.Length,Sha(wim),fetch,report,token);
            Assert(calls.SequenceEqual(new string[]{"2"}) && File.ReadAllBytes(dest).SequenceEqual(wim));
            calls.Clear();
            Engine.Save(parts,true,dest,wim.Length,Sha(wim),fetch,report,token);
            Assert(calls.Count==0);
            try{ Engine.Save(parts,false,dest,iso.Length,Sha(iso),fetch,report,token); Assert(false); }
            catch(IOException) { Assert(File.ReadAllBytes(dest).SequenceEqual(wim)); }
            dest=Path.Combine(folder,"test.iso");
            try{ Engine.Save(parts,false,dest,iso.Length,Sha(iso),(item,tmp,p,c)=>{File.WriteAllBytes(tmp,new byte[item.Size]);},report,token);Assert(false); }
            catch(InvalidDataException){Assert(!File.Exists(dest));}
            Engine.Save(parts,false,dest,iso.Length,Sha(iso),fetch,report,token);
            Assert(File.ReadAllBytes(dest).SequenceEqual(iso));
            Assert(Directory.GetFiles(folder).Length==2);
            Console.WriteLine("OK: ISO / WIM filtering, interruption, resume, idempotence, no overwrite, corrupt segment, scratch cleanup");
            if(args.Length==0)return;
            var exe = Assembly.LoadFile(Path.GetFullPath(args[0]));
            using(var zip = new ZipArchive(exe.GetManifestResourceStream("gh.zip"),ZipArchiveMode.Read))
            using(var mem = new MemoryStream()) {
                using(var cli=zip.GetEntry("bin/gh.exe").Open())cli.CopyTo(mem);
                Assert(Sha(mem.ToArray())=="76F889FFBBAE5EA459B92E11208BCF1D88A60F915655B5C39100E4033D900CF3");
                Console.WriteLine("OK: embedded GitHub CLI");
            }
            if(args.Length<2)return;
            #if WINTEST
            System.Windows.Forms.Application.EnableVisualStyles();
            System.Windows.Forms.Application.SetCompatibleTextRenderingDefault(false);
            using (var app = new Ltsc.App()) {
                app.Show();
                System.Windows.Forms.Application.DoEvents();
                using(var img=new System.Drawing.Bitmap(app.Width, app.Height)) {
                    app.DrawToBitmap(img, new System.Drawing.Rectangle(0,0,img.Width,img.Height));
                    img.Save("bin/downloader.png",System.Drawing.Imaging.ImageFormat.Png);
                }
                app.Close();
            }
            var hub = GitHub.ForDownload(token);
            if (args.Length > 2 && args[2] == "public") Assert(hub.Anonymous);
#else
            var hub = new GitHub(args[1]);
#endif
            Assert(hub.Ready(token));
            var last = Media.Content.Last(x=>x.SystemImage);
            string sample = Path.Combine(folder,"sample with spaces.bin");
            Engine.Save(new[]{last},true,sample,last.Size,last.Digest,hub.Download,report,token);
            Assert(Engine.Hash(sample)==last.Digest);
            Console.WriteLine("OK: verified release sample via " + (hub.Anonymous ? "anonymous HTTPS" : "GitHub CLI") + " " + last.Digest);
        } finally {Directory.Delete(folder,true);}
    }
}
