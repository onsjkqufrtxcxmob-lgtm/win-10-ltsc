using System;
using System.IO;
using System.Net;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;
using System.Collections.Generic;

namespace Win11Pro {
    public sealed class Block {
        public string name, sha256;
        public long size;
        public bool wim;
    }
    public sealed class Catalog {
        public string edition, isoSHA256, wimSHA256;
        public long isoBytes, wimBytes;
        public Block[] parts;
        internal Segment[] Content;
        public static Catalog Parse(string json) {
            var data = new JavaScriptSerializer {MaxJsonLength=131072,RecursionLimit=6}.Deserialize<Catalog>(json);
            const string sha = @"\A[A-F0-9]{64}\z";
            if (data == null || data.edition != "Win11-Pro-zh-CN-x64-v1" || data.parts==null ||
                data.parts.Length > 512 || data.wimBytes <= 0 || data.isoBytes <= data.wimBytes ||
                !Regex.IsMatch(data.isoSHA256??"",sha) || !Regex.IsMatch(data.wimSHA256??"",sha))
                throw new InvalidDataException("版本或校验清单不正确。");
            var list = new List<Segment>();
            long total=0, wim=0;
            int phase=0, number=0;
            foreach (Block p in data.parts) {
                if(p==null || p.size<1 || p.size>536870912 || !Regex.IsMatch(p.sha256??"",sha))
                    throw new InvalidDataException("清单含无效文件。");
                int kind=p.wim ? 1 : (phase==0 ? 0 : 2);
                if(kind<phase || (phase==0 && number==0 && kind!=0))
                    throw new InvalidDataException("镜像数据顺序错误。");
                if(phase!=kind){phase=kind;number=0;}
                string expected="win11-"+(phase==0?"start":phase==1?"system":"end")+"-"+(++number).ToString("D3")+".bin";
                if(p.name!=expected)throw new InvalidDataException("镜像数据编号错误。");
                list.Add(new Segment(p.name,p.size,p.sha256,p.wim));
                total+=p.size; if(p.wim)wim+=p.size;
            }
            if(total!=data.isoBytes || wim!=data.wimBytes || phase!=2)
                throw new InvalidDataException("清单与镜像大小不一致。");
            data.Content=list.ToArray();
            return data;
        }
    }
    internal static class Release {
        public const string Page="https://github.com/onsjkqufrtxcxmob-lgtm/win-10-ltsc/releases/tag/win11-pro-v1";
        const string Base="https://github.com/onsjkqufrtxcxmob-lgtm/win-10-ltsc/releases/download/win11-pro-v1/";
        static void Read(string name,long limit,Stream output,Action<long> progress,CancellationToken token) {
            ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
            var req=(HttpWebRequest)WebRequest.Create(Base+name);
            req.UserAgent="Win11-Pro-Downloader/1.0";
            req.UseDefaultCredentials=false;req.MaximumAutomaticRedirections=5;
            req.Timeout=25000;req.ReadWriteTimeout=45000;
            using(token.Register(req.Abort))
            using(var res=(HttpWebResponse)req.GetResponse()){
                if(res.StatusCode!=HttpStatusCode.OK || res.ResponseUri.Scheme!="https" || res.ContentLength>limit)
                    throw new InvalidDataException("GitHub 响应不符合清单。");
                using(var stream=res.GetResponseStream()){
                    byte[] buf=new byte[262144]; int n;
                    while((n=stream.Read(buf,0,buf.Length))>0){
                        token.ThrowIfCancellationRequested();
                        if(output.Position+n>limit)throw new InvalidDataException("响应过长。");
                        output.Write(buf,0,n);
                        if(progress!=null)progress(output.Position);
                    }
                }
            }
        }
        public static Catalog Load(CancellationToken token) {
            using(var ms=new MemoryStream()){
                try { Read("win11-media.json",131072,ms,null,token); }
                catch(WebException ex){
                    using(var response=ex.Response as HttpWebResponse){
                        token.ThrowIfCancellationRequested();
                        if(response!=null && response.StatusCode==HttpStatusCode.NotFound)return null;
                        throw new IOException("无法连接 GitHub。请检查网络并刷新。",ex);
                    }
                }
                return Catalog.Parse(Encoding.UTF8.GetString(ms.ToArray()));
            }
        }
        public static void Download(Segment p,string temp,Action<long> progress,CancellationToken token) {
            for(int i=0;i<3;i++){
                token.ThrowIfCancellationRequested();
                if(i!=0 && token.WaitHandle.WaitOne(1800*i))token.ThrowIfCancellationRequested();
                try{
                    using(var output=new FileStream(temp,FileMode.Create,FileAccess.Write,FileShare.None)){
                        Read(p.Name,p.Size,output,progress,token);
                        if(output.Position==p.Size)return;
                    }
                }catch(WebException ex){
                    if(ex.Response!=null)ex.Response.Close();
                    token.ThrowIfCancellationRequested();
                }catch(IOException){token.ThrowIfCancellationRequested();if(i==2)throw;}
            }
            throw new IOException("网络中断，保留了已校验的数据。重新选择相同文件夹即可继续。");
        }
    }
}
