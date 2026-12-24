#define COBJMACROS
#define INITGUID
#include <windows.h>
#include <tlhelp32.h>
#include <shellapi.h>
#include <mmdeviceapi.h>
#include <audioclient.h>
#include <audiopolicy.h>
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

void nsr_audio_shutdown(void)
{
    scan();
    set_all(1.0f, 1.0f);
    release_sessions();
    IMMDeviceEnumerator_Release(devices);
    CoUninitialize();
}
