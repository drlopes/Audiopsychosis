/* Native Spotify Radio 0.4 - RED4ext plugin
 *
 * Starts the helper program together with the game. That is all it does: it uses RED4ext
 * as a loader only (no hooks, no game addresses), so it is independent of the game version.
 * The helper watches the game's process and closes itself afterwards. */
#include <windows.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <wchar.h>

/* Layout of RED4ext::v1::PluginInfo (RED4ext.SDK, MIT license). */
typedef struct { uint8_t major; uint16_t minor; uint32_t patch; uint32_t pre_type, pre_number; } SemVer;
typedef struct { uint16_t major, minor, build, revision; } FileVer;
typedef struct { SemVer sdk; const wchar_t *name; const wchar_t *author; SemVer version; FileVer runtime; } PluginInfo;

__declspec(dllexport) uint32_t Supports(void) { return 0; } /* API v0, accepted by old and new loaders */

__declspec(dllexport) void Query(PluginInfo *info)
{
    const SemVer sdk = {0, 5, 0, 0, 0}, version = {0, 4, 0, 0, 0};
    const FileVer any = {0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF}; /* runtime independent */
    info->sdk = sdk;
    info->name = L"Native Spotify Radio";
    info->author = L"Daniel";
    info->version = version;
    info->runtime = any;
}

static void start_helper(void)
{
    static wchar_t dir[4096], exe[4600], cmd[4800];
    DWORD len = GetModuleFileNameW(NULL, dir, 4096);
    wchar_t *slash;
    STARTUPINFOW si = {0};
    PROCESS_INFORMATION pi = {0};

    if (len == 0 || len >= 4096 || !(slash = wcsrchr(dir, L'\\')))
        return;
    *slash = 0;
    _snwprintf(slash, 4096 - (slash - dir) - 1, L"\\plugins\\cyber_engine_tweaks\\mods\\NativeSpotifyRadio");
    _snwprintf(exe, 4599, L"%ls\\NativeSpotifyCompanion.exe", dir);
    _snwprintf(cmd, 4799, L"\"%ls\" --game-pid %lu", exe, GetCurrentProcessId());
    si.cb = sizeof si;
    if (CreateProcessW(exe, cmd, NULL, NULL, FALSE, CREATE_NO_WINDOW, NULL, dir, &si, &pi)) {
        CloseHandle(pi.hThread);
        CloseHandle(pi.hProcess);
    }
}

__declspec(dllexport) bool Main(HMODULE handle, uint8_t reason, const void *sdk)
{
    (void)handle; (void)sdk;
    if (reason == 0)
        start_helper();
    return true; /* a missing helper must never affect the game */
}
