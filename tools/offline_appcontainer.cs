// Local acceptance harness only. Never shipped with the game.
// Creates one per-user AppContainer with zero capabilities. Grants its unique
// SID access only to a disposable executable directory and disposable data.
// It does not modify firewall rules, loopback exemptions, or machine settings.
using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Security.AccessControl;
using System.Security.Cryptography;
using System.Security.Principal;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;

public static class OfflineAppContainer
{
    static JavaScriptSerializer Json = new JavaScriptSerializer { MaxJsonLength = 64 * 1024 * 1024 };
    static Dictionary<string, object> Dict(params object[] pairs) {
        var d = new Dictionary<string, object>();
        for (int i=0; i<pairs.Length; i+=2) d[(string)pairs[i]]=pairs[i+1];
        return d;
    }
    static void Save(string path, object value) { File.WriteAllText(path, Json.Serialize(value), new UTF8Encoding(false)); }
    static string Hash(string path) {
        using(var sha=SHA256.Create()) using(var file=File.OpenRead(path))
            return BitConverter.ToString(sha.ComputeHash(file)).Replace("-", "").ToLowerInvariant();
    }
    static string Quote(string value) {
        var b = new StringBuilder("\""); int slashes=0;
        foreach(char c in value) {
            if(c=='\\') { slashes++; continue; }
            b.Append('\\', c=='"' ? slashes*2+1 : slashes); slashes=0; b.Append(c);
        }
        b.Append('\\', slashes*2); return b.Append('"').ToString();
    }
    static IntPtr Info(IntPtr token, int kind) {
        int size=0; GetTokenInformation(token,kind,IntPtr.Zero,0,out size);
        if(size==0) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error(),"Token info size "+kind);
        IntPtr p=Marshal.AllocHGlobal(size);
        if(!GetTokenInformation(token,kind,p,size,out size)) { Marshal.FreeHGlobal(p); throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error()); }
        return p;
    }
    static Dictionary<string, object> Token(IntPtr process) {
        IntPtr token;
        if(!OpenProcessToken(process,8,out token)) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error(),"OpenProcessToken");
        try {
            IntPtr app=Info(token,29), caps=Info(token,30), sid=Info(token,31), integrity=Info(token,25);
            try {
                IntPtr package=Marshal.ReadIntPtr(sid);
                return Dict("is_appcontainer",Marshal.ReadInt32(app),"capability_count",Marshal.ReadInt32(caps),
                    "package_sid",package==IntPtr.Zero ? "" : new SecurityIdentifier(package).Value,
                    "integrity",new SecurityIdentifier(Marshal.ReadIntPtr(integrity)).Value);
            } finally { Marshal.FreeHGlobal(app);Marshal.FreeHGlobal(caps);Marshal.FreeHGlobal(sid);Marshal.FreeHGlobal(integrity); }
        } finally { CloseHandle(token); }
    }
    static Dictionary<string, object> Connect(string address,int port) {
        var watch=Stopwatch.StartNew();
        using(var socket=new Socket(AddressFamily.InterNetwork,SocketType.Stream,ProtocolType.Tcp)) {
            try {
                var pending=socket.BeginConnect(IPAddress.Parse(address),port,null,null);
                if(!pending.AsyncWaitHandle.WaitOne(3500)) return Dict("address",address,"port",port,"connected",false,"error","timeout","ms",watch.ElapsedMilliseconds);
                socket.EndConnect(pending);
                return Dict("address",address,"port",port,"connected",true,"error",0,"ms",watch.ElapsedMilliseconds);
            } catch(SocketException e) { return Dict("address",address,"port",port,"connected",false,"error",e.NativeErrorCode,"socket_error",e.SocketErrorCode.ToString(),"ms",watch.ElapsedMilliseconds); }
        }
    }
    static Dictionary<string, object> Network(int loopbackPort) {
        return Dict("token",Token(GetCurrentProcess()),"loopback",Connect("127.0.0.1",loopbackPort),
            "internet_ipv4",Connect("1.1.1.1",443),"scope","Direct numeric-IP TCP; no DNS or broker APIs, no application payload sent");
    }
    static void RequireContained(Dictionary<string,object> token,string expectedSid) {
        if((int)token["is_appcontainer"]!=1 || (int)token["capability_count"]!=0 || (string)token["package_sid"]!=expectedSid)
            throw new InvalidOperationException("Child token does not match zero-capability AppContainer");
    }
    static Dictionary<string, object> Launch(IntPtr sid,string sidText,string exe,string[] args,string data,int seconds) {
        IntPtr list=IntPtr.Zero, capabilities=IntPtr.Zero, environment=IntPtr.Zero;
        PROCESS_INFORMATION process=new PROCESS_INFORMATION();
        var clock=Stopwatch.StartNew();
        try {
            UIntPtr bytes=UIntPtr.Zero;
            InitializeProcThreadAttributeList(IntPtr.Zero,1,0,ref bytes);
            list=Marshal.AllocHGlobal((int)bytes.ToUInt64());
            if(!InitializeProcThreadAttributeList(list,1,0,ref bytes)) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
            var security=new SECURITY_CAPABILITIES { AppContainerSid=sid, Capabilities=IntPtr.Zero, CapabilityCount=0, Reserved=0 };
            capabilities=Marshal.AllocHGlobal(Marshal.SizeOf(security));Marshal.StructureToPtr(security,capabilities,false);
            if(!UpdateProcThreadAttribute(list,0,new UIntPtr(0x20009),capabilities,new UIntPtr((uint)Marshal.SizeOf(security)),IntPtr.Zero,IntPtr.Zero))
                throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error(),"Security capabilities attribute");
            var env=new SortedDictionary<string,string>(StringComparer.OrdinalIgnoreCase);
            string windows=Environment.GetEnvironmentVariable("SystemRoot");
            env["SystemRoot"]=windows;env["windir"]=windows;env["PATH"]=Path.Combine(windows,"System32");
            env["APPDATA"]=Path.Combine(data,"appdata");env["LOCALAPPDATA"]=Path.Combine(data,"local");
            env["TEMP"]=env["TMP"]=Path.Combine(data,"temp");env["USERPROFILE"]=Path.Combine(data,"profile");
            env["PROCESSOR_ARCHITECTURE"]="AMD64";
            foreach(string name in new[]{"appdata","local","temp","profile"}) Directory.CreateDirectory(Path.Combine(data,name));
            var block=new StringBuilder();foreach(var e in env)block.Append(e.Key).Append('=').Append(e.Value).Append('\0');block.Append('\0');
            environment=Marshal.StringToHGlobalUni(block.ToString());
            var startup=new STARTUPINFOEX();startup.StartupInfo.cb=Marshal.SizeOf(startup);
            startup.StartupInfo.dwFlags=1;startup.StartupInfo.wShowWindow=0;startup.lpAttributeList=list;
            var command=new StringBuilder(Quote(exe));foreach(string arg in args)command.Append(' ').Append(Quote(arg));
            if(!CreateProcessW(exe,command,IntPtr.Zero,IntPtr.Zero,false,0x00080000|0x00000400|0x08000000|0x4,
                environment,Path.GetDirectoryName(exe),ref startup,out process))
                throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error(),"CreateProcessW");
            var before=Token(process.hProcess);RequireContained(before,sidText);
            if(ResumeThread(process.hThread)==UInt32.MaxValue)throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
            while(WaitForSingleObject(process.hProcess,250)==258) {
                if(clock.Elapsed.TotalSeconds>seconds) { TerminateProcess(process.hProcess,124); WaitForSingleObject(process.hProcess,5000);throw new TimeoutException("Contained child exceeded "+seconds+" seconds"); }
            }
            uint exit;GetExitCodeProcess(process.hProcess,out exit);
            return Dict("exe",exe,"arguments",args,"pid",process.dwProcessId,"token_before_resume",before,"exit",exit,"seconds",clock.Elapsed.TotalSeconds);
        } finally {
            if(process.hProcess!=IntPtr.Zero) { if(WaitForSingleObject(process.hProcess,0)==258) {TerminateProcess(process.hProcess,125);WaitForSingleObject(process.hProcess,5000);} CloseHandle(process.hProcess); }
            if(process.hThread!=IntPtr.Zero)CloseHandle(process.hThread);
            if(list!=IntPtr.Zero){DeleteProcThreadAttributeList(list);Marshal.FreeHGlobal(list);}
            if(capabilities!=IntPtr.Zero)Marshal.FreeHGlobal(capabilities);
            if(environment!=IntPtr.Zero)Marshal.FreeHGlobal(environment);
        }
    }
    static string Grant(string path,SecurityIdentifier sid,FileSystemRights rights) {
        var acl=Directory.GetAccessControl(path,AccessControlSections.Access);string previous=acl.GetSecurityDescriptorSddlForm(AccessControlSections.Access);
        acl.AddAccessRule(new FileSystemAccessRule(sid,rights,InheritanceFlags.ContainerInherit|InheritanceFlags.ObjectInherit,PropagationFlags.None,AccessControlType.Allow));
        Directory.SetAccessControl(path,acl);return previous;
    }
    static void Restore(string path,string original,SecurityIdentifier sid) {
        // Restore only this harness's disposable directory. Remove any explicit
        // capability ACEs from files the child created, then restore inheritance.
        foreach(string file in Directory.GetFiles(path,"*",SearchOption.AllDirectories)) {
            var acl=File.GetAccessControl(file,AccessControlSections.Access);acl.PurgeAccessRules(sid);File.SetAccessControl(file,acl);
        }
        var dirs=new List<string>(Directory.GetDirectories(path,"*",SearchOption.AllDirectories));dirs.Reverse();
        foreach(string dir in dirs) { var acl=Directory.GetAccessControl(dir,AccessControlSections.Access);acl.PurgeAccessRules(sid);Directory.SetAccessControl(dir,acl); }
        var restored=new DirectorySecurity();restored.SetSecurityDescriptorSddlForm(original,AccessControlSections.Access);Directory.SetAccessControl(path,restored);
    }
    static int Main(string[] args) {
        if(args.Length==3 && args[0]=="child-probe") { Save(args[1],Network(Int32.Parse(args[2])));return 0; }
        if(args.Length!=1 && args.Length!=3) {Console.Error.WriteLine("Usage: offline_appcontainer.exe <chess-project-root> [<export.exe> <expected-sha256>]");return 2;}
        string root=Path.GetFullPath(args[0]);
        if(!File.Exists(Path.Combine(root,"project.godot")))throw new ArgumentException("Project root not found");
        string source=args.Length==3?Path.GetFullPath(args[1]):Path.Combine(root,"builds","A-Simple-Chess-Maybe-0.3.0-Windows","A-Simple-Chess-Maybe.exe");
        if(!source.StartsWith(Path.Combine(root,"builds")+Path.DirectorySeparatorChar,StringComparison.OrdinalIgnoreCase))throw new ArgumentException("Export must be inside this project's builds directory");
        string expected=args.Length==3?args[2].ToLowerInvariant():Json.Deserialize<Dictionary<string,object>>(File.ReadAllText(Path.Combine(Path.GetDirectoryName(source),"build.json")))["exe_sha256"].ToString();
        if(!System.Text.RegularExpressions.Regex.IsMatch(expected,"^[0-9a-f]{64}$"))throw new ArgumentException("Expected SHA-256 must be explicit and valid");
        string name="chess.v03.offline."+Guid.NewGuid().ToString("N");
        string stamp=DateTime.UtcNow.ToString("yyyyMMdd_HHmmss")+"_"+name.Substring(name.Length-6);
        string run=Path.Combine(root,"tests","runtime","offline_probe",stamp), bin=Path.Combine(run,"bin"), data=Path.Combine(run,"data");
        string evidence=Path.Combine(root,"docs","evidence","v03","final_offline",stamp);
        Directory.CreateDirectory(bin);Directory.CreateDirectory(data);Directory.CreateDirectory(evidence);
        var report=Dict("scope","Windows AppContainer direct network capability isolation; no physical disconnect or machine firewall change",
            "profile_name",name,"run_directory",run,"created_utc",DateTime.UtcNow.ToString("o"),"expected_exe_sha256",expected,
            "capabilities_requested",new string[0],"completed",false,"accepted",false,"cleanup",new Dictionary<string,object>());
        string journal=Path.Combine(evidence,"launcher.json");
        IntPtr sid=IntPtr.Zero;SecurityIdentifier identity=null;string oldBin=null,oldData=null;
        var listener=new TcpListener(IPAddress.Loopback,0);bool profileCreated=false;int result=1;
        try {
            string actual=Hash(source);report["source_exe_sha256"]=actual;report["source_exe"]=source;if(actual!=expected)throw new InvalidOperationException("Frozen export hash mismatch");
            string exe=Path.Combine(bin,"A-Simple-Chess-Maybe.exe"), helper=Path.Combine(bin,"network_probe.exe");
            File.Copy(source,exe,false);File.Copy(System.Reflection.Assembly.GetExecutingAssembly().Location,helper,false);
            report["copy_exe_sha256"]=Hash(exe);report["launcher_token"]=Token(GetCurrentProcess());Save(journal,report);
            listener.Start();int port=((IPEndPoint)listener.LocalEndpoint).Port;
            report["outside_control"]=Network(port);
            if(listener.Pending()) { using(var controlConnection=listener.AcceptSocket()) {} }
            Save(journal,report);
            int hr=CreateAppContainerProfile(name,"Chess 0.3 offline acceptance","Temporary zero-network test; removed after completion",IntPtr.Zero,0,out sid);
            report["create_profile_hresult"]=hr;Save(journal,report);
            if(hr<0)Marshal.ThrowExceptionForHR(hr);profileCreated=true;identity=new SecurityIdentifier(sid);report["package_sid"]=identity.Value;
            IntPtr profileFolder;
            if(GetAppContainerFolderPath(identity.Value,out profileFolder)==0) {report["profile_folder"]=Marshal.PtrToStringUni(profileFolder);Marshal.FreeCoTaskMem(profileFolder);}
            oldBin=Grant(bin,identity,FileSystemRights.ReadAndExecute);oldData=Grant(data,identity,FileSystemRights.Modify);
            report["temporary_acl_originals"]=Dict("bin",oldBin,"data",oldData);Save(journal,report);
            Console.WriteLine("AppContainer created with zero capabilities; running direct-network probe.");
            string networkPath=Path.Combine(data,"network.json");
            report["network_process"]=Launch(sid,identity.Value,helper,new[]{"child-probe",networkPath,port.ToString()},data,30);
            if(!File.Exists(networkPath))throw new InvalidOperationException("Network helper did not write evidence");
            var network=Json.Deserialize<Dictionary<string,object>>(File.ReadAllText(networkPath));report["inside_network"]=network;
            var local=(Dictionary<string,object>)network["loopback"];var internet=(Dictionary<string,object>)network["internet_ipv4"];
            var outside=(Dictionary<string,object>)report["outside_control"];
            var outsideLocal=(Dictionary<string,object>)outside["loopback"];
            report["contained_loopback_reached_listener"]=listener.Pending();
            // Loopback isolation can drop instead of returning WSAEACCES. Keep
            // that observed distinction: only the Internet probe is required
            // to provide an explicit OS authorization failure.
            if(internet["error"].ToString()!="10013" || Convert.ToBoolean(local["connected"]) || !Convert.ToBoolean(outsideLocal["connected"]) || listener.Pending())
                throw new InvalidOperationException("Required: Internet WSAEACCES; loopback reachable outside but not inside the container");
            Save(journal,report);Console.WriteLine("Internet socket denied (10013), loopback control isolated; running the frozen export.");
            string acceptance=Path.Combine(data,"acceptance.json"), log=Path.Combine(data,"game.log");
            report["game_process"]=Launch(sid,identity.Value,exe,new[]{"--headless","--log-file",log,"--","--qa","--acceptance","--report="+acceptance},data,900);
            if(File.Exists(log))File.Copy(log,Path.Combine(evidence,"game.log"),true);
            if(!File.Exists(acceptance))throw new InvalidOperationException("Export did not write its completed acceptance report");
            File.Copy(acceptance,Path.Combine(evidence,"acceptance.json"),true);
            var accepted=Json.Deserialize<Dictionary<string,object>>(File.ReadAllText(acceptance));
            var failures=(IList)accepted["failures"];
            var game=(Dictionary<string,object>)report["game_process"];
            bool ok=Convert.ToBoolean(accepted["completed"])&&failures.Count==0&&Convert.ToUInt32(game["exit"])==0;
            report["game_checks"]=accepted["checks"];report["accepted"]=ok;report["completed"]=true;result=ok?0:1;
        } catch(Exception e) { report["error"]=e.ToString();Console.Error.WriteLine(e.Message); }
        finally {
            listener.Stop();var cleanup=(Dictionary<string,object>)report["cleanup"];
            try { if(oldBin!=null){Restore(bin,oldBin,identity);cleanup["bin_acl_restored"]=true;}if(oldData!=null){Restore(data,oldData,identity);cleanup["data_acl_restored"]=true;} }
            catch(Exception e) {cleanup["acl_error"]=e.ToString();result=1;}
            if(profileCreated) {int hr=DeleteAppContainerProfile(name);cleanup["delete_profile_hresult"]=hr;if(hr<0)result=1;}
            if(report.ContainsKey("profile_folder"))cleanup["profile_folder_remaining"]=Directory.Exists((string)report["profile_folder"]);
            if(sid!=IntPtr.Zero)FreeSid(sid);
            report["ended_utc"]=DateTime.UtcNow.ToString("o");report["harness_exit"]=result;Save(journal,report);
            Console.WriteLine(Json.Serialize(Dict("report",journal,"accepted",report["accepted"],"exit",result,"cleanup",cleanup)));
        }
        return result;
    }

    [StructLayout(LayoutKind.Sequential)] struct SECURITY_CAPABILITIES {public IntPtr AppContainerSid,Capabilities;public uint CapabilityCount,Reserved;}
    [StructLayout(LayoutKind.Sequential,CharSet=CharSet.Unicode)] struct STARTUPINFO {
        public int cb;public string lpReserved,lpDesktop,lpTitle;public uint dwX,dwY,dwXSize,dwYSize,dwXCountChars,dwYCountChars,dwFillAttribute,dwFlags;
        public short wShowWindow,cbReserved2;public IntPtr lpReserved2,hStdInput,hStdOutput,hStdError;
    }
    [StructLayout(LayoutKind.Sequential)] struct STARTUPINFOEX {public STARTUPINFO StartupInfo;public IntPtr lpAttributeList;}
    [StructLayout(LayoutKind.Sequential)] struct PROCESS_INFORMATION {public IntPtr hProcess,hThread;public uint dwProcessId,dwThreadId;}
    [DllImport("userenv.dll",CharSet=CharSet.Unicode)] static extern int CreateAppContainerProfile(string name,string display,string description,IntPtr capabilities,uint count,out IntPtr sid);
    [DllImport("userenv.dll",CharSet=CharSet.Unicode)] static extern int DeleteAppContainerProfile(string name);
    [DllImport("userenv.dll",CharSet=CharSet.Unicode)] static extern int GetAppContainerFolderPath(string sid,out IntPtr folder);
    [DllImport("advapi32.dll")] static extern IntPtr FreeSid(IntPtr sid);
    [DllImport("advapi32.dll",SetLastError=true)] static extern bool OpenProcessToken(IntPtr process,uint access,out IntPtr token);
    [DllImport("advapi32.dll",SetLastError=true)] static extern bool GetTokenInformation(IntPtr token,int kind,IntPtr info,int size,out int returned);
    [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
    [DllImport("kernel32.dll",SetLastError=true)] static extern bool InitializeProcThreadAttributeList(IntPtr list,int count,int flags,ref UIntPtr size);
    [DllImport("kernel32.dll",SetLastError=true)] static extern bool UpdateProcThreadAttribute(IntPtr list,uint flags,UIntPtr attribute,IntPtr value,UIntPtr size,IntPtr previous,IntPtr returned);
    [DllImport("kernel32.dll")] static extern void DeleteProcThreadAttributeList(IntPtr list);
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern bool CreateProcessW(string app,StringBuilder command,IntPtr processAttrs,IntPtr threadAttrs,bool inherit,uint flags,IntPtr environment,string directory,ref STARTUPINFOEX startup,out PROCESS_INFORMATION process);
    [DllImport("kernel32.dll",SetLastError=true)] static extern uint ResumeThread(IntPtr thread);
    [DllImport("kernel32.dll")] static extern uint WaitForSingleObject(IntPtr handle,uint ms);
    [DllImport("kernel32.dll")] static extern bool GetExitCodeProcess(IntPtr process,out uint exit);
    [DllImport("kernel32.dll")] static extern bool TerminateProcess(IntPtr process,uint exit);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);
}
