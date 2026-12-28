// The world's step in C on the Playdate (docs/notes/native.md). The physics itself is the
// Kubb Engine's (native/engine, vendored; tools/physics32.mjs makes the 32-bit form in
// build/native): this file only carries a world across. The SDK gives C no way into a Lua
// table, so source/device/physics.lua packs the world into one string, the world then lives
// here for the whole throw, and each call hands back what the scene needs. A world this does
// not carry is refused, and the Lua runs it.
#include <float.h>
#include <math.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include "pd_api.h"

typedef struct { const char *name; size_t at; char kind; } Fld;
typedef struct Ctx Ctx; typedef struct Body Body;
static void ev_onContact(Ctx *X, float t, Body *a, Body *b, float peak, float net);
static void ev_onGround(Ctx *X, float t, Body *a, float peak, float x, float y, float speed);
#include "phys_gen.h"

// a world with listeners is refused, so these are never reached
static void ev_onContact(Ctx *X, float t, Body *a, Body *b, float peak, float net) { (void)t; (void)a; (void)b; (void)peak; (void)net; X->fault = 1; }
static void ev_onGround(Ctx *X, float t, Body *a, float peak, float x, float y, float speed) { (void)t; (void)a; (void)peak; (void)x; (void)y; (void)speed; X->fault = 1; }

_Static_assert(sizeof(float) == 4 && sizeof(int) == 4 && sizeof(int32_t) == 4, "every field is four bytes");
#define H (X->hand)
#define FRAMES 48   // recorded frames a call can hand back; past them Lua asks again
// the most a reply can hold: every body with every frame, or with every field changed
#define OUT (256 + (CAP_bodies + 1) * (FRAMES * 28 + (COUNT(F_Body) + 1) * 5 + COUNT(ARR_AT) * CAP_slots * 6 + CAP_warm * 28 + 128))
#define COUNT(a) ((int)(sizeof(a) / sizeof *(a)))

static PlaydateAPI *pd;
static const size_t ARR_AT[] = { offsetof(Body, gStamp), offsetof(Body, gN), offsetof(Body, gT1), offsetof(Body, gT2),
	offsetof(Body, gDig), offsetof(Body, gBite), offsetof(Body, gMf), offsetof(Body, gEf), offsetof(Body, gYf) };
static const char *const ARR[] = { "gStamp", "gN", "gT1", "gT2", "gDig", "gBite", "gMf", "gEf", "gYf" };
static const size_t PWN_AT[] = { offsetof(Pw, S), offsetof(Pw, F), offsetof(Pw, N), offsetof(Pw, X), offsetof(Pw, Y), offsetof(Pw, Z) };
static const struct { const char *name; const Fld *f; } SETS[] = {
	{ "body", F_Body }, { "world", F_World }, { "worldTune", F_WTune }, { "bodyTune", F_BTune },
	{ "collideTune", F_CTune }, { "surface", F_Surf }, { "texture", F_Tex }, { "law", F_Law } };

typedef struct { int32_t begun[CAP_bodies + 1], frames, calm, n, awakeMax, contactsMax; } Tape;
typedef struct {
	Ctx ctx;
	int held;             // a world is in here
	int recording;        // and its playback's tape
	Tape tape;
	float frameDt, calmLin2, calmAng2;
	float pose[FRAMES][CAP_bodies + 1][7];
	char out[OUT];
	size_t at;
	int full;             // the reply did not fit
} Kept;
static Kept *K;

// ---- the strings both ways: four bytes a value, little end first, as both machines have them
typedef struct { const char *p; size_t left; int bad; } In;
static void get(In *in, void *to, size_t n) {
	if (in->left < n) { in->bad = 1; memset(to, 0, n); return; }
	memcpy(to, in->p, n); in->p += n; in->left -= n;
}
static int32_t geti(In *in) { int32_t v; get(in, &v, 4); return v; }
static float getf(In *in) { float v; get(in, &v, 4); return v; }
static void getSet(In *in, const Fld *f, void *to) { for (; f->name; f++) get(in, (char *)to + f->at, 4); }
static void put(const void *from, size_t n) {
	if (K->at + n > sizeof K->out) { K->full = 1; return; }
	memcpy(K->out + K->at, from, n); K->at += n;
}
static void puti(int32_t v) { put(&v, 4); }
static void putf(float v) { put(&v, 4); }
static void putb(int v) { unsigned char c = (unsigned char)v; put(&c, 1); }
static int reply(void) {
	if (K->full) { pd->lua->pushNil(); return 1; }
	pd->lua->pushBytes(K->out, K->at);
	return 1;
}

static Ctx *start(void) {
	if (K) return &K->ctx;
	K = pd->system->realloc(NULL, sizeof *K);   // kept for good: about 0.6 MB of the 16
	if (!K) return NULL;
	memset(K, 0, sizeof *K);
	Ctx *X = &K->ctx;
	for (int i = 0; i <= CAP_contacts; i++) {
		H.rec[i].rimFeedback = NIL;
		for (int k = 0; k <= 84; k++) H.rec[i].v[k] = NIL;
		X->world_REC[i] = &H.rec[i];
		X->world_cuts[i] = NIL;
	}
	ctx_init(X);
	for (int k = 0; k < 8; k++) {
		float c = cosf((float)k * 3.141592653589793f / 4), s = sinf((float)k * 3.141592653589793f / 4);
		if (k % 2 == 0) { c = X->collide_RIMC_4[k / 2 + 1]; s = X->collide_RIMS_4[k / 2 + 1]; }
		X->collide_RIMC_8[k + 1] = c; X->collide_RIMS_8[k + 1] = s;
	}
	X->collide_halfSector_4 = cosf(3.141592653589793f / 4);
	X->collide_halfSector_8 = cosf(3.141592653589793f / 8);
	return X;
}

static Body *bodyAt(Ctx *X, In *in) {
	int32_t i = geti(in);
	if (i < 0 || i > H.world.n) { in->bad = 1; return NULL; }
	return i ? &H.body[i] : NULL;
}
static int indexOf(const Body *b) { return b ? (int)b->index : 0; }

// kubbcFields(): the names of what is carried, from the generated tables: "set kind name" lines
static int l_fields(lua_State *L) {
	(void)L;
	if (!start()) { pd->lua->pushNil(); return 1; }
	K->at = 0; K->full = 0;
	for (int s = 0; s < COUNT(SETS); s++)
		for (const Fld *f = SETS[s].f; f->name; f++) {
			put(SETS[s].name, strlen(SETS[s].name)); put(" ", 1); put(&f->kind, 1); put(" ", 1);
			put(f->name, strlen(f->name)); put("\n", 1);
		}
	for (int j = 0; j < COUNT(ARR); j++) { put("slots n ", 8); put(ARR[j], strlen(ARR[j])); put("\n", 1); }
	return reply();
}

// kubbcBegin(world): takes a world in. False: not carried.
static int l_begin(lua_State *L) {
	(void)L;
	size_t len = 0;
	Ctx *X = start();
	const char *text = pd->lua->getArgBytes(1, &len);
	if (!X || !text) { pd->lua->pushBool(0); return 1; }
	static const Note SEEN;
	In in = { text, len, 0 };
	World *w = &H.world;
	K->held = 0;
	X->fault = 0;
	X->world_loneFlight = geti(&in);
	getSet(&in, F_World, w);
	const int32_t nb = w->n;
	if (nb < 1 || nb > CAP_bodies) { pd->lua->pushBool(0); return 1; }
	getSet(&in, F_WTune, &X->world_tune);
	getSet(&in, F_BTune, &X->body_tune);
	getSet(&in, F_CTune, &X->collide_tune);
	getSet(&in, F_Surf, &H.surf);
	H.surf.texture = NULL; H.surf.field = NULL;
	if (geti(&in)) { getSet(&in, F_Tex, &H.texture); H.surf.texture = &H.texture; }
	if (geti(&in)) { getSet(&in, F_Tex, &H.field); H.surf.field = &H.field; }
	w->surface = &H.surf;
	w->law = NULL; w->special = NULL; w->blast = NULL; w->patches = NULL; w->shield = NULL; w->shieldHit = NULL;
	if (geti(&in)) { getSet(&in, F_Law, &H.law); w->law = &H.law; }
	for (int32_t i = 1; i <= nb && !in.bad; i++) {
		Body *b = &H.body[i];
		getSet(&in, F_Body, b);
		if (b->index != i) in.bad = 1;
		b->isle = 0; b->ring = NULL; b->crown = NULL;
		b->propBy = bodyAt(X, &in);
		const int32_t slots = geti(&in);
		if (slots < 0 || slots > CAP_slots) { in.bad = 1; break; }
		for (int j = 0; j < COUNT(ARR_AT); j++) {
			float *to = (float *)(void *)((char *)b + ARR_AT[j]);
			get(&in, to + 1, (size_t)slots * 4);
			for (int32_t q = slots + 1; q <= CAP_slots; q++) to[q] = NIL;
		}
		const int32_t n = geti(&in);
		if (n < 0 || n > CAP_warm - 2) { in.bad = 1; break; }
		b->pw.n = n;
		// (the place past the end is read by the step's own search, so it comes too)
		for (int j = 0; j < COUNT(PWN_AT); j++) {
			float *to = (float *)(void *)((char *)&b->pw + PWN_AT[j]);
			get(&in, to + 1, (size_t)(n + 1) * 4);
			for (int32_t q = n + 2; q <= CAP_warm; q++) to[q] = NIL;
		}
		memset(b->pw.B, 0, sizeof b->pw.B);
		for (int32_t q = 1; q <= n; q++) b->pw.B[q] = bodyAt(X, &in);
		w->bodies[i] = b;
	}
	w->projectile = bodyAt(X, &in);
	w->lone = bodyAt(X, &in);
	w->firstContact = geti(&in) ? (Note *)(uintptr_t)&SEEN : NULL;
	w->firstHit = geti(&in) ? (Note *)(uintptr_t)&SEEN : NULL;
	K->recording = geti(&in);
	if (K->recording) {
		Tape *t = &K->tape;
		K->frameDt = getf(&in); K->calmLin2 = getf(&in); K->calmAng2 = getf(&in);
		t->frames = geti(&in); t->calm = geti(&in); t->awakeMax = geti(&in); t->contactsMax = geti(&in);
		for (int32_t i = 1; i <= nb; i++) t->begun[i] = geti(&in);
	}
	if (in.bad || in.left) { pd->lua->pushBool(0); return 1; }
	H.worldWas = *w;
	memcpy(&H.was[1], &H.body[1], (size_t)nb * sizeof(Body));
	K->held = 1;
	pd->lua->pushBool(1);
	return 1;
}

enum { MOVING, REST, DEADLINE };
#define EPSILON 1e-9f
static int completion(Ctx *X, World *w) {
	return !world_hasAwakeBody(X, w) ? REST : w->time >= world_timeLimit(X, w) - EPSILON ? DEADLINE : MOVING;
}
// A step that runs out of room is dropped and the Lua carries on from the last kept world
// (the engine's native/phys.c, "checkpoint").
static int checkpoint(Ctx *X, int32_t n) { return !n || H.world.contacts > CAP_contacts / 2; }
static void keep(Ctx *X) {
	H.good.world = H.world; memcpy(&H.good.body[1], &H.body[1], (size_t)H.world.n * sizeof(Body));
	H.good.first = H.first; H.good.hit = H.hit;
	H.good.firstWith = H.firstWith; H.good.hitWith = H.hitWith; H.good.epoch = X->world_epoch;
}
static void goBack(Ctx *X) {
	H.world = H.good.world; memcpy(&H.body[1], &H.good.body[1], (size_t)H.world.n * sizeof(Body));
	H.first = H.good.first; H.hit = H.good.hit;
	H.firstWith = H.good.firstWith; H.hitWith = H.good.hitWith; X->world_epoch = H.good.epoch;
}
static void putNote(const Note *now, const Note *was, const Body *with) {
	puti(now != was);
	if (now != was) { putf(now->t); putf(now->x); putf(now->y); putf(now->z); puti(indexOf(with)); }
}
// `lost`: steps dropped when one ran out of room, for the Lua to do again
static void putHead(Ctx *X, int32_t n, int32_t lost, int ends) {
	const World *w = &H.world, *o = &H.worldWas;
	K->at = 0; K->full = 0;
	puti(X->world_epoch); puti(n); puti(X->fault); puti(lost); puti(ends);
	puti(w->steps); puti(w->awakeCount); puti(w->contacts); putf(w->time);
	putNote(w->firstContact, o->firstContact, H.firstWith);
	putNote(w->firstHit, o->firstHit, H.hitWith);
}

// kubbcRun(epoch, stop, seconds): world.run, to rest or to the time `stop`.
static int l_run(lua_State *L) {
	(void)L;
	if (!K || !K->held) { pd->lua->pushNil(); return 1; }
	Ctx *X = &K->ctx;
	World *w = &H.world;
	X->world_epoch = pd->lua->getArgInt(1);
	const float stop = pd->lua->getArgFloat(2);
	int32_t n = 0, kept = 0, lost = 0;
	int ends;
	while (!(ends = completion(X, w)) && w->time < stop - EPSILON) {
		if (checkpoint(X, n)) { keep(X); kept = n; }
		world_step(X, w);
		if (X->fault) { goBack(X); lost = n - kept; n = kept; break; }
		n++;
	}
	putHead(X, n, lost, ends);
	return reply();
}

// kubbcAdvance(epoch, want, left, most): playback.advance's loop. It ends once `want` frames
// are recorded, `left` seconds have gone by, `most` steps are done or the frames are full.
static int l_advance(lua_State *L) {
	(void)L;
	if (!K || !K->held || !K->recording) { pd->lua->pushNil(); return 1; }
	float last = pd->system->getElapsedTime();
	Ctx *X = &K->ctx;
	World *w = &H.world;
	X->world_epoch = pd->lua->getArgInt(1);
	const int32_t want = pd->lua->getArgInt(2);
	const float stop = last + pd->lua->getArgFloat(3);
	const int32_t most = pd->lua->getArgInt(4);
	Tape at = K->tape, good;
	const int32_t nb = w->n, from = at.frames;
	at.n = 0;
	good = at;
	const float dt = X->world_tune.dt;
	int ends = MOVING, full = 0;
	int32_t lost = 0;
	while (at.frames < want) {
		if (checkpoint(X, at.n)) { keep(X); good = at; }
		world_step(X, w);
		if (X->fault) { goBack(X); lost = at.n - good.n; at = good; ends = MOVING; break; }
		at.n++;
		if (w->awakeCount > at.awakeMax) at.awakeMax = w->awakeCount;
		if (w->contacts > at.contactsMax) at.contactsMax = w->contacts;
		ends = completion(X, w);
		for (int over = ends != MOVING;;) {
			if (w->time + dt * 0.5f >= (float)(at.frames + 1) * K->frameDt) ; else if (over) over = 0; else break;
			at.frames++;
			int still = 1;
			for (int32_t i = 1; i <= nb; i++) {
				const Body *b = &H.body[i];
				if (at.begun[i] < 0 && b->everAwake) at.begun[i] = at.frames;
				if (at.begun[i] < 0) continue;
				float *v = K->pose[at.frames - from - 1][i];
				v[0] = b->x; v[1] = b->y; v[2] = b->z; v[3] = b->qw; v[4] = b->qx; v[5] = b->qy; v[6] = b->qz;
				if (still && b->awake && (b->vx * b->vx + b->vy * b->vy + b->vz * b->vz > K->calmLin2
					|| b->wx * b->wx + b->wy * b->wy + b->wz * b->wz > K->calmAng2)) still = 0;
			}
			if (!still) at.calm = -1; else if (at.calm < 0) at.calm = at.frames;
			if (ends && !over) break;
		}
		if (ends || at.n >= most) break;
		// (a step can pass two frames, and the end records one more)
		if (at.frames - from > FRAMES - 4) { full = 1; break; }
		const float now = pd->system->getElapsedTime();
		if (now + (now - last) * 0.5f >= stop) break;
		last = now;
	}
	putHead(X, at.n, lost, ends);
	puti(full); puti(at.frames); puti(at.calm); puti(at.awakeMax); puti(at.contactsMax);
	for (int32_t i = 1; i <= nb; i++) {
		const Body *b = &H.body[i];
		// (a stake never wakes, but it can be touched)
		if (!b->everAwake && b->touched == H.was[i].touched) continue;
		puti(i);
		puti(b->awake | b->toppled << 1 | b->touched << 2 | b->leftPitch << 3 | b->everAwake << 4);
		putf(b->x); putf(b->y); putf(b->z); putf(b->qw); putf(b->qx); putf(b->qy); putf(b->qz);
		putf(b->vx); putf(b->vy); putf(b->vz); putf(b->wx); putf(b->wy); putf(b->wz);
		putf(b->touchT); putf(b->toppleT); putf(b->batonT);
		puti(at.begun[i]);
		if (at.begun[i] >= 0)
			for (int32_t f = at.begun[i] > from ? at.begun[i] : from + 1; f <= at.frames; f++) put(K->pose[f - from - 1][i], 28);
	}
	puti(0);
	K->tape = at;
	return reply();
}

// kubbcState(): everything that changed since the world was taken in, so that the Lua can go
// on from it; the world is let go. Per body: its fields (place, value), its slots (list, place,
// value) and its warm starts.
static void putFields(const Fld *f, const void *now, const void *was) {
	for (int k = 1; f->name; f++, k++) {
		const char *a = (const char *)now + f->at, *b = (const char *)was + f->at;
		if (memcmp(a, b, 4) != 0) { putb(k); put(a, 4); }
	}
	putb(0);
}
static int l_state(lua_State *L) {
	(void)L;
	if (!K || !K->held) { pd->lua->pushNil(); return 1; }
	Ctx *X = &K->ctx;
	const World *w = &H.world;
	K->at = 0; K->full = 0;
	putFields(F_World, w, &H.worldWas);
	puti(indexOf(w->lone));
	for (int32_t i = 1; i <= w->n; i++) {
		const Body *b = &H.body[i];
		Body *o = &H.was[i];
		o->isle = b->isle; o->solveGroup = b->solveGroup; o->manifoldFrame = b->manifoldFrame;   // the C's own marks
		if (memcmp(b, o, sizeof *b) == 0) continue;
		puti(i);
		putFields(F_Body, b, o);
		puti(indexOf(b->propBy));
		for (int j = 0; j < COUNT(ARR_AT); j++) {
			const float *a = (const float *)(const void *)((const char *)b + ARR_AT[j]);
			const float *c = (const float *)(const void *)((const char *)o + ARR_AT[j]);
			for (int q = 1; q <= CAP_slots; q++) if (memcmp(&a[q], &c[q], 4) != 0) { putb(j + 1); putb(q); putf(a[q]); }
		}
		putb(0);
		puti(b->pw.n);
		if (memcmp(&b->pw, &o->pw, sizeof b->pw) == 0) { puti(-1); continue; }
		int32_t last = CAP_warm;   // up to the last place that is not nil
		while (last > 0 && isnil(b->pw.S[last])) last--;
		puti(last);
		for (int32_t q = 1; q <= last; q++) {
			for (int j = 0; j < COUNT(PWN_AT); j++) put((const char *)&b->pw + PWN_AT[j] + (size_t)q * 4, 4);
			puti(indexOf(b->pw.B[q]));
		}
	}
	puti(0);
	K->held = 0;
	return reply();
}

_Static_assert(sizeof(Kept) < 700 * 1024, "the C's world is bigger than docs/notes/native.md says");

#ifdef _WINDLL
__declspec(dllexport)
#endif
int eventHandler(PlaydateAPI *playdate, PDSystemEvent event, uint32_t arg) {
	(void)arg;
	if (event == kEventInit) pd = playdate;
	if (event == kEventInitLua) {
		static const struct { lua_CFunction f; const char *name; } FNS[] = {
			{ l_fields, "kubbcFields" }, { l_begin, "kubbcBegin" }, { l_run, "kubbcRun" }, { l_advance, "kubbcAdvance" }, { l_state, "kubbcState" } };
		for (int i = 0; i < COUNT(FNS); i++) {
			const char *err = NULL;
			if (!pd->lua->addFunction(FNS[i].f, FNS[i].name, &err)) { pd->system->logToConsole("%s: %s", FNS[i].name, err); break; }
		}
	}
	return 0;
}
