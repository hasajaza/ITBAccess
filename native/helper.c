/*
 * ITB Access helper: entry point, version check, memory access and log.
 *
 * The mod loads this file with package.loadlib. It works only inside the
 * running game and only in memory. No file of the game is changed.
 */
#include "helper.h"
#include "game_1_2_93.h"
#include <stdarg.h>
#include <stdio.h>
#include <string.h>

uintptr_t itb_delta;

/* ------------------------------------------------------------- memory */

int itb_read(uintptr_t address, void *out, size_t size)
{
	SIZE_T got = 0;
	if (address < 0x10000) return 0;
	return ReadProcessMemory(GetCurrentProcess(), (LPCVOID)address, out, size, &got)
		&& got == size;
}

/* ------------------------------------------------------------ version */

int itb_game_known(const char **why)
{
	static char reason[160];
	const uint8_t *base = (const uint8_t *)GetModuleHandleW(NULL);
	const IMAGE_DOS_HEADER *dos = (const IMAGE_DOS_HEADER *)base;
	const IMAGE_NT_HEADERS32 *nt;

	*why = reason;
	if (!base || dos->e_magic != IMAGE_DOS_SIGNATURE) {
		snprintf(reason, sizeof reason, "the game program could not be read");
		return 0;
	}
	nt = (const IMAGE_NT_HEADERS32 *)(base + dos->e_lfanew);
	if (nt->Signature != IMAGE_NT_SIGNATURE
		|| nt->FileHeader.Machine != IMAGE_FILE_MACHINE_I386
		|| nt->FileHeader.TimeDateStamp != GAME_TIMESTAMP
		|| nt->OptionalHeader.SizeOfImage != GAME_IMAGE_SIZE) {
		snprintf(reason, sizeof reason,
			"this is not game version " GAME_VERSION_TEXT " (program stamp %08lx, size %lx)",
			(unsigned long)nt->FileHeader.TimeDateStamp,
			(unsigned long)nt->OptionalHeader.SizeOfImage);
		return 0;
	}
	itb_delta = (uintptr_t)base - GAME_BASE;
	*why = "";
	return 1;
}

/* ---------------------------------------------------------------- log */

#define LOG_LINES 64
#define LOG_WIDTH 240
static char log_ring[LOG_LINES][LOG_WIDTH];
static int log_first, log_count;
static CRITICAL_SECTION log_lock;
static LONG log_ready;

void itb_log(const char *format, ...)
{
	va_list args;
	int slot;
	if (!log_ready) return;
	EnterCriticalSection(&log_lock);
	slot = (log_first + log_count) % LOG_LINES;
	if (log_count == LOG_LINES) log_first = (log_first + 1) % LOG_LINES;
	else log_count++;
	va_start(args, format);
	vsnprintf(log_ring[slot], LOG_WIDTH, format, args);
	va_end(args);
	LeaveCriticalSection(&log_lock);
}

/* log() -> next waiting line or nil */
static int l_log(lua_State *L)
{
	char line[LOG_WIDTH];
	int any = 0;
	EnterCriticalSection(&log_lock);
	if (log_count > 0) {
		memcpy(line, log_ring[log_first], LOG_WIDTH);
		log_first = (log_first + 1) % LOG_LINES;
		log_count--;
		any = 1;
	}
	LeaveCriticalSection(&log_lock);
	if (any) lua_pushstring(L, line); else lua_pushnil(L);
	return 1;
}

/* ------------------------------------------------- reading game memory */

/*
 * Shared by get and peek. Follows a chain of pointers and pushes the value:
 *   d signed 32 bit, u unsigned 32 bit, b byte, f float, s std::string.
 * A chain that cannot be followed gives nil, never an error.
 */
static int push_value(lua_State *L, uintptr_t address, int first_offset)
{
	const char *kind = luaL_checklstring(L, 1, NULL);
	int i, top = lua_gettop(L);

	for (i = first_offset; i <= top; i++) {
		uint32_t next;
		if (!itb_read(address, &next, 4)) { lua_pushnil(L); return 1; }
		address = next + (uintptr_t)(int32_t)luaL_checknumber(L, i);
	}
	switch (*kind) {
	case 'd': { int32_t v; if (itb_read(address, &v, 4)) { lua_pushnumber(L, v); return 1; } break; }
	case 'u': { uint32_t v; if (itb_read(address, &v, 4)) { lua_pushnumber(L, v); return 1; } break; }
	case 'b': { uint8_t v; if (itb_read(address, &v, 1)) { lua_pushnumber(L, v); return 1; } break; }
	case 'f': { float v; if (itb_read(address, &v, 4)) { lua_pushnumber(L, v); return 1; } break; }
	case 'a': lua_pushnumber(L, (double)address); return 1;
	case 's': {
		uint8_t raw[24];
		uint32_t size, room;
		char text[2048];
		if (!itb_read(address, raw, sizeof raw)) break;
		memcpy(&size, raw + 16, 4);
		memcpy(&room, raw + 20, 4);
		if (size > room || size >= sizeof text) break;
		if (room > 15) {
			uint32_t where;
			memcpy(&where, raw, 4);
			if (size && !itb_read(where, text, size)) break;
			lua_pushlstring(L, text, size);
		} else {
			lua_pushlstring(L, (const char *)raw, size);
		}
		return 1;
	}
	}
	lua_pushnil(L);
	return 1;
}

/* get(kind, program address, offset, offset, ...) */
static int l_get(lua_State *L)
{
	return push_value(L, GAME((uint32_t)luaL_checknumber(L, 2)), 3);
}

/* peek(kind, object address, offset, offset, ...): the first offset is
 * added to the address, every further one follows a pointer. */
static int l_peek(lua_State *L)
{
	uintptr_t address = (uint32_t)luaL_checknumber(L, 2);
	if (lua_gettop(L) >= 3) address += (uintptr_t)(int32_t)luaL_checknumber(L, 3);
	return push_value(L, address, 4);
}

/* ------------------------------------------------------------- folders */

/*
 * remove_folder(folder, file) -> true when the folder is gone, otherwise false
 * and why: "other" and a name when it holds anything but this one file, or the
 * number of the Windows error. For an empty folder its attributes follow.
 *
 * It takes away what a deleted profile leaves behind, so it must never take
 * more. The folder is looked through first, and RemoveDirectory itself refuses
 * one that is not empty. Paths are UTF-8, like those of the mod loader.
 */
static BOOL remove_empty(const wchar_t *path, DWORD *attributes)
{
	/* OneDrive marks folders as read-only. Files can still be written in such
	 * a folder, but Windows refuses to remove it, with error 5. */
	DWORD error, marks = GetFileAttributesW(path);
	BOOL marked = marks != INVALID_FILE_ATTRIBUTES && (marks & FILE_ATTRIBUTE_READONLY);

	*attributes = marks;
	if (marked) SetFileAttributesW(path, marks & ~FILE_ATTRIBUTE_READONLY);
	if (RemoveDirectoryW(path)) return TRUE;
	error = GetLastError();
	if (marked) SetFileAttributesW(path, marks);
	SetLastError(error);
	return FALSE;
}

static int l_remove_folder(lua_State *L)
{
	const char *folder = luaL_checklstring(L, 1, NULL);
	const char *file = luaL_checklstring(L, 2, NULL);
	wchar_t path[MAX_PATH], only[MAX_PATH], full[MAX_PATH * 2 + 2];
	WIN32_FIND_DATAW entry;
	HANDLE search;
	DWORD error = 0, attributes = 0;
	char other[MAX_PATH * 3] = "";
	int found = 0;

	if (!MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, folder, -1, path, MAX_PATH)
		|| !MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, file, -1, only, MAX_PATH)) {
		error = GetLastError();
		goto failed;
	}
	lstrcpyW(full, path);
	lstrcatW(full, L"\\*");
	search = FindFirstFileW(full, &entry);
	if (search == INVALID_HANDLE_VALUE) {
		error = GetLastError();
		if (error == ERROR_FILE_NOT_FOUND || error == ERROR_PATH_NOT_FOUND) goto gone;
		goto failed;
	}
	do {
		if (!lstrcmpW(entry.cFileName, L".") || !lstrcmpW(entry.cFileName, L"..")) continue;
		if (!lstrcmpiW(entry.cFileName, only)
			&& !(entry.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY)) { found = 1; continue; }
		WideCharToMultiByte(CP_UTF8, 0, entry.cFileName, -1, other, sizeof other, NULL, NULL);
		FindClose(search);
		lua_pushboolean(L, 0);
		lua_pushstring(L, "other");
		lua_pushstring(L, other);
		return 3;
	} while (FindNextFileW(search, &entry));
	error = GetLastError();
	FindClose(search);
	if (error != ERROR_NO_MORE_FILES) goto failed;
	if (found) {
		lstrcpyW(full, path);
		lstrcatW(full, L"\\");
		lstrcatW(full, only);
		if (!DeleteFileW(full)) { error = GetLastError(); goto failed; }
	}
	if (!remove_empty(path, &attributes)) { error = GetLastError(); goto failed; }
gone:
	lua_pushboolean(L, 1);
	lua_pushnil(L);
	lua_pushnumber(L, (double)attributes);
	return 3;
failed:
	lua_pushboolean(L, 0);
	lua_pushnumber(L, (double)error);
	lua_pushnumber(L, (double)attributes);
	return 3;
}

/* ------------------------------------------------------------- set-up */

/* install() -> true, or false and the reason in words */
static int l_install(lua_State *L)
{
	const char *why = "";
	if (!itb_game_known(&why) || !scene_install(&why)) {
		lua_pushboolean(L, 0);
		lua_pushstring(L, why);
		return 2;
	}
	lua_pushboolean(L, 1);
	return 1;
}

void itb_register(lua_State *L, const char *name, lua_CFunction function)
{
	lua_pushcclosure(L, function, 0);
	lua_setfield(L, -2, name);
}

__declspec(dllexport) int luaopen_itb_access(lua_State *L)
{
	if (InterlockedCompareExchange(&log_ready, 0, 0) == 0) {
		HMODULE self;
		InitializeCriticalSection(&log_lock);
		InterlockedExchange(&log_ready, 1);
		/* Lua frees its libraries when it closes. The hooks must outlive
		 * that, so the helper stays loaded until the game ends. */
		GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_PIN | GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS,
			(LPCWSTR)(void *)&luaopen_itb_access, &self);
	}
	lua_createtable(L, 0, 40);
	lua_pushstring(L, ITB_HELPER_VERSION);
	lua_setfield(L, -2, "version");
	lua_pushstring(L, GAME_VERSION_TEXT);
	lua_setfield(L, -2, "game_version");
	itb_register(L, "install", l_install);
	itb_register(L, "log", l_log);
	itb_register(L, "get", l_get);
	itb_register(L, "peek", l_peek);
	itb_register(L, "remove_folder", l_remove_folder);
	scene_register(L);
	pictures_register(L);
	input_register(L);
	records_register(L);
	speech_register(L);
	return 1;
}

BOOL WINAPI DllMain(HINSTANCE instance, DWORD reason, LPVOID reserved)
{
	(void)reserved;
	if (reason == DLL_PROCESS_ATTACH) DisableThreadLibraryCalls(instance);
	return TRUE;
}
