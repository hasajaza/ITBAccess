/*
 * Input for the game.
 *
 * The game has its own controller mode in which every menu has a focus and
 * the battle has a tile cursor. The mod uses that mode: it hands the game
 * the same events a controller would send, and the game's own code does the
 * rest. A mouse event is only sent for the few places that have no
 * controller handling, to the live position of the button.
 */
#include "helper.h"
#include "game_1_2_93.h"
#include <string.h>

/* event numbers and layout of SDL 2 */
#define SDL_KEYDOWN              0x300
#define SDL_KEYUP                0x301
#define SDL_MOUSEMOTION          0x400
#define SDL_MOUSEBUTTONDOWN      0x401
#define SDL_MOUSEBUTTONUP        0x402
#define SDL_CONTROLLERAXISMOTION 0x650
#define SDL_CONTROLLERBUTTONDOWN 0x651
#define SDL_CONTROLLERBUTTONUP   0x652

static int(__cdecl *push_event)(void *);

static int send(uint8_t event[64])
{
	uint32_t time = GetTickCount();
	if (!push_event) {
		HMODULE sdl = GetModuleHandleW(L"SDL2.dll");
		if (sdl) *(FARPROC *)&push_event = GetProcAddress(sdl, "SDL_PushEvent");
		if (!push_event) return 0;
	}
	memcpy(event + 4, &time, 4);
	return push_event(event) == 1;
}

static void put32(uint8_t *at, int32_t value) { memcpy(at, &value, 4); }

/* button(number, down): 0 A, 1 B, 2 X, 3 Y, 4 back, 5 guide, 6 start,
 * 7 and 8 sticks, 9 and 10 shoulders, 11 to 14 up, down, left, right */
static int l_button(lua_State *L)
{
	uint8_t event[64] = { 0 };
	int button = (int)luaL_checkinteger(L, 1), down = lua_toboolean(L, 2);
	put32(event, down ? SDL_CONTROLLERBUTTONDOWN : SDL_CONTROLLERBUTTONUP);
	event[12] = (uint8_t)button;
	event[13] = (uint8_t)down;
	lua_pushboolean(L, send(event));
	return 1;
}

/* axis(number, value): 4 left trigger, 5 right trigger, 0 to 32767 */
static int l_axis(lua_State *L)
{
	uint8_t event[64] = { 0 };
	int16_t value = (int16_t)luaL_checkinteger(L, 2);
	put32(event, SDL_CONTROLLERAXISMOTION);
	event[12] = (uint8_t)luaL_checkinteger(L, 1);
	memcpy(event + 16, &value, 2);
	lua_pushboolean(L, send(event));
	return 1;
}

/* key(code, down): a key of the keyboard by its SDL code. The place of the
 * key is not filled in, as the game and the mod loader look at the code. */
static int l_key(lua_State *L)
{
	uint8_t event[64] = { 0 };
	int down = lua_toboolean(L, 2);
	put32(event, down ? SDL_KEYDOWN : SDL_KEYUP);
	event[12] = (uint8_t)down;
	put32(event + 20, (int32_t)luaL_checknumber(L, 1));
	lua_pushboolean(L, send(event));
	return 1;
}

/* mouse(what, x, y): "move", "down" or "up", left button */
static int l_mouse(lua_State *L)
{
	uint8_t event[64] = { 0 };
	const char *what = luaL_checklstring(L, 1, NULL);
	int x = (int)luaL_checkinteger(L, 2), y = (int)luaL_checkinteger(L, 3);
	if (*what == 'm') {
		put32(event, SDL_MOUSEMOTION);
	} else {
		int down = *what == 'd';
		put32(event, down ? SDL_MOUSEBUTTONDOWN : SDL_MOUSEBUTTONUP);
		event[16] = 1;
		event[17] = (uint8_t)down;
		event[18] = 1;
	}
	put32(event + 20, x);
	put32(event + 24, y);
	lua_pushboolean(L, send(event));
	return 1;
}

/*
 * window_point(x, y) -> the place in the window that the game takes for this
 * place on its own screen. The game's function is asked for a far point, so
 * the answer is right for every window size and scaling.
 */
static int l_window_point(lua_State *L)
{
	typedef void(__thiscall *Convert)(void *app, int32_t *out, int x, int y);
	const int far_away = 100000;
	double x = luaL_checknumber(L, 1), y = luaL_checknumber(L, 2);
	int32_t out[2] = { 0, 0 };
	void *app = NULL;
	if (!scene_installed() || !itb_read(GAME(VA_APP), &app, 4) || !app) return 0;
	((Convert)GAME(VA_WINDOW_TO_SCREEN))(app, out, far_away, far_away);
	if (out[0] <= 0 || out[1] <= 0) return 0;
	lua_pushnumber(L, (int)(x * far_away / out[0] + 0.5));
	lua_pushnumber(L, (int)(y * far_away / out[1] + 0.5));
	return 2;
}

/* mode() -> 0 mouse, 1 touch, 2 controller, or nil.
 * mode("controller") and mode("mouse") switch through the game's own
 * functions, the ones it calls itself when it sees such an event. */
static int l_mode(lua_State *L)
{
	int32_t mode;
	if (scene_installed() && !lua_isnone_or_nil(L, 1)) {
		const char *wanted = luaL_checklstring(L, 1, NULL);
		uintptr_t f = GAME(*wanted == 'c' ? VA_MODE_CONTROLLER : VA_MODE_MOUSE);
		((void(__cdecl *)(void))f)();
	}
	if (scene_installed() && itb_read(GAME(VA_INPUT_MODE), &mode, 4)) lua_pushnumber(L, mode);
	else lua_pushnil(L);
	return 1;
}

/*
 * name_key(window, key, shift, alt): moves the focus of the game's on-screen
 * keyboard to a key, as the pointer of a touch screen would. Pressing the key
 * is left to the controller button, so the game applies its own rules. The
 * window is checked first; anything else is refused.
 */
static int l_name_key(lua_State *L)
{
	uint32_t window = (uint32_t)luaL_checknumber(L, 1), table, list[2];
	int key = (int)luaL_checkinteger(L, 2);
	int ok = scene_installed()
		&& itb_read(window, &table, 4) && table == (uint32_t)GAME(VT_NAME_KEYBOARD)
		&& itb_read(window + NKB_KEYS, list, 8)
		&& key >= 0 && (uint32_t)key < (list[1] - list[0]) / NKB_KEY_SIZE;
	if (ok) {
		uint8_t *w = (uint8_t *)(uintptr_t)window;
		*(int32_t *)(w + NKB_FOCUS) = key;
		*(int32_t *)(w + NKB_SHIFT) = lua_toboolean(L, 3) ? 1 : 0;
		*(int32_t *)(w + NKB_ALT) = lua_toboolean(L, 4) ? 1 : 0;
	}
	lua_pushboolean(L, ok);
	return 1;
}

/* the running campaign, 0 without one */
static uint32_t campaign(void)
{
	uint32_t at = 0, table = 0;
	if (!scene_installed()) return 0;
	if (!itb_read(GAME(VA_APP), &at, 4) || !at) return 0;
	if (!itb_read(at + APP_GAME, &at, 4) || !at) return 0;
	if (!itb_read(at + GAME_MAP, &at, 4) || !at) return 0;
	if (!itb_read(at, &table, 4) || table != (uint32_t)GAME(VT_GAME_MAP)) return 0;
	return at;
}

/*
 * map_pointer(x, y): puts the round pointer of the island map and of the
 * region map to a place, as the stick of a controller would. What lies there
 * is found and shown by the game itself, and choosing it is left to the
 * controller button. map_pointer() only answers. -> x, y or nil without a map
 */
static int l_map_pointer(lua_State *L)
{
	uint32_t at = campaign();
	float point[2];
	if (!at) return 0;
	if (!lua_isnone_or_nil(L, 1)) {
		point[0] = (float)luaL_checknumber(L, 1);
		point[1] = (float)luaL_checknumber(L, 2);
		if (point[0] >= 0 && point[0] < 4096 && point[1] >= 0 && point[1] < 4096)
			memcpy((void *)(uintptr_t)(at + MAP_POINTER), point, sizeof point);
	}
	if (!itb_read(at + MAP_POINTER, point, sizeof point)) return 0;
	lua_pushnumber(L, point[0]);
	lua_pushnumber(L, point[1]);
	return 2;
}

/* true when the way from a picture's description to the picture is whole */
static int has_picture(uint32_t at)
{
	uint32_t picture = 0, size[2];
	return itb_read(at, &at, 4) && at && itb_read(at, &picture, 4) && picture && itb_read(picture + 4, size, 8);
}

/* The battle that is going on, 0 without one. */
static uint32_t battle(void)
{
	uint32_t at = campaign(), table;
	if (!at || !itb_read(at + MAP_BATTLE, &at, 4) || !at) return 0;
	return itb_read(at, &table, 4) && table == GAME(VT_BATTLE) ? at : 0;
}

uint32_t itb_battle_board(void)
{
	uint32_t at = battle();
	return at && itb_read(at + BATTLE_BOARD, &at, 4) ? at : 0;
}

/*
 * tile_cursor(x, y): puts the cursor of the battle on a tile, with the
 * function that the game uses itself when the player goes from unit to unit
 * with a controller. tile_cursor() only answers. -> x, y or nil without a
 * battle
 */
static int l_tile_cursor(lua_State *L)
{
	typedef void (__thiscall *SetCursor)(void *battle, int x, int y);
	uint32_t at = battle();
	int32_t tile[2];
	unsigned char fixed = 1;
	if (!at) return 0;
	if (!lua_isnone_or_nil(L, 1)) {
		int x = (int)luaL_checknumber(L, 1), y = (int)luaL_checknumber(L, 2);
		if (x >= 0 && x < 8 && y >= 0 && y < 8 && itb_read(at + BATTLE_CURSOR_FIXED, &fixed, 1) && !fixed)
			((SetCursor)GAME(VA_SET_CURSOR))((void *)(uintptr_t)at, x, y);
	}
	if (!itb_read(at + BATTLE_CURSOR, tile, sizeof tile)) return 0;
	lua_pushnumber(L, tile[0]);
	lua_pushnumber(L, tile[1]);
	return 2;
}

/*
 * map_area(island) or map_area(region) -> x, y, width, height: where the game
 * draws an island (0 to 3, 4 the last one) or a region (its address) now, in
 * the units of the pointer. The game's own functions answer, so it is right
 * for every window size. Nothing is returned for anything else.
 */
static int l_map_area(lua_State *L)
{
	typedef int32_t *(__thiscall *Area)(void *map, int32_t *out, uint32_t which);
	uint32_t which = (uint32_t)luaL_checknumber(L, 1), map = campaign(), at, list[2], value = 0, i;
	int32_t out[4] = { 0, 0, 0, 0 };
	int known = 0;
	if (!map) return 0;
	map += MAP_PART;
	if (which < 4) {
		known = itb_read(map + MP_ISLANDS, &at, 4) && at
			&& has_picture(at + which * MP_ISLAND_SIZE + MP_ISLAND_PICTURE);
	} else if (which == 4) {
		known = has_picture(map + MP_LAST_PICTURE);
	} else {
		if (itb_read(map + MP_LAST_REGION, &value, 4) && value == which) {
			known = has_picture(map + MP_LAST_PICTURE);
		} else if (itb_read(map + MP_REGIONS, list, 8) && list[1] - list[0] < 400) {
			for (i = list[0]; i < list[1] && !known; i += 4)
				known = itb_read(i, &value, 4) && value == which && has_picture(which + REGION_PICTURE);
		}
	}
	if (!known) return 0;
	((Area)GAME(which <= 4 ? VA_ISLAND_AREA : VA_REGION_AREA))((void *)(uintptr_t)map, out, which);
	for (i = 0; i < 4; i++) lua_pushnumber(L, out[i]);
	return 4;
}

/* key_name(code) -> the name SDL has for a key, the one the game draws */
static int l_key_name(lua_State *L)
{
	static const char *(__cdecl *get_name)(int32_t);
	const char *name = NULL;
	if (!get_name) {
		HMODULE sdl = GetModuleHandleW(L"SDL2.dll");
		if (sdl) *(FARPROC *)&get_name = GetProcAddress(sdl, "SDL_GetKeyName");
	}
	if (get_name) name = get_name((int32_t)luaL_checknumber(L, 1));
	if (name && *name) lua_pushstring(L, name);
	else lua_pushnil(L);
	return 1;
}

/* modifiers() -> shift, ctrl, alt, left ctrl, right ctrl, right alt as the
 * keyboard itself reports them. Counting key events goes wrong when the
 * player leaves the window with Alt and Tab. */
static int l_modifiers(lua_State *L)
{
	static const int keys[6] = { VK_SHIFT, VK_CONTROL, VK_MENU, VK_LCONTROL, VK_RCONTROL, VK_RMENU };
	int i;
	for (i = 0; i < 6; i++) lua_pushboolean(L, (GetAsyncKeyState(keys[i]) & 0x8000) != 0);
	return 6;
}

/* focused() -> true while the game window is in front */
static int l_focused(lua_State *L)
{
	DWORD process = 0;
	HWND window = GetForegroundWindow();
	if (window) GetWindowThreadProcessId(window, &process);
	lua_pushboolean(L, process == GetCurrentProcessId());
	return 1;
}

/*
 * Called at the start of every frame. While no controller has ever been
 * connected the game holds -1 for both stick directions, which would push
 * the cursor into a corner in controller mode. A resting stick reads 0.
 * With a real controller connected the game keeps these values itself.
 */
void input_frame(void)
{
	uint32_t app, controller = 1;
	int32_t mode = *(const int32_t *)GAME(VA_INPUT_MODE);
	uint32_t *x = (uint32_t *)GAME(VA_STICK_X), *y = (uint32_t *)GAME(VA_STICK_Y);
	if (mode != 2) return;
	app = *(const uint32_t *)GAME(VA_APP);
	if (app) controller = *(const uint32_t *)(uintptr_t)(app + 0x10);
	if (controller) return;
	if (*x == 0xbf800000u) *x = 0;
	if (*y == 0xbf800000u) *y = 0;
}

void input_register(lua_State *L)
{
	itb_register(L, "button", l_button);
	itb_register(L, "axis", l_axis);
	itb_register(L, "key", l_key);
	itb_register(L, "mouse", l_mouse);
	itb_register(L, "window_point", l_window_point);
	itb_register(L, "mode", l_mode);
	itb_register(L, "name_key", l_name_key);
	itb_register(L, "map_pointer", l_map_pointer);
	itb_register(L, "map_area", l_map_area);
	itb_register(L, "tile_cursor", l_tile_cursor);
	itb_register(L, "key_name", l_key_name);
	itb_register(L, "modifiers", l_modifiers);
	itb_register(L, "focused", l_focused);
}
