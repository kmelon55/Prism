// prism-transcribe: the bundled speech engine for models whisper.cpp cannot run.
//
//   prism-transcribe -m model.gguf -f audio.wav -l auto -of output   # writes output.txt
//
// Exits with 4 when decoding stopped early and output.txt holds only the first part.
//
// It accepts the whisper-cli options Prism uses, so both engines share one process contract. Running outside Prism
// keeps an engine crash away from the app and returns the model's memory as soon as a transcription ends.
// Links transcribe.cpp (MIT), fetched and checked by scripts/build-engine.sh.
#include <CTranscribe/transcribe.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

static uint32_t u32(const uint8_t *p) { return (uint32_t)p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24; }
static uint16_t u16(const uint8_t *p) { return (uint16_t)(p[0] | p[1] << 8); }

static void quiet(transcribe_log_level level, const char *message, void *userdata) {
    (void)userdata;
    if (level == TRANSCRIBE_LOG_LEVEL_ERROR) fputs(message, stderr);
}

/// Very short clips make the models invent words ("I'm not sure." for a second of nothing). Trailing silence stops it.
#define MINIMUM_SAMPLES (5 * 16000)
/// The exit code when decoding stopped early: the transcript was written, but speech after it is missing.
#define EXIT_PARTIAL 4

/// Reads a 16 kHz mono 16-bit PCM WAV, the only format Prism records.
static float *read_wav(const char *path, int *count) {
    FILE *file = fopen(path, "rb");
    if (!file) return NULL;
    struct stat info;
    uint8_t *bytes = NULL;
    float *samples = NULL;
    if (fstat(fileno(file), &info) == 0 && info.st_size >= 12 && info.st_size <= 256 * 1024 * 1024) {
        size_t size = (size_t)info.st_size;
        bytes = malloc(size);
        if (bytes && fread(bytes, 1, size, file) == size && !memcmp(bytes, "RIFF", 4) && !memcmp(bytes + 8, "WAVE", 4)) {
            int supported = 0;
            for (size_t offset = 12; offset + 8 <= size;) {
                const uint8_t *chunk = bytes + offset;
                size_t length = u32(chunk + 4), available = size - offset - 8;
                if (!memcmp(chunk, "fmt ", 4) && length >= 16 && length <= available) {
                    uint16_t format = u16(chunk + 8);
                    supported = (format == 1 || format == 0xFFFE) && u16(chunk + 10) == 1 && u32(chunk + 12) == 16000 && u16(chunk + 22) == 16;
                } else if (!memcmp(chunk, "data", 4)) {
                    if (length > available) length = available;
                    if (!supported || length < 2) break;
                    int recorded = (int)(length / 2);
                    *count = recorded < MINIMUM_SAMPLES ? MINIMUM_SAMPLES : recorded;
                    samples = calloc((size_t)*count, sizeof(float));
                    for (int i = 0; samples && i < recorded; i++) samples[i] = (float)(int16_t)u16(chunk + 8 + i * 2) / 32768.0f;
                    break;
                }
                if (length > available) break;
                offset += 8 + length + (length & 1);
            }
        }
    }
    free(bytes);
    fclose(file);
    return samples;
}

int main(int argc, char **argv) {
    const char *model = NULL, *audio = NULL, *output = NULL, *language = NULL;
    for (int i = 1; i < argc; i++) {
        const char *next = i + 1 < argc ? argv[i + 1] : NULL;
        if (!strcmp(argv[i], "--version")) { puts(transcribe_version()); return 0; }
        if (!strcmp(argv[i], "-m") && next) { model = next; i++; }
        else if (!strcmp(argv[i], "-f") && next) { audio = next; i++; }
        else if (!strcmp(argv[i], "-of") && next) { output = next; i++; }
        else if (!strcmp(argv[i], "-l") && next) { language = next; i++; }
        else if (!strcmp(argv[i], "--prompt") && next) i++; // These models take no text hint.
    }
    if (!model || !audio || !output) {
        fputs("usage: prism-transcribe -m model.gguf -f audio.wav [-l auto] -of output\n", stderr);
        return 2;
    }
    if (language && !strcmp(language, "auto")) language = NULL;

    transcribe_log_set(quiet, NULL);
    int count = 0;
    float *samples = read_wav(audio, &count);
    if (!samples) { fputs("The audio must be a 16 kHz mono 16-bit WAV file.\n", stderr); return 3; }

    struct transcribe_session *session = NULL;
    transcribe_status status = transcribe_init_backends_default();
    if (status == TRANSCRIBE_OK) status = transcribe_open(model, NULL, NULL, &session);
    if (status == TRANSCRIBE_OK) {
        struct transcribe_run_params params;
        transcribe_run_params_init(&params);
        params.timestamps = TRANSCRIBE_TIMESTAMPS_NONE;
        params.language = language;
        status = transcribe_run(session, samples, count, &params);
        if (status == TRANSCRIBE_ERR_UNSUPPORTED_LANGUAGE) {
            params.language = NULL;
            status = transcribe_run(session, samples, count, &params);
        }
    }
    int code = 1;
    int partial = status == TRANSCRIBE_ERR_OUTPUT_TRUNCATED || status == TRANSCRIBE_ERR_OUTPUT_REPETITION;
    if (status == TRANSCRIBE_OK || partial) {
        const char *text = transcribe_full_text(session);
        size_t length = strlen(output);
        char *path = malloc(length + 5);
        FILE *file = NULL;
        if (path) {
            memcpy(path, output, length);
            memcpy(path + length, ".txt", 5);
            file = fopen(path, "wb");
        }
        if (file) {
            int written = !text || fputs(text, file) >= 0;
            if (fclose(file) == 0 && written) code = partial ? EXIT_PARTIAL : 0;
        }
        free(path);
        if (code == 1) fputs("Could not write the transcript.\n", stderr);
    } else {
        fprintf(stderr, "Transcription failed: %s\n", transcribe_status_string(status));
    }
    if (session) transcribe_close(session);
    free(samples);
    return code;
}
