/*
 * Names of the pictures the game draws.
 *
 * The game loads every picture under the name of its file, for example
 * "img/combat/icons/icon_flying.png", and keeps them all in one table. The
 * scene recorder writes down which picture is drawn where. This file finds
 * the name that belongs to it, so an icon can be read by its meaning.
 */
#include "helper.h"
#include "game_1_2_93.h"
#include <stdlib.h>
#include <string.h>

#define MOST_PICTURES 60000

static struct Slot { uint32_t texture; char *name; } *slots;
static unsigned slot_mask;
static char *names;
static uint32_t known_size, known_list;
static DWORD built_at;

static void add(uint32_t texture, char *name)
{
	unsigned i;
	if (!texture) return;
	for (i = (texture >> 4) * 2654435761u & slot_mask; slots[i].texture; i = (i + 1) & slot_mask)
		if (slots[i].texture == texture) return;
	slots[i].texture = texture;
	slots[i].name = name;
}

/* Reads the whole table anew. The game holds two to three thousand pictures. */
static void build(uint32_t table_size, uint32_t list, uint32_t buckets)
{
	uint32_t node, size = 0, room = 0, used = 0;
	unsigned wanted = 1024;

	free(slots);
	free(names);
	slots = NULL;
	names = NULL;
	known_size = table_size;
	known_list = list;
	built_at = GetTickCount();
	if (table_size == 0 || table_size > MOST_PICTURES) return;
	while (wanted < table_size * 4) wanted *= 2;
	slots = calloc(wanted, sizeof *slots);
	room = table_size * 80 + 4096;
	names = malloc(room);
	if (!slots || !names) { free(slots); free(names); slots = NULL; names = NULL; return; }
	slot_mask = wanted - 1;

	if (!itb_read(list + buckets * 4, &node, 4)) return;      /* one entry more than buckets: the first node */
	while (node && size++ < table_size) {
		uint8_t raw[NODE_PICTURE + 4];
		uint32_t length, capacity, picture, texture[3];
		if (!itb_read(node, raw, sizeof raw)) break;
		memcpy(&length, raw + NODE_NAME + 16, 4);
		memcpy(&capacity, raw + NODE_NAME + 20, 4);
		memcpy(&picture, raw + NODE_PICTURE, 4);
		if (length > 0 && length < 260 && length <= capacity && used + length + 1 <= room
			&& itb_read(picture, texture, sizeof texture)) {
			char *name = names + used;
			uint32_t where = node + NODE_NAME;
			if (capacity > 15) memcpy(&where, raw + NODE_NAME, 4);
			if (itb_read(where, name, length)) {
				name[length] = 0;
				used += length + 1;
				add(texture[0], name);
				add(texture[2], name);
			}
		}
		memcpy(&node, raw + NODE_NEXT, 4);
	}
}

static const char *find(uint32_t texture)
{
	unsigned i;
	if (!slots) return NULL;
	for (i = (texture >> 4) * 2654435761u & slot_mask; slots[i].texture; i = (i + 1) & slot_mask)
		if (slots[i].texture == texture) return slots[i].name;
	return NULL;
}

/* An unknown picture means that the game has loaded some since. */
static const char *name_of(uint32_t texture)
{
	const char *name = find(texture);
	uint32_t head[3], list;
	if (name) return name;
	if (!itb_read(GAME(VA_PICTURE_TABLE), head, sizeof head)
		|| !itb_read(GAME(VA_PICTURE_TABLE) + TAB_LIST, &list, 4)) return NULL;
	if (!slots || head[2] != known_size || list != known_list || GetTickCount() - built_at > 5000) {
		build(head[2], list, head[1]);
		name = find(texture);
	}
	return name;
}

static void set_number(lua_State *L, const char *name, double value)
{
	lua_pushnumber(L, value);
	lua_setfield(L, -2, name);
}

static float as_float(uint32_t bits)
{
	float f;
	memcpy(&f, &bits, 4);
	return f;
}

/* The game passes 1 or 255 for full brightness; the graphics driver takes
 * everything above 1 as 1. */
static double shade(uint32_t bits)
{
	float f = as_float(bits);
	return f >= 1 ? 255 : f > 0 ? f * 255 : 0;
}

/*
 * pictures([window]) -> the pictures of the last finished frame, in the
 * order they were drawn, all of them or those of one window:
 *   name (missing when it is not in the table), x, y, w, h on the screen of
 *   the game, r, g, b, a, window, control, order (texts drawn before it)
 */
static int l_pictures(lua_State *L)
{
	int count, i, n = 0, only = lua_isnone_or_nil(L, 1) ? 0 : (int)luaL_checknumber(L, 1);
	const Picture *p = scene_pictures(&count);
	lua_createtable(L, only ? 32 : count, 0);
	for (i = 0; i < count; i++, p++) {
		const char *name;
		float sx, sy;
		if (only && p->window + 1 != only) continue;
		name = name_of(p->texture);
		sx = as_float(p->place[0]);
		sy = as_float(p->place[1]);
		lua_createtable(L, 0, 12);
		if (name) {
			lua_pushstring(L, name);
			lua_setfield(L, -2, "name");
		}
		set_number(L, "x", as_float(p->x) * sx + as_float(p->place[2]));
		set_number(L, "y", as_float(p->y) * sy + as_float(p->place[3]));
		set_number(L, "w", as_float(p->w) * sx);
		set_number(L, "h", as_float(p->h) * sy);
		set_number(L, "r", shade(p->colour[0]));
		set_number(L, "g", shade(p->colour[1]));
		set_number(L, "b", shade(p->colour[2]));
		set_number(L, "a", shade(p->colour[3]));
		set_number(L, "window", p->window + 1);
		set_number(L, "control", p->control + 1);
		set_number(L, "order", p->order);
		lua_rawseti(L, -2, ++n);
	}
	return 1;
}

void pictures_register(lua_State *L)
{
	itb_register(L, "pictures", l_pictures);
}
