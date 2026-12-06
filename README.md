# FSHint

FSHint is a lightweight, read-only Windows viewer for short notes and configuration information
stored in Rich Text Format (RTF).

## Usage

Place `FSHint.rtf` in the same folder as `fshint.exe` and run the executable.

The main window starts at 300 × 300 pixels, including its frame, and grows to fit the document within
the monitor's work area. Mouse wheel scrolling moves in discrete steps.
The viewer calculates its initial window size and placement each time you launch it.

Starting the same executable again brings its window to the foreground. Copies in different folders
can run independently.

Right-click the document to copy the selection, select all, search, print, or open About. The same
Find window follows the active text in the viewer, About, and Help. It supports whole-word searches
and regular expressions.

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| Ctrl+A | Select all text. |
| Ctrl+C | Copy the selection and trim surrounding whitespace. |
| Ctrl+F | Open Find. |
| F3 | Find the next match in the current search direction. |
| Shift+F3 | Find the next match in the opposite direction. |
| Ctrl+P | Print the document. |
| Ctrl+W | Toggle word wrap. |
| F1 | Open built-in Help. |
| Esc | Close the viewer. |

## Building

Build the Win32 executable with Delphi 7 and the Windows SDK resource compiler. Run these commands
from the project directory with `rc.exe` on `PATH` and `DELPHI7` set to the Delphi installation.

```bat
if not exist Build mkdir Build
rc.exe /nologo /fo Resources\fshint.res Resources\fshint.rc
"%DELPHI7%\Bin\dcc32.exe" -B -U"%DELPHI7%\Lib" fshint.dpr
```

The Release executable is `Build\fshint.exe`. Place `FSHint.rtf` next to it before launching.

## License

FSHint is licensed under the MIT License. [Full license text and third-party notices](license.txt)
