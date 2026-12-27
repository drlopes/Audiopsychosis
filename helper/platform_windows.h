#pragma once
int nsr_spotify_count(void);
int nsr_launch_spotify(void);
int nsr_hide_windows(void);
void nsr_close_spotify(void);
int nsr_wait_process(unsigned int pid);
int nsr_find_game(void);
int nsr_audio_init(void);
void nsr_audio_apply(float left, float right);
int nsr_audio_sessions(void);
void nsr_audio_describe(char *out, int size, float *peak);
void nsr_audio_shutdown(void);
