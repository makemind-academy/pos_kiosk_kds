/*
 * terminal_sim — a stand-in for the card terminal's secure endpoint.
 *
 * This is NOT the article's subject. It exists so the sample runs end to end
 * without physical hardware, exactly the way the LCD sample simulates an STM32
 * board with a C program: it really compiles, it really runs, and the messages
 * the adapter exchanges with it really go over the wire.
 *
 * What it stands for
 * ------------------
 * A payment terminal keeps card data and approval inside a certified security
 * enclave. Nothing outside it ever sees a PAN. The only thing the outside world
 * can do is ASK for an authorization and receive a verdict. That asymmetry is
 * the whole point of the article, so this simulator models exactly that surface
 * and nothing more:
 *
 *     authorize(amount)  ->  { approved, approvalCode, last4, brand }
 *
 * There is deliberately no way to read a card number here, because there is no
 * way to read one on a real terminal either.
 *
 * Wire format: one JSON request per line in, one JSON reply per line out.
 * On real hardware the same bytes travel over serial/USB instead of stdio.
 *
 * Build: cc -O2 -o terminal_sim terminal_sim.c
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#define LINE_MAX_LEN 4096

/* Approval latency of a real terminal is dominated by the acquirer round trip, not
 * by the local link. We keep a small, varying delay so that timings measured by
 * the article are a real measurement of something, not a constant zero. */
static void simulate_van_latency(void) {
    static unsigned int seed = 20260729u;
    seed = seed * 1103515245u + 12345u;
    long ms = 70 + (long)((seed >> 16) % 90); /* 70..159 ms */
    struct timespec ts;
    ts.tv_sec = ms / 1000;
    ts.tv_nsec = (ms % 1000) * 1000000L;
    nanosleep(&ts, NULL);
}

/* Minimal field readers. The sample keeps its own tiny parser so the tree has
 * no external dependency at all. */
static int json_str(const char *src, const char *key, char *out, size_t cap) {
    char pat[64];
    snprintf(pat, sizeof(pat), "\"%s\"", key);
    const char *p = strstr(src, pat);
    if (!p) return 0;
    p = strchr(p + strlen(pat), ':');
    if (!p) return 0;
    while (*p && *p != '"') p++;
    if (*p != '"') return 0;
    p++;
    size_t n = 0;
    while (*p && *p != '"' && n + 1 < cap) out[n++] = *p++;
    out[n] = '\0';
    return 1;
}

static int json_num(const char *src, const char *key, double *out) {
    char pat[64];
    snprintf(pat, sizeof(pat), "\"%s\"", key);
    const char *p = strstr(src, pat);
    if (!p) return 0;
    p = strchr(p + strlen(pat), ':');
    if (!p) return 0;
    p++;
    while (*p == ' ') p++;
    char *end = NULL;
    double v = strtod(p, &end);
    if (end == p) return 0;
    *out = v;
    return 1;
}

/* State the terminal legitimately owns. Card data is not here, on purpose. */
static long g_approval_seq = 4100;
static long g_approved_count = 0;
static long g_approved_total = 0;

int main(void) {
    char line[LINE_MAX_LEN];
    setvbuf(stdout, NULL, _IOLBF, 0);

    while (fgets(line, sizeof(line), stdin)) {
        double id_d = 0;
        json_num(line, "id", &id_d);
        long id = (long)id_d;

        char tool[128] = {0};
        if (!json_str(line, "tool", tool, sizeof(tool))) {
            printf("{\"id\":%ld,\"ok\":false,\"error\":\"missing tool\"}\n", id);
            continue;
        }

        if (strcmp(tool, "terminal.status") == 0) {
            printf("{\"id\":%ld,\"ok\":true,\"result\":{\"ready\":true,"
                   "\"model\":\"SIM-T1\",\"approvedCount\":%ld,"
                   "\"approvedTotal\":%ld}}\n",
                   id, g_approved_count, g_approved_total);

        } else if (strcmp(tool, "terminal.authorize") == 0) {
            double amount = 0;
            if (!json_num(line, "amount", &amount) || amount <= 0) {
                printf("{\"id\":%ld,\"ok\":false,"
                       "\"error\":\"amount must be positive\"}\n", id);
                continue;
            }
            /* The enclave takes its time; so does a real one. */
            simulate_van_latency();
            g_approval_seq++;
            g_approved_count++;
            g_approved_total += (long)amount;
            /* Note what is NOT in this reply: no card number, no track data.
             * The caller learns that it was approved and nothing else. */
            printf("{\"id\":%ld,\"ok\":true,\"result\":{\"approved\":true,"
                   "\"approvalCode\":\"A%ld\",\"last4\":\"4242\","
                   "\"brand\":\"SIM\",\"amount\":%ld}}\n",
                   id, g_approval_seq, (long)amount);

        } else {
            printf("{\"id\":%ld,\"ok\":false,\"error\":\"unknown tool\"}\n", id);
        }
    }
    return 0;
}
