using System;
using System.IO;
using System.Threading;
using System.Windows.Forms;
using System.Drawing;
using Win11Pro;
class Tests {
    [STAThread] static void Main(){
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        string folder=Path.GetFullPath("bin/fixture/parts");
        string json=File.ReadAllText(Path.Combine(folder,"win11-media.json"));
        var catalog=Catalog.Parse(json);
        foreach(string bad in new[]{json.Replace("Win11","Win10"),json.Replace("win11-start","../start"),json.Replace("win11-end","win11-system")}) {
            try{Catalog.Parse(bad);throw new Exception("Bad catalog accepted");}catch(InvalidDataException){}
        }
        string dest=Path.GetFullPath("bin/test download.wim");
        int calls=0;
        Engine.Fetch fetch=(p,f,progress,token)=>{calls++;File.Copy(Path.Combine(folder,p.Name),f);};
        Engine.Report report=(stage,n,total)=>{if(n>total || n<0)throw new Exception("bad progress");};
        var cts=new CancellationTokenSource();
        try{
            Engine.Save(catalog.Content,true,dest,catalog.wimBytes,catalog.wimSHA256,
                (p,f,g,t)=>{fetch(p,f,g,t);if(calls==2)cts.Cancel();},report,cts.Token);
            throw new Exception("Failed to pause");
        }catch(OperationCanceledException){}
        calls=0;
        Engine.Save(catalog.Content,true,dest,catalog.wimBytes,catalog.wimSHA256,fetch,report,CancellationToken.None);
        if(calls!=5||Engine.Hash(dest)!=Engine.Hash("bin/fixture/install.wim"))throw new Exception("Resume failed");
        try{Engine.Save(catalog.Content,false,dest,catalog.isoBytes,catalog.isoSHA256,fetch,report,CancellationToken.None);throw new Exception("Overwrote WIM");}catch(IOException){}
        dest+=".iso";
        try{
            Engine.Save(catalog.Content,false,dest,catalog.isoBytes,catalog.isoSHA256,
                (p,f,g,t)=>File.WriteAllBytes(f,new byte[p.Size]),report,CancellationToken.None);
            throw new Exception("Corruption accepted");
        }catch(InvalidDataException){}
        Engine.Save(catalog.Content,false,dest,catalog.isoBytes,catalog.isoSHA256,fetch,report,CancellationToken.None);
        if(Engine.Hash(dest)!=Engine.Hash("bin/fixture/Win11-Pro-zh-CN-x64.iso"))throw new Exception("ISO mismatch");
        using(var app=new App(false)){
            app.Show();app.SetMedia(null);Application.DoEvents();
            using(var bmp=new Bitmap(app.Width,app.Height)){
                app.DrawToBitmap(bmp,new Rectangle(0,0,app.Width,app.Height));
                bmp.Save("bin/Win11-Downloader.png",System.Drawing.Imaging.ImageFormat.Png);
            }
            app.SetMedia(catalog);Application.DoEvents();app.Close();
        }
        Console.WriteLine("Passed ISO, WIM, pause and resume, overwrite protection, corruption, catalog checks and UI");
    }
}
