/*
 * Scene recorder.
 *
 * The game draws its interface anew in every frame by calling one drawing
 * function per window and per control, and every text passes through one text
 * function. This file wraps those functions and writes down what they are
 * asked to draw: which window, which control, which text, in which order.
 *
 * Nothing is taken from the screen. The texts are the original characters,
 * read before they become a picture, so resolution, scaling and full screen
 * play no part.
 *
 * This file is compiled without SSE instructions (see build.sh), because the
 * text function receives two of its arguments in SSE registers.
 */
#include "helper.h"
#include "game_1_2_93.h"
#include <string.h>

#define MAX_WINDOWS  64
#define MAX_CONTROLS 600
#define MAX_TEXTS    1600
#define MAX_PICTURES 6000
#define MAX_CALLERS  10
#define ARENA_SIZE   196608
#define MAX_DEPTH    48

typedef struct {
	int hook, parent;
	uint32_t object;
	uint8_t open;
} Window;

typedef struct {
	int hook, window, parent;
	uint32_t object;
	int32_t rect[4];
	uint8_t kind, focus, enabled, hovered, held, checked;
	uint32_t value;              /* slider position, bits of a float */
	int id_at, id_len;           /* text id of the label, or setting name */
} Control;

typedef struct {
	uint32_t x, y;               /* bits of floats */
	int32_t wrap, font_type;
	uint32_t font;
	int window, control;
	int at, len;
	int role, button;            /* button: controller button of a hint */
	uint32_t from;               /* address in the function that asked for it */
	uint32_t place[4];           /* scale and origin at the time, bits of floats */
	uint32_t colour[4];          /* red, green, blue, alpha: bits of floats, 0 to 1 */
	uint32_t caller[MAX_CALLERS];
} Text;

typedef struct {
	unsigned number, dropped;
	int windows, controls, texts, pictures, used;
	uint32_t content_hash, state_hash, look_hash;
	Window window[MAX_WINDOWS];
	Control control[MAX_CONTROLS];
	Text text[MAX_TEXTS];
	Picture picture[MAX_PICTURES];
	char arena[ARENA_SIZE];
} Frame;

/* A text with less red than this is grey: 200 of 255 as the bits of a float.
 * Floats that are not negative have the order of their bits. */
#define DIM 0x3f48c8c9u

static Frame frames[2];
static Frame *now = &frames[0], *done = &frames[1];
static unsigned frame_number;
static int installed, recording;

/* what is being drawn at the moment */
static struct { int is_control, index; } stack[MAX_DEPTH];
static int depth;

/* used by the assembler part below */
void *itb_tramp[GAME_HOOK_COUNT] __attribute__((used));
void *itb_text_tramp __attribute__((used));
void *itb_picture_tramp __attribute__((used));

/* -------------------------------------------------------------- hashes */

static uint32_t hash_bytes(uint32_t h, const void *data, int size)
{
	const uint8_t *p = data;
	while (size-- > 0) { h ^= *p++; h *= 16777619u; }
	return h;
}

/* ------------------------------------------------------------- recording */

static int store(const char *text, int length)
{
	int at = now->used, i;
	if (at + length + 1 > ARENA_SIZE) { now->dropped++; return -1; }
	for (i = 0; i < length; i++) now->arena[at + i] = text[i];
	now->arena[at + length] = 0;
	now->used = at + length + 1;
	return at;
}

static int store_string(uint32_t object, int offset, int *length)
{
	const uint8_t *s = (const uint8_t *)(uintptr_t)object + offset;
	uint32_t size = *(const uint32_t *)(s + 16), room = *(const uint32_t *)(s + 20);
	const char *text = room > 15 ? *(const char *const *)s : (const char *)s;
	*length = 0;
	if (size == 0 || size > room || size > 200 || !text) return -1;
	*length = (int)size;
	return store(text, (int)size);
}

static int innermost(int want_control)
{
	int i;
	for (i = depth - 1; i >= 0; i--)
		if (stack[i].is_control == want_control) return stack[i].index;
	return -1;
}

static void frame_begin(void)
{
	now->windows = now->controls = now->texts = now->pictures = now->used = 0;
	now->dropped = 0;
	depth = 0;
	recording = 1;
	matrix_frame();
	input_frame();
}

static void frame_end(void)
{
	uint32_t content = 2166136261u, state = 2166136261u, look = 2166136261u;
	Frame *finished = now;
	int i;

	for (i = 0; i < finished->texts; i++) {
		const Text *t = &finished->text[i];
		uint8_t dim = t->colour[0] < DIM;
		content = hash_bytes(content, finished->arena + t->at, t->len + 1);
		look = hash_bytes(look, &dim, 1);
	}
	for (i = 0; i < finished->windows; i++) {
		const Window *w = &finished->window[i];
		state = hash_bytes(state, &w->object, 4);
		state = hash_bytes(state, &w->open, 1);
	}
	for (i = 0; i < finished->controls; i++) {
		const Control *c = &finished->control[i];
		uint8_t s[4] = { c->focus, c->enabled, c->checked, c->hovered };
		state = hash_bytes(state, &c->object, 4);
		state = hash_bytes(state, s, 4);
		state = hash_bytes(state, &c->value, 4);
		/* The size of the picture may change while the game runs. The first
		 * drawing after that gives some buttons a wrong frame, and only the
		 * next one puts it right. */
		look = hash_bytes(look, c->rect, sizeof c->rect);
	}
	finished->content_hash = content;
	finished->state_hash = state;
	finished->look_hash = look;
	finished->number = ++frame_number;
	now = done;
	done = finished;
	recording = 0;
	depth = 0;
}

/* called by the assembler part before a wrapped drawing function */
void __cdecl __attribute__((used)) itb_enter(int hook, uint32_t object)
{
	const GameHook *g = &game_hooks[hook];
	if (g->kind == KIND_FRAME) { frame_begin(); return; }
	if (!recording) return;
	if (depth >= MAX_DEPTH) { now->dropped++; depth++; return; }

	if (g->kind == KIND_WINDOW || g->kind == KIND_SCREEN) {
		int index = -1;
		if (now->windows < MAX_WINDOWS) {
			Window *w = &now->window[index = now->windows++];
			w->hook = hook;
			w->parent = innermost(0);
			w->object = object;
			w->open = 0;
		} else now->dropped++;
		stack[depth].is_control = 0;
		stack[depth].index = index;
	} else {
		int index = -1;
		if (now->controls < MAX_CONTROLS) {
			Control *c = &now->control[index = now->controls++];
			c->hook = hook;
			c->kind = g->kind;
			c->window = innermost(0);
			c->parent = innermost(1);
			c->object = object;
		} else now->dropped++;
		stack[depth].is_control = 1;
		stack[depth].index = index;
	}
	depth++;
}

/* The state is read after drawing: a toggle takes over its value from the
 * settings while it is drawn. */
static void read_control(Control *c)
{
	const uint8_t *o = (const uint8_t *)(uintptr_t)c->object;
	int i;
	c->held = c->checked = c->hovered = 0;
	c->value = 0;
	c->id_at = -1;
	c->id_len = 0;
	if (c->kind == KIND_BUTTON) {
		for (i = 0; i < 4; i++) c->rect[i] = ((const int32_t *)(o + BTN_RECT))[i];
		c->enabled = o[BTN_ENABLED];
		c->hovered = o[BTN_HOVERED];
		c->held = o[BTN_HELD];
		c->focus = o[BTN_FORCED];
		c->id_at = store_string(c->object, BTN_LABEL, &c->id_len);
	} else {
		for (i = 0; i < 4; i++) c->rect[i] = ((const int32_t *)(o + ITEM_RECT))[i];
		c->focus = o[ITEM_FOCUS];
		if (c->kind == KIND_TOGGLE) {
			c->checked = o[TGL_CHECKED];
			c->enabled = o[TGL_ENABLED];
			c->id_at = store_string(c->object, TGL_KEY, &c->id_len);
		} else {
			c->value = *(const uint32_t *)(o + SLD_VALUE);
			c->enabled = o[SLD_ENABLED];
		}
	}
}

/* called by the assembler part after a wrapped drawing function */
void __cdecl __attribute__((used)) itb_leave(int hook)
{
	const GameHook *g = &game_hooks[hook];
	if (g->kind == KIND_FRAME) { if (recording) frame_end(); return; }
	if (!recording || depth <= 0) return;
	depth--;
	if (depth >= MAX_DEPTH) return;
	if (stack[depth].index < 0) return;
	if (stack[depth].is_control) read_control(&now->control[stack[depth].index]);
	else {
		/* parts of a screen that are no windows of their own have no open
		 * flag; being drawn, they are open */
		Window *w = &now->window[stack[depth].index];
		w->open = g->kind == KIND_SCREEN ? 1 : ((const uint8_t *)(uintptr_t)w->object)[WIN_OPEN];
	}
}

/*
 * The game draws titles twice, once as a shadow. Equal texts at equal places
 * inside different parts of a window are no shadows: three pilots may have
 * earned the same. Only bits are compared here, no floating point is used.
 */
static int repeats_previous(const Text *t)
{
	const Text *p = t - 1;
	int i;
	if (now->texts == 0 || p->len != t->len || p->x != t->x || p->y != t->y
		|| p->window != t->window || p->control != t->control) return 0;
	for (i = 0; i < 4; i++)
		if (p->place[i] != t->place[i]) return 0;
	for (i = 0; i < t->len; i++)
		if (now->arena[p->at + i] != now->arena[t->at + i]) return 0;
	return 1;
}

/*
 * Called at the entry of the text function. saved points at the registers
 * the assembler part stored: xmm2 (x), xmm3 (y), flags, the eight general
 * registers, then the game's own stack with the return address first.
 */
void __cdecl __attribute__((used)) itb_on_text(const uint32_t *saved)
{
	const uint32_t *registers = saved + 9;      /* edi esi ebp esp ebx edx ecx eax */
	const uint32_t *arguments = registers + 8;
	const char *string = (const char *)(uintptr_t)arguments[4];
	const uint32_t *colours;
	uintptr_t frame, low, high, frame_of[MAX_CALLERS];
	Text *t;
	int i, step, length = 0;

	if (!recording || !string) return;
	while (string[length] && length < 4000) length++;
	if (length == 0) return;
	if (now->texts >= MAX_TEXTS) { now->dropped++; return; }
	t = &now->text[now->texts];
	t->at = store(string, length);
	if (t->at < 0) return;
	t->len = length;
	t->x = saved[0];
	t->y = saved[4];
	t->wrap = (int32_t)arguments[1];
	t->font_type = (int32_t)arguments[2];
	t->font = registers[5];                   /* edx */
	t->window = innermost(0);
	t->control = innermost(1);
	if (t->control >= 0 && now->control[t->control].window != t->window) t->control = -1;
	matrix_place(t->place);
	/* the game does not take every colour off this list again, so the list
	   grows all the time during a battle: only its end is of interest */
	colours = (const uint32_t *)GAME(VA_COLOUR_STACK);
	for (i = 0; i < 4; i++)
		t->colour[i] = colours[1] > colours[0] && ((colours[1] - colours[0]) & 15) == 0
			? ((const uint32_t *)(uintptr_t)(colours[1] - 16))[i] : 0x3f800000u;
	if (repeats_previous(t)) {
		/* the second one lies on top, so its colour counts */
		for (i = 0; i < 4; i++) t[-1].colour[i] = t->colour[i];
		now->used = t->at;
		return;
	}
	now->texts++;

	/* who asked for this text: the return addresses up the stack */
	for (i = 0; i < MAX_CALLERS; i++) { t->caller[i] = 0; frame_of[i] = 0; }
	t->caller[0] = arguments[0] - (uint32_t)itb_delta;
	low = (uintptr_t)saved;
	__asm__("movl %%fs:4, %0" : "=r"(high));      /* upper end of the stack */
	high -= 8;
	frame = registers[2];
	for (i = 1; i < MAX_CALLERS; i++) {
		uintptr_t next;
		if (frame <= low || frame > high || (frame & 3)) break;
		t->caller[i] = ((const uint32_t *)frame)[1] - (uint32_t)itb_delta;
		next = ((const uint32_t *)frame)[0];
		if (next <= frame || next > high || (next & 3)) break;
		frame_of[i] = next;                   /* frame of the asking function */
		frame = next;
	}

	t->role = ROLE_TEXT;
	t->button = -1;
	for (step = 0; step < MAX_CALLERS - 1; step++)
		if (t->caller[step] < TEXT_HELPERS_FROM || t->caller[step] >= TEXT_HELPERS_TO) break;
	t->from = t->caller[step];
	for (i = 0; i < TEXT_ROLE_COUNT; i++) {
		const TextRole *r = &text_roles[i];
		if (t->from < r->from || t->from >= r->to) continue;
		t->role = r->role;
		if (r->role == ROLE_HINT && frame_of[step])
			t->button = *(const int32_t *)(frame_of[step] - HINT_BUTTON_LOCAL);
		break;
	}
}

/*
 * Called at the entry of the function that draws a whole picture. saved
 * points at xmm2 (x), xmm3 (y), the eight general registers with the
 * texture in ecx, the return address and then width, height, one more
 * value, red, green, blue, alpha. Only bits are moved here, no floating
 * point register is touched.
 */
void __cdecl __attribute__((used)) itb_on_picture(const uint32_t *saved)
{
	const uint32_t *arguments = saved + 17;
	Picture *p;
	if (!recording) return;
	if (now->pictures >= MAX_PICTURES) { now->dropped++; return; }
	p = &now->picture[now->pictures++];
	p->texture = saved[14];
	p->x = saved[0];
	p->y = saved[4];
	p->w = arguments[0];
	p->h = arguments[1];
	p->colour[0] = arguments[3];
	p->colour[1] = arguments[4];
	p->colour[2] = arguments[5];
	p->colour[3] = arguments[6];
	matrix_place(p->place);
	p->window = innermost(0);
	p->control = innermost(1);
	p->order = now->texts;
}

/* ------------------------------------------------------ assembler part */

/*
 * itb_wrap stands in front of a drawing function f(this). A small piece of
 * code per function pushes the number of the hook and jumps here:
 *   itb_enter(hook, this); original(this); itb_leave(hook);
 */
void itb_wrap(void);
__asm__(
	".text\n.globl _itb_wrap\n"
	"_itb_wrap:\n"
	"	pushl %ecx\n"
	"	pushl %ecx\n"
	"	pushl 8(%esp)\n"
	"	call _itb_enter\n"
	"	addl $8, %esp\n"
	"	popl %ecx\n"
	"	movl (%esp), %eax\n"
	"	call *_itb_tramp(,%eax,4)\n"
	"	call _itb_leave\n"
	"	addl $4, %esp\n"
	"	ret\n");

/* itb_text_entry looks at the arguments of the text function and then lets
 * it run unchanged. Every register is put back as it was. */
void itb_text_entry(void);
__asm__(
	".text\n.globl _itb_text_entry\n"
	"_itb_text_entry:\n"
	"	pushal\n"
	"	pushfl\n"
	"	subl $32, %esp\n"
	"	movdqu %xmm2, (%esp)\n"
	"	movdqu %xmm3, 16(%esp)\n"
	"	movl %esp, %eax\n"
	"	subl $108, %esp\n"
	"	fnsave (%esp)\n"
	"	subl $64, %esp\n"
	"	movdqu %xmm0, (%esp)\n"
	"	movdqu %xmm1, 16(%esp)\n"
	"	movdqu %xmm4, 32(%esp)\n"
	"	movdqu %xmm5, 48(%esp)\n"
	"	cld\n"
	"	pushl %eax\n"
	"	call _itb_on_text\n"
	"	addl $4, %esp\n"
	"	movdqu (%esp), %xmm0\n"
	"	movdqu 16(%esp), %xmm1\n"
	"	movdqu 32(%esp), %xmm4\n"
	"	movdqu 48(%esp), %xmm5\n"
	"	addl $64, %esp\n"
	"	frstor (%esp)\n"
	"	addl $108, %esp\n"
	"	movdqu (%esp), %xmm2\n"
	"	movdqu 16(%esp), %xmm3\n"
	"	addl $32, %esp\n"
	"	popfl\n"
	"	popal\n"
	"	jmp *_itb_text_tramp\n");

/* The same for pictures. itb_on_picture is compiled without any use of SSE
 * or floating point registers, so the general ones are all that is saved. */
void itb_picture_entry(void);
__asm__(
	".text\n.globl _itb_picture_entry\n"
	"_itb_picture_entry:\n"
	"	pushal\n"
	"	subl $32, %esp\n"
	"	movdqu %xmm2, (%esp)\n"
	"	movdqu %xmm3, 16(%esp)\n"
	"	cld\n"
	"	pushl %esp\n"
	"	call _itb_on_picture\n"
	"	addl $36, %esp\n"
	"	popal\n"
	"	jmp *_itb_picture_tramp\n");

/* ------------------------------------------------------------ installing */

static const uint8_t usual_start[5] = { 0x55, 0x8b, 0xec, 0x6a, 0xff };
static const uint8_t other_start[6] = { 0x55, 0x8b, 0xec, 0x83, 0xe4, 0xf8 };

static int start_is_known(unsigned va, int length)
{
	return memcmp((const void *)GAME(va), length == 5 ? usual_start : other_start, (size_t)length) == 0;
}

static void write_jump(uint8_t *at, const void *target)
{
	int32_t distance = (int32_t)((const uint8_t *)target - (at + 5));
	at[0] = 0xe9;
	memcpy(at + 1, &distance, 4);
}

/* copies the first bytes of a function and continues behind them */
static uint8_t *make_trampoline(uint8_t *room, uint8_t *function, int length)
{
	memcpy(room, function, (size_t)length);
	write_jump(room + length, function + length);
	return room + length + 5;
}

static int redirect(uint8_t *function, int length, const void *target)
{
	DWORD old;
	if (!VirtualProtect(function, (SIZE_T)length, PAGE_EXECUTE_READWRITE, &old)) return 0;
	write_jump(function, target);
	if (length > 5) memset(function + 5, 0x90, (size_t)length - 5);
	VirtualProtect(function, (SIZE_T)length, old, &old);
	FlushInstructionCache(GetCurrentProcess(), function, (SIZE_T)length);
	return 1;
}

int scene_installed(void) { return installed; }

int scene_install(const char **why)
{
	uint8_t *room, *start;
	uint8_t *entry[GAME_HOOK_COUNT];
	DWORD old;
	int i;

	if (installed) return 1;

	/* look at every function first, change something only if all are right */
	if (!start_is_known(VA_TEXT, 5)) {
		*why = "the text function of the game looks different, perhaps because of another tool";
		return 0;
	}
	if (!start_is_known(VA_PICTURE, 6)) {
		*why = "the picture function of the game looks different, perhaps because of another tool";
		return 0;
	}
	for (i = 0; i < GAME_HOOK_COUNT; i++) {
		if (!start_is_known(game_hooks[i].va, game_hooks[i].len)) {
			*why = "a drawing function of the game looks different, perhaps because of another tool";
			return 0;
		}
	}

	room = start = VirtualAlloc(NULL, 4096, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
	if (!room) { *why = "no memory for the hooks"; return 0; }

	itb_text_tramp = room;
	room = make_trampoline(room, (uint8_t *)GAME(VA_TEXT), 5);
	itb_picture_tramp = room;
	room = make_trampoline(room, (uint8_t *)GAME(VA_PICTURE), 6);
	for (i = 0; i < GAME_HOOK_COUNT; i++) {
		itb_tramp[i] = room;
		room = make_trampoline(room, (uint8_t *)GAME(game_hooks[i].va), game_hooks[i].len);
		entry[i] = room;
		*room++ = 0x68;                         /* push the hook number */
		memcpy(room, &i, 4);
		room += 4;
		write_jump(room, (const void *)itb_wrap);
		room += 5;
	}
	if (!VirtualProtect(start, 4096, PAGE_EXECUTE_READ, &old)) {
		*why = "the hooks could not be made executable";
		return 0;
	}
	FlushInstructionCache(GetCurrentProcess(), start, 4096);

	for (i = 0; i < GAME_HOOK_COUNT; i++) {
		if (!redirect((uint8_t *)GAME(game_hooks[i].va), game_hooks[i].len, entry[i])) {
			*why = "Windows did not allow the hooks";
			return 0;
		}
	}
	if (!redirect((uint8_t *)GAME(VA_TEXT), 5, (const void *)itb_text_entry)) {
		*why = "Windows did not allow the text hook";
		return 0;
	}
	if (!redirect((uint8_t *)GAME(VA_PICTURE), 6, (const void *)itb_picture_entry)) {
		*why = "Windows did not allow the picture hook";
		return 0;
	}
	if (!matrix_install()) {
		*why = "Windows did not allow following the origin of the pictures";
		return 0;
	}
	installed = 1;
	itb_log("hooks installed: %d drawing functions, the text and the picture function", GAME_HOOK_COUNT);
	return 1;
}

/* ----------------------------------------------------------- Lua side */

const Picture *scene_pictures(int *count)
{
	*count = done->pictures;
	return done->picture;
}

/*
 * frame() -> number of the last finished frame, content hash, state hash,
 * and a hash that changes when a text turns grey or bright
 */
static int l_frame(lua_State *L)
{
	lua_pushnumber(L, done->number);
	lua_pushnumber(L, done->content_hash);
	lua_pushnumber(L, done->state_hash);
	lua_pushnumber(L, done->look_hash);
	return 4;
}

static void set_number(lua_State *L, const char *name, double value)
{
	lua_pushnumber(L, value);
	lua_setfield(L, -2, name);
}

static void set_flag(lua_State *L, const char *name, int value)
{
	lua_pushboolean(L, value != 0);
	lua_setfield(L, -2, name);
}

static void set_text(lua_State *L, const char *name, const char *value)
{
	lua_pushstring(L, value);
	lua_setfield(L, -2, name);
}

static float as_float(uint32_t bits)
{
	float f;
	memcpy(&f, &bits, 4);
	return f;
}

/*
 * scene([with_callers]) -> table of the last finished frame:
 *   number, dropped,
 *   windows[i]  = class, object, parent, open
 *   controls[i] = class, kind, object, window, parent, x, y, w, h, focus,
 *                 enabled, hovered, held, checked, value, id
 *   texts[i]    = s, x, y, ax, ay (place on the screen of the game), wrap,
 *                 size, font, window, control, role, button, from (address in
 *                 the function that asked for it), r, g, b, a, callers (only
 *                 when asked for)
 * Indexes count from 1, 0 means none.
 */
static int l_scene(lua_State *L)
{
	static const char *const kinds[] = { "frame", "window", "screen", "button", "toggle", "slider" };
	static const char *const roles[] = {
		"text", "title", "heading", "boxtitle", "boxtext", "hint",
		"weapon", "upgrade", "pilot", "tip", "unit", "tile",
	};
	const Frame *f = done;
	int callers = lua_toboolean(L, 1), i, k;

	lua_createtable(L, 0, 6);
	set_number(L, "number", f->number);
	set_number(L, "dropped", f->dropped);
	set_number(L, "content", f->content_hash);
	set_number(L, "state", f->state_hash);

	lua_createtable(L, f->windows, 0);
	for (i = 0; i < f->windows; i++) {
		const Window *w = &f->window[i];
		lua_createtable(L, 0, 4);
		set_text(L, "class", game_hooks[w->hook].name);
		set_number(L, "object", w->object);
		set_number(L, "parent", w->parent + 1);
		set_flag(L, "open", w->open);
		lua_rawseti(L, -2, i + 1);
	}
	lua_setfield(L, -2, "windows");

	lua_createtable(L, f->controls, 0);
	for (i = 0; i < f->controls; i++) {
		const Control *c = &f->control[i];
		lua_createtable(L, 0, 16);
		set_text(L, "class", game_hooks[c->hook].name);
		set_text(L, "kind", kinds[c->kind]);
		set_number(L, "object", c->object);
		set_number(L, "window", c->window + 1);
		set_number(L, "parent", c->parent + 1);
		set_number(L, "x", c->rect[0]);
		set_number(L, "y", c->rect[1]);
		set_number(L, "w", c->rect[2]);
		set_number(L, "h", c->rect[3]);
		set_flag(L, "focus", c->focus);
		set_flag(L, "enabled", c->enabled);
		set_flag(L, "hovered", c->hovered);
		set_flag(L, "held", c->held);
		if (c->kind == KIND_TOGGLE) set_flag(L, "checked", c->checked);
		if (c->kind == KIND_SLIDER) set_number(L, "value", as_float(c->value));
		if (c->id_at >= 0) {
			lua_pushlstring(L, f->arena + c->id_at, (size_t)c->id_len);
			lua_setfield(L, -2, "id");
		}
		lua_rawseti(L, -2, i + 1);
	}
	lua_setfield(L, -2, "controls");

	lua_createtable(L, f->texts, 0);
	for (i = 0; i < f->texts; i++) {
		const Text *t = &f->text[i];
		lua_createtable(L, 0, 18);
		lua_pushlstring(L, f->arena + t->at, (size_t)t->len);
		lua_setfield(L, -2, "s");
		set_number(L, "x", as_float(t->x));
		set_number(L, "y", as_float(t->y));
		set_number(L, "ax", as_float(t->x) * as_float(t->place[0]) + as_float(t->place[2]));
		set_number(L, "ay", as_float(t->y) * as_float(t->place[1]) + as_float(t->place[3]));
		set_number(L, "from", t->from);
		set_number(L, "wrap", t->wrap);
		set_number(L, "size", t->font_type);
		set_number(L, "font", t->font);
		set_number(L, "window", t->window + 1);
		set_number(L, "control", t->control + 1);
		set_text(L, "role", roles[t->role]);
		if (t->role == ROLE_HINT) set_number(L, "button", t->button);
		set_number(L, "r", as_float(t->colour[0]) * 255);
		set_number(L, "g", as_float(t->colour[1]) * 255);
		set_number(L, "b", as_float(t->colour[2]) * 255);
		set_number(L, "a", as_float(t->colour[3]) * 255);
		if (callers) {
			lua_createtable(L, MAX_CALLERS, 0);
			for (k = 0; k < MAX_CALLERS && t->caller[k]; k++) {
				lua_pushnumber(L, t->caller[k]);
				lua_rawseti(L, -2, k + 1);
			}
			lua_setfield(L, -2, "callers");
		}
		lua_rawseti(L, -2, i + 1);
	}
	lua_setfield(L, -2, "texts");
	return 1;
}

void scene_register(lua_State *L)
{
	itb_register(L, "frame", l_frame);
	itb_register(L, "scene", l_scene);
}
