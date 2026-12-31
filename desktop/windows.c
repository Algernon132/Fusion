#define UNICODE
#define _UNICODE
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <commdlg.h>
#include <shellapi.h>
#include <mmsystem.h>
#include <xinput.h>
#include "session.h"

static const wchar_t title[] = L"Fusion Overdrive  /  Local Co-op";
static bool direct = true, stacked, fullscreen, diagnostics;
static bool paused, muted, focused, done, pad[2];
static HWAVEOUT output;
static const wchar_t *notice;
static DWORD until;
static void notifyPair(const wchar_t *text) {
    notice = text;
    until = GetTickCount() + 2200;
}

static void rewindPair(bool manual) {
    if (retryPair(manual)) {
        if (output) waveOutReset(output);
        notifyPair(manual ? L"Both players restored to bookmark" : L"Retrying room together");
    } else {
        notifyPair(manual ? L"No usable bookmark" : L"No usable room checkpoint");
    }
}

static HFONT font;
static WAVEHDR queue[5];
static int16_t pcm[5][4096];

static void audioFrame(void) {
    static unsigned cursor, rate;
    unsigned hz = sampleRate();
    if (hz != rate) {
        if (output) {
            waveOutReset(output);
            for (int i = 0; i < 5; ++i)
                if (queue[i].dwFlags & WHDR_PREPARED)
                    waveOutUnprepareHeader(output, &queue[i], sizeof(WAVEHDR));
            waveOutClose(output);
            output = NULL;
        }
        rate = hz;
        WAVEFORMATEX fmt = { WAVE_FORMAT_PCM, 2, hz, hz*4, 4, 16, 0 };
        if (waveOutOpen(&output, WAVE_MAPPER, &fmt, 0, 0, CALLBACK_NULL) != MMSYSERR_NOERROR)
            output = NULL;
    }
    WAVEHDR *h = &queue[cursor];
    if (!output || muted || (h->dwFlags & WHDR_INQUEUE)) {
        int16_t discard[4096];
        takeAudio(discard, 2048);
        return;
    }
    if (h->dwFlags & WHDR_PREPARED) waveOutUnprepareHeader(output, h, sizeof *h);
    size_t frames = takeAudio(pcm[cursor], 2048);
    if (!frames) return;
    *h = (WAVEHDR){ .lpData = (LPSTR)pcm[cursor], .dwBufferLength = (DWORD)frames*4 };
    if (!waveOutPrepareHeader(output, h, sizeof *h)) waveOutWrite(output, h, sizeof *h);
    cursor = (cursor + 1) % 5;
}

static unsigned controls(int i) {
    // Indexed by the GBA button number. Preserve XInput slots across reconnects.
    static const int keyboard[2][10] = {
        {'K','J','U','I','D','A','W','S','E','Q'},
        {VK_NUMPAD2,VK_NUMPAD1,VK_NUMPAD7,VK_NUMPAD8,
         VK_RIGHT,VK_LEFT,VK_UP,VK_DOWN,VK_NUMPAD6,VK_NUMPAD4}
    };
    static const WORD map[10] = {
        XINPUT_GAMEPAD_A, XINPUT_GAMEPAD_X, XINPUT_GAMEPAD_BACK, XINPUT_GAMEPAD_START,
        XINPUT_GAMEPAD_DPAD_RIGHT, XINPUT_GAMEPAD_DPAD_LEFT,
        XINPUT_GAMEPAD_DPAD_UP, XINPUT_GAMEPAD_DPAD_DOWN,
        XINPUT_GAMEPAD_RIGHT_SHOULDER, XINPUT_GAMEPAD_LEFT_SHOULDER
    };
    unsigned keys = 0;
    static DWORD retry[2];
    DWORD now = GetTickCount();
    XINPUT_STATE state = {0};
    if (pad[i] || !retry[i] || (LONG)(now - retry[i]) >= 0) {
        pad[i] = XInputGetState(i, &state) == ERROR_SUCCESS;
        retry[i] = now + 1000;
    }
    XINPUT_GAMEPAD g = state.Gamepad;
    for (int b = 0; b < 10; b++)
        if ((GetAsyncKeyState(keyboard[i][b]) & 0x8000) || (g.wButtons & map[b])) keys |= 1u << b;
    if (g.wButtons & XINPUT_GAMEPAD_B) keys |= KEY(B);
    if (g.sThumbLX > 15000) keys |= KEY(RIGHT);
    if (g.sThumbLX < -15000) keys |= KEY(LEFT);
    if (g.sThumbLY > 15000) keys |= KEY(UP);
    if (g.sThumbLY < -15000) keys |= KEY(DOWN);
    return keys;
}

static void toggleFull(HWND window) {
    static WINDOWPLACEMENT place = {.length = sizeof(WINDOWPLACEMENT)};
    if (!fullscreen) {
        MONITORINFO info = {.cbSize = sizeof(MONITORINFO)};
        if (!GetWindowPlacement(window, &place) ||
            !GetMonitorInfoW(MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST), &info)) return;
        RECT m = info.rcMonitor;
        SetWindowLongW(window, GWL_STYLE, WS_POPUP | WS_VISIBLE);
        SetWindowPos(window, HWND_TOP, m.left, m.top, m.right-m.left, m.bottom-m.top, SWP_FRAMECHANGED);
    } else {
        SetWindowLongW(window, GWL_STYLE, WS_OVERLAPPEDWINDOW | WS_VISIBLE);
        SetWindowPlacement(window, &place);
        SetWindowPos(window, NULL, 0,0,0,0, SWP_FRAMECHANGED | SWP_NOSIZE | SWP_NOMOVE | SWP_NOZORDER);
    }
    fullscreen = !fullscreen;
}

static void paint(HWND window) {
    PAINTSTRUCT ps;
    HDC front = BeginPaint(window, &ps);
    RECT r;
    GetClientRect(window, &r);
    int w = r.right, h = r.bottom;
    if (w < 50 || h < 160) { EndPaint(window, &ps); return; }
    HDC dc = CreateCompatibleDC(front);
    HBITMAP buffer = CreateCompatibleBitmap(front, w, h);
    HGDIOBJ old = SelectObject(dc, buffer);
    SelectObject(dc, font);
    SetBkMode(dc, TRANSPARENT);
    SetDCBrushColor(dc, RGB(10,17,30));
    FillRect(dc, &r, GetStockObject(DC_BRUSH));
    int width = stacked ? min(w, (h-116)*3/4) : min((w-12)/2, (h-74)*3/2);
    int height = width*2/3, bottom = 0;
    BITMAPINFO info = {.bmiHeader = {sizeof(BITMAPINFOHEADER), WIDTH, -HEIGHT, 1, 32, BI_RGB}};
    static uint32_t pixels[WIDTH*HEIGHT];
    for (int i = 0; i < 2; ++i) {
        int x = stacked ? (w-width)/2 : (i ? w/2 + 6 : w/2 - width - 6);
        int top = stacked ? (h-2*height-42)/2 + i*(height+42) : (h-height)/2;
        bottom = top + height;
        for (int j = 0; j < WIDTH*HEIGHT; ++j) {
            uint32_t c = video[i][j];
            pixels[j] = (c & 0xff00) | ((c >> 16) & 255) | ((c & 255) << 16);
        }
        StretchDIBits(dc, x, top, width, height, 0, 0, WIDTH, HEIGHT,
                      pixels, &info, DIB_RGB_COLORS, SRCCOPY);
        wchar_t label[80];
        swprintf(label, 80, L"P%d   /   %ls     %ls", i+1, i ? L"Guest" : L"Host",
                 pad[i] ? L"+ Controller" : L"Keyboard");
        SetTextColor(dc, i ? RGB(251,155,192) : RGB(82,228,206));
        TextOutW(dc, x+8, top-28, label, lstrlenW(label));
    }
    SetTextColor(dc, RGB(212,225,241));
    wchar_t status[130];
    swprintf(status, 130, L"%ls     |     F1 Help    F4 Info    F5 Mark    F8 Retry    F9 Recall    M %ls",
             paused || !focused ? L"Paused" : paired() ? (direct ? L"Direct" : L"Cable") : L"Link Mode",
             muted ? L"Unmute" : output ? L"Mute" : L"No audio");
    if (diagnostics) {
        struct PlaytestInfo a = playtestInfo(0), b = playtestInfo(1);
        swprintf(status, 130, L"%ls   P1  A%u R%u E%u V%u S%02X %ls    |    P2  A%u R%u E%u V%u S%02X %ls",
                 paired() ? (arrived() ? L"Linked" : L"Loading") : L"Waiting",
                 a.area, a.room, a.event, a.visit, a.stabilizers, a.morph ? L"Ball" : L"",
                 b.area, b.room, b.event, b.visit, b.stabilizers, b.morph ? L"Ball" : L"");
    }
    if (notice && (LONG)(until - GetTickCount()) > 0)
        swprintf(status, 130, L"%ls", notice);
    RECT footer = {0,bottom,w,h};
    DrawTextW(dc, status, -1, &footer, DT_CENTER | DT_VCENTER | DT_SINGLELINE);
    BitBlt(front, 0, 0, w, h, dc, 0, 0, SRCCOPY);
    SelectObject(dc, old);
    DeleteObject(buffer);
    DeleteDC(dc);
    EndPaint(window, &ps);
}

static LRESULT CALLBACK handle(HWND window, UINT msg, WPARAM wp, LPARAM lp) {
    switch (msg) {
    case WM_GETMINMAXINFO:
        ((MINMAXINFO *)lp)->ptMinTrackSize = (POINT){650,350};
        return 0;
    case WM_PAINT: paint(window); return 0;
    case WM_ERASEBKGND: return 1;
    case WM_ACTIVATE:
        focused = LOWORD(wp) != WA_INACTIVE;
        InvalidateRect(window, NULL, FALSE);
        return 0;
    case WM_DESTROY: done = true; return 0;
    case WM_KEYDOWN:
        if (lp & (1L << 30)) return 0;
        if (wp == VK_ESCAPE) { DestroyWindow(window); return 0; }
        if (wp == VK_F2) { direct = !direct; setDirect(direct); }
        if (wp == VK_F3) stacked = !stacked;
        if (wp == VK_F4) diagnostics = !diagnostics;
        if (wp == VK_F5) notifyPair(markPair() ? L"Both players bookmarked" : L"Wait for both players to finish loading");
        if (wp == VK_F8 || wp == VK_F9) rewindPair(wp == VK_F9);
        if (wp == VK_F11) toggleFull(window);
        if (wp == 'P') paused = !paused;
        if (wp == 'M') muted = !muted;
        if (wp == VK_F1)
            MessageBoxW(window,
                L"Link Mode starts automatically. Progress lasts until you exit.\n\n"
                L"Controller 1 / 2   (XInput)\nD-pad or left stick   |   A jump   |   X or B fire\n"
                L"LB / RB shoulders   |   Back / Start\n\n"
                L"P1   WASD   |   K jump   |   J fire   |   Q / E shoulders\nU Select   |   I Start\n\n"
                L"P2   Arrows + number pad (Num Lock on)\n2 jump   |   1 fire   |   4 / 6 shoulders   |   7 Select   |   8 Start\n\n"
                L"F2 direct / cable sync   |   F3 screen layout   |   F11 fullscreen\n"
                L"F4 playtest info (area, room, event, visit, stabilizers, Morph Ball)\n"
                L"F5 bookmark both   |   F8 retry room   |   F9 recall bookmark\n"
                L"Knockouts retry together. Marks expire when you close the app.\n"
                L"Host leads through doors. P pauses both. M toggles host sound.",
                title, MB_OK);
        InvalidateRect(window, NULL, FALSE);
        return 0;
    }
    return DefWindowProcW(window, msg, wp, lp);
}

int WINAPI WinMain(HINSTANCE instance, HINSTANCE previous, LPSTR args, int show) {
    SetProcessDPIAware();
    int count = 0;
    wchar_t **argv = CommandLineToArgvW(GetCommandLineW(), &count);
    static wchar_t path[32768];
    OPENFILENAMEW ofn = {.lStructSize=sizeof ofn, .lpstrFile=path, .nMaxFile=32768,
        .lpstrTitle=L"Fusion Overdrive  /  Choose your clean US ROM",
        .lpstrFilter=L"Game Boy Advance (*.gba)\0*.gba\0", .Flags=OFN_FILEMUSTEXIST | OFN_NOCHANGEDIR};
    if (count < 2 && !GetOpenFileNameW(&ofn)) return 0;
    FILE *file = _wfopen(count >= 2 ? argv[1] : path, L"rb");
    LocalFree(argv);
    const char *error = startSession(file);
    if (file) fclose(file);
    if (error) { MessageBoxA(NULL, error, "Fusion Overdrive", MB_ICONERROR); return 1; }
    font = CreateFontW(-17,0,0,0,FW_SEMIBOLD,0,0,0,DEFAULT_CHARSET,0,0,CLEARTYPE_QUALITY,0,L"Segoe UI");
    WNDCLASSW wc = {.lpfnWndProc=handle,.hInstance=instance,.lpszClassName=L"FusionDesktop",
                    .hCursor=LoadCursor(NULL,IDC_ARROW)};
    if (!RegisterClassW(&wc)) return 1;
    HWND window = CreateWindowW(wc.lpszClassName,title,WS_OVERLAPPEDWINDOW,CW_USEDEFAULT,
        CW_USEDEFAULT, min(1250, GetSystemMetrics(SM_CXSCREEN)-40), 540,NULL,NULL,instance,NULL);
    if (!window) return 1;
    ShowWindow(window,show);
    LARGE_INTEGER freq, now;
    QueryPerformanceFrequency(&freq);
    QueryPerformanceCounter(&now);
    double next = now.QuadPart, period = freq.QuadPart * (280896.0 / 16777216.0);
    timeBeginPeriod(1);
    while (!done) {
        MSG msg;
        while (PeekMessageW(&msg,NULL,0,0,PM_REMOVE)) {
            TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
        if (done) break;
        if (!focused || paused || IsIconic(window)) { WaitMessage(); continue; }
        QueryPerformanceCounter(&now);
        if (now.QuadPart < next) { Sleep(1); continue; }
        if (now.QuadPart > next + 3*period) next = now.QuadPart;
        next += period;
        if (!advanceSession(controls(0),controls(1))) {
            MessageBoxW(window,L"Link stopped. Reopen the app to start a new session.",title,MB_ICONERROR);
            break;
        }
        if (pairKnockedOut()) rewindPair(false);
        audioFrame();
        InvalidateRect(window,NULL,FALSE);
        UpdateWindow(window);
    }
    timeEndPeriod(1);
    if (output) {
        waveOutReset(output);
        for (int i = 0; i < 5; ++i)
            if (queue[i].dwFlags & WHDR_PREPARED) waveOutUnprepareHeader(output,&queue[i],sizeof(WAVEHDR));
        waveOutClose(output);
    }
    DeleteObject(font);
    endSession();
    return 0;
}
