#define COBJMACROS
#define INITGUID
#include <windows.h>
#include <tlhelp32.h>
#include <shellapi.h>
#include <mmdeviceapi.h>
#include <audioclient.h>
#include <audiopolicy.h>
#include <endpointvolume.h>
#include <functiondiscoverykeys_devpkey.h>
#include <stdio.h>
#include <wchar.h>
#include "platform_windows.h"

#define MAX_PIDS 64
#define MAX_SESSIONS 32

/* ------------------------------------------------------------- processes */

static int find_pids(const wchar_t *name, DWORD *pids, int max)
{
    PROCESSENTRY32W e;
    int n = 0;
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snap == INVALID_HANDLE_VALUE) return 0;
    e.dwSize = sizeof e;
    for (BOOL ok = Process32FirstW(snap, &e); ok; ok = Process32NextW(snap, &e))
        if (!_wcsicmp(e.szExeFile, name) && n < max) pids[n++] = e.th32ProcessID;
    CloseHandle(snap);
    return n;
}

static int is_in(DWORD pid, const DWORD *pids, int n)
{
    for (int i = 0; i < n; i++) if (pids[i] == pid) return 1;
    return 0;
}

int nsr_spotify_count(void) { DWORD p[MAX_PIDS]; return find_pids(L"Spotify.exe", p, MAX_PIDS); }

int nsr_find_game(void) { DWORD p[4]; return find_pids(L"Cyberpunk2077.exe", p, 4) ? (int)p[0] : 0; }

int nsr_wait_process(unsigned int pid)
{
    HANDLE h = OpenProcess(SYNCHRONIZE, FALSE, pid);
    if (!h) return 0;
    WaitForSingleObject(h, INFINITE);
    CloseHandle(h);
    return 1;
}

static int launch(const wchar_t *variable, const wchar_t *rest)
{
    wchar_t base[1024], path[1400], cmd[1500];
    STARTUPINFOW si = {0};
    PROCESS_INFORMATION pi = {0};
    DWORD n = GetEnvironmentVariableW(variable, base, 1024);
    if (!n || n >= 1024) return 0;
    _snwprintf(path, 1399, L"%ls\\%ls", base, rest);
    path[1399] = 0;
    _snwprintf(cmd, 1499, L"\"%ls\" --minimized", path);
    cmd[1499] = 0;
    si.cb = sizeof si;
    si.dwFlags = STARTF_USESHOWWINDOW;
    si.wShowWindow = SW_HIDE;
    if (!CreateProcessW(path, cmd, NULL, NULL, FALSE, 0, NULL, NULL, &si, &pi)) return 0;
    CloseHandle(pi.hThread);
    CloseHandle(pi.hProcess);
    return 1;
}

static int open_shell(const wchar_t *target)
{
    return (INT_PTR)ShellExecuteW(NULL, L"open", target, NULL, NULL, SW_HIDE) > 32;
}

/* Microsoft Store version first, then the classic installer. */
int nsr_launch_spotify(void)
{
    return launch(L"LOCALAPPDATA", L"Microsoft\\WindowsApps\\Spotify.exe")
        || launch(L"APPDATA", L"Spotify\\Spotify.exe")
        || open_shell(L"shell:AppsFolder\\SpotifyAB.SpotifyMusic_zpdnekdrzrea0!Spotify")
        || open_shell(L"spotify:");
}

/* --------------------------------------------------------------- windows */

typedef struct { DWORD pids[MAX_PIDS]; int n; int count; int close; } window_job;

static BOOL CALLBACK each_window(HWND w, LPARAM p)
{
    window_job *job = (window_job *)p;
    DWORD pid = 0;
    GetWindowThreadProcessId(w, &pid);
    if (!is_in(pid, job->pids, job->n)) return TRUE;
    if (job->close) {
        if (GetWindowTextLengthW(w) > 0) { PostMessageW(w, WM_CLOSE, 0, 0); job->count++; }
    } else if (IsWindowVisible(w)) {
        ShowWindowAsync(w, SW_HIDE);
        job->count++;
    }
    return TRUE;
}

int nsr_hide_windows(void)
{
    window_job job = {0};
    job.n = find_pids(L"Spotify.exe", job.pids, MAX_PIDS);
    if (job.n) EnumWindows(each_window, (LPARAM)&job);
    return job.count;
}

/* Ask politely, then end whatever is left (Spotify may be set to stay in the tray). */
void nsr_close_spotify(void)
{
    window_job job = {0};
    job.close = 1;
    job.n = find_pids(L"Spotify.exe", job.pids, MAX_PIDS);
    if (job.n) EnumWindows(each_window, (LPARAM)&job);
    for (int i = 0; i < 30 && nsr_spotify_count(); i++) Sleep(100);
    job.n = find_pids(L"Spotify.exe", job.pids, MAX_PIDS);
    for (int i = 0; i < job.n; i++) {
        HANDLE h = OpenProcess(PROCESS_TERMINATE, FALSE, job.pids[i]);
        if (h) { TerminateProcess(h, 0); CloseHandle(h); }
    }
}

/* ----------------------------------------------------------------- audio */

static IMMDeviceEnumerator *devices;
static IChannelAudioVolume *sessions[MAX_SESSIONS];
static int session_count;
static float last_left = -1, last_right = -1;
static DWORD last_scan;

static void release_sessions(void)
{
    for (int i = 0; i < session_count; i++) IChannelAudioVolume_Release(sessions[i]);
    session_count = 0;
}

static void scan_device(IMMDevice *device, const DWORD *pids, int n)
{
    IAudioSessionManager2 *manager = NULL;
    IAudioSessionEnumerator *list = NULL;
    int count = 0;
    if (FAILED(IMMDevice_Activate(device, &IID_IAudioSessionManager2, CLSCTX_ALL, NULL, (void **)&manager))) return;
    if (SUCCEEDED(IAudioSessionManager2_GetSessionEnumerator(manager, &list))) {
        IAudioSessionEnumerator_GetCount(list, &count);
        for (int i = 0; i < count && session_count < MAX_SESSIONS; i++) {
            IAudioSessionControl *control = NULL;
            IAudioSessionControl2 *control2 = NULL;
            DWORD pid = 0;
            if (FAILED(IAudioSessionEnumerator_GetSession(list, i, &control))) continue;
            if (SUCCEEDED(IAudioSessionControl_QueryInterface(control, &IID_IAudioSessionControl2, (void **)&control2))) {
                IAudioSessionControl2_GetProcessId(control2, &pid);
                if (is_in(pid, pids, n)
                    && SUCCEEDED(IAudioSessionControl2_QueryInterface(control2, &IID_IChannelAudioVolume, (void **)&sessions[session_count])))
                    session_count++;
                IAudioSessionControl2_Release(control2);
            }
            IAudioSessionControl_Release(control);
        }
        IAudioSessionEnumerator_Release(list);
    }
    IAudioSessionManager2_Release(manager);
}

static void scan(void)
{
    DWORD pids[MAX_PIDS];
    IMMDeviceCollection *all = NULL;
    UINT count = 0;
    int n = find_pids(L"Spotify.exe", pids, MAX_PIDS);
    release_sessions();
    if (!n || FAILED(IMMDeviceEnumerator_EnumAudioEndpoints(devices, eRender, DEVICE_STATE_ACTIVE, &all))) return;
    IMMDeviceCollection_GetCount(all, &count);
    for (UINT i = 0; i < count; i++) {
        IMMDevice *device = NULL;
        if (SUCCEEDED(IMMDeviceCollection_Item(all, i, &device))) {
            scan_device(device, pids, n);
            IMMDevice_Release(device);
        }
    }
    IMMDeviceCollection_Release(all);
}

int nsr_audio_init(void)
{
    if (FAILED(CoInitializeEx(NULL, COINIT_MULTITHREADED))) return 0;
    return SUCCEEDED(CoCreateInstance(&CLSID_MMDeviceEnumerator, NULL, CLSCTX_ALL, &IID_IMMDeviceEnumerator, (void **)&devices));
}

static void set_all(float left, float right)
{
    for (int i = 0; i < session_count; i++) {
        UINT32 channels = 0;
        float middle = left > right ? left : right;
        if (FAILED(IChannelAudioVolume_GetChannelCount(sessions[i], &channels))) continue;
        for (UINT32 c = 0; c < channels; c++)
            IChannelAudioVolume_SetChannelVolume(sessions[i], c, channels == 1 ? middle : c == 0 ? left : c == 1 ? right : middle, NULL);
    }
}

void nsr_audio_apply(float left, float right)
{
    DWORD now = GetTickCount();
    int fresh = 0;
    /* Spotify opens a new entry when it changes output device or restarts. */
    if (!last_scan || now - last_scan > 1000) { scan(); last_scan = now ? now : 1; fresh = 1; }
    if (!fresh && left == last_left && right == last_right) return;
    last_left = left;
    last_right = right;
    set_all(left, right);
}

int nsr_audio_sessions(void) { return session_count; }

/* mingw has no declaration of this interface */
typedef struct meter { struct { HRESULT (STDMETHODCALLTYPE *QueryInterface)(struct meter *, REFIID, void **); ULONG (STDMETHODCALLTYPE *AddRef)(struct meter *); ULONG (STDMETHODCALLTYPE *Release)(struct meter *); HRESULT (STDMETHODCALLTYPE *GetPeakValue)(struct meter *, float *); } *lpVtbl; } meter_t;
static const IID meter_id = {0xC02216F6, 0x8C67, 0x4B5B, {0x9D, 0x00, 0xD0, 0x08, 0xE7, 0x3E, 0x00, 0x64}}; /* IAudioMeterInformation */

/* Everything that decides whether Spotify can be heard, in words, for the log. Reads only.
 * -1 means Windows did not say.
 * peak: how loud Spotify is playing right now, 0 to 1. */
void nsr_audio_describe(char *out, int size, float *peak)
{
    DWORD pids[MAX_PIDS];
    IMMDeviceCollection *all = NULL;
    IMMDevice *usual = NULL;
    LPWSTR usual_id = NULL;
    UINT count = 0;
    int n = find_pids(L"Spotify.exe", pids, MAX_PIDS), at = 0;
    out[0] = 0;
    *peak = -1;
    if (FAILED(IMMDeviceEnumerator_EnumAudioEndpoints(devices, eRender, DEVICE_STATE_ACTIVE, &all))) return;
    if (SUCCEEDED(IMMDeviceEnumerator_GetDefaultAudioEndpoint(devices, eRender, eConsole, &usual))) {
        IMMDevice_GetId(usual, &usual_id);
        IMMDevice_Release(usual);
    }
    IMMDeviceCollection_GetCount(all, &count);
    for (UINT i = 0; i < count; i++) {
        IMMDevice *device = NULL;
        IAudioSessionManager2 *manager = NULL;
        IAudioSessionEnumerator *list = NULL;
        IAudioEndpointVolume *master = NULL;
        IPropertyStore *store = NULL;
        PROPVARIANT name;
        LPWSTR id = NULL;
        char device_name[200] = "unknown output";
        float level = -1;
        BOOL silent = FALSE;
        int sessions_here = 0;
        if (FAILED(IMMDeviceCollection_Item(all, i, &device))) continue;
        PropVariantInit(&name);
        if (SUCCEEDED(IMMDevice_OpenPropertyStore(device, STGM_READ, &store))) {
            if (SUCCEEDED(IPropertyStore_GetValue(store, &PKEY_Device_FriendlyName, &name)) && name.vt == VT_LPWSTR)
                WideCharToMultiByte(CP_UTF8, 0, name.pwszVal, -1, device_name, sizeof device_name - 1, NULL, NULL);
            PropVariantClear(&name);
            IPropertyStore_Release(store);
        }
        IMMDevice_GetId(device, &id);
        if (SUCCEEDED(IMMDevice_Activate(device, &IID_IAudioEndpointVolume, CLSCTX_ALL, NULL, (void **)&master))) {
            IAudioEndpointVolume_GetMasterVolumeLevelScalar(master, &level);
            IAudioEndpointVolume_GetMute(master, &silent);
            IAudioEndpointVolume_Release(master);
        }
        if (SUCCEEDED(IMMDevice_Activate(device, &IID_IAudioSessionManager2, CLSCTX_ALL, NULL, (void **)&manager))) {
            if (SUCCEEDED(IAudioSessionManager2_GetSessionEnumerator(manager, &list)))
                IAudioSessionEnumerator_GetCount(list, &sessions_here);
            for (int k = 0; k < sessions_here; k++) {
                IAudioSessionControl *control = NULL;
                IAudioSessionControl2 *control2 = NULL;
                ISimpleAudioVolume *slider = NULL;
                IChannelAudioVolume *balance = NULL;
                meter_t *meter = NULL;
                DWORD pid = 0;
                if (FAILED(IAudioSessionEnumerator_GetSession(list, k, &control))) continue;
                if (SUCCEEDED(IAudioSessionControl_QueryInterface(control, &IID_IAudioSessionControl2, (void **)&control2)))
                    IAudioSessionControl2_GetProcessId(control2, &pid);
                if (control2 && is_in(pid, pids, n)) {
                    float bar = -1, left = -1, right = -1, now = -1;
                    UINT32 channels = 0;
                    BOOL muted = FALSE;
                    if (SUCCEEDED(IAudioSessionControl2_QueryInterface(control2, &IID_ISimpleAudioVolume, (void **)&slider))) {
                        ISimpleAudioVolume_GetMasterVolume(slider, &bar);
                        ISimpleAudioVolume_GetMute(slider, &muted);
                        ISimpleAudioVolume_Release(slider);
                    }
                    if (SUCCEEDED(IAudioSessionControl2_QueryInterface(control2, &IID_IChannelAudioVolume, (void **)&balance))) {
                        IChannelAudioVolume_GetChannelCount(balance, &channels);
                        if (channels > 0) IChannelAudioVolume_GetChannelVolume(balance, 0, &left);
                        if (channels > 1) IChannelAudioVolume_GetChannelVolume(balance, 1, &right);
                        IChannelAudioVolume_Release(balance);
                    }
                    if (SUCCEEDED(IAudioSessionControl2_QueryInterface(control2, &meter_id, (void **)&meter))) {
                        meter->lpVtbl->GetPeakValue(meter, &now);
                        meter->lpVtbl->Release(meter);
                    }
                    if (now > *peak) *peak = now;
                    if (at < size - 1)
                        at += _snprintf(out + at, size - at - 1, "%son \"%s\"%s (output at %d%%%s), mixer slider %d%%%s, balance %.2f/%.2f",
                            at ? "; " : "", device_name, usual_id && id && !wcscmp(id, usual_id) ? ", the default output" : ", NOT the default output",
                            (int)(level < 0 ? -1 : level * 100 + .5f), silent ? ", MUTED" : "", (int)(bar < 0 ? -1 : bar * 100 + .5f), muted ? ", MUTED" : "", left, right);
                    if (at < 0 || at > size - 1) at = size - 1;
                    out[at] = 0;
                }
                if (control2) IAudioSessionControl2_Release(control2);
                IAudioSessionControl_Release(control);
            }
            if (list) IAudioSessionEnumerator_Release(list);
            IAudioSessionManager2_Release(manager);
        }
        if (id) CoTaskMemFree(id);
        IMMDevice_Release(device);
    }
    if (usual_id) CoTaskMemFree(usual_id);
    IMMDeviceCollection_Release(all);
}

void nsr_audio_shutdown(void)
{
    scan();
    set_all(1.0f, 1.0f);
    release_sessions();
    IMMDeviceEnumerator_Release(devices);
    CoUninitialize();
}
