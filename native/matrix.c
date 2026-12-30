/*
 * Follows the origin of what the game draws.
 *
 * The game moves the origin before it draws a part of a window. With the mod
 * loader it leaves the sums to the graphics driver, through glPushMatrix,
 * glTranslatef and their like, and does not know itself where things end up.
 * Asking the driver for every text would slow the game down. So the game's
 * calls of these functions pass through here, and this file does the same
 * sums for the two dimensions of the interface.
 *
 * Only the game's own table of imported functions is changed, in memory, and
 * every call goes on to where it went before.
 */
#include "helper.h"
#include "game_1_2_93.h"
#include <math.h>
#include <string.h>

#define MODELVIEW 0x1700
#define MAX_SAVED 64

/* x' = a * x + c * y + e,  y' = b * x + d * y + f */
typedef struct { float a, b, c, d, e, f; } Matrix;

static const Matrix identity = { 1, 0, 0, 1, 0, 0 };
static Matrix matrix = { 1, 0, 0, 1, 0, 0 };
static Matrix saved[MAX_SAVED];
static int count;
static int elsewhere;            /* the game works on another matrix */
static int installed;

typedef void (WINAPI *Plain)(void);
typedef void (WINAPI *Mode)(unsigned);
typedef void (WINAPI *Three)(float, float, float);
typedef void (WINAPI *Four)(float, float, float, float);

static Plain game_push, game_pop, game_identity;
static Mode game_mode;
static Three game_translate, game_scale;
static Four game_rotate;

static void WINAPI on_push(void)
{
	if (!elsewhere) {
		if (count < MAX_SAVED) saved[count] = matrix;
		count++;
	}
	game_push();
}

static void WINAPI on_pop(void)
{
	if (!elsewhere && count > 0) {
		count--;
		if (count < MAX_SAVED) matrix = saved[count];
	}
	game_pop();
}

static void WINAPI on_identity(void)
{
	if (!elsewhere) matrix = identity;
	game_identity();
}

static void WINAPI on_mode(unsigned mode)
{
	elsewhere = mode != MODELVIEW;
	game_mode(mode);
}

static void WINAPI on_translate(float x, float y, float z)
{
	if (!elsewhere) {
		matrix.e += matrix.a * x + matrix.c * y;
		matrix.f += matrix.b * x + matrix.d * y;
	}
	game_translate(x, y, z);
}

static void WINAPI on_scale(float x, float y, float z)
{
	if (!elsewhere) {
		matrix.a *= x;
		matrix.b *= x;
		matrix.c *= y;
		matrix.d *= y;
	}
	game_scale(x, y, z);
}

static void WINAPI on_rotate(float angle, float x, float y, float z)
{
	if (!elsewhere && x == 0 && y == 0 && z != 0) {
		Matrix m = matrix;
		float turn = (z > 0 ? angle : -angle) * 3.14159265f / 180;
		float s = sinf(turn), c = cosf(turn);
		matrix.a = m.a * c + m.c * s;
		matrix.b = m.b * c + m.d * s;
		matrix.c = m.c * c - m.a * s;
		matrix.d = m.d * c - m.b * s;
	}
	game_rotate(angle, x, y, z);
}

/* a new frame starts from the beginning */
void matrix_frame(void)
{
	matrix = identity;
	count = 0;
	elsewhere = 0;
}

/* scale and origin at the moment, bits of floats */
void matrix_place(uint32_t place[4])
{
	const uint32_t *used = (const uint32_t *)GAME(VA_MATRIX);
	if (*(const uint8_t *)GAME(VA_MATRIX_USED)) {
		place[0] = used[0];
		place[1] = used[5];
		place[2] = used[12];
		place[3] = used[13];
		return;
	}
	memcpy(&place[0], &matrix.a, 4);
	memcpy(&place[1], &matrix.d, 4);
	memcpy(&place[2], &matrix.e, 4);
	memcpy(&place[3], &matrix.f, 4);
}

static int replace(unsigned slot, void *mine, void *original)
{
	void **entry = (void **)GAME(slot);
	DWORD old;
	if (!VirtualProtect(entry, sizeof *entry, PAGE_READWRITE, &old)) return 0;
	*(void **)original = *entry;     /* first, for the game may call at once */
	*entry = mine;
	VirtualProtect(entry, sizeof *entry, old, &old);
	return 1;
}

int matrix_install(void)
{
	if (installed) return 1;
	installed = replace(IMPORT_GL_PUSH_MATRIX, (void *)on_push, &game_push)
		&& replace(IMPORT_GL_POP_MATRIX, (void *)on_pop, &game_pop)
		&& replace(IMPORT_GL_LOAD_IDENTITY, (void *)on_identity, &game_identity)
		&& replace(IMPORT_GL_MATRIX_MODE, (void *)on_mode, &game_mode)
		&& replace(IMPORT_GL_TRANSLATE, (void *)on_translate, &game_translate)
		&& replace(IMPORT_GL_SCALE, (void *)on_scale, &game_scale)
		&& replace(IMPORT_GL_ROTATE, (void *)on_rotate, &game_rotate);
	return installed;
}
