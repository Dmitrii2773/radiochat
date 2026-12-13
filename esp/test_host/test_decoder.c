/* Host test for the AFSK receiver (afsk_decoder.c).
 *
 * Builds the real on-air bit stream with afsk_pack_block() and
 * afsk_serialize_block_ring(), turns it into 48 kHz / 24-bit audio the way the
 * PCM1808 would deliver it, damages it in various ways and feeds it to
 * afsk_decoder_process_sample(). The decoder's clock (esp_timer_get_time) is
 * driven by the number of samples fed, so results do not depend on how fast
 * the host runs.
 *
 *   cd test_host && gcc -O2 -Wall -Wextra -I stub -I ../main \
 *       test_decoder.c ../main/afsk_decoder.c ../main/afsk_protocol.c \
 *       -lm -o /tmp/test_decoder && /tmp/test_decoder
 *
 * Lines starting with "info" are measurements, not checks: they show how far
 * the receiver can be pushed and never fail the run.
 */
#include <math.h>
#include <stdio.h>
#include <string.h>
#include "afsk_decoder.h"
#include "afsk_protocol.h"

#define FULL_SCALE 8388608.0 /* 2^23 */
#define MAX_MSGS 16

/* ---- fake clock ------------------------------------------------------- */
static uint64_t g_samples;
int64_t esp_timer_get_time(void) {
    return (int64_t)((double)g_samples * 1e6 / (double)SAMPLE_RATE);
}

/* ---- checks ----------------------------------------------------------- */
static int failures;
#define CHECK(cond) do { if (!(cond)) { \
    printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); failures++; } } while (0)

/* ---- random numbers (deterministic) ----------------------------------- */
static uint64_t rng_state = 0x9E3779B97F4A7C15ull;
static double rnd_uniform(void) {
    rng_state ^= rng_state << 13;
    rng_state ^= rng_state >> 7;
    rng_state ^= rng_state << 17;
    return ((double)(rng_state >> 11) + 0.5) / 9007199254740992.0;
}
static double rnd_gauss(void) {
    return sqrt(-2.0 * log(rnd_uniform())) * cos(2.0 * M_PI * rnd_uniform());
}

/* ---- channel: modulator + impairments + decoder ----------------------- */
typedef struct {
    double amp;    /* tone amplitude, fraction of full scale          */
    double noise;  /* white noise sigma, fraction of full scale       */
    double dc;     /* DC offset, fraction of full scale               */
    double drift;  /* TX clock error: +0.01 = TX 1% fast              */
} chan_cfg_t;

typedef struct {
    chan_cfg_t cfg;
    afsk_decoder_t dec;
    double phase;
    int n_msgs;
    struct { bool valid; uint8_t len; uint8_t data[MAX_MESSAGE_LEN]; } msg[MAX_MSGS];
} chan_t;

static void chan_init(chan_t *c, chan_cfg_t cfg) {
    memset(c, 0, sizeof *c);
    c->cfg = cfg;
    g_samples = 0;
    afsk_decoder_init(&c->dec, SAMPLE_RATE);
}

static void chan_sample(chan_t *c, double tone) {
    double v = tone * c->cfg.amp + c->cfg.dc;
    if (c->cfg.noise > 0.0) v += rnd_gauss() * c->cfg.noise;
    double q = v * FULL_SCALE;
    if (q > FULL_SCALE - 1) q = FULL_SCALE - 1;
    if (q < -FULL_SCALE) q = -FULL_SCALE;
    afsk_message_t m;
    g_samples++;
    if (afsk_decoder_process_sample(&c->dec, (int32_t)lrint(q), &m)) {
        if (c->n_msgs < MAX_MSGS) {
            c->msg[c->n_msgs].valid = m.crc_valid;
            c->msg[c->n_msgs].len = m.length;
            memcpy(c->msg[c->n_msgs].data, m.text, m.length);
        }
        c->n_msgs++;
    }
}

static void chan_silence(chan_t *c, double sec) {
    long n = lrint(sec * SAMPLE_RATE);
    for (long i = 0; i < n; i++) chan_sample(c, 0.0);
}

/* A pure tone (stray carrier) instead of data. */
static void chan_tone(chan_t *c, double freq, double sec) {
    long n = lrint(sec * SAMPLE_RATE);
    for (long i = 0; i < n; i++) {
        c->phase += 2.0 * M_PI * freq / SAMPLE_RATE;
        chan_sample(c, sin(c->phase));
    }
}

/* Keys a bit stream as AFSK: continuous-phase FSK, bit boundaries accumulated
 * in floating point so a drifting bit clock does not round to whole samples. */
static void chan_bits(chan_t *c, const volatile bool *bits, uint32_t n) {
    double scale = 1.0 + c->cfg.drift;
    double spb = (double)SAMPLE_RATE / BAUD_RATE / scale;
    double edge = 0.0;
    long done = 0;
    for (uint32_t b = 0; b < n; b++) {
        double f = (bits[b] ? MARK_FREQ : SPACE_FREQ) * scale;
        edge += spb;
        while ((double)done < edge) {
            c->phase += 2.0 * M_PI * f / SAMPLE_RATE;
            chan_sample(c, sin(c->phase));
            done++;
        }
    }
}

/* ---- frame helpers ---------------------------------------------------- */
typedef struct {
    volatile bool bits[BLOCK_BITS + 64];
    uint32_t n;
    uint8_t frame[AFSK_HDR_LEN + MAX_BLOCK_LEN];
    size_t frame_len;
} block_t;

static void make_block(block_t *b, uint8_t seq, uint8_t no, uint8_t total, const char *text) {
    afsk_block_hdr_t h = { .seq = seq, .block_no = no, .total = total };
    b->frame_len = afsk_pack_block(b->frame, sizeof b->frame, &h,
                                   (const uint8_t *)text, strlen(text));
    volatile uint32_t w = 0;
    uint32_t dropped = afsk_serialize_block_ring(b->frame, b->frame_len, b->bits,
                                                 &w, NULL, BLOCK_BITS + 64);
    CHECK(dropped == 0);
    b->n = w;
}

static bool msg_is(const chan_t *c, int i, const block_t *b) {
    return i < c->n_msgs && c->msg[i].valid && c->msg[i].len == b->frame_len &&
           memcmp(c->msg[i].data, b->frame, b->frame_len) == 0;
}

static const chan_cfg_t CLEAN = { .amp = 0.3 };

/* One block, `lead` s of silence before it and 2.5 s after (longer than
 * SIGNAL_TIMEOUT_MS, so a frame that is only finalized by the timeout still
 * comes out). Returns true when it was decoded intact. */
static bool one_block(chan_cfg_t cfg, const block_t *b) {
    static chan_t c;
    chan_init(&c, cfg);
    chan_silence(&c, 0.5);
    chan_bits(&c, b->bits, b->n);
    chan_silence(&c, 2.5);
    return c.n_msgs == 1 && msg_is(&c, 0, b);
}

/* ---- tests ------------------------------------------------------------ */
static void test_clean(void) {
    static block_t b;
    make_block(&b, 1, 0, 1, "Hello");
    CHECK(one_block(CLEAN, &b));

    make_block(&b, 2, 0, 1, "\xD0\x9F\xD1\x80\xD0\xB8\xD0\xB2\xD0\xB5\xD1\x82, \xD0\x9C\xD0\xB8\xD1\x80!"); /* "Привет, Мир!" */
    CHECK(one_block(CLEAN, &b));

    /* longest block the protocol allows */
    char full[MAX_BLOCK_LEN + 1];
    for (int i = 0; i < MAX_BLOCK_LEN; i++) full[i] = (char)('A' + i % 26);
    full[MAX_BLOCK_LEN] = '\0';
    make_block(&b, 3, 0, 1, full);
    CHECK(one_block(CLEAN, &b));

    /* every byte value, including 0x00 and 0xFF, must survive framing */
    afsk_block_hdr_t h = { .seq = 4, .block_no = 0, .total = 1 };
    uint8_t raw[MAX_BLOCK_LEN];
    for (int i = 0; i < MAX_BLOCK_LEN; i++) raw[i] = (uint8_t)(i * 5 + 250);
    raw[0] = 0x00; raw[1] = 0xFF;
    b.frame_len = afsk_pack_block(b.frame, sizeof b.frame, &h, raw, sizeof raw);
    volatile uint32_t w = 0;
    afsk_serialize_block_ring(b.frame, b.frame_len, b.bits, &w, NULL, BLOCK_BITS + 64);
    b.n = w;
    CHECK(one_block(CLEAN, &b));
}

static void test_multi_block_message(void) {
    /* Blocks of one message are keyed with PTT dropped between them: the
     * receiver sees silence of BLOCK_GAP_MS + PTT lead + tail. */
    static block_t b[3];
    static chan_t c;
    make_block(&b[0], 9, 0, 3, "first block of a long message");
    make_block(&b[1], 9, 1, 3, "second block");
    make_block(&b[2], 9, 2, 3, "third");
    chan_init(&c, CLEAN);
    chan_silence(&c, 0.5);
    for (int i = 0; i < 3; i++) {
        chan_bits(&c, b[i].bits, b[i].n);
        chan_silence(&c, (BLOCK_GAP_MS + PTT_OVERHEAD_MS) / 1000.0);
    }
    chan_silence(&c, 2.5);
    CHECK(c.n_msgs == 3);
    for (int i = 0; i < 3; i++) CHECK(msg_is(&c, i, &b[i]));
}

static void test_back_to_back_messages(void) {
    static block_t a, b2;
    static chan_t c;
    make_block(&a, 1, 0, 1, "one");
    make_block(&b2, 2, 0, 1, "two");
    chan_init(&c, CLEAN);
    chan_silence(&c, 0.5);
    chan_bits(&c, a.bits, a.n);
    chan_silence(&c, 5.0);
    chan_bits(&c, b2.bits, b2.n);
    chan_silence(&c, 2.5);
    CHECK(c.n_msgs == 2);
    CHECK(msg_is(&c, 0, &a));
    CHECK(msg_is(&c, 1, &b2));
}

static void test_levels(void) {
    static block_t b;
    make_block(&b, 5, 0, 1, "level test");
    chan_cfg_t q = { .amp = 0.03 };  /* quiet but above the squelch */
    chan_cfg_t l = { .amp = 0.95 };  /* almost full scale           */
    CHECK(one_block(q, &b));
    CHECK(one_block(l, &b));

    /* Below the absolute squelch (MIN_TONE_AMPLITUDE) nothing may be decoded:
     * that is the documented behaviour, not a weakness. */
    chan_cfg_t t = { .amp = 0.004 };
    CHECK(!one_block(t, &b));
}

static void test_dc_offset(void) {
    static block_t b;
    make_block(&b, 6, 0, 1, "dc offset");
    chan_cfg_t p = { .amp = 0.2, .dc = 0.25 };
    chan_cfg_t n = { .amp = 0.2, .dc = -0.25 };
    CHECK(one_block(p, &b));
    CHECK(one_block(n, &b));
    /* A weak signal on a large offset. At 200 baud both tones make a whole
     * number of cycles per bit (6 and 11), so the integrator cancels DC by
     * itself and the DC blocker is redundant; at other baud rates (e.g.
     * -DBAUD_RATE=300) it is what keeps this case decodable. */
    chan_cfg_t w = { .amp = 0.03, .dc = 0.5 };
    CHECK(one_block(w, &b));
    w.dc = -0.5;
    CHECK(one_block(w, &b));
}

static void test_clock_drift(void) {
    static block_t b;
    make_block(&b, 7, 0, 1, "clock drift test message");
    double ok[] = { 0.0, +0.005, -0.005, +0.01, -0.01 };
    for (unsigned i = 0; i < sizeof ok / sizeof ok[0]; i++) {
        chan_cfg_t c = { .amp = 0.3, .drift = ok[i] };
        bool pass = one_block(c, &b);
        if (!pass) printf("  drift %+.1f%% not decoded\n", ok[i] * 100);
        CHECK(pass);
    }
    double edge[] = { +0.02, -0.02, +0.03, -0.03, +0.05, -0.05 };
    for (unsigned i = 0; i < sizeof edge / sizeof edge[0]; i++) {
        chan_cfg_t c = { .amp = 0.3, .drift = edge[i] };
        printf("info drift %+.0f%%: %s\n", edge[i] * 100,
               one_block(c, &b) ? "decoded" : "LOST");
    }
}

static void test_noise(void) {
    static block_t b;
    make_block(&b, 8, 0, 1, "noise test message, 40 characters!");
    /* tone amplitude 0.3: sigma is the noise RMS in the full 24 kHz band */
    double must[] = { 0.0, 0.01, 0.03, 0.06 };
    for (unsigned i = 0; i < sizeof must / sizeof must[0]; i++) {
        int good = 0;
        for (int t = 0; t < 10; t++) {
            chan_cfg_t c = { .amp = 0.3, .noise = must[i] };
            good += one_block(c, &b);
        }
        if (good != 10) printf("  noise sigma %.2f: %d/10\n", must[i], good);
        CHECK(good == 10);
    }
    double sweep[] = { 0.10, 0.20, 0.30, 0.40, 0.60, 0.80, 1.20 };
    for (unsigned i = 0; i < sizeof sweep / sizeof sweep[0]; i++) {
        int good = 0;
        for (int t = 0; t < 20; t++) {
            chan_cfg_t c = { .amp = 0.3, .noise = sweep[i] };
            good += one_block(c, &b);
        }
        printf("info noise sigma %.2f (tone 0.30): %d/20 decoded\n", sweep[i], good);
    }
}

static void test_no_false_messages(void) {
    static chan_t c;

    chan_init(&c, CLEAN);
    chan_silence(&c, 15.0);
    CHECK(c.n_msgs == 0);

    chan_cfg_t nz = { .amp = 0.0, .noise = 0.05 };
    chan_init(&c, nz);
    chan_silence(&c, 15.0);
    CHECK(c.n_msgs == 0);

    /* Strong noise: no message may ever come out as valid */
    chan_cfg_t loud = { .amp = 0.0, .noise = 0.3 };
    chan_init(&c, loud);
    chan_silence(&c, 15.0);
    for (int i = 0; i < c.n_msgs && i < MAX_MSGS; i++) CHECK(!c.msg[i].valid);

    /* Stray carrier on either tone (a keyed transmitter, clock crosstalk) */
    chan_init(&c, CLEAN);
    chan_tone(&c, MARK_FREQ, 12.0);
    chan_silence(&c, 3.0);
    CHECK(c.n_msgs == 0);

    chan_init(&c, CLEAN);
    chan_tone(&c, SPACE_FREQ, 12.0);
    chan_silence(&c, 3.0);
    CHECK(c.n_msgs == 0);

    /* A tone between the two (a voice/whistle-like signal) */
    chan_init(&c, CLEAN);
    chan_tone(&c, 1700, 12.0);
    chan_silence(&c, 3.0);
    for (int i = 0; i < c.n_msgs && i < MAX_MSGS; i++) CHECK(!c.msg[i].valid);
}

static void test_corrupted_frame(void) {
    static block_t b;
    static chan_t c;
    make_block(&b, 10, 0, 1, "corrupt me");
    /* Flip one data bit in the middle of the payload (a data bit, not a
     * START/STOP slot): the CRC must catch it. A frame may also be dropped
     * outright, but a damaged frame must never come out marked valid. */
    int flipped = 0;
    for (uint32_t pos = PREAMBLE_BITS + 10 * 4 + 3; pos < b.n && !flipped; pos++) {
        b.bits[pos] = !b.bits[pos];
        flipped = 1;
    }
    chan_init(&c, CLEAN);
    chan_silence(&c, 0.5);
    chan_bits(&c, b.bits, b.n);
    chan_silence(&c, 2.5);
    CHECK(flipped);
    for (int i = 0; i < c.n_msgs && i < MAX_MSGS; i++) CHECK(!c.msg[i].valid);
}

static void test_recovery_after_garbage(void) {
    static block_t good;
    static chan_t c;
    make_block(&good, 11, 0, 1, "after the storm");

    /* noise burst, then a transmission cut off halfway, then a good one */
    chan_cfg_t cfg = { .amp = 0.3, .noise = 0.05 };
    chan_init(&c, cfg);
    chan_silence(&c, 0.5);
    {
        chan_cfg_t burst = { .amp = 0.0, .noise = 0.4 };
        chan_cfg_t save = c.cfg;
        c.cfg = burst;
        chan_silence(&c, 1.0);
        c.cfg = save;
    }
    chan_silence(&c, 0.5);
    chan_bits(&c, good.bits, PREAMBLE_BITS + 60); /* cut mid-frame */
    chan_silence(&c, 3.0);
    int before = c.n_msgs;
    chan_bits(&c, good.bits, good.n);
    chan_silence(&c, 2.5);
    CHECK(c.n_msgs > before);
    CHECK(msg_is(&c, c.n_msgs - 1, &good));
    for (int i = 0; i < before && i < MAX_MSGS; i++) CHECK(!c.msg[i].valid);
}

int main(void) {
    test_clean();
    test_multi_block_message();
    test_back_to_back_messages();
    test_levels();
    test_dc_offset();
    test_clock_drift();
    test_noise();
    test_no_false_messages();
    test_corrupted_frame();
    test_recovery_after_garbage();
    printf(failures ? "FAILED: %d\n" : "OK\n", failures);
    return failures != 0;
}
