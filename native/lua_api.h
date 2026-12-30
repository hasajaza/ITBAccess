/* The small part of the Lua 5.1 C interface the helper uses. The functions
 * come from the lua5.1.dll that is already loaded by the game. */
#ifndef ITB_LUA_API_H
#define ITB_LUA_API_H
#include <stddef.h>

typedef struct lua_State lua_State;
typedef int (*lua_CFunction)(lua_State *);
typedef double lua_Number;
typedef ptrdiff_t lua_Integer;

#define LUA_API(ret, name) __declspec(dllimport) ret __cdecl name

LUA_API(int, lua_gettop)(lua_State *);
LUA_API(void, lua_settop)(lua_State *, int);
LUA_API(int, lua_type)(lua_State *, int);
LUA_API(int, lua_toboolean)(lua_State *, int);
LUA_API(lua_Number, lua_tonumber)(lua_State *, int);
LUA_API(void, lua_pushnil)(lua_State *);
LUA_API(void, lua_pushboolean)(lua_State *, int);
LUA_API(void, lua_pushnumber)(lua_State *, lua_Number);
LUA_API(void, lua_pushinteger)(lua_State *, lua_Integer);
LUA_API(void, lua_pushstring)(lua_State *, const char *);
LUA_API(void, lua_pushlstring)(lua_State *, const char *, size_t);
LUA_API(void, lua_pushcclosure)(lua_State *, lua_CFunction, int);
LUA_API(void, lua_createtable)(lua_State *, int, int);
LUA_API(void, lua_setfield)(lua_State *, int, const char *);
LUA_API(void, lua_rawseti)(lua_State *, int, int);
LUA_API(const char *, luaL_checklstring)(lua_State *, int, size_t *);
LUA_API(lua_Number, luaL_checknumber)(lua_State *, int);
LUA_API(lua_Integer, luaL_checkinteger)(lua_State *, int);

#define LUA_TNIL 0
#define lua_isnone_or_nil(L, i) (lua_type(L, i) <= LUA_TNIL)
#endif
