/*
 * Speech through Universal Speech, on a thread of its own.
 *
 * Universal Speech talks to JAWS through its COM interface and to NVDA
 * through nvdaControllerClient.dll. Both calls can take a moment, and COM
 * wants to be used from one thread only, so all of it happens on a worker
 * thread and the game never waits for a screen reader.
 *
 * Which engine is used is decided here once a second instead of by
 * Universal Speech itself, for three reasons:
 *   - a screen reader started after the game is picked up at once,
 *   - Narrator is listed by Universal Speech as available but stays silent,
 *   - a JAWS that was closed and started again needs a fresh connection.
 */
#include "helper.h"
#include <objbase.h>
#include <stdio.h>
#include <string.h>

/* parameters of speechGetValue and speechSetValue, see UniversalSpeech.h */
#define SP_RATE                 4
#define SP_ENABLE_NATIVE_SPEECH 0xffff
#define SP_ENGINE               0x40000
#define SP_ENGINE_AVAILABLE     0x50000

typedef int(__cdecl *SayFunction)(const wchar_t *, int);
typedef int(__cdecl *PlainFunction)(void);
typedef int(__cdecl *GetFunction)(int);
typedef int(__cdecl *SetFunction)(int, int);
typedef const wchar_t *(__cdecl *NameFunction)(int);
typedef int(__cdecl *BrailleFunction)(const wchar_t *);

static struct {
	SayFunction say, jaws_say, nvda_say;
	PlainFunction stop, jaws_load, jaws_unload;
	BrailleFunction braille;
	GetFunction get;
	SetFunction set;
	NameFunction name;
} us;

enum { ITEM_SAY, ITEM_STOP, ITEM_BRAILLE };
typedef struct Item {
	struct Item *next;
	int kind, interrupt;
	wchar_t text[1];
} Item;

#define MAX_ENGINES 24
static CRITICAL_SECTION lock;
static HANDLE wake;
static Item *first, *last;
static int waiting;
static volatile LONG started, look_now;

/* settings and state, guarded by lock */
static wchar_t wanted_engine[32];    /* empty: automatic */
static int windows_voice = 1, windows_rate = -1;
static char engine_name[32] = "none", problem[200];
static int engine_ready;
static unsigned spoken, failed;

/* used by the worker only */
static int jaws_index = -1, nvda_index = -1, voice_index = -1, current = -1;
static int applied_rate = -1;
static HWND jaws_window;
static int jaws_connected;
static DWORD jaws_tried;

/* A screen reader that is still starting is there, but takes no text yet.
 * The text is then offered again on every round for this long, in ms. */
#define PATIENCE 10000
static DWORD refused_since;          /* 0: the last text was taken */

/* --------------------------------------------------------------- queue */

static void add(int kind, const char *utf8, int interrupt)
{
	int count = utf8 ? MultiByteToWideChar(CP_UTF8, 0, utf8, -1, NULL, 0) : 1;
	Item *item;
	if (!started || count <= 0) return;
	item = HeapAlloc(GetProcessHeap(), HEAP_ZERO_MEMORY, sizeof(Item) + (size_t)count * sizeof(wchar_t));
	if (!item) return;
	if (utf8) MultiByteToWideChar(CP_UTF8, 0, utf8, -1, item->text, count);
	item->kind = kind;
	item->interrupt = interrupt;
	EnterCriticalSection(&lock);
	if (last) last->next = item; else first = item;
	last = item;
	waiting++;
	LeaveCriticalSection(&lock);
	SetEvent(wake);
}

/*
 * Next item to deliver. Everything in front of the newest interrupting item
 * is out of date by the time it would be spoken, so it is dropped. That
 * keeps speech level with the keys when the player moves quickly.
 */
static Item *take(void)
{
	Item *item, *newest = NULL;
	EnterCriticalSection(&lock);
	for (item = first; item; item = item->next)
		if (item->interrupt || item->kind == ITEM_STOP) newest = item;
	while (newest && first != newest) {
		item = first;
		first = item->next;
		waiting--;
		HeapFree(GetProcessHeap(), 0, item);
	}
	item = first;
	if (item) {
		first = item->next;
		if (!first) last = NULL;
		waiting--;
	}
	LeaveCriticalSection(&lock);
	return item;
}

/* An item that could not be delivered goes back to the front. When something
 * newer cuts it off in the meantime, take() drops it like any other. */
static void put_back(Item *item)
{
	EnterCriticalSection(&lock);
	item->next = first;
	first = item;
	if (!last) last = item;
	waiting++;
	LeaveCriticalSection(&lock);
}

/* -------------------------------------------------------------- engines */

static void set_problem(const char *text)
{
	EnterCriticalSection(&lock);
	lstrcpynA(problem, text, sizeof problem);
	LeaveCriticalSection(&lock);
	if (*text) itb_log("speech: %s", text);
}

static int load_library(void)
{
	wchar_t path[MAX_PATH + 40], *slash, *c;
	HMODULE self = NULL, library;
	GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
		(LPCWSTR)(void *)&load_library, &self);
	if (!GetModuleFileNameW(self, path, MAX_PATH)) return 0;
	/* the mod loader names files with forward slashes */
	for (c = path; *c; c++) if (*c == L'/') *c = L'\\';
	slash = wcsrchr(path, L'\\');
	if (!slash) return 0;
	wcscpy(slash + 1, L"UniversalSpeech.dll");
	library = LoadLibraryExW(path, NULL, LOAD_WITH_ALTERED_SEARCH_PATH);
	if (!library) {
		char text[120];
		snprintf(text, sizeof text, "UniversalSpeech.dll could not be loaded, Windows error %lu", GetLastError());
		set_problem(text);
		return 0;
	}
	*(FARPROC *)&us.say = GetProcAddress(library, "speechSay");
	*(FARPROC *)&us.stop = GetProcAddress(library, "speechStop");
	*(FARPROC *)&us.braille = GetProcAddress(library, "brailleDisplay");
	*(FARPROC *)&us.get = GetProcAddress(library, "speechGetValue");
	*(FARPROC *)&us.set = GetProcAddress(library, "speechSetValue");
	*(FARPROC *)&us.name = GetProcAddress(library, "speechGetString");
	/* The general function reports success even when the screen reader did
	 * not take the text. The ones for a single screen reader tell the truth. */
	*(FARPROC *)&us.jaws_say = GetProcAddress(library, "jfwSayW");
	*(FARPROC *)&us.nvda_say = GetProcAddress(library, "nvdaSayW");
	*(FARPROC *)&us.jaws_load = GetProcAddress(library, "jfwLoad");
	*(FARPROC *)&us.jaws_unload = GetProcAddress(library, "jfwUnload");
	if (!us.say || !us.stop || !us.get || !us.set || !us.name) {
		set_problem("UniversalSpeech.dll lacks a function the mod needs");
		return 0;
	}
	return 1;
}

static void find_engines(void)
{
	int i;
	for (i = 0; i < MAX_ENGINES; i++) {
		const wchar_t *name = us.name(SP_ENGINE + i);
		if (!name || !*name) break;
		if (!_wcsicmp(name, L"Jaws")) jaws_index = i;
		else if (!_wcsicmp(name, L"NVDA")) nvda_index = i;
		else if (!_wcsicmp(name, L"SAPI5")) voice_index = i;
	}
}

static int available(int index)
{
	if (index == jaws_index && index >= 0) return jaws_window != NULL && jaws_connected;
	return index >= 0 && us.get(SP_ENGINE_AVAILABLE + index) != 0;
}

static int find_named(const wchar_t *wanted)
{
	int i;
	for (i = 0; i < MAX_ENGINES; i++) {
		const wchar_t *name = us.name(SP_ENGINE + i);
		if (!name || !*name) break;
		if (!_wcsicmp(name, wanted)) return i;
	}
	return -1;
}

/*
 * JAWS is recognised by its window. Its speech interface is a separate part
 * that may be missing, or not ready while JAWS is still starting. Then the
 * next engine speaks, and JAWS is tried again every few seconds.
 */
static void look_for_jaws(void)
{
	HWND window = FindWindowW(L"JFWUI2", NULL);
	if (window != jaws_window) {
		/* JAWS came, went or was started again: the old connection is dead */
		if (us.jaws_unload) us.jaws_unload();
		jaws_window = window;
		jaws_connected = 0;
		jaws_tried = 0;
		itb_log("speech: JAWS is %s", window ? "running" : "not running");
	}
	if (!window || jaws_connected) return;
	if (jaws_tried && GetTickCount() - jaws_tried < 3000) return;
	jaws_connected = us.jaws_load ? us.jaws_load() : 1;
	if (!jaws_connected && !jaws_tried)
		itb_log("speech: JAWS is running, but its speech interface cannot be reached yet");
	jaws_tried = GetTickCount();
	if (!jaws_tried) jaws_tried = 1;
}

static void choose_engine(void)
{
	wchar_t wanted[32];
	int voice, rate, best = -1;

	EnterCriticalSection(&lock);
	wcscpy(wanted, wanted_engine);
	voice = windows_voice;
	rate = windows_rate;
	LeaveCriticalSection(&lock);

	look_for_jaws();

	/* The chosen program comes first. When it is not running the usual order
	 * applies, because silence would leave the player with nothing. */
	if (wanted[0]) best = find_named(wanted);
	if (best >= 0 && !available(best)) best = -1;
	if (best < 0) {
		if (available(jaws_index)) best = jaws_index;
		else if (available(nvda_index)) best = nvda_index;
		else if (voice) best = voice_index;
	}
	if (best == voice_index && best >= 0 && rate >= 0 && (best != current || rate != applied_rate)) {
		us.set(SP_ENGINE, best);
		us.set(SP_RATE, rate);
		applied_rate = rate;
	}
	if (best == current) return;

	if (current >= 0) us.stop();
	current = best;
	EnterCriticalSection(&lock);
	engine_ready = best >= 0;
	if (best >= 0) {
		us.set(SP_ENGINE, best);
		WideCharToMultiByte(CP_UTF8, 0, us.name(SP_ENGINE + best), -1, engine_name, sizeof engine_name, NULL, NULL);
	} else {
		strcpy(engine_name, "none");
	}
	LeaveCriticalSection(&lock);
	itb_log("speech: engine is now %s", engine_name);
}

/* --------------------------------------------------------------- worker */

static int say_with_current(const Item *item)
{
	if (current == jaws_index && us.jaws_say) return us.jaws_say(item->text, item->interrupt);
	if (current == nvda_index && us.nvda_say) return us.nvda_say(item->text, item->interrupt);
	return us.say(item->text, item->interrupt);
}

/* Notes that a text was refused; true while it is worth offering it again. */
static int offer_again(void)
{
	DWORD time = GetTickCount();
	if (!refused_since) {
		refused_since = time ? time : 1;
		itb_log("speech: %s does not take a text yet", engine_name);
		return 1;
	}
	if (time - refused_since < PATIENCE) return 1;
	if (++failed <= 5) itb_log("speech: %s did not take a text", engine_name);
	return 0;
}

/* Returns 0 when the item has to be delivered again later. */
static int deliver(const Item *item)
{
	int ok = 1, again = 0;
	if (current < 0) choose_engine();
	if (current < 0) { failed++; return 1; }
	switch (item->kind) {
	case ITEM_SAY:
		ok = say_with_current(item);
		if (!ok) {
			/* closed a moment ago? Then somebody else has to say it. */
			int before = current;
			choose_engine();
			if (current >= 0 && current != before) ok = say_with_current(item);
		}
		if (ok) {
			if (refused_since) itb_log("speech: %s takes texts now", engine_name);
			refused_since = 0;
			spoken++;
		} else {
			again = offer_again();
		}
		break;
	case ITEM_STOP: us.stop(); break;
	case ITEM_BRAILLE: if (us.braille) us.braille(item->text); break;
	}
	/* Universal Speech may have moved on to another engine by itself */
	if (us.get(SP_ENGINE) != current) { current = -2; choose_engine(); }
	return !again;
}

static DWORD WINAPI worker(LPVOID unused)
{
	DWORD last_look = 0;
	(void)unused;
	CoInitializeEx(NULL, COINIT_APARTMENTTHREADED);
	if (!load_library()) return 1;
	us.set(SP_ENABLE_NATIVE_SPEECH, 1);
	find_engines();
	for (;;) {
		MSG message;
		Item *item;
		DWORD time;
		MsgWaitForMultipleObjects(1, &wake, FALSE, 250, QS_ALLINPUT);
		while (PeekMessageW(&message, NULL, 0, 0, PM_REMOVE)) {
			TranslateMessage(&message);
			DispatchMessageW(&message);
		}
		time = GetTickCount();
		if (InterlockedExchange(&look_now, 0) || last_look == 0 || time - last_look >= 1000) {
			last_look = time ? time : 1;
			choose_engine();
		}
		while ((item = take()) != NULL) {
			if (!deliver(item)) { put_back(item); break; }
			HeapFree(GetProcessHeap(), 0, item);
		}
	}
	return 0;
}

/* ------------------------------------------------------------- Lua side */

/* speech_start([engine name or "auto"], [use Windows voice], [voice rate]) */
static int l_start(lua_State *L)
{
	const char *engine = lua_isnone_or_nil(L, 1) ? "auto" : luaL_checklstring(L, 1, NULL);
	int voice = lua_isnone_or_nil(L, 2) ? 1 : lua_toboolean(L, 2);
	int rate = lua_isnone_or_nil(L, 3) ? -1 : (int)luaL_checkinteger(L, 3);
	int begin = 0;

	if (!started) {
		InitializeCriticalSection(&lock);
		wake = CreateEventW(NULL, FALSE, FALSE, NULL);
		begin = 1;
	}
	EnterCriticalSection(&lock);
	wanted_engine[0] = 0;
	if (_stricmp(engine, "auto") != 0)
		MultiByteToWideChar(CP_UTF8, 0, engine, -1, wanted_engine, 32);
	windows_voice = voice;
	windows_rate = rate;
	LeaveCriticalSection(&lock);
	if (begin) {
		HANDLE thread;
		InterlockedExchange(&started, 1);
		thread = CreateThread(NULL, 0, worker, NULL, 0, NULL);
		if (thread) CloseHandle(thread);
		else set_problem("the speech thread could not be started");
	} else {
		InterlockedExchange(&look_now, 1);
		SetEvent(wake);
	}
	lua_pushboolean(L, 1);
	return 1;
}

/* say(text, interrupt) */
static int l_say(lua_State *L)
{
	add(ITEM_SAY, luaL_checklstring(L, 1, NULL), lua_toboolean(L, 2));
	return 0;
}

static int l_braille(lua_State *L)
{
	add(ITEM_BRAILLE, luaL_checklstring(L, 1, NULL), 0);
	return 0;
}

/* hush() stops speech and forgets everything that waits */
static int l_hush(lua_State *L)
{
	(void)L;
	add(ITEM_STOP, NULL, 1);
	return 0;
}

/* speech_state() -> engine name, ready, problem, spoken, failed, waiting */
static int l_state(lua_State *L)
{
	char name[32], text[200];
	int ready = 0, queue = 0;
	name[0] = text[0] = 0;
	if (started) {
		EnterCriticalSection(&lock);
		strcpy(name, engine_name);
		strcpy(text, problem);
		ready = engine_ready;
		queue = waiting;
		LeaveCriticalSection(&lock);
	}
	lua_pushstring(L, name);
	lua_pushboolean(L, ready);
	lua_pushstring(L, text);
	lua_pushnumber(L, spoken);
	lua_pushnumber(L, failed);
	lua_pushnumber(L, queue);
	return 6;
}

void speech_register(lua_State *L)
{
	itb_register(L, "speech_start", l_start);
	itb_register(L, "say", l_say);
	itb_register(L, "braille", l_braille);
	itb_register(L, "hush", l_hush);
	itb_register(L, "speech_state", l_state);
}
