using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;
using System.Reflection;

[assembly: AssemblyTitle("Windows 11 专业版镜像下载器")]
[assembly: AssemblyProduct("Win11 Pro Downloader")]
[assembly: AssemblyVersion("1.0.0.0")]
[assembly: AssemblyFileVersion("1.0.0.0")]

namespace Win11Pro {
    internal sealed class App : Form {
        readonly RadioButton wim=new RadioButton(),iso=new RadioButton();
        readonly Button start=new Button(),refresh=new Button(),stop=new Button();
        readonly Label status=new Label(),detail=new Label();
        readonly ProgressBar bar=new ProgressBar();
        readonly Color blue=Color.FromArgb(0,101,191),ink=Color.FromArgb(22,41,66),dim=Color.FromArgb(77,99,123);
        CancellationTokenSource cancel;
        Catalog data;
        [STAThread] static void Main(){
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new App());
        }
        Font Face(int size,bool bold=false){return new Font("Microsoft YaHei UI",size,bold?FontStyle.Bold:FontStyle.Regular,GraphicsUnit.Pixel);}
        void TextAt(Label l,string s,int x,int y,int width,int height,int size,bool bold=false){
            l.Text=s;l.Font=Face(size,bold);l.ForeColor=bold?ink:dim;l.SetBounds(x,y,width,height);
            l.TextAlign=ContentAlignment.MiddleLeft; Controls.Add(l);
        }
        void ButtonAt(Button b,string label,int x,int width,bool primary=false){
            b.SetBounds(x,367,width,40);b.FlatStyle=FlatStyle.Flat;b.Cursor=Cursors.Hand;
            b.FlatAppearance.BorderColor=primary?blue:Color.FromArgb(192,205,219);
            b.Text=label;b.BackColor=primary?blue:Color.White;b.ForeColor=primary?Color.White:ink;Controls.Add(b);
        }
        void Choice(RadioButton b,string label,string note,int y){
            b.Text=label;b.Font=Face(16,true);b.ForeColor=ink;b.SetBounds(32,y,505,27);
            Controls.Add(b);TextAt(new Label(),note,52,y+28,490,24,14);
        }
        public App(bool connect=true){
            Text="Win11 专业版镜像下载器";StartPosition=FormStartPosition.CenterScreen;
            AutoScaleMode=AutoScaleMode.Dpi;AutoScaleDimensions=new SizeF(96,96);
            BackColor=Color.White;Font=Face(14);ClientSize=new Size(568,436);
            FormBorderStyle=FormBorderStyle.FixedSingle;MaximizeBox=false;
            TextAt(new Label(),"Windows 11 专业版",30,16,515,42,25,true);
            TextAt(new Label(),"简体中文   /   x64   /   办公与开发环境预装版",32,58,505,25,14);
            Choice(wim,"WIM","在 PE 中部署到已分好的系统分区，映像索引选 1。",97);
            Choice(iso,"ISO","制作可启动的 Windows 11 安装盘。",161);
            wim.Checked=true;
            TextAt(status,"正在检查镜像发布状态…",32,231,510,30,15,true);
            bar.SetBounds(32,271,504,10);bar.Maximum=1000;Controls.Add(bar);
            TextAt(detail,"公开下载，无需登录。程序不会分区或安装系统。",32,292,505,53,14);
            ButtonAt(refresh,"刷新",32,94);ButtonAt(stop,"暂停",285,80);
            ButtonAt(start,"选择位置并下载",379,157,true);
            start.Enabled=stop.Enabled=false;
            refresh.Click+=async(s,e)=>await Reload();
            start.Click+=async(s,e)=>await Save();
            stop.Click+=(s,e)=>Pause();
            FormClosing+=(s,e)=>{if(cancel!=null){e.Cancel=true;Pause();}};
            wim.CheckedChanged+=(s,e)=>{if(data!=null && cancel==null)Describe();};
            if(connect) Shown+=async(s,e)=>await Reload();
            AcceptButton=start;
        }
        void Pause(){if(cancel!=null){cancel.Cancel();stop.Enabled=false;}}
        void Lock(bool busy){
            wim.Enabled=iso.Enabled=refresh.Enabled=!busy;
            start.Enabled=!busy && data!=null;
            stop.Enabled=busy;
        }
        static string Size(long bytes){return (bytes/1e9).ToString("F2")+" GB";}
        void Describe(){
            status.Text=wim.Checked?"install.wim":"Win11-Pro-zh-CN-x64.iso";
            detail.Text="建议预留 "+Math.Ceiling(((wim.Checked?data.wimBytes:data.isoBytes)+629145600L)/1e9)+" GB。使用 NTFS 或 exFAT 分区，续传时选择原文件夹。";
            bar.Value=0;
        }
        internal void SetMedia(Catalog c){
            data=c;
            wim.Text="WIM"+(c==null?"":"      "+Size(data.wimBytes));
            iso.Text="ISO"+(c==null?"":"      "+Size(data.isoBytes));
            if(c==null){
                status.Text="此版本的预装镜像尚未发布";
                detail.Text="发布后点击“刷新”即可下载。无需登录，也不用手动下载分块。";
            }else Describe();
            Lock(false);
        }
        async Task Reload(){
            if(cancel!=null)return;
            cancel=new CancellationTokenSource();var token=cancel.Token;
            SetMedia(null);Lock(true);bar.Value=0;status.Text="正在检查 GitHub 发布状态…";detail.Text="正在读取镜像清单。";
            try{SetMedia(await Task.Run(()=>Release.Load(token)));}
            catch(OperationCanceledException){status.Text="已暂停";detail.Text="点击刷新重新连接。";}
            catch(Exception ex){status.Text="暂时无法获取镜像清单";detail.Text=ex.Message;}
            finally{cancel.Dispose();cancel=null;Lock(false);}
        }
        async Task Save(){
            if(data==null||cancel!=null)return;
            bool useWim=wim.Checked;
            string name=useWim?"install.wim":"Win11-Pro-zh-CN-x64.iso";
            string hash=useWim?data.wimSHA256:data.isoSHA256;
            long length=useWim?data.wimBytes:data.isoBytes;
            string dest;
            using(var d=new FolderBrowserDialog()){
                d.Description="选择 "+name+" 的保存文件夹。继续下载请选择上次的文件夹。";
                if(d.ShowDialog(this)!=DialogResult.OK)return;
                dest=Path.Combine(d.SelectedPath,name);
            }
            cancel=new CancellationTokenSource();var token=cancel.Token;Lock(true);bar.Value=0;
            try{
                if(dest.Length>190)throw new IOException("请选择较短的保存路径。");
                if(!dest.StartsWith(@"\\")){
                    var drive=new DriveInfo(Path.GetPathRoot(dest));
                    if(drive.DriveFormat.StartsWith("FAT",StringComparison.OrdinalIgnoreCase))throw new IOException("请选 NTFS 或 exFAT 分区。");
                    var temp=new FileInfo(dest+"."+hash.Substring(0,12)+".partial");
                    if(!File.Exists(dest)&&drive.AvailableFreeSpace+(temp.Exists?temp.Length:0)<length+629145600L)
                        throw new IOException("可用空间不足。请释放空间或切换分区。");
                }
                var clock=Stopwatch.StartNew();string stage="";
                Engine.Report report=(s,n,total)=>{
                    if(clock.ElapsedMilliseconds<160&&stage==s&&n<total)return;
                    stage=s;clock.Restart();
                    BeginInvoke(new Action(()=>{
                        bar.Value=(int)Math.Min(1000,n*1000L/total);
                        status.Text=s;
                        detail.Text=Size(n)+" / "+Size(total)+"      "+(100.0*n/total).ToString("F1")+"%";
                    }));
                };
                await Task.Run(()=>Engine.Save(data.Content,useWim,dest,length,hash,Release.Download,report,token));
                status.Text="已完成，整文件 SHA-256 校验通过";detail.Text=name;bar.Value=1000;
                if(MessageBox.Show(this,"已保存到 "+dest+"\n\n打开所在文件夹？","下载完成",MessageBoxButtons.YesNo,MessageBoxIcon.Information)==DialogResult.Yes)
                    Process.Start("explorer.exe","/select,\""+dest+"\"");
            }catch(OperationCanceledException){status.Text="已暂停";detail.Text="选择相同格式和文件夹即可继续，已校验的数据会保留。";}
            catch(Exception ex){status.Text="下载未完成";detail.Text=ex.Message;MessageBox.Show(this,ex.Message,"下载提示");}
            finally{cancel.Dispose();cancel=null;Lock(false);}
        }
    }
}
