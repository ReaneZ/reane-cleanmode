# Режим очистки. Весь код находится в этом файле. Windows PowerShell 5.1, STA.
$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSEdition -eq 'Core' -or [Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') {
    & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -STA -File $PSCommandPath
    return
}

#region REANE Trust Self-Verification & Anti-Tamper Guard
function Invoke-ReaneTrustSelfCheck {
    param([string]$ScriptFile)
    if ([string]::IsNullOrWhiteSpace($ScriptFile) -or (-not (Test-Path -LiteralPath $ScriptFile))) { return }
    $signerThumb = '42AE337126B66622E972AB9C1821848B9A90219A'
    $rootThumb   = '11E7E4087D771BE3FF4582C8E8045680A966ABDB'
    $aid         = 'VRF-SW-CM2026'
    $relUrl      = 'https://trust.reane.com.ua/releases.html?app=cleanmode'
    $offlineOnly = $true
    $actualSha   = (Get-FileHash -LiteralPath $ScriptFile -Algorithm SHA256).Hash.ToLowerInvariant()

    function Fail-ReaneSelf([string]$hdr, [string]$why) {
        Write-Host ""
        Write-Host "======================================================================" -ForegroundColor Red
        Write-Host "  [!] $hdr" -ForegroundColor Red
        Write-Host "======================================================================" -ForegroundColor Red
        Write-Host "  Файл:        $(Split-Path -Leaf $ScriptFile) ($aid)" -ForegroundColor Yellow
        Write-Host "  Причина:     $why" -ForegroundColor White
        Write-Host "  SHA-256:     $actualSha" -ForegroundColor Magenta
        Write-Host "  Если вы изменили открытый исходный код (MIT), хеш и подпись сняты." -ForegroundColor Gray
        Write-Host "  Официальный подписанный оригинал: $relUrl" -ForegroundColor Cyan
        Write-Host "======================================================================" -ForegroundColor Red
        try { Read-Host "Нажмите Enter для выхода" } catch {}
        exit 99
    }

    $sig = Get-AuthenticodeSignature -LiteralPath $ScriptFile
    if ($sig.Status -eq 'NotSigned') {
        Fail-ReaneSelf 'ОТСУТСТВУЕТ ЦИФРОВАЯ ПОДПИСЬ REANE TRUST!' 'Скрипт не подписан (Status: NotSigned). Возможно, файл был изменён или сохранён без блока подписи.'
    }
    if ($sig.Status -eq 'HashMismatch') {
        Fail-ReaneSelf 'ОБНАРУЖЕНА МОДИФИКАЦИЯ СКРИПТА (HashMismatch)!' 'Цифровая подпись Authenticode НАРУШЕНА — содержимое файла изменено и не соответствует официальному релизу REANE Trust.'
    }
    if ($null -eq $sig.SignerCertificate -or $sig.SignerCertificate.Thumbprint.ToUpperInvariant() -ne $signerThumb) {
        Fail-ReaneSelf 'НЕДОВЕРЕННАЯ ПОДПИСЬ!' 'Цифровая подпись не принадлежит REANE Official Release Signer.'
    }

    $hasRoot = $false
    foreach ($sp in @('Cert:\LocalMachine\Root', 'Cert:\CurrentUser\Root')) {
        try {
            if (Get-ChildItem -Path $sp -ErrorAction SilentlyContinue | Where-Object { $_.Thumbprint -eq $rootThumb }) { $hasRoot = $true; break }
        } catch {}
    }
    if ((-not $hasRoot) -or ($sig.Status -ne 'Valid')) {
        Write-Host ""
        Write-Host "[!] Подпись REANE Official Release Signer подтверждена, но на ПК не установлен REANE Ecosystem Trust Root CA." -ForegroundColor Yellow
        $ans = ''
        try { $ans = Read-Host "Установить корневой сертификат REANE Root CA сейчас? [Y/n] (Enter = Да)" } catch {}
        if ([string]::IsNullOrWhiteSpace($ans) -or $ans.Trim() -match '^(y|yes|д|да|т|так)$') {
            $cer = Join-Path (Split-Path -Parent $ScriptFile) 'REANE-Root-CA.cer'
            if ((-not (Test-Path -LiteralPath $cer)) -and (-not $offlineOnly)) {
                try {
                    $cer = Join-Path $env:TEMP 'REANE-Root-CA.cer'
                    try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}
                    Invoke-WebRequest -Uri 'https://trust.reane.com.ua/install/reane-root-ca.der' -OutFile $cer -UseBasicParsing -TimeoutSec 5
                } catch {}
            }
            if (Test-Path -LiteralPath $cer) {
                try {
                    $co = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($cer)
                    if ($co.Thumbprint.ToUpperInvariant() -eq $rootThumb) {
                        & certutil.exe -user -f -addstore Root $cer | Out-Null
                    }
                } catch {}
            }
        }
    }

    if (-not $offlineOnly) {
        try {
            try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}
            $res = Invoke-RestMethod -Uri ("https://trust.reane.com.ua/api/verification/ecosystem/software/verify?sha256=$actualSha&artifact_id=$aid") -Method Get -TimeoutSec 3 -ErrorAction Stop
            if (($null -ne $res.PSObject.Properties['status']) -and ($res.status -eq 'REVOKED')) {
                Fail-ReaneSelf 'РЕЛИЗ ОТОЗВАН (REVOKED)!' 'Данная версия отозвана службой безопасности REANE Trust.'
            }
            if (($null -ne $res.PSObject.Properties['verified']) -and (-not [bool]$res.verified)) {
                Fail-ReaneSelf 'ХЕШ НЕ СООТВЕТСТВУЕТ РЕЕСТРУ REANE TRUST!' 'Контрольная сумма файла не найдена среди официальных релизов (файл модифицирован).'
            }
        } catch {}
    }
}
Invoke-ReaneTrustSelfCheck -ScriptFile $PSCommandPath
#endregion

$source = @'
// Режим очистки 1.0. Только текущий интерактивный рабочий стол.
// Никаких записей клавиш, драйверов, прав администратора или постоянных настроек.
using System;
using System.IO;
using System.Text;
using System.Media;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using System.Collections.Generic;
using System.Threading;
using Timer = System.Windows.Forms.Timer;

namespace WipeTime {
internal enum Plan { Keys, ScreenOnly, Steps, Both }
internal enum Page { Setup, Prep, Keys, ScreenOnly, Both, Gap, Done, AudioPrompt, Audio }
internal static class Native {
    [DllImport("user32.dll")] internal static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll",SetLastError=true)] internal static extern IntPtr SetWindowsHookEx(int type, LowKeyboard cb, IntPtr module, uint tid);
    [DllImport("user32.dll",SetLastError=true)] internal static extern bool UnhookWindowsHookEx(IntPtr handle);
    [DllImport("user32.dll")] internal static extern IntPtr CallNextHookEx(IntPtr handle,int n,IntPtr msg,IntPtr data);
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode)] internal static extern IntPtr GetModuleHandle(string name);
    [DllImport("kernel32.dll")] internal static extern uint SetThreadExecutionState(uint state);
    [DllImport("user32.dll")] internal static extern bool SetProcessDpiAwarenessContext(IntPtr context);
    [DllImport("user32.dll")] internal static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] internal static extern bool CloseTouchInputHandle(IntPtr handle);
    [DllImport("user32.dll")] internal static extern bool CloseGestureInfoHandle(IntPtr handle);
    internal delegate IntPtr LowKeyboard(int n, IntPtr msg, IntPtr data);
    [StructLayout(LayoutKind.Sequential, Pack=4)] struct PropKey { public Guid fmt; public uint id; }
    [StructLayout(LayoutKind.Explicit,Size=24)] struct Variant {
        [FieldOffset(0)] public ushort type;
        [FieldOffset(8)] public short value;
    }
    [ComImport,Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"),InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IPropertyStore {
        [PreserveSig] int GetCount(out uint count);
        [PreserveSig] int GetAt(uint index,out PropKey key);
        [PreserveSig] int GetValue(ref PropKey key,out Variant value);
        [PreserveSig] int SetValue(ref PropKey key,ref Variant value);
        [PreserveSig] int Commit();
    }
    [DllImport("shell32.dll")] static extern int SHGetPropertyStoreForWindow(IntPtr wnd,ref Guid iid,[MarshalAs(UnmanagedType.Interface)] out IPropertyStore store);
    // Параметр относится только к полноэкранному окну программы.
    internal static void Edges(IntPtr hwnd,bool disable){
        IPropertyStore props=null;
        try{
            Guid iid=typeof(IPropertyStore).GUID;
            if(SHGetPropertyStoreForWindow(hwnd,ref iid,out props)!=0 || props==null)return;
            PropKey key=new PropKey{fmt=new Guid("32CE38B2-2C9A-41B1-9BC5-B3784394AA44"),id=2};
            Variant val=new Variant{type=11,value=(short)(disable?-1:0)};
            props.SetValue(ref key,ref val);
        } catch(Exception){} finally{if(props!=null)Marshal.ReleaseComObject(props);}
    }
    // Касание остаётся в нашем окне. Не отключаем HID, мышь или тачпад.
    internal static bool Shield(ref Message m){
        switch(m.Msg){
          case 0x0240: CloseTouchInputHandle(m.LParam);break; // WM_TOUCH
          case 0x0119: CloseGestureInfoHandle(m.LParam);break;
          case 0x02CC: m.Result=new IntPtr(0x00000001|0x00000008|0x00000010|0x00000100|0x00010000|0x00080000|0x00100000);return true;
          case 0x024B: m.Result=new IntPtr(3);return true; // WM_POINTERACTIVATE, PA_NOACTIVATE
          case 0x0245:case 0x0246:case 0x0247:case 0x0249:case 0x024A:
          case 0x024E:case 0x024F:case 0x0201:case 0x0202:case 0x0203:
          case 0x0204:case 0x0205:case 0x0206:case 0x0207:case 0x0208:
          case 0x0209:case 0x020A:case 0x020B:case 0x020C:case 0x020D:case 0x020E:case 0x007B:break;
          default:return false;
        }
        m.Result=IntPtr.Zero;return true;
    }
}

internal sealed class KeyGate : IDisposable {
    IntPtr hook=IntPtr.Zero, owner;
    Native.LowKeyboard proc;
    // Оставляем только время начала удержания Esc. Нет буфера или журнала нажатий.
    long esc=-1, expires;
    internal bool Lost {get;private set;}
    internal static long Now {get{return (long)(Stopwatch.GetTimestamp()*(1000.0/Stopwatch.Frequency));}}
    internal double EscapeHeld(long now){return esc<0?0:Math.Min(1.0,(now-esc)/1800.0);}
    internal bool Begin(IntPtr window,long end){
        Dispose(); Lost=false;owner=window;expires=end;esc=-1;
        if(Native.GetForegroundWindow()!=owner||end<=Now||end-Now>180100)return false;
        proc=Handler;
        hook=Native.SetWindowsHookEx(13,proc,Native.GetModuleHandle(null),0);
        return hook!=IntPtr.Zero;
    }
    IntPtr Handler(int n,IntPtr msg,IntPtr data){
        if(n<0||hook==IntPtr.Zero)return Native.CallNextHookEx(hook,n,msg,data);
        long now=Now;
        if(now>=expires||Lost||Native.GetForegroundWindow()!=owner){
            Lost=true;
            return Native.CallNextHookEx(hook,n,msg,data);
        }
        // Только аппаратная клавиша выхода имеет специальное значение.
        if(Marshal.ReadInt32(data)==27){
            if(msg.ToInt32()==0x101||msg.ToInt32()==0x105)esc=-1;
            else if(esc<0)esc=now;
        }
        return new IntPtr(1);
    }
    public void Dispose(){
        IntPtr token=hook;hook=IntPtr.Zero;
        if(token!=IntPtr.Zero)Native.UnhookWindowsHookEx(token);
        esc=-1;expires=0;owner=IntPtr.Zero;
    }
}
internal static class Tone {
    // Короткий слышимый свип. Никакого изменения громкости Windows.
    internal static byte[] Build(){
        const int sr=44100, seconds=5, n=sr*seconds;
        using(MemoryStream mem=new MemoryStream())
        using(BinaryWriter w=new BinaryWriter(mem)){
            w.Write(Encoding.ASCII.GetBytes("RIFF"));w.Write(36+n*2);
            w.Write(Encoding.ASCII.GetBytes("WAVEfmt "));w.Write(16);w.Write((short)1);
            w.Write((short)1);w.Write(sr);w.Write(sr*2);w.Write((short)2);w.Write((short)16);
            w.Write(Encoding.ASCII.GetBytes("data"));w.Write(n*2);
            double phase=0;
            for(int i=0;i<n;i++){
                double t=i/(double)sr;
                double hz=450-170*Math.Cos(2*Math.PI*t/2.5);
                phase+=2*Math.PI*hz/sr;
                double fade=Math.Min(1,Math.Min(i,n-1-i)/(.22*sr));
                w.Write((short)(Math.Sin(phase)*1500*(0.5-0.5*Math.Cos(Math.PI*fade))));
            }
            w.Flush();return mem.ToArray();
        }
    }
}
internal sealed class SpareScreen : Form {
    protected override bool ShowWithoutActivation {get{return true;}}
    protected override CreateParams CreateParams {get{CreateParams p=base.CreateParams;p.ExStyle|=0x08000000|0x80;return p;}}
    internal SpareScreen(Rectangle bounds){
        AutoScaleMode=AutoScaleMode.None;StartPosition=FormStartPosition.Manual;FormBorderStyle=FormBorderStyle.None;
        ShowInTaskbar=false;TopMost=true;BackColor=Color.FromArgb(8,19,30);Bounds=bounds;
    }
    protected override void WndProc(ref Message m){
        if(m.Msg==0x21){m.Result=new IntPtr(3);return;}
        if(!Native.Shield(ref m))base.WndProc(ref m);
    }
}


internal sealed class Cleaner : Form {
    const int CW=924, CH=596;
    readonly Timer ticker=new Timer();
    readonly KeyGate keys=new KeyGate();
    readonly List<SpareScreen> shades=new List<SpareScreen>();
    readonly List<Hit> targets=new List<Hit>();
    readonly int[] lengths={30,60,90,120,150,180};
    Plan plan=Plan.Steps;
    Page page=Page.Setup;
    int choice=0;
    bool offerAudio=true, dry, bright, full, closing, changing, finishing;
    long begin, end, acceptAfter;
    Rectangle before;
    IntPtr activeHandle;
    MemoryStream wav;
    SoundPlayer player;
    string notice="";
    int hot=-1,down=-1,tab=-1;
    float scale=1,ox,oy;
    internal Cleaner(){
        SetStyle(ControlStyles.AllPaintingInWmPaint|ControlStyles.UserPaint|ControlStyles.OptimizedDoubleBuffer|ControlStyles.ResizeRedraw,true);
        AutoScaleMode=AutoScaleMode.None; Font=new Font("Segoe UI",10);
        Text="Режим очистки";StartPosition=FormStartPosition.CenterScreen;
        FormBorderStyle=FormBorderStyle.FixedSingle;MaximizeBox=false;MinimizeBox=true;
        KeyPreview=true;BackColor=Paper;Icon=LogoIcon();
        Rectangle wa=Screen.PrimaryScreen.WorkingArea;
        float dpi=1;using(Graphics g=Graphics.FromHwnd(IntPtr.Zero)){dpi=g.DpiX/96f;}
        float k=Math.Min(Math.Max(1f,dpi), Math.Min((wa.Width-36f)/CW,(wa.Height-54f)/CH));
        ClientSize=new Size((int)(CW*k),(int)(CH*k));
        ticker.Interval=35;ticker.Tick+=OnTick;
        Shown+=delegate{Invalidate();};
    }
    bool Shielded {get{return page==Page.ScreenOnly||page==Page.Both||page==Page.Gap;}}
    bool Keyboard {get{return page==Page.Keys||page==Page.Both;}}
    int Seconds {get{return lengths[choice];}}
    static string Clock(int seconds){return (seconds/60).ToString("00")+":"+(seconds%60).ToString("00");}
    static string Duration(int seconds){return seconds==30?"30 сек":((seconds/60)+" мин"+((seconds%60)>0?" 30 сек":""));}
    void PageTo(Page next,int sec){
        page=next;hot=down=tab=-1;Cursor=Cursors.Default;targets.Clear();
        begin=KeyGate.Now;end=begin+sec*1000L;
        acceptAfter=begin+250;
        if(sec>0)ticker.Start();else ticker.Stop();
        Invalidate();
    }
    void EnterFull(){
        if(changing||full||page!=Page.Setup)return;
        changing=true;
        try{
            notice="";bright=false;
            before=Bounds;
            Screen monitor=Screen.FromControl(this);
            full=true;PageTo(Page.Prep,3);
            FormBorderStyle=FormBorderStyle.None;
            WindowState=FormWindowState.Normal;TopMost=true;
            Bounds=monitor.Bounds;
            activeHandle=Handle;
            foreach(Screen s in Screen.AllScreens) if(s.DeviceName!=monitor.DeviceName){
                SpareScreen shade=new SpareScreen(s.Bounds);shades.Add(shade);shade.Show();Native.Edges(shade.Handle,true);
            }
            BringToFront();Activate();Focus();
            Native.Edges(Handle,true);
            Native.SetThreadExecutionState(0x80000003);
        } catch(Exception){
            Finish(false,"Не удалось открыть защитное окно. Ввод свободен.");
        } finally{changing=false;}
    }
    void Stage(Page next){
        keys.Dispose();
        if(Native.GetForegroundWindow()!=activeHandle||!full){Finish(false,"Проверка фокуса не пройдена. Запустите ещё раз.");return;}
        PageTo(next,Seconds);
        if(Keyboard&&!keys.Begin(activeHandle,end)){
            Finish(false,"Блокировка клавиш недоступна. Очистка отменена.");
        }
    }
    void LeaveFull(){
        keys.Dispose();
        if(!full)return;
        full=false;changing=true;
        try{
            Native.SetThreadExecutionState(0x80000000);
            Native.Edges(activeHandle,false);
            foreach(SpareScreen s in shades){s.Dispose();}
            shades.Clear();
            if(!closing){
                TopMost=false;FormBorderStyle=FormBorderStyle.FixedSingle;
                Bounds=before;
                if(!Screen.FromControl(this).WorkingArea.IntersectsWith(Bounds))CenterToScreen();
            }
        }finally{changing=false;activeHandle=IntPtr.Zero;}
    }
    void Finish(bool completed,string reason){
        if(finishing||closing)return;
        finishing=true;
        try{
            ticker.Stop();keys.Dispose();StopTone();LeaveFull();
            dry=false;notice=reason;
            PageTo(completed?(offerAudio?Page.AudioPrompt:Page.Done):Page.Setup,0);
            acceptAfter=KeyGate.Now+700;
        }finally{finishing=false;}
    }
    void StartTone(){
        if(page!=Page.AudioPrompt||!dry||player!=null)return;
        try{
            wav=new MemoryStream(Tone.Build(),false);
            player=new SoundPlayer(wav);player.Load();
            PageTo(Page.Audio,5);
            player.Play();
        }catch(Exception){StopTone();notice="Звуковое устройство недоступно.";PageTo(Page.Setup,0);}
    }
    void StopTone(){
        if(player!=null){try{player.Stop();player.Dispose();}catch{}player=null;}
        if(wav!=null){wav.Dispose();wav=null;}
    }
    void SilentHome(string msg){StopTone();dry=false;notice=msg;PageTo(Page.Setup,0);}
    void OnTick(object sender,EventArgs args){
        if(changing||closing||finishing)return;
        long now=KeyGate.Now;
        if(full){
            if(Native.GetForegroundWindow()!=activeHandle||WindowState==FormWindowState.Minimized){
                Finish(false,"Режим остановлен при смене окна. Ввод свободен.");return;
            }
            if(Keyboard&&keys.EscapeHeld(now)>=1){Finish(false,"Остановлено по Esc. Ввод свободен.");return;}
            if(Keyboard&&keys.Lost&&now<end){Finish(false,"Ввод снова доступен. Запустите режим заново.");return;}
        }
        if(now>=end){
            switch(page){
             case Page.Prep: Stage(plan==Plan.Both?Page.Both:plan==Plan.ScreenOnly?Page.ScreenOnly:Page.Keys);break;
             case Page.Keys:
                keys.Dispose();
                if(plan==Plan.Steps)PageTo(Page.Gap,3);else Finish(true,"");break;
             case Page.Gap:Stage(Page.ScreenOnly);break;
             case Page.ScreenOnly:case Page.Both: Finish(true,"");break;
             case Page.Audio:StopTone();notice="Проверка звука завершена.";PageTo(Page.Done,0);break;
            }
        }
        Invalidate();
    }
    protected override void OnDeactivate(EventArgs e){
        base.OnDeactivate(e);
        if(changing||closing||finishing)return;
        if(full){keys.Dispose();Finish(false,"Режим остановлен при смене окна. Ввод свободен.");}
        else if(page==Page.Audio)SilentHome("Тест остановлен при смене окна.");
        else if(page==Page.AudioPrompt){dry=false;Invalidate();}
    }
    protected override void OnFormClosing(FormClosingEventArgs e){
        closing=true;ticker.Stop();keys.Dispose();StopTone();LeaveFull();base.OnFormClosing(e);
    }
    protected override void Dispose(bool disposing){
        if(disposing){
            closing=true;ticker.Dispose();keys.Dispose();StopTone();LeaveFull();
        }
        base.Dispose(disposing);
    }
    protected override void WndProc(ref Message m){
        if(full&&!changing&&!closing&&(m.Msg==0x7E||(m.Msg==0x218&&m.WParam.ToInt64()==4))){
            keys.Dispose();
            BeginInvoke((Action)delegate{if(full)Finish(false,"Изменилось состояние дисплея. Ввод свободен.");});
        }
        if(full&&Shielded&&Native.Shield(ref m))return;
        base.WndProc(ref m);
    }
    void HitAction(int id){
        if(id<0||KeyGate.Now<acceptAfter||Shielded)return;
        if(page==Page.Setup){
            if(id<4){
                plan=(Plan)id;offerAudio=plan==Plan.Steps;
                notice="";
            }else if(id>=10&&id<16){choice=id-10;notice="";}
            else if(id==20){offerAudio=!offerAudio;notice="";}
            else if(id==21){dry=false;notice="";PageTo(Page.AudioPrompt,0);}
            else if(id==22)EnterFull();
        }else if(page==Page.Prep||page==Page.Keys){
            if(id==30)Finish(false,"Остановлено. Ввод снова доступен.");
        }else if(page==Page.AudioPrompt){
            if(id==40)dry=!dry;
            if(id==41)StartTone();
            if(id==42)SilentHome("");
        }else if(page==Page.Audio&&id==43)SilentHome("Проверка звука остановлена.");
        else if(page==Page.Done&&id==44)SilentHome("");
        Invalidate();
    }
    int Find(Point p){
        if(Shielded||scale<=0)return -1;
        foreach(Hit t in targets)if(t.R.Contains((p.X-ox)/scale,(p.Y-oy)/scale))return t.Id;
        return -1;
    }
    protected override void OnMouseMove(MouseEventArgs e){
        int next=Find(e.Location);
        if(next!=hot){hot=next;Cursor=hot>=0?Cursors.Hand:Cursors.Default;Invalidate();}
        base.OnMouseMove(e);
    }
    protected override void OnMouseLeave(EventArgs e){hot=-1;Invalidate();base.OnMouseLeave(e);}
    protected override void OnMouseDown(MouseEventArgs e){
        if(e.Button==MouseButtons.Left&&KeyGate.Now>=acceptAfter){down=Find(e.Location);tab=-1;Invalidate();}
        base.OnMouseDown(e);
    }
    protected override void OnMouseUp(MouseEventArgs e){
        int id=down;down=-1;base.OnMouseUp(e);
        if(e.Button==MouseButtons.Left&&id==Find(e.Location))HitAction(id);
    }
    protected override bool ProcessCmdKey(ref Message msg, Keys data){
        Keys k=data&Keys.KeyCode;
        if(Keyboard)return true;
        bool repeat=(msg.LParam.ToInt64()&0x40000000L)!=0;
        if(k==Keys.Escape){
            if(!repeat){
                if(full)Finish(false,"Остановлено. Ввод снова доступен.");
                else if(page!=Page.Setup)SilentHome("");
                else if(KeyGate.Now>=acceptAfter)Close();
            }
            return true;
        }
        if(full){
            if(page==Page.ScreenOnly&&k==Keys.Space&&!repeat){bright=!bright;Invalidate();return true;}
            return base.ProcessCmdKey(ref msg,data);
        }
        if(k==Keys.Tab||k==Keys.Left||k==Keys.Right||k==Keys.Up||k==Keys.Down){
            if(targets.Count>0){
                int pos=targets.FindIndex(delegate(Hit h){return h.Id==tab;});
                int step=((data&Keys.Shift)!=0||k==Keys.Left||k==Keys.Up)?-1:1;
                if(pos<0&&step<0)pos=0;
                tab=targets[(pos+step+targets.Count)%targets.Count].Id;
                Invalidate();
            }
            return true;
        }
        if((k==Keys.Enter||k==Keys.Space)&&tab>=0){
            if(!repeat)HitAction(tab);return true;
        }
        return base.ProcessCmdKey(ref msg,data);
    }


    sealed class Hit {internal int Id;internal RectangleF R;internal Hit(int i,RectangleF r){Id=i;R=r;}}
    static Color C(string value){return ColorTranslator.FromHtml("#"+value);}
    static readonly Color Ink=C("122B40"),Muted=C("506579"),Paper=C("F3F6F9"),Line=C("D8E3EA"),Teal=C("00796F"),Mint=C("46E1C5"),Pale=C("E2F8F3"),Night=C("0B1D2D"),White=Color.White;
    static GraphicsPath Round(RectangleF r,float k){
        GraphicsPath p=new GraphicsPath();
        float a=Math.Min(Math.Min(r.Width,r.Height),k*2);
        p.AddArc(r.Left,r.Top,a,a,180,90);p.AddArc(r.Right-a,r.Top,a,a,270,90);
        p.AddArc(r.Right-a,r.Bottom-a,a,a,0,90);p.AddArc(r.Left,r.Bottom-a,a,a,90,90);p.CloseFigure();return p;
    }
    static void Card(Graphics g,RectangleF r,float k,Color fill,Color edge,float width){
        using(GraphicsPath path=Round(r,k)){
            using(Brush b=new SolidBrush(fill))g.FillPath(b,path);
            if(width>0)using(Pen pen=new Pen(edge,width))g.DrawPath(pen,path);
        }
    }
    static void Box(Graphics g,float x,float y,float w,float h,float k,Color fill){
        Card(g,new RectangleF(x,y,w,h),k,fill,fill,0);
    }
    static void Label(Graphics g,string value,float x,float y,float w,float h,float px,Color color,bool bold,bool center){
        using(Font f=new Font("Segoe UI",px,bold?FontStyle.Bold:FontStyle.Regular,GraphicsUnit.Pixel))
        using(Brush brush=new SolidBrush(color))
        using(StringFormat format=new StringFormat(StringFormat.GenericTypographic)){
            format.Alignment=center?StringAlignment.Center:StringAlignment.Near;format.LineAlignment=StringAlignment.Center;
            format.FormatFlags|=StringFormatFlags.NoWrap;format.Trimming=StringTrimming.EllipsisCharacter;
            g.DrawString(value,f,brush,new RectangleF(x,y,w,h),format);
        }
    }
    static void L(Graphics g,string msg,float x,float y,float w,float h,float px,Color ink,bool b){Label(g,msg,x,y,w,h,px,ink,b,false);}
    static void Mid(Graphics g,string msg,float x,float y,float w,float h,float px,Color ink,bool b){Label(g,msg,x,y,w,h,px,ink,b,true);}
    static Pen Stroke(Color c,float w){Pen p=new Pen(c,w);p.StartCap=p.EndCap=LineCap.Round;p.LineJoin=LineJoin.Round;return p;}
    static void Star(Graphics g,float x,float y,float size,Color color){
        PointF[] v=new PointF[8];for(int i=0;i<8;i++){double a=i*Math.PI/4;float r=i%2==0?size:size*.30f;v[i]=new PointF(x+(float)Math.Cos(a)*r,y+(float)Math.Sin(a)*r);}
        using(Brush b=new SolidBrush(color))g.FillPolygon(b,v);
    }
    static void Mark(Graphics g,float x,float y,Color ink){
        using(Pen p=Stroke(ink,2.4f)){g.DrawLines(p,new[]{new PointF(x,y),new PointF(x+4,y+4),new PointF(x+11,y-4)});}
    }
    static void Glyph(Graphics g, int id,float x,float y,Color ink){
        GraphicsState st=g.Save();g.TranslateTransform(x,y);
        using(Pen p=Stroke(ink,1.9f)){
            if(id==0||id==3){
                int py=id==3?15:7;
                if(id==3){
                    Card(g,new RectangleF(4,1,24,16),3,Color.Transparent,ink,1.8f);
                    Star(g,21,6,3,ink);
                }
                Card(g,new RectangleF(1,py,30,id==3?12:17),3,id==3?Pale:Color.Transparent,ink,1.8f);
                for(int j=0;j<(id==3?1:2);j++)for(int i=0;i<5;i++)g.DrawLine(p,6+i*5,py+4+j*4,6.6f+i*5,py+4+j*4);
                g.DrawLine(p,10,py+(id==3?8:13),22,py+(id==3?8:13));
            }else if(id==1){
                Card(g,new RectangleF(2,2,28,21),3,Color.Transparent,ink,1.8f);
                g.DrawLine(p,16,23,16,27);g.DrawLine(p,10,27,22,27);
                Star(g,20,10,6,ink);Star(g,10,15,3,ink);
            }else if(id==2){
                g.DrawLine(p,3,8,27,8);g.DrawLines(p,new[]{new Point(21,2),new Point(28,8),new Point(21,14)});
                g.DrawLine(p,5,21,29,21);g.DrawLines(p,new[]{new Point(11,15),new Point(4,21),new Point(11,27)});
            }else if(id==4){
                g.DrawPolygon(p,new[]{new Point(3,10),new Point(9,10),new Point(16,4),new Point(16,26),new Point(9,20),new Point(3,20)});
                g.DrawArc(p,11,8,13,14,-53,106);g.DrawArc(p,8,3,22,24,-47,94);
            }
        }
        g.Restore(st);
    }
    [DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr h);
    static Icon LogoIcon(){
        using(Bitmap bitmap=new Bitmap(64,64)){
            using(Graphics g=Graphics.FromImage(bitmap)){
                g.SmoothingMode=SmoothingMode.AntiAlias;Box(g,1,1,62,62,16,Ink);
                Star(g,27,36,23,Mint);Star(g,48,15,11,White);
            }
            IntPtr token=bitmap.GetHicon();
            try{using(Icon icon=Icon.FromHandle(token))return (Icon)icon.Clone();}finally{DestroyIcon(token);}
        }
    }
    void Register(Graphics g,int id,RectangleF r){
        targets.Add(new Hit(id,r));
        if(tab==id){r.Inflate(3,3);Card(g,r,13,Color.Transparent,C("3F99E5"),2);}
    }
    void Button(Graphics g,int id,float x,float y,float w,float h,string title,Color bg,Color fg,bool enabled){
        RectangleF r=new RectangleF(x,y,w,h);
        Color fill=enabled?bg:C("DBE4EA");
        if(enabled&&hot==id)fill=down==id?ControlPaint.Dark(bg,.07f):ControlPaint.Light(bg,.13f);
        Card(g,r,12,fill,fill,0);
        float shift=id==21?28:0;
        Mid(g,title,x+6+shift,y-1,w-12-shift,h,16,enabled?fg:C("728393"),true);
        if(enabled)Register(g,id,r);
    }
    void Checkbox(Graphics g,int id,float x,float y,float w,bool value,string caption){
        RectangleF r=new RectangleF(x-5,y-6,w,35);
        Card(g,new RectangleF(x,y,21,21),6,value?Teal:White,hot==id?Teal:value?Teal:C("9EB2C1"),1.4f);
        if(value)Mark(g,x+5,y+10,White);
        L(g,caption,x+32,y-4,w-37,28,15,Ink,true);Register(g,id,r);
    }
    static void Art(Graphics g){
        GraphicsState state=g.Save();
        g.SetClip(new Rectangle(0,0,CW,121));
        g.TranslateTransform(655,2);
        using(Brush b=new SolidBrush(C("193D55")))g.FillEllipse(b,37,-135,328,328);
        using(Pen p=Stroke(C("28546A"),1.6f)){g.DrawEllipse(p,-1,-50,290,215);g.DrawEllipse(p,14,-38,262,190);}
        g.TranslateTransform(120,58);g.RotateTransform(-7);g.TranslateTransform(-120,-58);
        Card(g,new RectangleF(65,13,133,78),9,C("0B243C"),C("83DBC9"),2);
        using(GraphicsPath path=Round(new RectangleF(71,19,121,66),5))
        using(Brush b=new LinearGradientBrush(new Point(72,20),new Point(184,87),C("246E7B"),C("12384C")))g.FillPath(b,path);
        using(Brush b=new SolidBrush(C("68D2C4")))g.FillPolygon(b,new[]{new Point(64,90),new Point(198,90),new Point(221,105),new Point(41,105)});
        using(Brush b=new SolidBrush(C("204A60")))g.FillPolygon(b,new[]{new Point(72,93),new Point(190,93),new Point(198,98),new Point(63,98)});
        Box(g,41,104,180,5,3,C("B9F5E9"));
        Star(g,125,54,23,Mint);Star(g,157,36,9,White);Star(g,99,66,7,White);
        Star(g,210,26,13,Mint);Star(g,225,47,5,White);Star(g,41,55,7,Mint);
        g.Restore(state);
    }
    void Home(Graphics g){
        using(Brush b=new SolidBrush(Ink))g.FillRectangle(b,0,0,CW,121);
        Art(g);
        L(g,"Режим очистки",33,17,580,52,35,White,true);
        L(g,"Защита от случайных нажатий с автоматическим отключением",36,70,614,28,16,C("C7DEEA"),false);
        L(g,"Что будете протирать?",34,138,700,34,21,Ink,true);
        string[] labels={"Клавиатура","Экран","По очереди","Вместе"};
        string[] details={"Касания работают","Клавиши работают","Клавиши → экран","Клавиши и экран"};
        for(int i=0;i<4;i++){
            int x=34+i*217;bool chosen=(int)plan==i;
            RectangleF r=new RectangleF(x,184,205,116);
            Card(g,r,15,chosen?Pale:White,chosen?Teal:hot==i?C("70BCAE"):Line,chosen?2:1.3f);
            Glyph(g,i,x+16,199,chosen?Teal:Ink);
            if(chosen){Box(g,x+164,199,24,24,12,Teal);Mark(g,x+170,211,White);}
            else Card(g,new RectangleF(x+166,200,20,20),10,White,C("C6D5E0"),1.5f);
            L(g,labels[i],x+16,233,178,28,19,chosen?Teal:Ink,true);
            L(g,details[i],x+16,261,175,25,14.4f,Muted,false);
            Register(g,i,r);
        }
        L(g,plan==Plan.Steps?"Время каждого этапа":"Время очистки",34,315,470,34,20,Ink,true);
        string duration=plan==Plan.Steps?"Два этапа и пауза 3 сек  ·  "+Clock(Seconds*2+3):"Автовыход через "+Clock(Seconds);
        Label(g,duration,500,318,390,29,14,Muted,false,true);
        for(int i=0;i<6;i++){
            int x=34+i*144;int id=10+i;bool sel=i==choice;
            RectangleF r=new RectangleF(x,359,135,44);
            Card(g,r,11,sel?Ink:White,sel?Ink:hot==id?Teal:Line,1.25f);
            Mid(g,Duration(lengths[i]),x+2,358,131,44,15.4f,sel?White:Ink,true);
            Register(g,id,r);
        }
        Card(g,new RectangleF(34,422,856,82),14,White,Line,1.2f);
        Checkbox(g,20,54,439,632,offerAudio,"Предложить проверку динамиков после очистки");
        L(g,"Звук 5 секунд, только по подтверждению. Если попала жидкость, не включайте.",54,468,641,25,13.4f,Muted,false);
        Button(g,21,699,441,173,44,"Тест звука",C("EAF1F6"),Ink,true);
        Glyph(g,4,711,448,Teal);
        if(notice==""){
            L(g,"Для сухой салфетки. Не нажимайте кнопку питания.",34,525,557,23,14,Ink,true);
            L(g,"Удерживайте Esc 2 секунды, чтобы выйти досрочно.",34,548,557,24,14,Muted,false);
        }else L(g,notice,34,526,560,40,15,Teal,true);
        Button(g,22,614,522,276,54,"Начать очистку    →",Teal,White,true);
    }
    void Countdown(Graphics g){
        bool light=bright&&page==Page.ScreenOnly;
        Color text=light?Ink:White, sub=light?Muted:C("B3CBDA"),accent=light?Teal:Mint;
        bool prep=page==Page.Prep, gap=page==Page.Gap;
        string badge=prep?"ПОДГОТОВКА":gap?"СМЕНА ЭТАПА":plan==Plan.Steps?(page==Page.Keys?"ЭТАП  1  /  2":"ЭТАП  2  /  2"):"ОЧИСТКА";
        Mid(g,badge,0,21,CW,30,15,accent,true);
        string title=prep?"Приготовьтесь к очистке":gap?"Теперь протрите экран":page==Page.Keys?"Клавиатура защищена":page==Page.Both?"Клавиши и экран защищены":"Касания не проходят";
        string info=prep?"Дождитесь включения защиты":gap?"Клавиатура уже доступна. Касания игнорируются.":page==Page.Keys?"Экран реагирует на касания. Избегайте кнопки питания.":page==Page.Both?"Обычные клавиши и касания игнорируются.":"Клавиатура работает. Пробел меняет цвет фона.";
        Mid(g,title,0,57,CW,53,35,text,true);
        Mid(g,info,8,112,CW-16,34,18,sub,false);
        long now=KeyGate.Now,remain=Math.Max(0,end-now);
        float left=Math.Min(1f,remain/(float)Math.Max(1L,end-begin));
        const int diameter=242,x=(CW-diameter)/2,y=175;
        using(Pen p=Stroke(light?C("CBDDE1"):C("1D3D51"),10))g.DrawEllipse(p,x,y,diameter,diameter);
        if(left>0.0001f)using(Pen p=Stroke(accent,10))g.DrawArc(p,x,y,diameter,diameter,-90,359.995f*left);
        int sec=(int)((remain+999)/1000);
        Mid(g,prep||gap?sec.ToString():Clock(sec),0,239,CW,89,prep||gap?76:60,text,true);
        Mid(g,prep||gap?"секунды":"осталось",0,324,CW,29,17,sub,false);
        string hint=Keyboard?"Удерживайте Esc 2 секунды для выхода":"Esc  ·  завершить досрочно";
        double held=keys.EscapeHeld(now);
        if(Keyboard&&held>0){hint="Держите Esc для выхода…";Box(g,335,490,254,5,3,C("315068"));Box(g,335,490,(float)Math.Max(2,254*held),5,3,accent);}
        Mid(g,hint,0,445,CW,38,19,text,true);
        if(page==Page.Keys||prep)Button(g,30,337,512,250,51,"Завершить",C("23465C"),White,true);
        else if(page==Page.ScreenOnly||page==Page.Both)Mid(g,"Защита действует, пока это окно активно",0,512,CW,34,15,sub,false);
    }
    void Extra(Graphics g){
        bool prompt=page==Page.AudioPrompt,play=page==Page.Audio;
        Card(g,new RectangleF(70,46,784,504),24,White,Line,1.3f);
        Box(g,424,82,76,76,38,Pale);
        if(prompt||play){GraphicsState s=g.Save();g.TranslateTransform(436,95);g.ScaleTransform(1.63f,1.63f);Glyph(g,4,0,0,Teal);g.Restore(s);}
        else{GraphicsState s=g.Save();g.TranslateTransform(443,120);g.ScaleTransform(3.2f,3.2f);Mark(g,0,0,Teal);g.Restore(s);}
        if(prompt){
            Mid(g,"Проверка динамиков",20,174,884,52,32,Ink,true);
            Mid(g,"Тихий слышимый тон на 5 секунд. Это тест, он не удаляет жидкость.",50,234,824,33,17,Muted,false);
            Mid(g,"Снимите наушники и выберите небольшую громкость Windows.",45,270,834,30,16,Muted,false);
            Box(g,122,319,680,51,12,C("FFF3DA"));
            Mid(g,"Если внутрь попала жидкость, выключите ноутбук и отключите зарядку.",124,319,676,50,15,C("754818"),true);
            Checkbox(g,40,179,401,618,dry,"Динамики сухие, наушники сняты, громкость проверена");
            Button(g,42,188,462,210,52,"Пропустить",C("E8EFF5"),Ink,true);
            Button(g,41,413,462,318,52,"Воспроизвести 5 секунд",Teal,White,dry);
        }else if(play){
            Mid(g,"Тест звука",0,187,CW,50,34,Ink,true);
            long now=KeyGate.Now;
            for(int i=-18;i<=18;i++){
                double ht=10+Math.Abs(Math.Cos(i*.4-(now-begin)/220.0))*(67-2*Math.Abs(i));
                Box(g,CW/2+i*11-3,305-(float)ht/2,6,(float)ht,3,Teal);
            }
            Mid(g,"Осталось "+Math.Max(0,(end-now+999)/1000)+" сек   ·   Esc — остановить",0,361,CW,42,18,Muted,false);
            Button(g,43,330,444,264,52,"Остановить звук",Ink,White,true);
        }else{
            Mid(g,"Готово",0,189,CW,54,38,Ink,true);
            Mid(g,notice!=""?notice:"Таймер завершён. Защита ввода снята.",14,257,CW-28,44,21,Ink,false);
            Mid(g,"Клавиатура и сенсорный экран доступны.",14,306,CW-28,35,17,Muted,false);
            Button(g,44,330,421,264,54,"К выбору режима",Teal,White,true);
        }
    }
    void Draw(Graphics g,int w,int h){
        g.SmoothingMode=SmoothingMode.AntiAlias;g.TextRenderingHint=TextRenderingHint.AntiAliasGridFit;
        g.Clear(full?(bright&&page==Page.ScreenOnly?C("F9FCFF"):Night):Paper);
        scale=Math.Max(.01f,Math.Min(w/(float)CW,h/(float)CH));
        ox=(w-CW*scale)/2;oy=(h-CH*scale)/2;
        g.TranslateTransform(ox,oy);g.ScaleTransform(scale,scale);targets.Clear();
        if(page==Page.Setup)Home(g);else if(full)Countdown(g);else Extra(g);
    }
    protected override void OnPaint(PaintEventArgs e){Draw(e.Graphics,ClientSize.Width,ClientSize.Height);}
    protected override void OnPaintBackground(PaintEventArgs e){}
}
public static class Program {
    [STAThread] public static void Main(){
        try{Native.SetProcessDpiAwarenessContext(new IntPtr(-4));}catch{try{Native.SetProcessDPIAware();}catch{}}
        bool created;
        using(Mutex guard=new Mutex(true,@"Local\WipeTime_1_2FD8135C",out created)){
            if(!created)return;
            Cleaner form=null;
            try{
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.SetUnhandledExceptionMode(UnhandledExceptionMode.ThrowException);
                form=new Cleaner();
                Application.Run(form);
            }catch(Exception err){
                if(form!=null)form.Dispose();
                MessageBox.Show("Режим остановлен. "+err.Message,"Режим очистки",MessageBoxButtons.OK,MessageBoxIcon.Information);
            }finally{
                if(form!=null&&!form.IsDisposed)form.Dispose();
                guard.ReleaseMutex();
            }
        }
    }
}
}


'@
if (-not ('WipeTime.Program' -as [type])) {
    Add-Type -TypeDefinition $source -Language CSharp -ReferencedAssemblies 'System.dll','System.Drawing.dll','System.Windows.Forms.dll'
}
[WipeTime.Program]::Main()

# SIG # Begin signature block
# MIIZtAYJKoZIhvcNAQcCoIIZpTCCGaECAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCCKqTp76C2YGh7o
# geGCFvXMKibkfQG5zSn2Tlp0r2PbfKCCClAwggSiMIICiqADAgECAhR0IShiXLNp
# 5sbLQLvKxXosNcAvfDANBgkqhkiG9w0BAQsFADBrMQswCQYDVQQGEwJVQTEWMBQG
# A1UECgwNUkVBTkUgTmV0d29yazEcMBoGA1UECwwTUkVBTkUgVHJ1c3QgTmV0d29y
# azEmMCQGA1UEAwwdUkVBTkUgRWNvc3lzdGVtIFRydXN0IFJvb3QgQ0EwHhcNMjYx
# MDI0MTE0OTE1WhcNMzExMDIzMTE1NDE1WjB0MQswCQYDVQQGEwJVQTEWMBQGA1UE
# CgwNUkVBTkUgTmV0d29yazElMCMGA1UECwwcUkVBTkUgQ29kZSBTaWduaW5nIEF1
# dGhvcml0eTEmMCQGA1UEAwwdUkVBTkUgT2ZmaWNpYWwgUmVsZWFzZSBTaWduZXIw
# ggEiMA0GCSqGSIb3DQEBAQUAA4IBDwAwggEKAoIBAQC8yenxQuDJaHepA/Vh2IQK
# 8c9H5/2xnevFMyWPZQUGvHzgs5tMSSXujgD/pLy5+8m2omTiRG9glcRZvrDJJ/28
# qr5TuBVwlagw4p6gdGaDM1GKR6c4nkn7FOLFbuHAc/2LTb7f0tDAH78hK6vBToRi
# FnnG6BiAp02MvhtfKw9fwlJOFyn9L62UcqeEhquHn0XPjx3HDgCJpifAAtfIZnZm
# 6bJTzof2/OzjDQ4Nbpfmdg6iCWkxvYB76zW3yVBbEBThH9KiS7xX1nlKLog+NnQH
# Mc1sf+4yKUAXE+TaceJqo872VtNv1yRR35Zi5S4FiI+BdQpKRVDcFlykMboJ/sAB
# AgMBAAGjNTAzMA4GA1UdDwEB/wQEAwIHgDATBgNVHSUEDDAKBggrBgEFBQcDAzAM
# BgNVHRMBAf8EAjAAMA0GCSqGSIb3DQEBCwUAA4ICAQDFh++dsEFHtQYCqf24gFOR
# lViP+uIsrGEbB/3Gi8lJI5qhH/dRJwfLbYiHkLeedaBXz7RvdLZCO2L6r5PY9lP4
# KNk8guEun7tNPvGTlWADQwyvkS4UxozQBixSVkFj6+tMpY3XH58nFJbqq0O/WvyQ
# DJfHuDqsdI0WlaH7hPX+iPn860DG55Gts9HmYS2XTcGXK/Q5OdqBKwrMG4bDcr+1
# xWz4/bU8AMPxo1E6WmxUBZ6/NQzBtbTaz0vy3INc5SQdzevL8MREHkqY1uBOb9i5
# r4iVRW9takJFUnxkw7GItKg4d2Zc5MFqXDsTXPH++/tPWcFvMhhNoscCiNxd05nx
# YbtfMK7OgG/DaBup3xqRBiHTKNS3gWRIsfo+8nELtXc7rLMynrNmATjVIRJPQOfn
# XsWK9EQKCl3pA9rx+m+V+PgcamgFD7my+cGGbH3zJpe60RNB2Y9wysVK+a5Ntybw
# oBwd8JBhRKO2Qg/dZYSnzY2wPpob8VH5wUX84AOv6DcqcEZyRloYb8ZK432oL+fh
# k7+0mzKEYMytl/Siji5CNNOdBNwUdtajUVd2khMAfTBeBfR5F0jqniMwk99N3eA1
# pPCJmz8sI7yPotEAPEAPt5Tw6yIQuoreZntG2Og8Sr9mNB39eZzqrncycIiPcQI1
# EXuv5xUpA6ceaapdn4FRwTCCBaYwggOOoAMCAQICFFRn8VLTHYxXFyCUXywW1a9H
# dEfEMA0GCSqGSIb3DQEBCwUAMGsxCzAJBgNVBAYTAlVBMRYwFAYDVQQKDA1SRUFO
# RSBOZXR3b3JrMRwwGgYDVQQLDBNSRUFORSBUcnVzdCBOZXR3b3JrMSYwJAYDVQQD
# DB1SRUFORSBFY29zeXN0ZW0gVHJ1c3QgUm9vdCBDQTAeFw0yNjEwMTcwODI5NTVa
# Fw0zNjEwMTQwODM0NTVaMGsxCzAJBgNVBAYTAlVBMRYwFAYDVQQKDA1SRUFORSBO
# ZXR3b3JrMRwwGgYDVQQLDBNSRUFORSBUcnVzdCBOZXR3b3JrMSYwJAYDVQQDDB1S
# RUFORSBFY29zeXN0ZW0gVHJ1c3QgUm9vdCBDQTCCAiIwDQYJKoZIhvcNAQEBBQAD
# ggIPADCCAgoCggIBAM/bhAzrB2wGPakPylox/ThfwQc0vY1Qg3QJxqe/yB2y7LLC
# VzXaEiMmrgtDyDqtS4qApMOW5GumNMDS/CvPQqGfKphN/jZX6XJuudkdacHOvXcd
# l95ie6gQCEH2UxYGlpANyc5AuLjb8FUHSewYMO4Nu28FENl8uh+l7838X1ZuIvyE
# y0Cyvi4NQ0FzYJq7dWO/1Txwiq2747cwLmikS+3iozU8xiSVd0Ob5KvWdbmd8vyL
# 1y3b/QhegpYYLl5V3XFIfJmoCiDO+oN2YgXH4vm0mSsVdHkm+r4Of+17aqBiznYn
# 0S7TujnI7n1zpkpJiw3C5teR9/qg/haiF7Vi+5Dl8Exp4TS+q7t1RKyOpF4ZF887
# uSkCJ3B7g6uey53sEiz8+VNznuF5PAe9+9jxdH9EPHuL1bFuaS8fxZqInod/mgdl
# UR6Iosb9QTKYgMpr8nYGCBSw4AMS86FXw05WIx4Vy6Av8Fwqj16QFvU0B1LHkLOX
# vAQU4vuYE0NaNKRTNbu5m0Fdbx5NQwmoo1eBy/c2ibPqDkc2pVWzw2hyeZQJtZ1K
# CZJAQy5K/l2n96kOK+mBpiPHDPvQLpyVwFS5Y9vIDDAQLFwGHckWiNzVC60EefFL
# QQ8hr97ufTrQZdDiwZ5qj9CSQuhINpMERiEwK/H2efcjw6jcstLcpFoSx6RvAgMB
# AAGjQjBAMA8GA1UdEwEB/wQFMAMBAf8wDgYDVR0PAQH/BAQDAgGGMB0GA1UdDgQW
# BBQSAB7DLfubarbnEKhVNpZ/hoV+gjANBgkqhkiG9w0BAQsFAAOCAgEAGHvjGuwo
# j82n5vNvTtor3ZkYp5KNBcqR5N0mjgSzOWuNOvSoVbovvIru1YE754lyPXIVySD6
# ByJqEFg4EpEa/SdY9y5zAw7Cj8xRJ31qh7YORXvksqRF9UKTo2+WpApb0Q6QSKew
# GHHc1Em0Fy6sl9dvVefAlPUpJdH+Q6fkiwuRiIzjdqArsm1Djjd0cRpz1gN52DlI
# ZEBqnSeM+KYfC8hc4SRc9GdwdRq1COUs0lFuOXgYhi887u9XtCNs7f4qD5cZL+Pi
# mjHzdrpTdxL+YS9PQJwtMsJgtUk3A27d6tGVIFcZZGMefRPBq61DvdMIg/sd17lX
# jpjVc/DbkDR02j5KNHLzuJSpU2iHR1oWkG3Z1LDg15u0yAYlQABi3Is4WWOPrd7A
# PO1U1vl35a+T6n5jvLVNkt8gDm8cghxsFpbyZRUNNwYUQHiBGbPuyexCUE3lB4HC
# QhEFU3V/368hQ1mIjDJHdMcG+yOdC9VWQMZZp+OlGo0xJX3DOE72RBCPaZq+yw9J
# Q8yNrmBx93Cy4x71t1L/l2+oXc11VZC/XkdcEVTNats2y+P0qJAkm0b/sOJYnZ3b
# fs3fnNLAUE90CV0k5VgDxZQ6die4ROpf8p2zN3lPXm36tSCiiz91LwF7Kaz59TyN
# LfumAMw9cQvP0Oe6KSXYODpAghExRbd3qS0xgg66MIIOtgIBATCBgzBrMQswCQYD
# VQQGEwJVQTEWMBQGA1UECgwNUkVBTkUgTmV0d29yazEcMBoGA1UECwwTUkVBTkUg
# VHJ1c3QgTmV0d29yazEmMCQGA1UEAwwdUkVBTkUgRWNvc3lzdGVtIFRydXN0IFJv
# b3QgQ0ECFHQhKGJcs2nmxstAu8rFeiw1wC98MA0GCWCGSAFlAwQCAQUAoIHgMBkG
# CSqGSIb3DQEJAzEMBgorBgEEAYI3AgEEMBwGCisGAQQBgjcCAQsxDjAMBgorBgEE
# AYI3AgEVMC8GCSqGSIb3DQEJBDEiBCDeR4nGVjO6+3EK3PUP1fopZrOo5tfxkLce
# zzQNms4OMDB0BgorBgEEAYI3AgEMMWYwZKAogCYAUgBFAEEATgBFACAAQwBsAGUA
# YQBuAE0AbwBkAGUAIAAxAC4AMKE4gDZodHRwczovL3RydXN0LnJlYW5lLmNvbS51
# YS9yZWxlYXNlcy5odG1sP2FwcD1jbGVhbm1vZGUwDQYJKoZIhvcNAQEBBQAEggEA
# uwynttjyTrD2Q7f5eE180vtSoNhPFS9TQiLnymMC5lDagdjxaMpYxlMMmPxmaNHs
# WQ01haHKlGq5T5ErCy0w4zVAC1NEmbuRaAGK+SVShtQBw5LkmiJgQzJbtuwjzmhM
# yM2ZDzD05klpccSK/zFLxg2zM4YxTuEhx/BMJY+t7kb00oi7bEsCsQ11vyxw2VBB
# Z39xCx4ZZt477DZ0BQFyxXt8UwzGNnidavPsO+WNTYOH9GhRC3BCdgpDLyOZdxqQ
# O621QEhe1k4skA4/PaXXfrHl3rOmuPN0zNKtgmTeCIzY6QKWSog4saTgdyIvA/o9
# FwJOXsr7dkM2leVwfBuivqGCDCQwggwgBgorBgEEAYI3AwMBMYIMEDCCDAwGCSqG
# SIb3DQEHAqCCC/0wggv5AgEDMQ8wDQYJYIZIAWUDBAIBBQAwcAYLKoZIhvcNAQkQ
# AQSgYQRfMF0CAQEGCisGAQQBg9RfAQEwMTANBglghkgBZQMEAgEFAAQgEZFnDhPH
# J6uVQICxr0R0xFtHXSsNGB0LVlarBStBAuQCCA0rzZmfZC6dGA8yMDI2MTIzMTEx
# MjY1NlqgggnSMIIEJDCCAgygAwIBAgIUes+uc3COFWfbgKZmE/yeVVrG9pAwDQYJ
# KoZIhvcNAQELBQAwazELMAkGA1UEBhMCVUExFjAUBgNVBAoMDVJFQU5FIE5ldHdv
# cmsxHDAaBgNVBAsME1JFQU5FIFRydXN0IE5ldHdvcmsxJjAkBgNVBAMMHVJFQU5F
# IEVjb3N5c3RlbSBUcnVzdCBSb290IENBMB4XDTI2MTIwNjE5MTQxOFoXDTMxMTIw
# NTE5MTkxOFowfjELMAkGA1UEBhMCVUExHDAaBgNVBAoME1JFQU5FIFRydXN0IE5l
# dHdvcmsxKTAnBgNVBAsMIFJGQyAzMTYxIFRpbWUtU3RhbXBpbmcgQXV0aG9yaXR5
# MSYwJAYDVQQDDB1SRUFORSBFY29zeXN0ZW0gUXVhbGlmaWVkIFRTQTBZMBMGByqG
# SM49AgEGCCqGSM49AwEHA0IABDZg0GbYJcjDpI6lPttN4vVc1ZEKotAGxD/EPPRS
# 0y7HlwDym25tJaIaKp97W8Qzq+IzzU5BiwU8GYfnbyk4pX6jeDB2MAwGA1UdEwEB
# /wQCMAAwDgYDVR0PAQH/BAQDAgbAMBYGA1UdJQEB/wQMMAoGCCsGAQUFBwMIMB0G
# A1UdDgQWBBT+gpL6QiC2sNcgBK6OakFd2WmXAzAfBgNVHSMEGDAWgBQSAB7DLfub
# arbnEKhVNpZ/hoV+gjANBgkqhkiG9w0BAQsFAAOCAgEABMDrF2iV3pt2M04+04fJ
# QWmfRaZsH3JgICkd2LP2zF/cR/kDlfZ7DB7Qjd6iSgqsPqLG/AlxmFgRmyCNT0EZ
# tbSlFivadT2t6XzUXx1sCR3X0ku9QfDhYFp1uQq1aTS9UZ832RmfVh+epC1Xsy0N
# 5OJZnVpMCz4tJzOei1jyGM+vZv374RxGn6Yt+T4Gp0iWjpSZioIAXvalSImEkQT1
# 1ITX3A9Kha+uZAMnmMsw1WvMbutHWTWvfLNq6yWdpoHMf+w1wvEfCT32d/Fm/God
# Z/3AxtvE3RHqF/DyCf3odIRQZ8Y3TJjjK5kI3jO7j292jiLjyviY1fmPGdG0junk
# v+iBHSwEjpeZFpklMdPUolW7zAfA2X67vaMAUYTnrkTGfjOYUpCfwy0lAMQfu9vQ
# e/5MOoavAg2TY/Nojb5qQwMixEYtYTKCeE4cDRkokhfG+4eSwYRMS+EZnX95Xq+y
# Cjk2yRu+e16b0CYxV1eOowtyDIMvAqPFaamSi+JL5fDl2cXtsIkXSOm9kHjGJuE6
# 7U/5HMgaPzWDdPIpEZEycZ7sbJUKOlmHjli/hmuvFjuXlpY0ISe92W2Xd5DV49Ys
# /Xmd72325A1p6HnAKCUAtlS5FNRBzACW4/H8uaUmmcPc0WEzx4h8nDLPfLvFyGCF
# 5Q0ZD6r9gU153GgARd6zgrkwggWmMIIDjqADAgECAhRUZ/FS0x2MVxcglF8sFtWv
# R3RHxDANBgkqhkiG9w0BAQsFADBrMQswCQYDVQQGEwJVQTEWMBQGA1UECgwNUkVB
# TkUgTmV0d29yazEcMBoGA1UECwwTUkVBTkUgVHJ1c3QgTmV0d29yazEmMCQGA1UE
# AwwdUkVBTkUgRWNvc3lzdGVtIFRydXN0IFJvb3QgQ0EwHhcNMjYxMDE3MDgyOTU1
# WhcNMzYxMDE0MDgzNDU1WjBrMQswCQYDVQQGEwJVQTEWMBQGA1UECgwNUkVBTkUg
# TmV0d29yazEcMBoGA1UECwwTUkVBTkUgVHJ1c3QgTmV0d29yazEmMCQGA1UEAwwd
# UkVBTkUgRWNvc3lzdGVtIFRydXN0IFJvb3QgQ0EwggIiMA0GCSqGSIb3DQEBAQUA
# A4ICDwAwggIKAoICAQDP24QM6wdsBj2pD8paMf04X8EHNL2NUIN0Ccanv8gdsuyy
# wlc12hIjJq4LQ8g6rUuKgKTDluRrpjTA0vwrz0KhnyqYTf42V+lybrnZHWnBzr13
# HZfeYnuoEAhB9lMWBpaQDcnOQLi42/BVB0nsGDDuDbtvBRDZfLofpe/N/F9WbiL8
# hMtAsr4uDUNBc2Cau3Vjv9U8cIqtu+O3MC5opEvt4qM1PMYklXdDm+Sr1nW5nfL8
# i9ct2/0IXoKWGC5eVd1xSHyZqAogzvqDdmIFx+L5tJkrFXR5Jvq+Dn/te2qgYs52
# J9Eu07o5yO59c6ZKSYsNwubXkff6oP4Wohe1YvuQ5fBMaeE0vqu7dUSsjqReGRfP
# O7kpAidwe4Ornsud7BIs/PlTc57heTwHvfvY8XR/RDx7i9WxbmkvH8WaiJ6Hf5oH
# ZVEeiKLG/UEymIDKa/J2BggUsOADEvOhV8NOViMeFcugL/BcKo9ekBb1NAdSx5Cz
# l7wEFOL7mBNDWjSkUzW7uZtBXW8eTUMJqKNXgcv3Nomz6g5HNqVVs8NocnmUCbWd
# SgmSQEMuSv5dp/epDivpgaYjxwz70C6clcBUuWPbyAwwECxcBh3JFojc1QutBHnx
# S0EPIa/e7n060GXQ4sGeao/QkkLoSDaTBEYhMCvx9nn3I8Oo3LLS3KRaEsekbwID
# AQABo0IwQDAPBgNVHRMBAf8EBTADAQH/MA4GA1UdDwEB/wQEAwIBhjAdBgNVHQ4E
# FgQUEgAewy37m2q25xCoVTaWf4aFfoIwDQYJKoZIhvcNAQELBQADggIBABh74xrs
# KI/Np+bzb07aK92ZGKeSjQXKkeTdJo4EszlrjTr0qFW6L7yK7tWBO+eJcj1yFckg
# +gciahBYOBKRGv0nWPcucwMOwo/MUSd9aoe2DkV75LKkRfVCk6NvlqQKW9EOkEin
# sBhx3NRJtBcurJfXb1XnwJT1KSXR/kOn5IsLkYiM43agK7JtQ443dHEac9YDedg5
# SGRAap0njPimHwvIXOEkXPRncHUatQjlLNJRbjl4GIYvPO7vV7QjbO3+Kg+XGS/j
# 4pox83a6U3cS/mEvT0CcLTLCYLVJNwNu3erRlSBXGWRjHn0TwautQ73TCIP7Hde5
# V46Y1XPw25A0dNo+SjRy87iUqVNoh0daFpBt2dSw4NebtMgGJUAAYtyLOFljj63e
# wDztVNb5d+Wvk+p+Y7y1TZLfIA5vHIIcbBaW8mUVDTcGFEB4gRmz7snsQlBN5QeB
# wkIRBVN1f9+vIUNZiIwyR3THBvsjnQvVVkDGWafjpRqNMSV9wzhO9kQQj2mavssP
# SUPMja5gcfdwsuMe9bdS/5dvqF3NdVWQv15HXBFUzWrbNsvj9KiQJJtG/7DiWJ2d
# 237N35zSwFBPdAldJOVYA8WUOnYnuETqX/Kdszd5T15t+rUgoos/dS8Beyms+fU8
# jS37pgDMPXELz9Dnuikl2Dg6QIIRMUW3d6ktMYIBmTCCAZUCAQEwgYMwazELMAkG
# A1UEBhMCVUExFjAUBgNVBAoMDVJFQU5FIE5ldHdvcmsxHDAaBgNVBAsME1JFQU5F
# IFRydXN0IE5ldHdvcmsxJjAkBgNVBAMMHVJFQU5FIEVjb3N5c3RlbSBUcnVzdCBS
# b290IENBAhR6z65zcI4VZ9uApmYT/J5VWsb2kDANBglghkgBZQMEAgEFAKCBpjAa
# BgkqhkiG9w0BCQMxDQYLKoZIhvcNAQkQAQQwHgYJKoZIhvcNAQkFMREYDzIwMjYx
# MjMxMTEyNjU2WjAvBgkqhkiG9w0BCQQxIgQgzjayYxZngIDvqjgVm0xNZQhV4y6S
# Mbt8KAemtUg6NjswNwYLKoZIhvcNAQkQAi8xKDAmMCQwIgQgno6sI8ROueoDnOhe
# p+fvfH/qnTWciQgdAjb3F6bs7WcwCgYIKoZIzj0EAwIERjBEAiBfgrxshRCtzjlf
# T+rcNSVbFkDlKtXbi2w/phhtRetnlgIgDr4CE5trRt3N6kH1ro0pYRLcyBZMm0HD
# IX7ID0CK/aA=
# SIG # End signature block
