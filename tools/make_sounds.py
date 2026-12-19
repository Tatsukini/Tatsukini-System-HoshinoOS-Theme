# Hoshino ARG UI - procedural sound prototypes
# Reference: Neon//Scope js/sfx.js (procedural sine/triangle UI ticks; no sample assets)
# All effects <= 1.5 s, soft onset, no square/saw, gentle low-pass, target sample peak <= -6 dBFS.
import os, json, subprocess, math
import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt

SR = 48000
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WAV = os.path.join(ROOT, 'sounds', 'wav'); OGG = os.path.join(ROOT, 'sounds', 'ogg')
os.makedirs(WAV, exist_ok=True); os.makedirs(OGG, exist_ok=True)
FFMPEG = r'C:\Users\tatsukini\AppData\Local\Microsoft\WinGet\Packages\Gyan.FFmpeg_Microsoft.Winget.Source_8wekyb3d8bbwe\ffmpeg-9.0.2-full_build\bin\ffmpeg.exe'
rng = np.random.default_rng(20261218)

def t_grid(dur): return np.arange(int(round(dur*SR)), dtype=np.float64)/SR

def env_ar(n, attack=0.004, release=None, shape=2.0):
    a = max(1, int(attack*SR)); out = np.ones(n)
    out[:min(a,n)] = np.linspace(0, 1, min(a,n), endpoint=False)**0.8
    if release:
        r = max(1, int(release*SR)); r = min(r,n); out[-r:] *= np.linspace(1,0,r,endpoint=True)**shape
    return out

def lowpass(x, cutoff=6500, order=2):
    if cutoff >= SR/2: return x
    sos = butter(order, cutoff/(SR/2), btype='low', output='sos'); return sosfilt(sos, x, axis=0)

def triangle(f, t, glide=None):
    ph = 2*math.pi*np.cumsum(f if glide is None else glide)* (1/SR if False else 1) / SR if False else None
    # use explicit frequency array or scalar
    if glide is None: phase = 2*math.pi*f*t
    else:
        phase = 2*math.pi*np.cumsum(glide)/SR
    return 2/math.pi*np.arcsin(np.sin(phase))

def sine_f(freq, t, glide=None):
    if glide is None: phase = 2*math.pi*freq*t
    else: phase = 2*math.pi*np.cumsum(glide)/SR
    return np.sin(phase)

def glide_curve(f0, f1, t, dur):
    x = np.clip(t/dur, 0, 1)
    return f0*(f1/f0)**x

def place(L, R, sig, start=0.0, pan=0.0, gain=1.0):
    i = int(round(start*SR)); n = len(sig); j = min(len(L), i+n)
    if j <= i: return
    s = sig[:j-i]*gain
    gl = math.cos((pan+1)*math.pi/4); gr = math.sin((pan+1)*math.pi/4)
    L[i:j] += s*gl; R[i:j] += s*gr

def bell(freq, dur, amp=0.2, tau=None, pan=0.0, bright=0.35, attack=0.004):
    """soft glass bell: fundamental + quiet inharmonic partials + airy tail."""
    t = t_grid(dur); tau = tau or dur/4.5
    out = np.zeros_like(t)
    for mult, a, ratio in [(1.0, 1.0, 1.0), (2.01, bright*0.55, 0.62), (3.02, bright*0.28, 0.42), (4.07, bright*0.12, 0.30)]:
        out += a*np.sin(2*math.pi*freq*mult*t + rng.uniform(0, 2*math.pi))*np.exp(-t/(tau*ratio))
    # very soft attack & release
    a = max(1, int(attack*SR)); out[:a] *= np.linspace(0,1,a,endpoint=False)
    out[-min(len(out), int(0.012*SR)):] *= np.linspace(1,0,min(len(out),int(0.012*SR)),endpoint=True)
    return out*amp

def air(dur, lo=700, hi=3200, amp=0.02, attack=0.15, release=0.35, curve=None):
    n = int(round(dur*SR)); t = np.arange(n)/SR
    x = rng.normal(0, 1, n)
    sos = butter(2, [lo/(SR/2), min(hi, SR/2-200)/(SR/2)], btype='band', output='sos')
    x = sosfilt(sos, x)
    if curve is not None: x *= np.interp(t, np.linspace(0,dur,len(curve)), curve)
    env = np.ones(n); a=max(1,int(attack*SR)); r=max(1,int(release*SR))
    env[:min(a,n)] = np.linspace(0,1,min(a,n),endpoint=False); env[-min(r,n):] *= np.linspace(1,0,min(r,n),endpoint=True)
    return x/np.max(np.abs(x)+1e-12)*env*amp

def make_event(name, parts, dur, target_peak_db=-8.0, cutoff=7000, fade_out=0.02):
    """parts: list of (start, L/R signal) added to stereo buffers."""
    N = int(round(dur*SR)); L=np.zeros(N); R=np.zeros(N)
    for p in parts:
        start, sig, pan, gain = p
        place(L,R,sig,start,pan,gain)
    X = np.stack([L,R], axis=1)
    X = lowpass(X, cutoff, order=2)
    # final fade to avoid clicks
    f=int(min(N, max(1,int(fade_out*SR)))); X[-f:] *= np.linspace(1,0,f,endpoint=True) [:,None]
    # optional mild stereo room (short cross taps)
    d1=int(0.037*SR); d2=int(0.053*SR)
    if N > d2+10:
        Y=X.copy()
        Y[d1:,0] += 0.12*X[:-d1,1]; Y[d2:,1] += 0.12*X[:-d2,0]
        X=Y
    peak=np.max(np.abs(X))+1e-12; target=10**(target_peak_db/20); X *= target/peak
    # final safety peak
    np.clip(X,-1,1,out=X)
    path=os.path.join(WAV,name+'.wav'); sf.write(path, X, SR, subtype='PCM_24')
    ogg=os.path.join(OGG,name+'.ogg')
    r=subprocess.run([FFMPEG,'-y','-v','error','-i',path,'-c:a','libvorbis','-q:a','5',ogg],capture_output=True,text=True)
    if r.returncode!=0: print('ffmpeg err',name,r.stderr[:200])
    # metrics from the WAV (before encode)
    rms=20*math.log10(np.sqrt(np.mean(X**2))+1e-12); pk=20*math.log10(np.max(np.abs(X))+1e-12)
    return {'file':name+'.wav','ogg':name+'.ogg','duration_s':round(N/SR,3),'peak_dbfs':round(pk,1),'rms_dbfs':round(rms,1),'target_peak_dbfs':target_peak_db}

def tone_part(freq, dur, amp, wave='sine', glide_to=None, attack=0.004, decay=None, pan=0.0, cutoff=None, start=0.0):
    t=t_grid(dur); curve=glide_curve(freq,glide_to,t,dur) if glide_to else None
    sig = sine_f(freq,t,curve) if wave=='sine' else triangle(freq,t,curve)
    env=np.exp(-t/(decay or dur/3.2)); a=max(1,int(attack*SR)); env[:a]*=np.linspace(0,1,a,endpoint=False)
    sig=sig*env*amp
    if cutoff: sig=lowpass(sig,cutoff)
    return (start,sig,pan,1.0)

def noise_part(dur, lo, hi, amp, attack, release, start=0.0, curve=None):
    return (start, air(dur,lo,hi,amp,attack,release,curve), 0.0, 1.0)

EVENTS={}
def add(name, parts, dur, peak=-8.0, cutoff=7000, fade=0.02):
    EVENTS[name]=make_event(name,parts,dur,peak,cutoff,fade)

# 1 hover: tiny glass air tick (optional, off by default)
add('ui.hover', [tone_part(1320,0.07,0.12,'triangle',attack=0.003,decay=0.022,cutoff=5200)], 0.09, -22.0, 6500)
# 2 click: Neon//Scope-ish triangle 1250 -> 860
add('ui.click', [tone_part(1250,0.11,0.22,'triangle',glide_to=860,attack=0.002,decay=0.032,cutoff=6200)], 0.13, -15.0)
# 3 select: soft two-note pluck (880 -> 1320)
add('ui.select', [tone_part(880,0.11,0.12,'sine',attack=0.004,decay=0.05), tone_part(1320,0.16,0.10,'sine',start=0.055,attack=0.004,decay=0.07)], 0.24, -13.0)
# 4 confirm: Neon 700 / 1050 Hz soft sine pair + faint bell
add('ui.confirm', [tone_part(700,0.20,0.16,'sine',attack=0.005,decay=0.075), tone_part(1050,0.30,0.15,'sine',start=0.085,attack=0.005,decay=0.11), (0.085,bell(1050,0.32,0.06,tau=0.10,bright=0.2),0.1,1.0)], 0.47, -10.5)
# 5 cancel: gentle descending minor third (660 -> 523)
add('ui.cancel', [tone_part(660,0.16,0.14,'sine',attack=0.006,decay=0.065), tone_part(523.25,0.24,0.13,'sine',start=0.09,attack=0.006,decay=0.10)], 0.36, -12.5)
# 6 toggle on: water-drop rise 880 -> 1320
add('ui.toggle_on', [tone_part(880,0.12,0.17,'sine',glide_to=1320,attack=0.004,decay=0.06), tone_part(1320,0.12,0.07,'sine',start=0.075,attack=0.003,decay=0.05)], 0.23, -14.0)
# 7 toggle off: drop fall 880 -> 587
add('ui.toggle_off', [tone_part(880,0.13,0.16,'sine',glide_to=587.33,attack=0.004,decay=0.065)], 0.23, -14.5)
# 8 toast: Neon 540 -> 430 soft ping
add('ui.toast', [tone_part(540,0.20,0.18,'sine',glide_to=430,attack=0.005,decay=0.09), tone_part(540,0.26,0.05,'sine',start=0.04,decay=0.12)], 0.50, -12.0)
# 9 notification: Neon success triad 660/880/1174 as soft glass bells
add('ui.notification', [(0.0,bell(659.25,0.55,0.13,tau=0.17,bright=0.3),-0.15,1.0), (0.11,bell(880,0.65,0.12,tau=0.21,bright=0.28),0.05,1.0), (0.22,bell(1174.66,0.68,0.11,tau=0.24,bright=0.24),0.2,1.0)], 0.92, -8.5, cutoff=7500)
# 10 warning: two soft warm pulses (G4 -> D4-ish), no buzz
add('ui.warning', [tone_part(392,0.24,0.12,'sine',attack=0.02,decay=0.11), tone_part(392,0.24,0.11,'sine',start=0.28,attack=0.02,decay=0.12), (0,air(0.7,500,1800,0.012,0.1,0.3),0,1.0)], 0.76, -11.0, cutoff=5500)
# 11 error: gentle two-note descent 392 -> 293.66 (no saw/square)
add('ui.error', [tone_part(392,0.20,0.14,'sine',attack=0.008,decay=0.09), tone_part(293.66,0.32,0.14,'sine',start=0.13,attack=0.01,decay=0.14), tone_part(392,0.18,0.05,'triangle',start=0.0,attack=0.004,decay=0.06)], 0.62, -11.0, cutoff=4800)
# 12 app launch: airy whoosh + Hoshino hint D5-F#5-A5
add('app.launch', [noise_part(0.65,450,3200,0.035,0.18,0.35,curve=[0,0.7,1,0.55,0.15,0]), (0.16,bell(587.33,0.42,0.10,tau=0.14,bright=0.28),-0.1,1.0), (0.27,bell(739.99,0.44,0.09,tau=0.16,bright=0.26),0.1,1.0), (0.38,bell(880,0.52,0.09,tau=0.20,bright=0.22),0.0,1.0)], 1.05, -9.5, cutoff=7000)
# 13 app close: soft downward air + low note
add('app.close', [noise_part(0.42,350,2400,0.028,0.05,0.28,curve=[0,1,0.7,0.25,0.05,0]), tone_part(523.25,0.25,0.10,'sine',glide_to=392,attack=0.008,decay=0.11,start=0.02,pan=-0.1)], 0.52, -12.5, cutoff=6000)
# 14 workspace switch: stereo air sweep + tiny tick
add('workspace.switch', [noise_part(0.5,300,2600,0.032,0.10,0.30,curve=[0,0.8,1,0.6,0.12,0]), tone_part(880,0.10,0.07,'sine',glide_to=1320,start=0.08,attack=0.004,decay=0.05,pan=-0.15), (0.34,air(0.22,800,2600,0.018,0.05,0.15),0.3,1.0)], 0.58, -13.0, cutoff=6500)
# 15 lock: warm pad D3/A3 + soft D5 chime
add('session.lock', [(0.0,bell(146.83,1.15,0.10,tau=0.55,bright=0.12,attack=0.06),0,1.0), (0.0,bell(220,1.15,0.07,tau=0.55,bright=0.10,attack=0.08),0,1.0), (0.38,bell(587.33,0.75,0.07,tau=0.28,bright=0.18,attack=0.02),0.1,1.0), (0,air(1.1,300,2200,0.012,0.25,0.55),0,1.0)], 1.26, -9.0, cutoff=5500)
# 16 unlock: rising D4/A4/D5 + soft air
add('session.unlock', [(0.0,bell(293.66,0.60,0.09,tau=0.24,bright=0.2,attack=0.03),-0.1,1.0), (0.20,bell(440,0.65,0.09,tau=0.26,bright=0.22),0.08,1.0), (0.40,bell(587.33,0.70,0.10,tau=0.30,bright=0.22),0.0,1.0), (0,air(0.9,500,2800,0.018,0.3,0.4),0,1.0)], 1.15, -8.5, cutoff=6500)
# 17 startup: Hoshino motif D5-F#5-A5-D6, gentle pad + air
add('system.startup', [(0.0,bell(587.33,0.90,0.095,tau=0.33,bright=0.28,attack=0.02),-0.15,1.0), (0.24,bell(739.99,0.92,0.09,tau=0.36,bright=0.26,attack=0.02),0.1,1.0), (0.48,bell(880,0.92,0.09,tau=0.38,bright=0.24,attack=0.02),-0.05,1.0), (0.72,bell(1174.66,0.72,0.085,tau=0.34,bright=0.22,attack=0.02),0.15,1.0), (0,bell(293.66,1.4,0.055,tau=0.7,bright=0.1,attack=0.12),0,1.0), (0,air(1.3,400,2500,0.014,0.3,0.5),0,1.0)], 1.48, -8.0, cutoff=6500, fade=0.05)
# 18 shutdown: reverse motif D6-A5-F#5-D5 + low pad
add('system.shutdown', [(0.0,bell(1174.66,0.70,0.085,tau=0.28,bright=0.2,attack=0.02),0.15,1.0), (0.20,bell(880,0.72,0.085,tau=0.30,bright=0.2,attack=0.02),-0.05,1.0), (0.40,bell(739.99,0.72,0.085,tau=0.32,bright=0.2,attack=0.02),0.1,1.0), (0.60,bell(587.33,0.62,0.09,tau=0.34,bright=0.2,attack=0.02),-0.15,1.0), (0,bell(146.83,1.2,0.06,tau=0.6,bright=0.1,attack=0.1),0,1.0), (0,air(1.1,300,2200,0.014,0.15,0.5),0,1.0)], 1.26, -8.5, cutoff=6000, fade=0.05)

# metadata (trigger, category, throttle, default, notes) - file metrics merged later
META={
 'ui.hover': ('指针/焦点移到可交互元素上','interaction',90,False,'极轻的气泡/玻璃 tick；可选，默认关闭'),
 'ui.click': ('点击按钮、Dock 图标（轻动作）','interaction',45,True,'Neon click: triangle 1250→860 Hz；2ms 起音，短促不刺耳'),
 'ui.select': ('切换标签/选中列表项/选中卡片','interaction',60,True,'880→1320 Hz 两音，轻 pluck'),
 'ui.confirm': ('确认 / 应用 / 保存成功','feedback',120,True,'Neon confirm: 700→1050 Hz 正弦双音 + 少量钟声泛音'),
 'ui.cancel': ('取消 / 关闭编辑 / 撤销','feedback',120,True,'660→523 Hz 下行小三度；柔和、不报警'),
 'ui.toggle_on': ('开关打开 / 启用','interaction',100,True,'880→1320 Hz 水滴上行'),
 'ui.toggle_off': ('开关关闭 / 停用','interaction',100,True,'880→587 Hz 水滴下行'),
 'ui.toast': ('轻提示/Toast 出现','feedback',300,True,'Neon toast: 540→430 Hz 软 ping'),
 'ui.notification': ('通知/消息到达','notification',500,True,'Neon success: 660/880/1174 Hz 三枚玻璃铃；可做 DND 降级'),
 'ui.warning': ('需要注意但不紧急：低电量/网络差/权限提示','feedback',500,True,'392 Hz 两下柔和脉冲 + 少量 air；无蜂鸣'),
 'ui.error': ('操作失败 / 校验不通过','feedback',500,True,'G4→D4 柔下降；取消 Neon 的 saw/square，保留辨识度但不刺耳'),
 'app.launch': ('启动应用 / 打开窗口','navigation',200,True,'轻柔 whoosh + D5/F#5/A5 铃音，Hoshino 动机'),
 'app.close': ('关闭应用 / 收起到托盘','navigation',150,True,'下行 air + D5→G4 软音'),
 'workspace.switch': ('切换工作区 / 窗口平铺布局切换','navigation',120,True,'L→R 空气扫频 + 轻 tick；带轻微立体声位移'),
 'session.lock': ('锁屏 / 离开','session',800,True,'D3/A3 暖 pad + D5 铃；淡出，不抢戏'),
 'session.unlock': ('解锁 / 回到桌面','session',800,True,'D4/A4/D5 上行铃 + air'),
 'system.startup': ('登录/桌面就绪（仅一次）','system',1500,True,'Hoshino 动机 D5-F#5-A5-D6 + 低 pad + air；1.48s'),
 'system.shutdown': ('关机/注销前（仅一次）','system',1500,True,'反转 D6-A5-F#5-D5 + 低 pad；1.26s'),
}
out=[]
for k,v in META.items():
    met=EVENTS[k]; met.update({'id':k,'trigger':v[0],'category':v[1],'throttle_ms':v[2],'enabled_by_default':v[3],'design':v[4]}); out.append(met)
# order user-facing: interaction, feedback, notification, navigation, session, system
order=['ui.hover','ui.click','ui.select','ui.confirm','ui.cancel','ui.toggle_on','ui.toggle_off','ui.toast','ui.warning','ui.error','ui.notification','app.launch','app.close','workspace.switch','session.lock','session.unlock','system.startup','system.shutdown']
out=sorted(out,key=lambda x:order.index(x['id']))
json.dump({'project':'Hoshino ARG UI sounds','version':'0.1-prototype','sample_rate':SR,'channels':2,'master_format':'WAV PCM24 / OGG Vorbis q5','constraints':{'max_duration_s':1.5,'max_sample_peak_dbfs':-6.0,'no_square_saw':True},'reference':'Neon//Scope js/sfx.js (procedural UI ticks)','events':out}, open(os.path.join(ROOT,'sounds','events.json'),'w',encoding='utf-8'), ensure_ascii=False, indent=2)
print('id                   dur_s  peak_dBFS rms_dBFS  ogg')
for m in out: print(f"{m['id']:20} {m['duration_s']:5.2f}  {m['peak_dbfs']:7.1f}  {m['rms_dbfs']:7.1f}  {m['ogg']}")
print('count',len(out),'max dur',max(m['duration_s'] for m in out),'max peak',max(m['peak_dbfs'] for m in out))
