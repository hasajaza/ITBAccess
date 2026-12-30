/*
 * Reading many values of the game's objects in one go.
 *
 * During a battle the mod looks at 64 tiles and at every unit several times
 * a second. Asking for each number by itself would be far too slow, so the
 * Lua side describes once which values an object holds and where, and gets
 * all of them for a whole row of objects with one look at the memory.
 *
 * A description is a line of words such as
 *     health=d8a8 flying=b8d0 name=s94
 * with the name, the kind (see get and peek in helper.c) and the place in
 * the object as a hexadecimal number.
 */
#include "helper.h"
#include "game_1_2_93.h"
#include <stdlib.h>
#include <string.h>

#define FIELDS 80
#define SHAPES 40
#define NAME 24

typedef struct { char name[NAME]; char kind; uint32_t offset; } Field;
typedef struct { char *text; int count; uint32_t low, span; Field field[FIELDS]; } Shape;

static Shape shapes[SHAPES];
static int shape_count;

static uint8_t block[128 * 1024];

static int size_of(char kind)
{
	switch (kind) {
	case 'd': case 'u': case 'f': return 4;
	case 'b': return 1;
	case 's': return 24;
	}
	return 0;
}

/* Returns 0 when the description cannot be understood. */
static int understand(Shape *s, const char *text)
{
	uint32_t low = 0xffffffffu, high = 0;
	s->count = 0;
	while (*text) {
		Field *f = &s->field[s->count];
		const char *mark;
		char *end;
		while (*text == ' ' || *text == '\n' || *text == '\t') text++;
		if (!*text) break;
		mark = strchr(text, '=');
		if (s->count == FIELDS || !mark || mark - text >= NAME || !size_of(mark[1])) return 0;
		memcpy(f->name, text, mark - text);
		f->name[mark - text] = 0;
		f->kind = mark[1];
		f->offset = strtoul(mark + 2, &end, 16);
		if (end == mark + 2) return 0;
		if (f->offset < low) low = f->offset;
		if (f->offset + size_of(f->kind) > high) high = f->offset + size_of(f->kind);
		s->count++;
		text = end;
	}
	if (!s->count) return 0;
	s->low = low;
	s->span = high - low;
	return 1;
}

/* shape(description) -> its number, or nothing when it is not understood */
static int l_shape(lua_State *L)
{
	const char *text = luaL_checklstring(L, 1, NULL);
	int i;
	for (i = 0; i < shape_count; i++)
		if (!strcmp(shapes[i].text, text)) break;
	if (i == shape_count) {
		size_t length = strlen(text) + 1;
		if (i == SHAPES || !understand(&shapes[i], text)) return 0;
		shapes[i].text = malloc(length);
		if (!shapes[i].text) return 0;
		memcpy(shapes[i].text, text, length);
		shape_count++;
	}
	lua_pushnumber(L, i + 1);
	return 1;
}

static uint32_t mix(uint32_t hash, const void *data, uint32_t size)
{
	const uint8_t *at = data;
	while (size--) hash = (hash ^ *at++) * 16777619u;
	return hash;
}

/* A text of the game: where its letters are, or 0 when it is unreadable. */
static const char *text_at(const uint8_t *raw, char *room, uint32_t most, uint32_t *length)
{
	uint32_t size, capacity, where;
	memcpy(&size, raw + 16, 4);
	memcpy(&capacity, raw + 20, 4);
	if (size > capacity || size >= most) return NULL;
	*length = size;
	if (capacity <= 15) return (const char *)raw;
	memcpy(&where, raw, 4);
	return !size || itb_read(where, room, size) ? room : NULL;
}

/*
 * records(shape, address, count, stride, known) -> hash, list
 *
 * Reads count objects that lie stride bytes apart. The hash changes with
 * every value. When it is the one the caller knows already, nothing else is
 * returned. Without readable memory there is no answer at all. Every object
 * of the list also has its address, in the field at.
 */
static int l_records(lua_State *L)
{
	int which = (int)luaL_checkinteger(L, 1) - 1;
	uint32_t address = (uint32_t)luaL_checknumber(L, 2);
	int count = (int)luaL_checkinteger(L, 3), i, k;
	uint32_t stride = (uint32_t)luaL_checknumber(L, 4), whole, hash = 2166136261u;
	int told = !lua_isnone_or_nil(L, 5);
	lua_Number known = told ? lua_tonumber(L, 5) : 0;
	const Shape *s;
	char room[1024];

	if (which < 0 || which >= shape_count || count < 0 || count > 1000) return 0;
	s = &shapes[which];
	whole = count ? stride * (uint32_t)(count - 1) + s->span : 0;
	if (whole > sizeof block || (count && !itb_read(address + s->low, block, whole))) return 0;

	for (i = 0; i < count; i++) {
		for (k = 0; k < s->count; k++) {
			const Field *f = &s->field[k];
			const uint8_t *raw = block + stride * (uint32_t)i + f->offset - s->low;
			if (f->kind == 's') {
				uint32_t length = 0;
				const char *text = text_at(raw, room, sizeof room, &length);
				hash = mix(hash, &length, 4);
				if (text) hash = mix(hash, text, length);
			} else {
				hash = mix(hash, raw, (uint32_t)size_of(f->kind));
			}
		}
	}
	lua_pushnumber(L, hash);
	if (told && known == (lua_Number)hash) return 1;

	lua_createtable(L, count, 0);
	for (i = 0; i < count; i++) {
		lua_createtable(L, 0, s->count + 1);
		lua_pushnumber(L, address + stride * (uint32_t)i);
		lua_setfield(L, -2, "at");
		for (k = 0; k < s->count; k++) {
			const Field *f = &s->field[k];
			const uint8_t *raw = block + stride * (uint32_t)i + f->offset - s->low;
			int32_t d; uint32_t u, length; float real;
			const char *text;
			switch (f->kind) {
			case 'd': memcpy(&d, raw, 4); lua_pushnumber(L, d); break;
			case 'u': memcpy(&u, raw, 4); lua_pushnumber(L, u); break;
			case 'f': memcpy(&real, raw, 4); lua_pushnumber(L, real); break;
			case 'b': lua_pushnumber(L, *raw); break;
			default:
				text = text_at(raw, room, sizeof room, &length);
				if (!text) continue;
				lua_pushlstring(L, text, length);
			}
			lua_setfield(L, -2, f->name);
		}
		lua_rawseti(L, -2, i + 1);
	}
	return 2;
}

/*
 * Lists of texts that the game puts together itself. The functions are the
 * ones its own windows ask, so the mod has the same words as the screen. The
 * list belongs to the caller, who gives it back to the game's own clean-up.
 */
typedef void *(__thiscall *Clean)(uint32_t list[3]);

static void push_texts(lua_State *L, uint32_t first, int count)
{
	uint8_t raw[24];
	char room[1024];
	uint32_t length;
	const char *text;
	int i;
	lua_createtable(L, count, 0);
	for (i = 0; i < count; i++) {
		text = itb_read(first + 24u * (uint32_t)i, raw, sizeof raw) ? text_at(raw, room, sizeof room, &length) : NULL;
		lua_pushlstring(L, text ? text : "", text ? length : 0);
		lua_rawseti(L, -2, i + 1);
	}
}

/*
 * tile_words(x, y) -> list of title, explanation, title, explanation...
 * What the game explains about a tile of the battle, wherever the cursor is.
 */
static int l_tile_words(lua_State *L)
{
	typedef void *(__thiscall *Ask)(void *board, uint32_t list[3], int x, int y);
	int x = (int)luaL_checknumber(L, 1), y = (int)luaL_checknumber(L, 2);
	uint32_t board = itb_battle_board(), list[3] = { 0, 0, 0 };
	if (!board || x < 0 || x > 7 || y < 0 || y > 7) return 0;
	((Ask)GAME(VA_TILE_WORDS))((void *)(uintptr_t)board, list, x, y);
	push_texts(L, list[0], (int)((list[1] - list[0]) / 24));
	((Clean)GAME(VA_CLEAN_PAIRS))(list);
	return 1;
}

/* The unit whose address the caller gave, if it is in the battle; else NULL. */
static void *battle_unit(lua_State *L)
{
	uint32_t unit = (uint32_t)luaL_checknumber(L, 1), board = itb_battle_board();
	uint32_t units[2], at, value = 0;
	if (!board || !unit || !itb_read(board + BOARD_UNITS, units, sizeof units) || units[1] - units[0] > 4000) return NULL;
	for (at = units[0]; at < units[1] && value != unit; at += 4)
		if (!itb_read(at, &value, 4)) return NULL;
	return value == unit ? (void *)(uintptr_t)unit : NULL;
}

/*
 * unit_states(unit) -> list of names such as flying, acid, smoke
 * What the game shows as small pictures beside the box of a unit.
 */
static int l_unit_states(lua_State *L)
{
	typedef void *(__thiscall *Ask)(void *unit, uint32_t list[3]);
	uint32_t list[3] = { 0, 0, 0 };
	void *unit = battle_unit(L);
	if (!unit) return 0;
	((Ask)GAME(VA_UNIT_STATES))(unit, list);
	push_texts(L, list[0], (int)((list[1] - list[0]) / 24));
	((Clean)GAME(VA_CLEAN_TEXTS))(list);
	return 1;
}

/*
 * unit_move(unit) -> how far it goes, the number in the box of a unit
 */
static int l_unit_move(lua_State *L)
{
	typedef int (__thiscall *Ask)(void *unit);
	void *unit = battle_unit(L);
	if (!unit) return 0;
	lua_pushinteger(L, ((Ask)GAME(VA_UNIT_MOVE))(unit));
	return 1;
}

void records_register(lua_State *L)
{
	itb_register(L, "shape", l_shape);
	itb_register(L, "records", l_records);
	itb_register(L, "tile_words", l_tile_words);
	itb_register(L, "unit_states", l_unit_states);
	itb_register(L, "unit_move", l_unit_move);
}
