using System;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Diagnostics;
using System.Security.Cryptography;
using System.Text;
using System.Collections.Generic;
using System.Windows.Forms;

internal static class Launcher {
    const string Version = "3.0.0";
    static string Hash(byte[] bytes) {
        using (var h=SHA256.Create()) return BitConverter.ToString(h.ComputeHash(bytes)).Replace("-","").ToLowerInvariant();
    }
    static string Quote(string s) { return "\"" + s.Replace("\"","\\\"") + "\""; }
    static string FullDir(string p) {
        if (!Path.IsPathRooted(p)) throw new ArgumentException("QA directory must be absolute.");
        return Path.GetFullPath(p);
    }
    static void NoReparse(string dir) {
        var p=new DirectoryInfo(dir);
        while (p!=null) {
            if (p.Exists && (p.Attributes&FileAttributes.ReparsePoint)!=0) throw new IOException("Unexpected directory link: "+p.FullName);
            p=p.Parent;
        }
    }
    static string Install(string baseDir, byte[] payload) {
        NoReparse(baseDir);
        Directory.CreateDirectory(baseDir);
        string id=Hash(payload), target=Path.Combine(baseDir,"app-"+Version+"-"+id.Substring(0,12));
        string marker=Path.Combine(target,".payload-sha256");
        if (Directory.Exists(target)) {
            NoReparse(target);
            if (!File.Exists(marker) || File.ReadAllText(marker).Trim()!=id) throw new IOException("Existing install was not verified; no files overwritten.");
            if(!File.Exists(Path.Combine(target,"Android-WiFi-Control.ps1")))throw new IOException("Application file is missing; reinstall in a new directory.");
            return target;
        }
        string staging=Path.Combine(baseDir,".install-"+Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(staging);
        try {
            using(var stream=new MemoryStream(payload))
            using(var zip=new ZipArchive(stream,ZipArchiveMode.Read)) {
                var seen=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                foreach(var entry in zip.Entries) {
                    string rel=entry.FullName.Replace('/',Path.DirectorySeparatorChar);
                    if (String.IsNullOrEmpty(rel) || rel.IndexOf(':')>=0 || Path.IsPathRooted(rel) || rel.IndexOf('\\')>=0 && Path.DirectorySeparatorChar!='\\') throw new IOException("Invalid payload path.");
                    foreach(var component in rel.Split(Path.DirectorySeparatorChar)) {
                        if(String.IsNullOrEmpty(component) || component=="." || component==".." || component.EndsWith(".") || component.EndsWith(" ")) throw new IOException("Invalid payload path.");
                    }
                    string path=Path.GetFullPath(Path.Combine(staging,rel));
                    if (!path.StartsWith(staging+Path.DirectorySeparatorChar,StringComparison.OrdinalIgnoreCase) || !seen.Add(path)) throw new IOException("Invalid payload path.");
                    Directory.CreateDirectory(Path.GetDirectoryName(path));
                    using(var input=entry.Open())
                    using(var output=new FileStream(path,FileMode.CreateNew,FileAccess.Write)) input.CopyTo(output);
                }
            }
            File.WriteAllText(Path.Combine(staging,".payload-sha256"),id,new UTF8Encoding(false));
            try { Directory.Move(staging,target); }
            catch(IOException) {
                if(!File.Exists(marker)||File.ReadAllText(marker).Trim()!=id)throw;
            }
        } finally { if(Directory.Exists(staging))Directory.Delete(staging,true); }
        return target;
    }
    static Process LaunchPS(string script, string workDir, string args, bool capture) {
        string ps=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows),"System32","WindowsPowerShell","v1.0","powershell.exe");
        var p=new ProcessStartInfo(ps,"-NoProfile -ExecutionPolicy Bypass -STA -File "+Quote(script)+" "+args);
        p.WorkingDirectory=workDir;p.UseShellExecute=false;p.CreateNoWindow=true;p.WindowStyle=ProcessWindowStyle.Hidden;
        p.RedirectStandardOutput=capture;p.RedirectStandardError=capture;
        return Process.Start(p);
    }
    [STAThread] static int Main(string[] args) {
        string qa=null,scrcpy=null; bool smoke=false,extract=false, integration=false;
        try {
            for(int i=0;i<args.Length;i++) {
                switch(args[i]) {
                    case "--qa-dir": if(++i>=args.Length)throw new ArgumentException("Missing QA path.");qa=FullDir(args[i]);break;
                    case "--scrcpy-dir": if(++i>=args.Length)throw new ArgumentException("Missing runtime path.");scrcpy=FullDir(args[i]);break;
                    case "--smoke-test":smoke=true;break;
                    case "--integration-test":integration=true;break;
                    case "--extract-only":extract=true;break;
                    default:throw new ArgumentException("Unknown launcher option: "+args[i]);
                }
            }
            if((smoke||extract||integration||scrcpy!=null)&&qa==null)throw new ArgumentException("Test options require --qa-dir.");
            if(smoke&&integration)throw new ArgumentException("Choose one test.");
            string local=Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            if(String.IsNullOrEmpty(local))throw new IOException("Local application directory unavailable.");
            string baseDir=qa!=null?qa:Path.Combine(local,"Programs","AndroidWiFiControlSuite");
            string data=qa!=null?Path.Combine(qa,"data"):Path.Combine(local,"AndroidWiFiControlSuite");
            if(qa!=null) {
                foreach(string protectedDir in new[]{Path.Combine(local,"Programs","AndroidWiFiControl"),Path.Combine(local,"Programs","AndroidWiFiControlSuite"),Path.Combine(local,"AndroidWiFiControlSuite")}) {
                    if(qa.Equals(protectedDir,StringComparison.OrdinalIgnoreCase)||qa.StartsWith(protectedDir+Path.DirectorySeparatorChar,StringComparison.OrdinalIgnoreCase))throw new IOException("QA must use an isolated directory.");
                }
            }
            NoReparse(data);
            byte[] payload;
            using(var resource=Assembly.GetExecutingAssembly().GetManifestResourceStream("SuitePayload.zip")) {
                if(resource==null)throw new IOException("Missing embedded suite.");
                using(var buf=new MemoryStream()){resource.CopyTo(buf);payload=buf.ToArray();}
            }
            string app=Install(baseDir,payload);
            if(qa==null) {
                string installedExe=Path.Combine(app,"AndroidWiFiControl.exe");
                if(!File.Exists(installedExe)) {
                    string temp=installedExe+"."+Guid.NewGuid().ToString("N")+".tmp";
                    File.Copy(Assembly.GetExecutingAssembly().Location,temp);
                    try{File.Move(temp,installedExe);}catch(IOException){if(!File.Exists(installedExe))throw;}
                    finally{if(File.Exists(temp))File.Delete(temp);}
                }
                // Shortcut failure must not prevent app launch.
                try{using(var s=LaunchPS(Path.Combine(app,"Install-AndroidShortcut.ps1"),app,"-LauncherPath "+Quote(installedExe),false)){s.WaitForExit();}}catch{}
            }
            if(extract){File.WriteAllText(Path.Combine(baseDir,"extracted-path.txt"),app);return 0;}
            string psArgs="-DataDir "+Quote(data);
            if(qa!=null)psArgs+=" -NoMigration -NoUpdate";
            if(smoke)psArgs+=" -SmokeTest";
            if(integration)psArgs+=" -IntegrationTest";
            if(scrcpy!=null)psArgs+=" -ScrcpyDir "+Quote(scrcpy);
            bool capture=smoke||integration;
            using(var p=LaunchPS(Path.Combine(app,"Android-WiFi-Control.ps1"),app,psArgs,capture)) {
                if(capture) {
                    var o=new StringBuilder();
                    p.OutputDataReceived+=delegate(object sender,DataReceivedEventArgs e){if(e.Data!=null)lock(o)o.AppendLine(e.Data);};
                    p.ErrorDataReceived+=delegate(object sender,DataReceivedEventArgs e){if(e.Data!=null)lock(o)o.AppendLine(e.Data);};
                    p.BeginOutputReadLine();p.BeginErrorReadLine();p.WaitForExit();p.WaitForExit();
                    File.WriteAllText(Path.Combine(baseDir,smoke?"smoke-test.log":"integration-test.log"),o.ToString());
                    return p.ExitCode;
                }
            }
            return 0;
        } catch(Exception e) {
            if(qa!=null){try{Directory.CreateDirectory(qa);File.WriteAllText(Path.Combine(qa,"launcher-error.log"),e.ToString());}catch{}}
            else MessageBox.Show("无法打开 Android WiFi Control：\n"+e.Message,"Android WiFi Control",MessageBoxButtons.OK,MessageBoxIcon.Error);
            return 1;
        }
    }
}
