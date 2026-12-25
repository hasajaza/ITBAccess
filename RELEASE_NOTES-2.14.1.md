# ITB Access 2.14.1

The island map's buffers, made readable line by line with JAWS running.
Companion 1.35.1.

In the 25 December log Ctrl + Left and Right changed buffer 13 times, and
Ctrl + Up and Down never arrived. Three plain arrows came instead, within a
fifth of a second, and moved the focus to another region.

- Page Down and Page Up read the next and previous line of a buffer. They
  need no Ctrl, and the game binds neither. Ctrl + Up and Down still work
  wherever they arrive.
- jaws_keys.cmd, new and optional, asks JAWS to pass Ctrl + Up and Down to
  the game. It writes Breach.jkm, which applies in Into the Breach only.
  `jaws_keys.cmd remove` undoes it. Not yet tried with a real JAWS.
- An arrow that arrives without Ctrl just after Ctrl went down is logged.
- A region with no name yet starts its line with a capital.
- The reason given for a black screen capture used the wrong meanings for
  Windows' state numbers. State 2 is a program running full screen; it was
  logged as nothing special. State 5 is the normal state; it would have been
  logged as a locked screen.

35 suites pass; 50 modules compile under Lua 5.1. Not yet run in the game.
