// Finds, for each of a frame's 1000 tiles, the most similar tile already in MEGA65 memory.
#include <stdint.h>
#include <stdlib.h>
#if defined(__x86_64__) || defined(_M_X64)
#include <emmintrin.h>      // SSE2: any 64-bit PC
#define FAST
#endif
#ifdef _WIN32
__declspec(dllexport)
#endif
void match(const uint8_t *src, const uint8_t *pool, const int32_t *slot, int n, const int32_t *shown, float tol, int32_t *out) {
    int lim = (int)(tol*48);                       // per 4x4 quarter, 48 bytes
    for (int t = 0; t < 1000; t++) {
        const uint8_t *a = src+t*192; int best = lim*4+1, bi = -1;
        for (int k = -1; k < n; k++) {
            int s = k < 0 ? shown[t] : slot[k];    // the tile already in this place gets first go
            if (s < 0) continue;
            const uint8_t *b = pool+s*192;
#ifdef FAST
            __m128i z = _mm_setzero_si128();
            for (int i = 0; i < 192; i += 16) {
                z = _mm_add_epi64(z, _mm_sad_epu8(_mm_loadu_si128((const __m128i *)(a+i)), _mm_loadu_si128((const __m128i *)(b+i))));
                if (i == 48 && k >= 0 && _mm_cvtsi128_si32(z)+_mm_extract_epi16(z, 4) >= best) break;
            }
            int d = _mm_cvtsi128_si32(z)+_mm_extract_epi16(z, 4);
#else
            int d = 0;
            for (int i = 0; i < 192; i++) { d += abs(a[i]-b[i]); if (i == 63 && k >= 0 && d >= best) break; }
#endif
            if (k < 0) d = d*7/10;                 // and an advantage: it keeps the picture steady
            if (d >= best) continue;
            int q[4] = {0};
            for (int i = 0; i < 192; i++) q[(i/96)*2+(i%24)/12] += abs(a[i]-b[i]);
            if (q[0] > lim || q[1] > lim || q[2] > lim || q[3] > lim) continue;
            best = d; bi = s;
        }
        out[t] = bi;
    }
}
