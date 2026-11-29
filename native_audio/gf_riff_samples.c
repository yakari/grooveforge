// gf_riff_samples.c — Recorded guitar noises read from a soundfont. See
// gf_riff_samples.h.
//
// A SoundFont 2 file is a RIFF file: a "sdta" list holding every sample as
// 16-bit mono PCM ("smpl"), and a "pdta" list of fixed-size records that
// describe them. Only two of those tables are needed here: the sample
// headers ("shdr": name, start, end, rate), and the instrument zones
// ("inst", "ibag", "igen") that map keys to samples. Everything else in the
// file is ignored.

#include "gf_riff_samples.h"

#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/// Record sizes of the tables read, in bytes (SoundFont 2.04, section 7).
#define SHDR_SIZE 46
#define INST_SIZE 22
#define BAG_SIZE 4
#define GEN_SIZE 4

/// Generator numbers used: a zone's key range and its sample, and the
/// note zones' tuning (SoundFont 2.04, section 8.1.2).
#define GEN_COARSE_TUNE 51
#define GEN_FINE_TUNE 52
#define GEN_KEY_RANGE 43
#define GEN_SAMPLE_ID 53
#define GEN_ROOT_KEY 58
#define GEN_SAMPLE_MODES 54

/// Longest sample kept, in samples: no noise lasts 10 s, and a corrupt header
/// must not make us allocate the whole file.
#define MAX_SAMPLE_LEN (44100 * 10)

/// Longest note kept: a low nylon string recorded to its end rings 16 s.
#define MAX_NOTE_LEN (48000 * 20)

/// The tables of a file, as raw bytes, and where its samples start.
typedef struct {
    uint8_t* shdr; uint32_t n_shdr;
    uint8_t* inst; uint32_t n_inst;
    uint8_t* ibag; uint32_t n_ibag;
    uint8_t* igen; uint32_t n_igen;
    long smpl_offset;      ///< File offset of the first sample.
    uint32_t smpl_count;   ///< Number of 16-bit samples there.
} sf2_tables;

static uint32_t u32(const uint8_t* p) {
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static uint16_t u16(const uint8_t* p) { return (uint16_t)(p[0] | (p[1] << 8)); }

/// Reads [n] bytes at the file's current position into a new buffer.
static uint8_t* read_block(FILE* f, uint32_t n) {
    uint8_t* b = (uint8_t*)malloc(n ? n : 1);
    if (b && fread(b, 1, n, f) != n) { free(b); return NULL; }
    return b;
}

/// Keeps the "pdta" table [id] of [n] bytes, read from the file's current
/// position. Other tables are skipped.
static int keep_table(FILE* f, sf2_tables* t, const char* id, uint32_t n) {
    uint8_t** dst = NULL;
    uint32_t* count = NULL;
    uint32_t size = 0;
    if (!memcmp(id, "shdr", 4)) { dst = &t->shdr; count = &t->n_shdr; size = SHDR_SIZE; }
    else if (!memcmp(id, "inst", 4)) { dst = &t->inst; count = &t->n_inst; size = INST_SIZE; }
    else if (!memcmp(id, "ibag", 4)) { dst = &t->ibag; count = &t->n_ibag; size = BAG_SIZE; }
    else if (!memcmp(id, "igen", 4)) { dst = &t->igen; count = &t->n_igen; size = GEN_SIZE; }
    if (!dst) return fseek(f, (long)(n + (n & 1)), SEEK_CUR) == 0;
    free(*dst);
    *dst = read_block(f, n);
    if (!*dst) return 0;
    *count = n / size;
    if (n & 1) fseek(f, 1, SEEK_CUR);
    return 1;
}

/// Walks the chunks of the list that ends at [end], keeping the tables and
/// the sample data's position.
static int walk_list(FILE* f, sf2_tables* t, long end) {
    uint8_t h[8];
    while (ftell(f) + 8 <= end && fread(h, 1, 8, f) == 8) {
        const uint32_t n = u32(h + 4);
        const long body = ftell(f);
        if (!memcmp(h, "LIST", 4)) {
            uint8_t kind[4];
            if (fread(kind, 1, 4, f) != 4) return 0;
            if (!walk_list(f, t, body + (long)n)) return 0;
        } else if (!memcmp(h, "smpl", 4)) {
            t->smpl_offset = body;
            t->smpl_count = n / 2;
        } else if (!keep_table(f, t, (const char*)h, n)) {
            return 0;
        }
        if (fseek(f, body + (long)n + (long)(n & 1), SEEK_SET) != 0) return 0;
    }
    return 1;
}

static void free_tables(sf2_tables* t) {
    free(t->shdr);
    free(t->inst);
    free(t->ibag);
    free(t->igen);
}

/// Reads the tables of the SoundFont [f]. Returns 0 when it is not one.
static int read_tables(FILE* f, sf2_tables* t) {
    uint8_t h[12];
    if (fread(h, 1, 12, f) != 12) return 0;
    if (memcmp(h, "RIFF", 4) || memcmp(h + 8, "sfbk", 4)) return 0;
    if (!walk_list(f, t, 8 + (long)u32(h + 4))) return 0;
    // The last record of each table is a terminator ("EOS", "EOI").
    return t->shdr && t->n_shdr > 1 && t->smpl_count > 0;
}

/// Name of sample header [i], NUL-terminated in [out] (21 bytes).
static void sample_name(const sf2_tables* t, uint32_t i, char* out) {
    memcpy(out, t->shdr + i * SHDR_SIZE, 20);
    out[20] = '\0';
}

/// Loads sample [i] as floats into [s]. Returns 0 on a bad header or a
/// failed read.
static int load_sample(FILE* f, const sf2_tables* t, uint32_t i, gf_riff_sample* s) {
    const uint8_t* h = t->shdr + i * SHDR_SIZE;
    const uint32_t start = u32(h + 20), end = u32(h + 24), rate = u32(h + 36);
    if (end <= start || end > t->smpl_count || end - start > MAX_SAMPLE_LEN || rate == 0) return 0;
    const int len = (int)(end - start);
    int16_t* raw = (int16_t*)malloc(sizeof(int16_t) * (size_t)len);
    float* data = (float*)malloc(sizeof(float) * (size_t)len);
    int ok = raw && data && fseek(f, t->smpl_offset + (long)start * 2, SEEK_SET) == 0
          && fread(raw, 2, (size_t)len, f) == (size_t)len;
    if (ok) {
        for (int k = 0; k < len; ++k) {
            // Little-endian on disk; rebuilt byte by byte so a big-endian
            // machine reads it right too.
            const uint8_t* b = (const uint8_t*)&raw[k];
            data[k] = (float)(int16_t)(b[0] | (b[1] << 8)) * (1.0f / 32768.0f);
        }
        s->data = data;
        s->len = len;
        s->rate = (float)rate;
    } else {
        free(data);
    }
    free(raw);
    return ok;
}

/// Adds every sample whose name starts with [prefix] to [dst].
static void load_by_prefix(FILE* f, const sf2_tables* t, const char* prefix,
                           gf_riff_sample* dst, int* n) {
    char name[21];
    for (uint32_t i = 0; i + 1 < t->n_shdr && *n < GF_RIFF_BANK_MAX; ++i) {
        sample_name(t, i, name);
        if (strncmp(name, prefix, strlen(prefix)) != 0) continue;
        if (load_sample(f, t, i, &dst[*n])) (*n)++;
    }
}

/// A recorded slide's sound starts and ends where its envelope (the loudest
/// sample in each 10 ms) passes this share of its peak: before and after,
/// the hand is not yet or no longer moving.
#define SLIDE_TRIM_SHARE 0.1f

/// RMS every slide is brought to, so the slide control sounds alike
/// whichever recording a gesture plays.
#define SLIDE_RMS 0.1f

/// Cuts slide [s] down to where it sounds (SLIDE_TRIM_SHARE) and brings it to
/// SLIDE_RMS. The slide control reads a recording at the finger's speed and
/// can land anywhere in it; in a quiet head or tail the squeak faded out in
/// the middle of a gesture.
static void trim_slide(gf_riff_sample* s) {
    const int win = (int)(0.010f * s->rate) + 1;
    float peak = 0.0f;
    for (int i = 0; i < s->len; ++i) peak = fmaxf(peak, fabsf(s->data[i]));
    if (peak <= 0.0f) return;
    int first = -1, last = -1;
    for (int i0 = 0; i0 < s->len; i0 += win) {
        float m = 0.0f;
        for (int i = i0; i < i0 + win && i < s->len; ++i) m = fmaxf(m, fabsf(s->data[i]));
        if (m < SLIDE_TRIM_SHARE * peak) continue;
        if (first < 0) first = i0;
        last = i0 + win < s->len ? i0 + win : s->len;
    }
    if (first < 0 || last - first < win) return;
    memmove(s->data, s->data + first, sizeof(float) * (size_t)(last - first));
    s->len = last - first;
    double e = 0.0;
    for (int i = 0; i < s->len; ++i) e += (double)s->data[i] * s->data[i];
    const float g = SLIDE_RMS / (float)sqrt(e / s->len);
    for (int i = 0; i < s->len; ++i) s->data[i] *= g;
}

/// Index of the instrument named [name], or -1.
static int find_instrument(const sf2_tables* t, const char* name) {
    char buf[21];
    for (uint32_t i = 0; i + 1 < t->n_inst; ++i) {
        memcpy(buf, t->inst + i * INST_SIZE, 20);
        buf[20] = '\0';
        if (strcmp(buf, name) == 0) return (int)i;
    }
    return -1;
}

/// Whether sample [id] was already loaded as one of the bank's pick attacks.
static int seen_sample(const int* ids, int n, int id) {
    for (int k = 0; k < n; ++k) if (ids[k] == id) return 1;
    return 0;
}

/// Loads the pick attacks: each zone of the instrument "Kof_Ws" maps a key
/// range to one short sample; the lowest key of the range is kept for it.
static void load_picks(FILE* f, const sf2_tables* t, gf_riff_noise_bank* b) {
    const int inst = find_instrument(t, "Kof_Ws");
    if (inst < 0 || !t->ibag || !t->igen) return;
    const uint32_t bag0 = u16(t->inst + (uint32_t)inst * INST_SIZE + 20);
    const uint32_t bag1 = u16(t->inst + (uint32_t)(inst + 1) * INST_SIZE + 20);
    int ids[GF_RIFF_BANK_MAX];
    for (uint32_t z = bag0; z < bag1 && z + 1 < t->n_ibag && b->n_picks < GF_RIFF_BANK_MAX; ++z) {
        const uint32_t g0 = u16(t->ibag + z * BAG_SIZE), g1 = u16(t->ibag + (z + 1) * BAG_SIZE);
        int key = -1, sample = -1;
        for (uint32_t g = g0; g < g1 && g < t->n_igen; ++g) {
            const uint8_t* gen = t->igen + g * GEN_SIZE;
            if (u16(gen) == GEN_KEY_RANGE) key = gen[2];
            if (u16(gen) == GEN_SAMPLE_ID) sample = u16(gen + 2);
        }
        if (key < 0 || sample < 0 || (uint32_t)sample + 1 >= t->n_shdr) continue;
        if (seen_sample(ids, b->n_picks, sample)) continue;
        if (!load_sample(f, t, (uint32_t)sample, &b->picks[b->n_picks])) continue;
        b->pick_key[b->n_picks] = key;
        ids[b->n_picks++] = sample;
    }
}

/// The FG460s's note instruments, softest first, and the top velocity its
/// "FG460s Pure Gtr" preset gives each.
static const struct { const char* name; int top; } k_layers[GF_RIFF_LAYERS] = {
    {"Hbr_Pr", 33}, {"Sft_Pr", 66}, {"Nrm_Pr", 99}, {"Hrd_Pr", 127},
};

/// Loads sample [i] as 16-bit data into note [n], with its loop. Returns 0
/// on a bad header or a failed read.
static int load_note_data(FILE* f, const sf2_tables* t, uint32_t i, gf_riff_note* n) {
    const uint8_t* h = t->shdr + i * SHDR_SIZE;
    const uint32_t start = u32(h + 20), end = u32(h + 24);
    const uint32_t ls = u32(h + 28), le = u32(h + 32), rate = u32(h + 36);
    if (end <= start || end > t->smpl_count || end - start > MAX_NOTE_LEN || rate == 0) return 0;
    const int len = (int)(end - start);
    int16_t* data = (int16_t*)malloc(sizeof(int16_t) * (size_t)len);
    if (!data || fseek(f, t->smpl_offset + (long)start * 2, SEEK_SET) != 0
        || fread(data, 2, (size_t)len, f) != (size_t)len) {
        free(data);
        return 0;
    }
    for (int k = 0; k < len; ++k) {
        // Little-endian on disk, whatever the machine.
        const uint8_t* b = (const uint8_t*)&data[k];
        data[k] = (int16_t)(b[0] | (b[1] << 8));
    }
    n->data = data;
    n->owns = 1;
    n->len = len;
    n->rate = (float)rate;
    n->loop_start = n->loop_end = 0;
    if (ls >= start && le > ls + 4 && le <= end) {
        n->loop_start = (int)(ls - start);
        n->loop_end = (int)(le - start);
    }
    return 1;
}

/// Loads the zones of note instrument [inst] into layer [layer]. With
/// [strict] (the FG460s), single-key looped zones only: a sustained note
/// loops its tail, and the noises the same instrument maps around the notes
/// (slides, finger squeaks) play once. Otherwise every zone, each key of its
/// range sharing its recording.
static void load_layer(FILE* f, const sf2_tables* t, int inst, int layer, int strict,
                       gf_riff_noise_bank* b) {
    const uint32_t bag0 = u16(t->inst + (uint32_t)inst * INST_SIZE + 20);
    const uint32_t bag1 = u16(t->inst + (uint32_t)(inst + 1) * INST_SIZE + 20);
    for (uint32_t z = bag0; z < bag1 && z + 1 < t->n_ibag; ++z) {
        const uint32_t g0 = u16(t->ibag + z * BAG_SIZE), g1 = u16(t->ibag + (z + 1) * BAG_SIZE);
        int lo = -1, hi = -1, sample = -1, root = -1, coarse = 0, fine = 0, loops = 0;
        for (uint32_t g = g0; g < g1 && g < t->n_igen; ++g) {
            const uint8_t* gen = t->igen + g * GEN_SIZE;
            const int op = u16(gen);
            const int amount = (int16_t)u16(gen + 2);
            if (op == GEN_KEY_RANGE) { lo = gen[2]; hi = gen[3]; }
            else if (op == GEN_SAMPLE_ID) sample = u16(gen + 2);
            else if (op == GEN_ROOT_KEY) root = amount;
            else if (op == GEN_COARSE_TUNE) coarse = amount;
            else if (op == GEN_FINE_TUNE) fine = amount;
            else if (op == GEN_SAMPLE_MODES) loops = (amount & 1) != 0;
        }
        if (lo < 0 || hi < lo || sample < 0 || (uint32_t)sample + 1 >= t->n_shdr) continue;
        if (strict && (!loops || lo != hi)) continue;
        gf_riff_note* n = &b->notes[layer][lo];
        if (n->data || !load_note_data(f, t, (uint32_t)sample, n)) continue;
        // A zone that does not loop plays its recording once, whatever loop
        // points the sample header carries.
        if (!loops) n->loop_start = n->loop_end = 0;
        // The sample's own pitch correction, in cents (signed byte 41).
        const int corr = (int8_t)t->shdr[(uint32_t)sample * SHDR_SIZE + 41];
        if (root < 0) root = t->shdr[(uint32_t)sample * SHDR_SIZE + 40];
        // A key K plays the zone's sample shifted by (K + coarse + fine/100)
        // - (root - corr/100) semitones: read at its own rate, it sounds at
        // the key where that shift is zero.
        n->pitch = (float)root - (float)(corr + fine) / 100.0f - (float)coarse;
        b->n_notes++;
        // The rest of the zone's keys play the same recording, shifted.
        for (int k = lo + 1; k <= hi && k < 128; ++k) {
            if (b->notes[layer][k].data) continue;
            b->notes[layer][k] = *n;
            b->notes[layer][k].owns = 0;
        }
    }
}

/// Loads the notes: the FG460s's four velocity layers (see k_layers) when
/// the file has them, else its first instrument as one layer for every
/// velocity.
static void load_notes(FILE* f, const sf2_tables* t, gf_riff_noise_bank* b) {
    if (!t->ibag || !t->igen) return;
    for (int l = 0; l < GF_RIFF_LAYERS; ++l) {
        b->layer_top[l] = k_layers[l].top;
        const int inst = find_instrument(t, k_layers[l].name);
        if (inst >= 0) load_layer(f, t, inst, l, 1, b);
    }
    if (b->n_notes > 0 || t->n_inst < 2) return;
    for (int l = 0; l < GF_RIFF_LAYERS; ++l) b->layer_top[l] = l == 0 ? 127 : 0;
    load_layer(f, t, 0, 0, 0, b);
}

gf_riff_noise_bank* gf_riff_noise_bank_load(const char* path) {
    if (!path) return NULL;
    FILE* f = fopen(path, "rb");
    if (!f) return NULL;
    sf2_tables t;
    memset(&t, 0, sizeof t);
    gf_riff_noise_bank* b = NULL;
    if (read_tables(f, &t)) {
        b = (gf_riff_noise_bank*)calloc(1, sizeof *b);
        if (b) {
            load_by_prefix(f, &t, "ChSld", b->slides, &b->n_slides);
            for (int i = 0; i < b->n_slides; ++i) trim_slide(&b->slides[i]);
            load_by_prefix(f, &t, "FngDrt", b->lifts, &b->n_lifts);
            load_picks(f, &t, b);
            load_notes(f, &t, b);
            if (b->n_slides + b->n_lifts + b->n_picks + b->n_notes == 0) {
                free(b);
                b = NULL;
            }
        }
    }
    free_tables(&t);
    fclose(f);
    return b;
}

void gf_riff_noise_bank_free(gf_riff_noise_bank* b) {
    if (!b) return;
    for (int i = 0; i < b->n_slides; ++i) free(b->slides[i].data);
    for (int i = 0; i < b->n_lifts; ++i) free(b->lifts[i].data);
    for (int i = 0; i < b->n_picks; ++i) free(b->picks[i].data);
    for (int l = 0; l < GF_RIFF_LAYERS; ++l) {
        for (int k = 0; k < 128; ++k) {
            if (b->notes[l][k].owns) free(b->notes[l][k].data);
        }
    }
    free(b);
}
