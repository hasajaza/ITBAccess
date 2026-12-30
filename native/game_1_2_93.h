/*
 * Addresses inside Breach.exe, version 1.2.93 (build of 13 March 2024).
 *
 * Everything here belongs to that one program version. helper.c compares
 * the running program with these values first and installs nothing when they
 * do not match, so a different version is never touched.
 *
 * All addresses are written as they appear at the preferred base 0x400000.
 * Windows usually loads the program somewhere else; GAME() converts.
 */
#ifndef ITB_GAME_1_2_93_H
#define ITB_GAME_1_2_93_H

#define GAME_VERSION_TEXT   "1.2.93"
#define GAME_BASE           0x400000u
#define GAME_TIMESTAMP      0x65f16972u
#define GAME_IMAGE_SIZE     0x56f000u

/* --- data ------------------------------------------------------------- */
#define VA_APP              0x8b9cf8u  /* CApp*: +0x10 controller, +0x18 Game* */
#define VA_INPUT_MODE       0x8b9cd4u  /* 0 mouse, 1 touch, 2 controller */
#define VA_TEXT_ENTRY       0x8b9c58u  /* above 0 while a name is being typed */
#define VA_STICK_X          0x8bc720u  /* float, -1 while no controller exists */
#define VA_STICK_Y          0x8bc724u
#define VA_COLOUR_STACK     0x8bd1c0u  /* begin and end of the list of colours in use, last is current */
#define VA_MATRIX           0x8bcd80u  /* 16 floats: 0 and 5 scale, 12 and 13 origin of what is drawn */
#define VA_MATRIX_USED      0x8b9c7fu  /* 0 when the graphics driver keeps the matrix instead */
#define VA_PICTURE_TABLE    0x8d5660u  /* hash table: name of a picture -> picture */

/* --- the on-screen keyboard for names ---------------------------------- */
#define VT_NAME_KEYBOARD    0x82d038u
#define NKB_KEYS            0x50       /* begin and end of the list of keys */
#define NKB_KEY_SIZE        0x40
#define NKB_SHIFT           0x74       /* 0 off, 1 for one letter, 2 locked */
#define NKB_ALT             0x78       /* 1 shows the second sign of every key */
#define NKB_FOCUS           0x7c       /* the key the controller focus is on */

/* --- the maps of a campaign -------------------------------------------- */
#define APP_GAME            0x18       /* CApp: the running game */
#define GAME_MAP            0x10       /* the running game: the campaign, 0 without one */
#define VT_GAME_MAP         0x83544cu
#define MAP_POINTER         0x5364     /* campaign: two floats, the pointer the stick moves */
#define MAP_PART            0x04       /* campaign: the part that is the map */
#define MP_REGIONS          0x1f4      /* map: begin and end of the list of regions */
#define MP_ISLANDS          0x5334     /* map: table of the four islands */
#define MP_ISLAND_SIZE      0x16c
#define MP_ISLAND_PICTURE   0x150      /* island: how it is drawn, first word: its picture */
#define MP_LAST_PICTURE     0x5378     /* map: the same for the last island */
#define MP_LAST_REGION      0x5380     /* map: region of the final mission */
#define REGION_PICTURE      0x4870     /* region: how it is drawn */

/* --- the battle ------------------------------------------------------- */
#define MAP_BATTLE          0xc204     /* campaign: the battle, 0 without one */
#define VT_BATTLE           0x830148u
#define BATTLE_BOARD        0x04
#define BATTLE_CURSOR       0x1c       /* two numbers, the tile under the cursor */
#define BATTLE_CURSOR_FIXED 0x80       /* 1 while the player cannot move the cursor */
#define BOARD_UNITS         0x3c       /* board: begin and end of the list of units */

/* --- table of imported functions -------------------------------------- */
#define IMPORT_GL_TRANSLATE     0x7d6260u
#define IMPORT_GL_SCALE         0x7d6264u
#define IMPORT_GL_ROTATE        0x7d6268u
#define IMPORT_GL_POP_MATRIX    0x7d626cu
#define IMPORT_GL_PUSH_MATRIX   0x7d6270u
#define IMPORT_GL_LOAD_IDENTITY 0x7d6278u
#define IMPORT_GL_MATRIX_MODE   0x7d6294u

/* --- functions -------------------------------------------------------- */
#define VA_FRAME            0x4e5650u  /* CApp::OnRender, one call per frame */
#define VA_TEXT             0x4ae430u  /* every text the game draws passes here */
#define VA_PICTURE          0x4980d0u  /* every whole picture the game draws passes here */
#define VA_MODE_CONTROLLER  0x4d56d0u  /* void __cdecl(void) */
#define VA_MODE_MOUSE       0x4d5760u  /* void __cdecl(void) */
#define VA_WINDOW_TO_SCREEN 0x4e71e0u  /* void __thiscall(CApp *, int out[2], int x, int y) */
#define VA_ISLAND_AREA      0x5fabd0u  /* int * __thiscall(map, int out[4], int number) */
#define VA_REGION_AREA      0x5faa10u  /* int * __thiscall(map, int out[4], region) */

#define VA_SET_CURSOR       0x57ec10u  /* void __thiscall(battle, int x, int y), in controller mode only */
#define VA_TILE_WORDS       0x573c20u  /* list * __thiscall(board, list *out, int x, int y): pairs of texts */
#define VA_UNIT_STATES      0x63b180u  /* list * __thiscall(unit, list *out): texts */
#define VA_UNIT_MOVE        0x63e180u  /* int __thiscall(unit) */
#define VA_CLEAN_PAIRS      0x506d50u  /* void __thiscall(list *) of pairs of texts */
#define VA_CLEAN_TEXTS      0x46c610u  /* void __thiscall(list *) of texts */

/*
 * Drawing functions of the game's windows and controls. All are
 * void __thiscall f(void) and all but one begin with the same five bytes.
 */
enum { KIND_FRAME, KIND_WINDOW, KIND_SCREEN, KIND_BUTTON, KIND_TOGGLE, KIND_SLIDER };

typedef struct { unsigned va; unsigned char kind, len; const char *name; } GameHook;

static const GameHook game_hooks[] = {
	{ VA_FRAME,  KIND_FRAME,  5, "Frame" },

	{ 0x618200u, KIND_WINDOW, 5, "MainMenu" },
	{ 0x525ea0u, KIND_SCREEN, 5, "Hangar" },
	{ 0x528650u, KIND_SCREEN, 5, "HangarMech" },
	{ 0x4f0a50u, KIND_WINDOW, 5, "AchScreen" },
	{ 0x4f3c00u, KIND_WINDOW, 5, "AdvancedOptions" },
	{ 0x476600u, KIND_WINDOW, 5, "ChoiceBox" },
	{ 0x5b40e0u, KIND_WINDOW, 5, "ConfirmBox" },
	{ 0x50afd0u, KIND_WINDOW, 5, "CorpReward" },
	{ 0x510ae0u, KIND_WINDOW, 5, "CorpStore" },
	{ 0x517900u, KIND_WINDOW, 5, "CorpWindow" },
	{ 0x51dae0u, KIND_WINDOW, 5, "GameMenu" },
	{ 0x533dd0u, KIND_WINDOW, 5, "HDRSettings" },
	{ 0x536950u, KIND_WINDOW, 5, "LanguageMenu" },
	{ 0x53da90u, KIND_WINDOW, 5, "OnScreenRename" },
	{ 0x5430f0u, KIND_WINDOW, 5, "OptionsMenu" },
	{ 0x548950u, KIND_WINDOW, 5, "PhoneRename" },
	{ 0x549fe0u, KIND_WINDOW, 5, "PilotNews" },
	{ 0x54c3f0u, KIND_WINDOW, 5, "PilotScreen" },
	{ 0x556b90u, KIND_WINDOW, 5, "ProfileManager" },
	{ 0x558510u, KIND_WINDOW, 5, "ProfileSelector" },
	{ 0x64e340u, KIND_WINDOW, 6, "ResearchControl" },
	{ 0x5d4000u, KIND_WINDOW, 5, "SquadList" },
	{ 0x5d94a0u, KIND_WINDOW, 5, "StatScreen" },
	{ 0x5ec7b0u, KIND_WINDOW, 5, "TutorialAnim" },
	{ 0x5eed40u, KIND_WINDOW, 5, "UnlockWindow" },
	{ 0x5ca8b0u, KIND_WINDOW, 5, "VictoryScreen" },
	{ 0x58f5d0u, KIND_SCREEN, 5, "BoardPlayer" },
	{ 0x5fe0f0u, KIND_SCREEN, 5, "MapInfo" },      /* the box about the island or the region under the pointer */
	{ 0x5fe7d0u, KIND_SCREEN, 5, "MapWarning" },
	{ 0x612290u, KIND_SCREEN, 5, "TopBar" },
	{ 0x5d2ae0u, KIND_SCREEN, 5, "MechBar" },
	{ 0x5f0290u, KIND_SCREEN, 5, "Speech" },       /* what a pilot or a CEO says */
	{ 0x5ead70u, KIND_SCREEN, 5, "Tutorial" },

	{ 0x474b20u, KIND_BUTTON, 5, "Button" },
	{ 0x615740u, KIND_BUTTON, 5, "KaijuButton" },
	{ 0x615fb0u, KIND_BUTTON, 5, "KaijuContinue" },
	{ 0x5c9170u, KIND_BUTTON, 5, "SkillToggle" },
	{ 0x4fc9d0u, KIND_BUTTON, 5, "OrderOverlay" },
	{ 0x4853c0u, KIND_TOGGLE, 5, "ToggleBox" },
	{ 0x482480u, KIND_SLIDER, 5, "SlideBar" },
};
#define GAME_HOOK_COUNT ((int)(sizeof game_hooks / sizeof game_hooks[0]))

/* --- offsets inside a control ----------------------------------------- */
#define BTN_RECT            0x34   /* x, y, width, height */
#define BTN_LABEL           0x44   /* std::string, text id of the label */
#define BTN_FORCED          0x61   /* highlighted by the controller focus */
#define BTN_ENABLED         0x80
#define BTN_HOVERED         0x81
#define BTN_HELD            0x83
#define ITEM_FOCUS          0x04   /* toggles and sliders */
#define ITEM_RECT           0x0c
#define TGL_CHECKED         0x3c
#define TGL_ENABLED         0x70
#define TGL_KEY             0x74   /* std::string, name of the setting */
#define SLD_VALUE           0x48   /* float, 0 to 1 */
#define SLD_ENABLED         0x4d
#define WIN_OPEN            0x04   /* open flag of a window */

/* --- the table of pictures -------------------------------------------- */
#define TAB_BUCKETS         0x04       /* number of buckets */
#define TAB_SIZE            0x08       /* number of pictures */
#define TAB_LIST            0x14       /* the buckets; the one behind the last leads to the first picture */
#define NODE_NEXT           0x00
#define NODE_NAME           0x08       /* std::string */
#define NODE_PICTURE        0x20       /* first word: texture, third word: texture for colour blind players */

/*
 * What a text is for, by the function that asked for it. The text function
 * is reached through small helpers that lie together; the first address
 * outside of them belongs to the asking function.
 */
#define TEXT_HELPERS_FROM   0x4ab000u
#define TEXT_HELPERS_TO     0x4af000u

enum {
	ROLE_TEXT, ROLE_TITLE, ROLE_HEADING, ROLE_BOX_TITLE, ROLE_BOX_TEXT, ROLE_HINT,
	ROLE_WEAPON, ROLE_UPGRADE, ROLE_PILOT, ROLE_TIP, ROLE_UNIT, ROLE_TILE
};

typedef struct { unsigned from, to; unsigned char role; } TextRole;
static const TextRole text_roles[] = {
	{ 0x614cf0u, 0x615317u, ROLE_TITLE },      /* frame with a large title */
	{ 0x649aa0u, 0x649e31u, ROLE_HEADING },    /* frame with a small title */
	{ 0x47e6cau, 0x47e6cbu, ROLE_BOX_TITLE },  /* explanation box, first line */
	{ 0x47e340u, 0x47e794u, ROLE_BOX_TEXT },   /* explanation box, text */
	{ 0x47b1f0u, 0x47b459u, ROLE_HINT },       /* controller button and its use */
	{ 0x66ce10u, 0x670608u, ROLE_WEAPON },     /* box about a weapon */
	{ 0x66bb30u, 0x66c8b8u, ROLE_UPGRADE },    /* box about the upgrade of a weapon */
	{ 0x6230d0u, 0x6248c6u, ROLE_PILOT },      /* box about a pilot */
	{ 0x5f4d80u, 0x5f561eu, ROLE_TIP },        /* small box with a title and a text */
	{ 0x507db0u, 0x508fc0u, ROLE_UNIT },       /* box about a unit and its states */
	{ 0x504da0u, 0x506b15u, ROLE_TILE },       /* box about a tile */
};
#define TEXT_ROLE_COUNT ((int)(sizeof text_roles / sizeof text_roles[0]))
/* where the hint function keeps the number of the button, below its frame */
#define HINT_BUTTON_LOCAL 0x20

#endif
