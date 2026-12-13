using System;
using System.IO;
using System.Security.Cryptography;
using System.Threading;
using System.Linq;
using Ltsc;
class FullTest {
    static void Main() {
        string target = Path.Combine(Path.GetFullPath("bin"),Media.iso);
        string stage = "";
        var cli = GitHub.ForDownload(CancellationToken.None);
        if (Environment.GetEnvironmentVariable("TEST_ANONYMOUS")=="1" && !cli.Anonymous) throw new Exception("Expected anonymous download");
        Console.WriteLine(cli.Anonymous ? "Anonymous HTTPS" : "GitHub CLI");
        Engine.Save(Media.Content,false,target,Media.isoSize,Media.isoSha,cli.Download,(s,b,t)=>{
            if (stage != s) { Console.WriteLine("{0} / {1}  {2}", b, t, s); stage=s; }
        },CancellationToken.None);
        Console.WriteLine("Verified full ISO " + Media.isoSha);
        long pos=0;
        using (var iso=File.OpenRead(target)) {
            foreach(var chunk in Media.Content) {
                if(chunk.SystemImage)break;
                pos+=chunk.Size;
            }
            using (var digest=SHA256.Create()) {
                iso.Position=pos;
                byte[] buf=new byte[1024*1024];
                long left=Media.wimSize;
                while(left>0) {
                    int n=iso.Read(buf,0,(int)Math.Min(left,buf.Length));
                    if(n==0)throw new EndOfStreamException();
                    digest.TransformBlock(buf,0,n,buf,0);
                    left-=n;
                }
                digest.TransformFinalBlock(buf,0,0);
                if (BitConverter.ToString(digest.Hash).Replace("-","")!=Media.wimSha)
                    throw new InvalidDataException("Invalid WIM");
            }
        }
        Console.WriteLine("Verified the WIM extent " + Media.wimSha);
    }
}
