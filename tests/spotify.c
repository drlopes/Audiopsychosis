// A pretend Spotify app: plays a tone, opens a window, and logs whether it was seen.
#define COBJMACROS
#define INITGUID
#include <windows.h>
#include <mmdeviceapi.h>
#include <audioclient.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
static DWORD WINAPI tone(void*x){ IMMDeviceEnumerator*e;IMMDevice*d;IAudioClient*c;IAudioRenderClient*r;WAVEFORMATEX f={3,2,48000,48000*8,8,32,0};UINT32 n,pad;BYTE*b;double t=0;
 CoInitializeEx(0,0); if(FAILED(CoCreateInstance(&CLSID_MMDeviceEnumerator,0,1,&IID_IMMDeviceEnumerator,(void**)&e))||FAILED(IMMDeviceEnumerator_GetDefaultAudioEndpoint(e,0,0,&d))) return 1;
 IMMDevice_Activate(d,&IID_IAudioClient,1,0,(void**)&c); HRESULT h=IAudioClient_Initialize(c,0,0x80000000|0x08000000,1000000,0,&f,0); if(FAILED(h))return 2;
 IAudioClient_GetBufferSize(c,&n);IAudioClient_GetService(c,&IID_IAudioRenderClient,(void**)&r);IAudioClient_Start(c);
 for(;;){IAudioClient_GetCurrentPadding(c,&pad);UINT32 k=n-pad;if(k&&SUCCEEDED(IAudioRenderClient_GetBuffer(r,k,&b))){float*o=(float*)b;for(UINT32 i=0;i<k;i++){o[2*i]=o[2*i+1]=0.5f*sin(t);t+=6.2831853*440/48000;}IAudioRenderClient_ReleaseBuffer(r,k,0);}Sleep(5);} }
static LRESULT CALLBACK P(HWND w,UINT m,WPARAM a,LPARAM b){ if(m==WM_DESTROY)PostQuitMessage(0); return DefWindowProcW(w,m,a,b);}
int WINAPI WinMain(HINSTANCE i,HINSTANCE q,LPSTR s,int c){ (void)q;(void)c; FILE*g=fopen(getenv("FAKE_SPOTIFY_LOG"),"a"); fprintf(g,"started args=[%s]\n",s); fflush(g); CreateThread(0,0,tone,0,0,0); Sleep(1500);
 WNDCLASSW k={0};k.lpfnWndProc=P;k.hInstance=i;k.lpszClassName=L"SP";RegisterClassW(&k); HWND w=CreateWindowW(L"SP",L"Spotify Premium",WS_OVERLAPPEDWINDOW,0,0,300,200,0,0,i,0); ShowWindow(w,SW_SHOW);ShowWindow(w,SW_SHOW);
 fprintf(g,"window visible=%d\n",IsWindowVisible(w));fflush(g); MSG m;DWORD t=GetTickCount();int done=0; SetTimer(w,1,200,0);
 while(GetMessageW(&m,0,0,0)){DispatchMessageW(&m); if(!done&&GetTickCount()-t>1000){done=1;fprintf(g,"after 1s visible=%d\n",IsWindowVisible(w));fflush(g);}} fprintf(g,"closed politely\n");fclose(g);return 0;}
