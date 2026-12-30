/* Shared declarations of the ITB Access helper. */
#ifndef ITB_HELPER_H
#define ITB_HELPER_H

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
#include "lua_api.h"
#include "version.h"

/* Address in the running program for an address written at base 0x400000. */
extern uintptr_t itb_delta;
#define GAME(va) ((uintptr_t)(va) + itb_delta)

/* Reads memory without ever raising an exception. */
int itb_read(uintptr_t address, void *out, size_t size);

/* Checks that the running program is the known version. Returns 0 and a
 * reason in words when it is not. */
int itb_game_known(const char **why);

/* scene.c: records windows, controls and texts of every frame. */
int scene_install(const char **why);
int scene_installed(void);
void scene_register(lua_State *L);

/* A picture that was drawn: texture, place and size before scaling, scale
 * and origin, colour. All but the last three are bits of floats. */
typedef struct {
	uint32_t texture;
	uint32_t x, y, w, h;
	uint32_t place[4], colour[4];
	int window, control;
	int order;                   /* number of texts drawn before it */
} Picture;

/* the pictures of the last finished frame */
const Picture *scene_pictures(int *count);

/* matrix.c: where the origin lies and how large everything is drawn. */
int matrix_install(void);
void matrix_frame(void);
void matrix_place(uint32_t place[4]);

/* pictures.c: the names of these pictures. */
void pictures_register(lua_State *L);

/* input.c: controller and mouse events, input mode, modifier keys. */
void input_frame(void);
void input_register(lua_State *L);
uint32_t itb_battle_board(void);  /* the board of the battle, 0 without one */

/* records.c: many values of the game's objects in one go. */
void records_register(lua_State *L);

/* speech.c: Universal Speech on its own thread. */
void speech_register(lua_State *L);

/* A short log line for the mod's log file. Safe from any thread. */
void itb_log(const char *format, ...) __attribute__((format(printf, 1, 2)));

void itb_register(lua_State *L, const char *name, lua_CFunction function);

#endif
