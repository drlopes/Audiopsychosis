#include <windows.h>
#include <stdio.h>
#include <stdint.h>
#include <stdbool.h>
typedef struct { uint8_t a; uint16_t b; uint32_t c,d,e; } SV; typedef struct { SV sdk; const wchar_t*n,*au; SV v; uint16_t r[4]; } PI;
int main(void){ HMODULE h=LoadLibraryW(L"..\\..\\red4ext\\plugins\\Audiopsychosis\\Audiopsychosis.dll"); PI p={0};
 uint32_t api=((uint32_t(*)(void))GetProcAddress(h,"Supports"))(); ((void(*)(PI*))GetProcAddress(h,"Query"))(&p);
 bool ok=((bool(*)(HMODULE,uint8_t,const void*))GetProcAddress(h,"Main"))(h,0,NULL);
 printf("plugin api=%u sdk=%u.%u.%u name=%ls version=%u.%u.%u runtime=%x,%x,%x,%x main=%d\n",api,p.sdk.a,p.sdk.b,p.sdk.c,p.n,p.v.a,p.v.b,p.v.c,p.r[0],p.r[1],p.r[2],p.r[3],ok); fflush(stdout);
 while(GetFileAttributesA("quit")==INVALID_FILE_ATTRIBUTES) Sleep(100); return 0; }
