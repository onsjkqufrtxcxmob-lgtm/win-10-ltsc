using System;
using System.Diagnostics;
using System.IO;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;
using System.Drawing;
using System.Reflection;

[assembly: AssemblyTitle("LTSC 镜像下载工具")]
[assembly: AssemblyProduct("Windows 10 LTSC 2021 Office Image Downloader")]
[assembly: AssemblyVersion("1.1.0.0")]
[assembly: AssemblyFileVersion("1.1.0.0")]

namespace Ltsc {
    internal class App : Form {
        readonly RadioButton wim = new RadioButton();
        readonly RadioButton iso = new RadioButton();
        readonly Button start = new Button();
        readonly Button login = new Button();
        readonly Button stop = new Button();
        readonly ProgressBar bar = new ProgressBar();
        readonly Label detail = new Label();
        readonly Label info = new Label();
        CancellationTokenSource cancel;
        readonly Color blue = Color.FromArgb(17,91,179);
        readonly Color ink = Color.FromArgb(22,45,73);
        readonly Color dim = Color.FromArgb(70,89,112);

        [STAThread] static void Main() {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new App());
        }
        Label TextAt(string text, int x, int y, int w, int h, int size, bool bold) {
            var label = new Label {Text=text, ForeColor=bold ? ink : dim,
                Font=new Font("Microsoft YaHei UI",size,bold ? FontStyle.Bold : FontStyle.Regular,GraphicsUnit.Pixel),
                TextAlign=ContentAlignment.MiddleLeft};
            label.SetBounds(x,y,w,h); Controls.Add(label); return label;
        }
        void ButtonAt(Button b, string title, int left, int width, bool primary) {
            b.Text=title; b.SetBounds(left,360,width,40); b.FlatStyle=FlatStyle.Flat;
            b.FlatAppearance.BorderColor = primary ? blue : Color.FromArgb(192,205,219);
            b.ForeColor=primary ? Color.White : ink; b.BackColor=primary ? blue : Color.White;
            b.Cursor=Cursors.Hand; Controls.Add(b);
        }
        void Choice(RadioButton r,string title,string text,int top) {
            r.Text=title; r.ForeColor=ink; r.SetBounds(32,top,500,27);
            r.Font=new Font("Microsoft YaHei UI",16,FontStyle.Bold,GraphicsUnit.Pixel);
            Controls.Add(r);
            TextAt(text,52,top+27,472,24,14,false);
        }
        public App() {
            Text="LTSC 镜像下载工具"; AutoScaleMode=AutoScaleMode.Dpi; AutoScaleDimensions=new SizeF(96,96);
            BackColor=Color.White; Font=new Font("Microsoft YaHei UI",14,GraphicsUnit.Pixel);
            StartPosition=FormStartPosition.CenterScreen; ClientSize=new Size(562,427);
            FormBorderStyle=FormBorderStyle.FixedSingle; MaximizeBox=false;
            TextAt("Windows 10 企业版 LTSC 2021",30,21,512,37,24,true);
            TextAt("简体中文  ·  64 位  ·  办公预装版  ·  2026 年 12 月 13 日",32,58,498,24,14,false);
            Choice(wim,"WIM    9.74 GB","直接使用 PE 部署，映像索引选 1。",100);
            Choice(iso,"ISO    10.71 GB","制作可启动的安装盘，支持 UEFI 和传统 BIOS。",164);
            wim.Checked=true;
            info=TextAt("选择保存位置后，工具会自动下载、合并并校验整份镜像。",32,235,500,27,14,false);
            bar.SetBounds(32,274,498,10); bar.Maximum=1000; Controls.Add(bar);
            detail=TextAt("公开下载无需登录。请预留至少 12 GB 空间。",32,293,500,45,14,false);
            ButtonAt(login,"私有仓库登录",32,131,false); ButtonAt(stop,"暂停",278,85,false);
            ButtonAt(start,"选择位置并下载",376,154,true); stop.Enabled=false;
            start.Click += async (s,e) => await Work(false);
            login.Click += async (s,e) => await Work(true);
            stop.Click += (s,e) => { if (cancel!=null) {cancel.Cancel();stop.Enabled=false;} };
            FormClosing += (s,e) => { if (cancel!=null) {e.Cancel=true; cancel.Cancel();} };
            AcceptButton=start;
        }

        async Task Work(bool loginOnly) {
            if (cancel!=null) return;
            string dest=null; bool useWim=wim.Checked;
            string file=useWim ? Media.wim : Media.iso;
            long length=useWim ? Media.wimSize : Media.isoSize;
            string hash=useWim ? Media.wimSha : Media.isoSha;
            if (!loginOnly) {
                using (var folder=new FolderBrowserDialog()) {
                    folder.Description="选择 "+file+" 的保存文件夹。续传时请选择上次的文件夹。";
                    folder.ShowNewFolderButton=true;
                    if(folder.ShowDialog(this)!=DialogResult.OK)return;
                    dest=Path.Combine(folder.SelectedPath,file);
                }
            }
            start.Enabled=login.Enabled=wim.Enabled=iso.Enabled=false;
            stop.Enabled=!loginOnly; bar.Value=0;
            cancel=new CancellationTokenSource();
            var ct=cancel.Token;
            detail.ForeColor=dim; detail.Text="正在连接 GitHub…";
            info.Text=loginOnly ? "请在 GitHub 官方窗口完成登录。" : file;
            try {
                if (!loginOnly && dest.Length>190) throw new IOException("请选择路径短一些的文件夹。");
                if (!loginOnly && !dest.StartsWith(@"\\")) {
                    var d=new DriveInfo(Path.GetPathRoot(dest));
                    if(d.DriveFormat.StartsWith("FAT",StringComparison.OrdinalIgnoreCase)) throw new IOException("此分区无法存放大文件，请选 NTFS 或 exFAT。");
                    var tmp=new FileInfo(dest+"."+hash.Substring(0,12)+".partial");
                    if(!File.Exists(dest) && d.AvailableFreeSpace+(tmp.Exists ? tmp.Length : 0)<length+600L*1024*1024)
                        throw new IOException("磁盘可用空间不足。请选择其他分区，或清理空间后重试。");
                }
                var github=await Task.Run(()=>loginOnly ? GitHub.Open() : GitHub.ForDownload(ct));
                detail.Text=github.Anonymous ? "已连接，开始免登录下载…" : "正在检查私有仓库访问权限…";
                bool ready = !loginOnly && (await Task.Run(()=>github.Ready(ct)));
                if (!ready) {
                    var choice=MessageBox.Show(this,
                        "请用有权访问 win-10-ltsc 的账号登录。GitHub CLI 将打开官方登录窗口，请根据提示在浏览器完成授权。\n\n此操作使用官方 GitHub CLI 保存登录状态。是否继续？",
                        "登录 GitHub",MessageBoxButtons.OKCancel,MessageBoxIcon.Information);
                    if (choice!=DialogResult.OK) { detail.Text="尚未授权。已有下载进度将保留。";return; }
                    stop.Enabled=false; detail.Text="请按 GitHub 官方窗口的提示完成授权…";
                    await Task.Run(()=>github.Login());
                    ct.ThrowIfCancellationRequested();
                    if (!await Task.Run(()=>github.Ready(ct))) throw new IOException("无法访问此私有发布页。请检查网络、账号与仓库权限。");
                    stop.Enabled=!loginOnly;
                }
                if(loginOnly){detail.Text="已连接 GitHub，可以选择镜像下载。";return;}
                var clock=Stopwatch.StartNew(); string stage="";
                Engine.Report progress=(name,n,total)=>{
                    if(clock.ElapsedMilliseconds<160 && name==stage && n!=total)return;
                    stage=name;clock.Restart();
                    BeginInvoke(new Action(()=>{
                        bar.Value=(int)Math.Min(1000,1000L*n/total);
                        detail.Text=String.Format("{0}    {1:F2} / {2:F2} GB    {3:F1}%",name,n/1e9,total/1e9,100.0*n/total);
                    }));
                };
                await Task.Run(()=>Engine.Save(Media.Content,useWim,dest,length,hash,github.Download,progress,ct));
                bar.Value=1000;detail.ForeColor=Color.DarkGreen;
                detail.Text="下载完成，整文件 SHA-256 校验通过。";
                if (MessageBox.Show(this,"镜像已保存并通过校验。\n\n"+dest+"\n\n打开所在文件夹？","下载完成",MessageBoxButtons.YesNo,MessageBoxIcon.Information)==DialogResult.Yes)
                    Process.Start("explorer.exe","/select,\""+dest+"\"");
            } catch (OperationCanceledException) {
                detail.Text="已暂停。再次选择相同文件夹即可续传。";
            } catch(Exception e) {
                detail.Text="操作未完成，已校验的下载进度会保留。";
                MessageBox.Show(this,e.Message,"下载工具",MessageBoxButtons.OK,MessageBoxIcon.Warning);
            } finally {
                cancel.Dispose(); cancel=null; stop.Enabled=false;
                start.Enabled=login.Enabled=wim.Enabled=iso.Enabled=true;
                info.Text="选同一个文件夹可续传。程序不会自动运行或安装镜像。";
            }
        }
    }
}
