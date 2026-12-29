# How Boarded works

What every feature does, where its code is, and which parts share code. Written on 26 December 2026. Whoever changes a
part changes its lines here too.

## 1. The big picture

```
Main screen (board_screen.dart): what is open, where things lie, menus, keys
 ├─ Board side: the page of the board ──┐
 ├─ PDF side: a PDF or a PowerPoint ────┤ both are a Drawing surface
 ├─ Main bar and tool panels            │
 ├─ Tool windows (calculator, timer...) │
 └─ Side panel (open files, settings)   │
                                        ▼
Drawing surface (drawing_surface.dart): turns touches into lines, shapes, text...
 └─ Page content (page_content.dart): the things on the page, with undo and redo
```

Three ideas explain most of the app:

1. **There is one drawing surface.** The board, PDFs and PowerPoints all use it. A fix to drawing or touch there works in
   all three.
2. **A thing on a page never changes.** Moving or recolouring a line makes a new line that takes its place. So undo only
   has to remember the old lists.
3. **The side touched last is the one that listens.** In split screen, undo, zoom, keys, sticky notes, pictures and the
   time go to the side you touched last.

## 2. All the tools

The groups are the owner's. **What happens** is what the code does with a tool; it is what decides how a tool is built.
The two are not the same: a sticky note is "click to use" for a teacher, but in the code it is put on the page once.

| Tool | Group | What happens | Code |
|---|---|---|---|
| Select (cursor) | Click to use | Stays chosen | `drawing/selection.dart`, `lasso_cut.dart` |
| Hand | Click to use | Stays chosen | `drawing/zoom_pan.dart` |
| Pen | Click to use | Stays chosen | `drawing/live_stroke.dart`, `stroke_painter.dart` |
| Marker | Click to use | Stays chosen | the same as the pen |
| Eraser | Click to use | Stays chosen | `drawing/erasers.dart` |
| Text | Click to use | Stays chosen | `drawing/drawing_surface.dart` (typing) |
| Shapes | Click to use | Stays chosen | `drawing/shape_paths.dart` |
| Lines and arrows | Click to use | Stays chosen | `drawing/item_painter.dart` |
| Sticky note | Click to use | Put on the page | `board/page_inserts.dart` (`addNote`), `drawing/items.dart` |
| Calculator | Click to appear | Opens a window | `more/calculator_window.dart`, `calculator_engine.dart` |
| Random name | Click to appear | Opens a window | `more/name_picker_window.dart` |
| Dice | Click to appear | Opens a window | `more/dice_window.dart` |
| Timer | Click to appear | Opens a window | `more/timer_window.dart` |
| Stopwatch | Click to appear | Opens a window | `more/timer_window.dart` |
| Insert image | Special | Put on the page | `board/page_inserts.dart`, `more/insert_image.dart`, `drawing/image_library.dart` |
| Time, Date, Day | Special | Put on the page | `drawing/clock_text.dart` |
| Ruler, protractor, set squares, compass | Special | Switched on and off | `geometry/` |
| Page background | Special | Opens its panel | `board/background_panel.dart`, `page_background.dart` |

**Why these are not one list in the code.** A tool that stays chosen decides what the next touch does. A window, a picture
or a ruler does not. In one list the code would accept "the chosen tool is the calculator", and touching the board would
then only move it. So there is one list for each kind of "what happens", and they share what a menu needs: a name and an
icon. The groups go into the code when something reads them (shortcuts).

## 3. How each part works

**Touch.** One finger, a pen or the left mouse button uses the chosen tool. Two fingers move and zoom. While a
stylus is in use, and for one second after, fingers only move the board; touches are ignored while the stylus is down. The back of a stylus erases. The right
mouse button and the wheel move the board, or turn a geometry tool under them. A touch that closes an open panel does
nothing else. Two quick taps on one spot (0.6 s, 12 px for a finger, 6 px for a pen) switch to the hand, and from the hand
back to the tool before it; what the first tap did is taken back.

**Pen and marker.** The line grows while you draw and becomes one thing on the page when you let go. Pressure makes it
thicker. The colour, size and opacity are kept by `ToolController` (`tools/tool.dart`), as for every tool.

**Tips.** A line remembers its own tip (`Stroke.nib`, `Stroke.brush`), so changing the tools never changes old writing.
`PenType` is what the pen panel offers: *Pen* (round), *Fountain pen* (flat, held at 35°) and *Brush* (pressure changes the
width a lot; a finger or mouse has no pressure, so a fast line is thinner). `MarkerType` is the same for the marker: *Flat
tip*, almost upright (80°), so a line across is as wide as the weight and a line down about a third of it, and *Round tip*.
A flat line is everything the tip passes over, as one path (`flatPieces` in `drawing/stroke_painter.dart`), so a see-through
line is even where it crosses itself. Lines drawn along a geometry tool are always round and even. To change how a tip
feels, change the angles in `tools/tool.dart` and `_nibThickness`.

**Erasers.** *Part* removes a whole thing. *Lasso* removes what you circle. *Pixel* rubs out lines and shapes where it
passes; text, notes and pictures stay whole.

**Select.** Tap, drag a box, or draw a loop (the loop cuts lines that cross it). The selection can be moved, resized,
recoloured, copied, deleted and turned (the round handle above the frame; it clicks into place every 45°).

**Turned things.** Shapes, lines, texts, notes and pictures keep an upright box and an angle (`BoardItem.angle`). Whatever
touches one asks it for its own upright view of the point (`own`, `ownLoop`), so erasing, cutting and choosing need no
second version. Ink has no angle: its points are turned. While typing, a turned text or note is shown upright.

**Saving copies** (`lib/save/`, side panel). A page as a picture, the board as a PDF, and the open PDF or PowerPoint with
the writing on it, always as a new file: it is made in a temporary folder first, then `keepOnDevice` asks where it goes
(Android's own window, a save window on computers, the Files app on an iPhone or iPad). `pictureOf` draws the writing with
the same code as the screen, at 2.5 pixels to a page unit (300 dpi on A4, at most 4096 a side). `PdfWriter` puts that
picture on the PDF's page with PDFium, on pdfrx's own thread; `addToSlides` adds it to the slide as a picture and leaves
every other part of the PowerPoint as it was. So saved writing cannot be edited stroke by stroke any more, and what lies
beside a page is not in the copy.

**Shapes.** `ShapeTool` is what the panel offers, `ShapeKind` is what is saved. The circle is always round. A 3D shape
(`drawing/solids.dart`) also keeps from where it is seen (`ShapeItem.view`, turned with the round 3D handle beside its
frame); the lines behind are worked out from that and drawn dashed. Only a board that holds one is saved as format 6, so
every other board still opens in 0.7.0.

**Text, time and date.** A text knows its font, size and colour. The time, date and day are texts with a small mark
(`ClockKind`); the surface rewrites them every second, without an undo step. Older versions show them as plain text.

**Geometry tools.** They lie on a page or a PDF but are not part of the drawing, and are not saved. A line drawn beside an
edge is straight, with its length shown. On the board one square of the squares paper is 1 cm; on a PDF they measure the
printed page.

**Windows.** `more/tool_windows.dart` knows which are open, and where. All five sit in the same frame
(`more/floating_window.dart`): drag by the title, × closes, a touch brings one
to the front. Panels and menus always open above them.

**Pages and paper.** `BoardDocument` holds the pages. Each page has its own things, zoom and background. *Next* on the last
page makes a new one. The number opens the popup with small pictures of all pages (`widgets/pages_popup.dart`,
`drawing/page_picture.dart`): on the board to choose, open, add and delete pages; on a PDF one tap goes to the page. Deleted
pages can be brought back from the message for 8 seconds.

**PDF mode.** The file chooser (`pdf/pdf_picker.dart`) asks `pdf/pdf_library.dart` to search the device, USB sticks and SD
cards. `pdf/pdf_pages.dart` keeps only a few page pictures in memory. Notes are saved per file, recognised by its contents,
so a renamed or copied file keeps its notes. On Android a file on a stick opens from a copy. Let go while moving, the pages
glide on until a touch or the last page (`PdfPaneState._glide`); the board does not.

**PowerPoint.** The reader is a project of its own, *pptxed*: it reads the file and draws it. Boarded shows one slide at a
time (`slides/slide_pane.dart`), each with its own notes. Common fonts the device lacks are replaced by ones of the same
width.

The arrows, the keyboard and a tap in the clean show play the next animation, and turn the slide when all were played
(`SlideSession.step`). Going back takes one animation away at a time. pptxed's `SlidePlayer` runs the animations, slide
changes, sounds, videos and buttons; slides without any are drawn once, like PDF pages. Sounds and videos stop when the
presentation is closed or Boarded is out of sight. A video plays under the slide (`SlideVideoLayer`), which is left open there,
so writing on it stays on top.

Slides with a set time go on by themselves in the clean show only (`SlidePaneState._byThemselves`). A touch, to write or to zoom,
holds the slide; the next tap or click on the clicker sets the show going again.

Text that must fit its box is made smaller until it does. pptxed also makes it smaller, down to 40 %, when a table or a
chart lies on part of it; PowerPoint leaves that part hidden. Pictures do not count: they are often see through, like
the writing in a saved copy.

**Messages at the bottom.** Only for trouble: Boarded froze or closed, a file could not be opened or saved, the board is
not being saved. Two exceptions: *Undo* after deleting pages, and where a copy went when there was no window to choose the
place. What cannot be done yet is grey in the side panel, with the reason under it.

**Split screen.** Board on one side, file on the other, with a divider to drag. Each side has its own zoom button. While no
file is open, all the tools lie on the board's side.

**Side panel and settings.** Quick actions, Debug (speed, crash log, credits: the
README's list, `credits.dart`) and Settings. At the bottom `BoardedLogo`, with a random word across its last
letter that pulses as in Minecraft. Settings are one small file; `SettingsStore.change` makes
one change at a time.

**Saving.** The board is saved one second after a change, and when the app goes to the background. It is written to a second
file first, so a crash cannot leave half a board. A board that cannot be read is put aside, never overwritten.

**Crash report.** `health/` writes short lines about what the app does (no drawings, no files), so a freeze can be looked at
afterwards. *Safe graphics* uses Android's older graphics engine.

**After a freeze.** `health/freeze_guard.dart`: the app says every 5 seconds that it is alive. After 20 silent seconds on
screen, or when it was touched and not even a frame it asked for is drawn, it is closed and opened again. A second isolate
watches on computers, a thread on Android (`FreezeGuard.kt`). Not within its first minute (it would freeze again and
again), and not on iPhones and iPads, where an app cannot open itself.

**Opening a file.** In the side panel `OpenRow` has three buttons: the file on the left, on the whole screen, or on the right. The
blue one is how the file is shown now; pressed again it asks for another file. From the board the file of before comes back.
*Old PDF buttons* in Settings brings the separate rows back. While a file opens, `LoadingBox` lies over everything, so
nothing else can be pressed. Its X stops it: the file is let go when it arrives (`_openPdf` in `board_screen.dart`).

**Where you left off.** `place` in `settings.json`: the open file, PDF mode or split screen, and where in the file. While
that file is opened again the place is forgotten until it has been open for 30 seconds, so a file that freezes Boarded
does not come back at every start.

**Dark mode.** In Settings, on at the start. Only the bars, menus and windows change; the page never does. The colours of both
are the two `PanelColors` in `theme.dart`: dark is Boarded's look from before 0.8.0, to the last pixel. The file chooser and
the gray around a PDF are light in both. A new control takes its colours from `context.colors`, never fixed ones; a question
or message box opens with `showPopup`, which gives it the look of Boarded's own windows. `test/dark_mode_test.dart`
opens every screen in both, checks that the words can be read, and stops fixed colours. With `LOOK_PICTURES=<folder>` it
also saves a picture of each. Version 0.8.0 also had an Android, a Windows and a macOS look; the owner took them out.

## 4. What shares code

| Shared part | Used by | State |
|---|---|---|
| Drawing surface | Board, PDF, PowerPoint | Good |
| Tool window frame | The five windows | Good |
| Card of the panels (`panel_parts.dart`), colour rows (`style_controls.dart`) | All tool panels | Good |
| What bars of buttons lie on (`BarSurface`, `Pill` in `widgets/controls.dart`) | Main bar, zoom, undo, page buttons | Good. One colour and shadow; the tool panels have a thin line instead |
| Open file (`OpenDocument`) | PDF and PowerPoint | Good |
| Look of the page button (`PagePill`) and its popup (`PagesPopup`) | Board and PDF | Good. What the arrows and a tap on a picture do differs, and stays apart |
| Colours (`theme.dart`) | All controls | Good. Buttons are blue and white; red only confirms a deletion (`confirmDelete`) |
| Name and icon of the menu's tools (`MenuTool`) | `WindowTool`, `PageTool`, `GeometryKind` | Good |
| Rows of the 3-dot menu and of the side panel | | Two designs on purpose (owner, 26 Dec 2026) |
| PowerPoint's page arrows (`SlideButtons`) | | Apart on purpose: no number, and a button for the clean show |
| Main screen (about 1,450 lines) | | **Split during step 5:** windows, things put on the page, crash report |
| Rotation (`BoardItem.turned`, `own`, `onPage`) | Everything on a page | Good. Geometry tools turn in their own code |

## 5. Traps

- **Names in the code are keys.** Buttons are found by names such as `tool-pen` and `more-timer`, made from the lists.
  Renaming an entry breaks tests.
- **`ShapeKind` and `ClockKind` are written in saved boards.** Never rename or delete one. To offer fewer shapes, remove
  them from `ShapeTool` only; a board with an unknown shape cannot be opened.
- **`frame` is upright, `bounds` is on the page.** Use `bounds` to ask where a thing lies, `frame` only together with `own`.
  A new kind of copy must keep `angle`.
- **The board file is format 5** since things can be turned: old boards open, older versions refuse new boards.
- **The layout of the main screen stays in one piece.** The sizes of both sides are worked out and used in the same step.
  As separate parts, one would draw with the sizes of the step before.
- **Choosing a picture takes time.** The side it goes to is remembered before the gallery opens, or it could land on the
  other side.
- **Windows need their fixed key and place in the stack,** or a running timer could start again.
