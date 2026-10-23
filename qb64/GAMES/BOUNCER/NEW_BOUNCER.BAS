''
' BOUNCER
'
' A ball bouncing around randomly placed blocks in text mode.
' Single-file rewrite of BOUNCER.BAS without the debugger.
'
' How the ball moves: one cell diagonally every frame.
'
' How it bounces: before each step it checks the cell beside it, the cell
' above/below it, and the diagonal it is stepping into. See ball_bounce.
'
' How it avoids endless loops: a diagonal-only ball can never leave the
' "checkerboard color" it started on, and its path repeats forever. So a
' bounce sometimes adds one straight step (a kink) - that puts it on a new
' path and lets it reach every cell. See ball_bounce and ball_plan.
'
' Keys: ESC quit, SPACE new blocks, , . fewer/more blocks, - + speed,
'       S sound, F1 trace path, F4 ball shape
'
' @author Rick Christy <grymmjack@gmail.com>
'
OPTION _EXPLICIT
$EXEICON:'./BOUNCER.ico'
_TITLE "BOUNCER"

CONST FALSE = 0
CONST TRUE = NOT FALSE

' settings
CONST FULLSCREEN         = TRUE
CONST MAX_BLOCKS         = 16  ' SPACE picks 1 to this many blocks
CONST BLOCKS_LIMIT       = 99  ' most blocks , and . can ask for
CONST BLOCK_MAX_W        = 10
CONST BLOCK_MAX_H        = 10
CONST NEW_BLOCKS_SECS    = 30  ' new layout this often (0 = never)
CONST BLOCK_KINK_CHANCE  = 50  ' % chance a block hit adds one straight step
CONST WALL_KINK_CHANCE   = 15  ' % chance a wall hit adds one straight step
CONST HUD_ROWS           = 2

' ball.kink
CONST KINK_NONE   = 0
CONST KINK_ACROSS = 1 ' next step is straight left/right
CONST KINK_UPDOWN = 2 ' next step is straight up/down

' what cell_at finds
CONST CELL_EMPTY = 0
CONST CELL_BLOCK = 1
CONST CELL_WALL  = 2

CONST TRACE_CHAR = 249
CONST BLOCK_CHAR = 219

TYPE BALL_OBJECT
    x     AS INTEGER
    y     AS INTEGER
    sx    AS INTEGER ' heading on each axis: -1 or 1
    sy    AS INTEGER
    kink  AS INTEGER ' KINK_NONE, or a one-off straight step for the next move
    kolor AS INTEGER
    shape AS STRING * 1
END TYPE

DIM SHARED ball AS BALL_OBJECT
REDIM SHARED solid(1 TO 1, 1 TO 1) AS _BYTE ' CELL_EMPTY or CELL_BLOCK, sized in blocks_new
DIM SHARED AS INTEGER level_w, level_h, bg_kolor
DIM SHARED AS LONG num_blocks, fps
DIM SHARED AS INTEGER sound_on, trace_on
DIM SHARED AS LONG hits_top, hits_bot, hits_left, hits_right, hits_block
DIM SHARED last_new_blocks AS DOUBLE

RANDOMIZE TIMER
_CONTROLCHR OFF ' so the ball shapes CHR$(9) and CHR$(10) print as glyphs
IF FULLSCREEN THEN _FULLSCREEN _SQUAREPIXELS , _SMOOTH

level_w  = _WIDTH
level_h  = _HEIGHT - HUD_ROWS
fps      = 30
sound_on = TRUE
trace_on = TRUE

ball.shape = CHR$(9)
ball.x     = rand_int(1, level_w)
ball.y     = rand_int(1, level_h)
ball.sx    = 1
ball.sy    = -1

num_blocks = rand_int(1, MAX_BLOCKS)
blocks_new

DIM k AS STRING
DO
    _LIMIT fps
    k = INKEY$
    SELECT CASE k
        CASE CHR$(27)
            EXIT DO
        CASE " "
            num_blocks = rand_int(1, MAX_BLOCKS)
            blocks_new
        CASE ","
            IF num_blocks > 1 THEN num_blocks = num_blocks - 1: blocks_new
        CASE "."
            IF num_blocks < BLOCKS_LIMIT THEN num_blocks = num_blocks + 1: blocks_new
        CASE "=", "+"
            IF fps < 500 THEN fps = fps + 1
        CASE "-"
            IF fps > 1 THEN fps = fps - 1
        CASE "s", "S"
            sound_on = NOT sound_on
        CASE CHR$(0) + ";" ' F1
            trace_on = NOT trace_on
            IF NOT trace_on THEN trace_clear
        CASE CHR$(0) + ">" ' F4
            IF ball.shape = CHR$(9) THEN ball.shape = CHR$(10) ELSE ball.shape = CHR$(9)
    END SELECT

    IF NEW_BLOCKS_SECS > 0 THEN
        IF seconds_since(last_new_blocks) >= NEW_BLOCKS_SECS THEN
            num_blocks = rand_int(1, MAX_BLOCKS)
            blocks_new
        END IF
    END IF

    ball_step
    hud_draw
    _DISPLAY
LOOP
SYSTEM


'------------------------------------------------------------------------------
' BALL
'------------------------------------------------------------------------------

SUB ball_step
    ' One frame: bounce, move one cell, redraw.
    DIM AS INTEGER old_x, old_y, mx, my
    old_x = ball.x: old_y = ball.y
    ball_bounce
    ball_plan mx, my
    IF can_go(mx, my) THEN
        ball.x = ball.x + mx
        ball.y = ball.y + my
        ball.kink = KINK_NONE
    ELSE
        ball_unstick
    END IF
    ball_draw old_x, old_y
END SUB


SUB ball_plan (mx AS INTEGER, my AS INTEGER)
    ' Which neighbour cell the ball steps to this frame: diagonal, unless
    ' a kink is due.
    mx = ball.sx: my = ball.sy
    IF ball.kink = KINK_ACROSS THEN my = 0
    IF ball.kink = KINK_UPDOWN THEN mx = 0
END SUB


SUB ball_bounce
    ' Turn the ball away from whatever is in front of it.
    DIM AS INTEGER mx, my, side_x, side_y, hit_block, hit_wall, sx, sy, i
    ball_plan mx, my

    ' Something beside it (x) or above/below it (y) where it's about to
    ' step: flip that axis. Both can flip at once in an inside corner.
    IF mx <> 0 THEN side_x = cell_at(ball.x + mx, ball.y)
    IF my <> 0 THEN side_y = cell_at(ball.x, ball.y + my)
    IF side_x <> CELL_EMPTY THEN sfx_hit side_x, mx, 0: ball.sx = -ball.sx
    IF side_y <> CELL_EMPTY THEN sfx_hit side_y, 0, my: ball.sy = -ball.sy
    hit_block = (side_x = CELL_BLOCK OR side_y = CELL_BLOCK)
    hit_wall = (side_x = CELL_WALL OR side_y = CELL_WALL)

    ' A diagonal step with both sides clear but the diagonal cell solid:
    ' it hit an outside corner point-first, so it goes straight back.
    IF mx <> 0 AND my <> 0 AND side_x = CELL_EMPTY AND side_y = CELL_EMPTY THEN
        IF cell_at(ball.x + mx, ball.y + my) <> CELL_EMPTY THEN
            ball.sx = -ball.sx: ball.sy = -ball.sy
            hit_block = TRUE
            sfx_corner
        END IF
    END IF

    ' Sometimes make the next step a straight one - the kink that keeps it
    ' out of endless loops.
    IF hit_block THEN
        IF rand_int(1, 100) <= BLOCK_KINK_CHANCE THEN ball.kink = rand_int(KINK_ACROSS, KINK_UPDOWN)
    ELSEIF hit_wall THEN
        IF rand_int(1, 100) <= WALL_KINK_CHANCE THEN ball.kink = rand_int(KINK_ACROSS, KINK_UPDOWN)
    END IF

    ' In a tight spot the new heading can still be blocked. Try the other
    ' headings, straight back first. If none work, ball_step slides it.
    ball_plan mx, my
    IF NOT can_go(mx, my) THEN
        sx = ball.sx: sy = ball.sy
        FOR i = 1 TO 3
            SELECT CASE i
                CASE 1: ball.sx = -sx: ball.sy = -sy
                CASE 2: ball.sx = -sx: ball.sy = sy
                CASE 3: ball.sx = sx: ball.sy = -sy
            END SELECT
            ball_plan mx, my
            IF can_go(mx, my) THEN EXIT FOR
        NEXT i
    END IF
END SUB


SUB ball_unstick
    ' Every way forward is blocked (a gap 1 cell wide), so slide one cell
    ' straight along the gap instead of freezing.
    IF ball_shift(ball.sx, 0) THEN EXIT SUB
    IF ball_shift(0, ball.sy) THEN EXIT SUB
    ball.sx = -ball.sx: ball.sy = -ball.sy
    IF ball_shift(ball.sx, 0) THEN EXIT SUB
    IF ball_shift(0, ball.sy) THEN EXIT SUB
END SUB


FUNCTION ball_shift% (dx AS INTEGER, dy AS INTEGER)
    ' Move the ball one cell if that cell is clear.
    ball_shift% = FALSE
    IF NOT can_go(dx, dy) THEN EXIT FUNCTION
    ball.x = ball.x + dx
    ball.y = ball.y + dy
    ball_shift% = TRUE
END FUNCTION


FUNCTION can_go% (dx AS INTEGER, dy AS INTEGER)
    ' The cell the ball would step into must be empty. For a diagonal step
    ' the two cells it cuts between must be empty too - that stops it
    ' slipping through where two blocks meet at a corner.
    can_go% = FALSE
    IF cell_at(ball.x + dx, ball.y + dy) <> CELL_EMPTY THEN EXIT FUNCTION
    IF cell_at(ball.x + dx, ball.y) <> CELL_EMPTY THEN EXIT FUNCTION
    IF cell_at(ball.x, ball.y + dy) <> CELL_EMPTY THEN EXIT FUNCTION
    can_go% = TRUE
END FUNCTION


FUNCTION cell_at% (x AS INTEGER, y AS INTEGER)
    ' Outside the level counts as wall, so walls bounce just like blocks.
    IF x < 1 OR x > level_w OR y < 1 OR y > level_h THEN
        cell_at% = CELL_WALL
    ELSE
        cell_at% = solid(x, y)
    END IF
END FUNCTION


SUB ball_draw (old_x AS INTEGER, old_y AS INTEGER)
    COLOR ball.kolor, bg_kolor
    LOCATE old_y, old_x
    IF trace_on THEN PRINT CHR$(TRACE_CHAR); ELSE PRINT " ";
    LOCATE ball.y, ball.x
    PRINT ball.shape;
END SUB


SUB trace_clear
    DIM AS INTEGER x, y
    COLOR ball.kolor, bg_kolor
    FOR y = 1 TO level_h
        FOR x = 1 TO level_w
            IF SCREEN(y, x) = TRACE_CHAR THEN LOCATE y, x: PRINT " ";
        NEXT x
    NEXT y
END SUB


'------------------------------------------------------------------------------
' BLOCKS
'------------------------------------------------------------------------------

SUB blocks_new
    ' New colors and num_blocks random blocks. Blocks keep a 1 cell gap
    ' around the ball so it never starts inside or touching one.
    DIM AS INTEGER i, row, col, w, h, x, y, tries, clear_of_ball
    bg_kolor   = rand_int(0, 7)
    ball.kolor = rand_int(8, 15)
    IF bg_kolor = 7 THEN ball.kolor = 0 ' readable on light gray
    COLOR ball.kolor, bg_kolor
    CLS
    REDIM solid(1 TO level_w, 1 TO level_h) AS _BYTE

    FOR i = 1 TO num_blocks
        w = rand_int(1, BLOCK_MAX_W)
        h = rand_int(1, BLOCK_MAX_H)
        tries = 0
        DO
            x = rand_int(1, level_w - w + 1)
            y = rand_int(1, level_h - h + 1)
            clear_of_ball = ball.x < x - 1 OR ball.x > x + w OR ball.y < y - 1 OR ball.y > y + h
            tries = tries + 1
        LOOP UNTIL clear_of_ball OR tries >= 100
        IF clear_of_ball THEN
            COLOR rand_int(8, 15), bg_kolor
            FOR row = y TO y + h - 1
                LOCATE row, x
                PRINT STRING$(w, BLOCK_CHAR);
                FOR col = x TO x + w - 1
                    solid(col, row) = CELL_BLOCK
                NEXT col
            NEXT row
        END IF
    NEXT i

    COLOR ball.kolor, bg_kolor
    LOCATE ball.y, ball.x
    PRINT ball.shape;
    last_new_blocks = TIMER
    sfx_new_blocks
END SUB


'------------------------------------------------------------------------------
' HUD
'------------------------------------------------------------------------------

SUB hud_draw
    DIM AS STRING keys, stats
    keys = "ESC:QUIT SPACE:NEW ,/.:BLOCKS -/+:SPEED S:SOUND F1:TRACE F4:BALL"
    stats = "BOUNCES T" + n$(hits_top) + " R" + n$(hits_right) + _
            " B" + n$(hits_bot) + " L" + n$(hits_left) + _
            " BLOCK" + n$(hits_block) + _
            "  FPS:" + n$(fps) + "  BLOCKS:" + n$(num_blocks)
    IF trace_on THEN stats = stats + "  TRACE"
    IF sound_on THEN stats = stats + "  SOUND" ELSE stats = stats + "  MUTE"
    COLOR 15, 0
    LOCATE level_h + 1, 1: PRINT LEFT$(keys + SPACE$(_WIDTH), _WIDTH);
    LOCATE level_h + 2, 1: PRINT LEFT$(stats + SPACE$(_WIDTH), _WIDTH);
END SUB


'------------------------------------------------------------------------------
' SOUND
'------------------------------------------------------------------------------

SUB sfx (notes AS STRING)
    IF sound_on THEN PLAY notes
END SUB


SUB sfx_hit (kind AS INTEGER, dx AS INTEGER, dy AS INTEGER)
    ' Count the bounce and play its sound. dx/dy say which side was hit.
    IF kind = CELL_BLOCK THEN
        hits_block = hits_block + 1
        SELECT CASE rand_int(1, 6)
            CASE 1: sfx "V70 O1 T180 MS L32 C MF"
            CASE 2: sfx "V70 O1 T180 MS L32 G MF"
            CASE 3: sfx "V70 O1 T180 MS L32 D MF"
            CASE 4: sfx "V70 O1 T180 MS L32 F MF"
            CASE 5: sfx "V70 O1 T180 MS L32 G MF"
            CASE 6: sfx "V70 O3 T255 MS L64 A MF"
        END SELECT
    ELSEIF dx = 1 THEN
        hits_right = hits_right + 1
        sfx "V50 O3 T180 MS L32 G MF"
    ELSEIF dx = -1 THEN
        hits_left = hits_left + 1
        sfx "V50 O3 T180 MS L32 F MF"
    ELSEIF dy = -1 THEN
        hits_top = hits_top + 1
        sfx "V50 O4 T180 MS L32 C MF"
    ELSE
        hits_bot = hits_bot + 1
        sfx "V50 O3 T180 MS L32 C MF"
    END IF
END SUB


SUB sfx_corner
    sfx "V25 O5 T255 MS L64 C,D#,E#,G MF"
END SUB


SUB sfx_new_blocks
    SELECT CASE rand_int(1, 6)
        CASE 1: sfx "V70 O3 T180 MS L32 C,C#,D,D# O4 C,C#,D,D# O5 C,C#,D,D# MB"
        CASE 2: sfx "V70 O3 T180 MS L32 G,G#,A,A# O4 G,G#,A,A# O5 G,G#,A,A# MB"
        CASE 3: sfx "V70 O3 T180 MS L32 D,D#,E,E# O4 D,D#,E,E# O5 D,D#,E,E# MB"
        CASE 4: sfx "V70 O3 T180 MS L32 F,F#,G,G# O4 F,F#,G,G# O5 F,F#,G,G# MB"
        CASE 5: sfx "V70 O3 T180 MS L32 B,B#,C,C# O4 B,B#,C,C# O5 B,B#,C,C# MB"
        CASE 6: sfx "V70 O3 T255 MS L32 A,A#,C,C# O4 A,A#,C,C# O5 A,A#,C,C# MB"
    END SELECT
END SUB


'------------------------------------------------------------------------------
' HELPERS
'------------------------------------------------------------------------------

FUNCTION rand_int% (lo AS INTEGER, hi AS INTEGER)
    rand_int% = INT(RND * (hi - lo + 1)) + lo
END FUNCTION


FUNCTION seconds_since# (t AS DOUBLE)
    ' TIMER wraps to 0 at midnight
    DIM d AS DOUBLE
    d = TIMER - t
    IF d < 0 THEN d = d + 86400
    seconds_since# = d
END FUNCTION


FUNCTION n$ (v AS LONG)
    n$ = _TRIM$(STR$(v))
END FUNCTION
