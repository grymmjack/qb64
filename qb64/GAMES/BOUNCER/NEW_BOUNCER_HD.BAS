''
' BOUNCER HD
'
' NEW_BOUNCER.BAS in 32-bit pixels at 4K (3840 x 2160).
'
' How the ball moves: it has a real angle (20 to 70 degrees off the
' horizontal) and moves `speed` pixels per frame, in steps of 1 pixel.
' Each step moves x, checks for a hit, then moves y and checks again.
' Taking 1 pixel at a time means it can never skip through a block.
'
' How it bounces: if moving x would make it touch something, it doesn't
' move x and flips its x heading. Same for y. Hitting a corner flips
' whichever axis touches first, like a real glancing hit.
'
' How it avoids endless loops: a bounce sometimes nudges the angle a few
' degrees, so it never repeats one path for long.
'
' Keys: ESC quit, SPACE new blocks, , . fewer/more blocks, - + speed,
'       S sound, F1 trace path, F4 ball shape
'
' @author Rick Christy <grymmjack@gmail.com>
'
OPTION _EXPLICIT
$EXEICON:'./BOUNCER.ico'
_TITLE "BOUNCER HD"

CONST FALSE = 0
CONST TRUE = NOT FALSE

' settings
CONST SCREEN_W           = 3840
CONST SCREEN_H           = 2160
CONST FULLSCREEN         = TRUE
CONST FPS                = 60
CONST HUD_H              = 120 ' status bar at the bottom
CONST HUD_FONT_SIZE      = 40
CONST GRID               = 48  ' blocks are sized and placed on this grid
CONST BLOCK_MAX_W        = 10  ' in grid cells
CONST BLOCK_MAX_H        = 8   ' in grid cells
CONST BEVEL              = 5   ' block edge highlight/shadow width
CONST MAX_BLOCKS         = 16  ' SPACE picks 1 to this many blocks
CONST BLOCKS_LIMIT       = 99  ' most blocks , and . can ask for
CONST NEW_BLOCKS_SECS    = 30  ' new layout this often (0 = never)
CONST BALL_R             = 20  ' ball radius in pixels (keep 2 * BALL_R < GRID so it fits 1-cell gaps)
CONST RING_W             = 5   ' thickness of the hollow ball's ring
CONST START_SPEED        = 12  ' pixels per frame
CONST MAX_SPEED          = 60
CONST ANGLE_MIN          = 20  ' degrees off horizontal - keeps it from
CONST ANGLE_MAX          = 70  ' running nearly flat or nearly straight up
CONST ANGLE_NUDGE        = 15  ' a nudge changes the angle by up to this
CONST BLOCK_NUDGE_CHANCE = 50  ' % chance a block hit nudges the angle
CONST WALL_NUDGE_CHANCE  = 15  ' % chance a wall hit nudges the angle
CONST TRAIL_GAP          = 14  ' pixels between trace dots
CONST TRAIL_R            = 4   ' trace dot radius

' what ball_hits finds
CONST HIT_NONE  = 0
CONST HIT_BLOCK = 1
CONST HIT_WALL  = 2

TYPE BLOCK_RECT
    x1    AS SINGLE
    y1    AS SINGLE
    x2    AS SINGLE
    y2    AS SINGLE
    kolor AS _UNSIGNED LONG
END TYPE

TYPE BALL_OBJECT
    x          AS SINGLE ' center
    y          AS SINGLE
    sx         AS INTEGER ' heading on each axis: -1 or 1
    sy         AS INTEGER
    angle      AS SINGLE ' degrees off horizontal, ANGLE_MIN to ANGLE_MAX
    step_x     AS SINGLE ' how far one 1-pixel step moves on each axis
    step_y     AS SINGLE
    speed      AS INTEGER ' pixels per frame
    kolor      AS _UNSIGNED LONG
    hollow     AS INTEGER
    trail_dist AS SINGLE ' pixels since the last trace dot
END TYPE

DIM SHARED ball AS BALL_OBJECT
DIM SHARED blk(1 TO BLOCKS_LIMIT) AS BLOCK_RECT
DIM SHARED AS INTEGER blk_count, level_w, level_h
DIM SHARED AS INTEGER sound_on, trace_on
DIM SHARED AS LONG num_blocks, scr, canvas, ball_img, dot_img, hud_font
DIM SHARED AS LONG hits_top, hits_bot, hits_left, hits_right, hits_block
DIM SHARED bg_kolor AS _UNSIGNED LONG
DIM SHARED last_new_blocks AS DOUBLE

RANDOMIZE TIMER
scr = _NEWIMAGE(SCREEN_W, SCREEN_H, 32)
SCREEN scr
canvas = _NEWIMAGE(SCREEN_W, SCREEN_H, 32) ' background + blocks + trail, without the ball
IF FULLSCREEN THEN _FULLSCREEN _SQUAREPIXELS , _SMOOTH: _MOUSEHIDE
hud_font = load_font(HUD_FONT_SIZE)
_FONT hud_font

level_w  = SCREEN_W
level_h  = SCREEN_H - HUD_H
sound_on = TRUE
trace_on = TRUE

ball.x     = rand_int(BALL_R + 1, level_w - BALL_R - 2)
ball.y     = rand_int(BALL_R + 1, level_h - BALL_R - 2)
ball.sx    = 1
ball.sy    = -1
ball.speed = START_SPEED
ball_set_angle 45

num_blocks = rand_int(1, MAX_BLOCKS)
blocks_new

DIM k AS STRING
DO
    _LIMIT FPS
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
            IF ball.speed < MAX_SPEED THEN ball.speed = ball.speed + 1
        CASE "-"
            IF ball.speed > 1 THEN ball.speed = ball.speed - 1
        CASE "s", "S"
            sound_on = NOT sound_on
        CASE CHR$(0) + ";" ' F1
            trace_on = NOT trace_on
            IF NOT trace_on THEN canvas_redraw: _PUTIMAGE , canvas, scr
        CASE CHR$(0) + ">" ' F4
            ball.hollow = NOT ball.hollow
            sprites_build
    END SELECT

    IF NEW_BLOCKS_SECS > 0 THEN
        IF seconds_since(last_new_blocks) >= NEW_BLOCKS_SECS THEN
            num_blocks = rand_int(1, MAX_BLOCKS)
            blocks_new
        END IF
    END IF

    ball_frame
    hud_draw
    _DISPLAY
LOOP
SYSTEM


'------------------------------------------------------------------------------
' BALL
'------------------------------------------------------------------------------

SUB ball_frame
    ' Move speed pixels, then repaint only the patch the ball left.
    DIM AS SINGLE old_x, old_y
    DIM i AS INTEGER
    old_x = ball.x: old_y = ball.y
    FOR i = 1 TO ball.speed
        ball_step
    NEXT i
    ' cover the old ball with what's underneath it (background, blocks, trail)
    _PUTIMAGE (old_x - BALL_R - 1, old_y - BALL_R - 1)-(old_x + BALL_R + 1, old_y + BALL_R + 1), canvas, scr, _
              (old_x - BALL_R - 1, old_y - BALL_R - 1)-(old_x + BALL_R + 1, old_y + BALL_R + 1)
    _PUTIMAGE (ball.x - BALL_R, ball.y - BALL_R), ball_img, scr
END SUB


SUB ball_step
    ' Move 1 pixel along the current angle: x first, then y. If a move
    ' would touch something, skip that move and flip that heading.
    DIM AS SINGLE nx, ny
    DIM hit AS INTEGER

    nx = ball.x + ball.sx * ball.step_x
    hit = ball_hits(nx, ball.y)
    IF hit = HIT_NONE THEN
        ball.x = nx
    ELSE
        sfx_hit hit, ball.sx, 0
        ball.sx = -ball.sx
        ball_maybe_nudge hit
    END IF

    ny = ball.y + ball.sy * ball.step_y
    hit = ball_hits(ball.x, ny)
    IF hit = HIT_NONE THEN
        ball.y = ny
    ELSE
        sfx_hit hit, 0, ball.sy
        ball.sy = -ball.sy
        ball_maybe_nudge hit
    END IF

    IF trace_on THEN
        ball.trail_dist = ball.trail_dist + 1
        IF ball.trail_dist >= TRAIL_GAP THEN
            ball.trail_dist = 0
            ' on the canvas so it stays, and on screen so it shows now
            _PUTIMAGE (ball.x - TRAIL_R, ball.y - TRAIL_R), dot_img, canvas
            _PUTIMAGE (ball.x - TRAIL_R, ball.y - TRAIL_R), dot_img, scr
        END IF
    END IF
END SUB


SUB ball_maybe_nudge (hit AS INTEGER)
    ' Sometimes turn a few degrees on a bounce - the endless-loop breaker.
    DIM chance AS INTEGER
    IF hit = HIT_BLOCK THEN chance = BLOCK_NUDGE_CHANCE ELSE chance = WALL_NUDGE_CHANCE
    IF rand_int(1, 100) <= chance THEN
        ball_set_angle ball.angle + rand_int(-ANGLE_NUDGE, ANGLE_NUDGE)
    END IF
END SUB


SUB ball_set_angle (degrees AS SINGLE)
    DIM a AS SINGLE
    a = degrees
    IF a < ANGLE_MIN THEN a = ANGLE_MIN
    IF a > ANGLE_MAX THEN a = ANGLE_MAX
    ball.angle  = a
    ball.step_x = COS(_D2R(a))
    ball.step_y = SIN(_D2R(a))
END SUB


FUNCTION ball_hits% (x AS SINGLE, y AS SINGLE)
    ' What the ball would touch with its center at x, y.
    DIM i AS INTEGER
    DIM AS SINGLE nx, ny
    ' walls keep a 1 pixel margin so ball_frame's erase patch stays on screen
    IF x - BALL_R < 1 OR x + BALL_R > level_w - 2 OR _
       y - BALL_R < 1 OR y + BALL_R > level_h - 2 THEN
        ball_hits% = HIT_WALL
        EXIT FUNCTION
    END IF
    FOR i = 1 TO blk_count
        ' nearest point of the block to the ball's center
        nx = clampf(x, blk(i).x1, blk(i).x2)
        ny = clampf(y, blk(i).y1, blk(i).y2)
        IF (x - nx) * (x - nx) + (y - ny) * (y - ny) < BALL_R * BALL_R THEN
            ball_hits% = HIT_BLOCK
            EXIT FUNCTION
        END IF
    NEXT i
    ball_hits% = HIT_NONE
END FUNCTION


SUB sprites_build
    ' Pre-draw the ball and the trace dot once, so each frame is just a copy.
    DIM old_dest AS LONG
    DIM d AS INTEGER
    old_dest = _DEST
    IF ball_img < -1 THEN _FREEIMAGE ball_img
    IF dot_img < -1 THEN _FREEIMAGE dot_img

    d = BALL_R * 2 + 1
    ball_img = _NEWIMAGE(d, d, 32)
    _DEST ball_img
    _DONTBLEND
    LINE (0, 0)-(d - 1, d - 1), _RGBA32(0, 0, 0, 0), BF
    _BLEND
    IF ball.hollow THEN
        ring BALL_R, BALL_R, BALL_R, BALL_R - RING_W, ball.kolor
    ELSE
        disc BALL_R, BALL_R, BALL_R, ball.kolor
        disc BALL_R - BALL_R \ 3, BALL_R - BALL_R \ 3, BALL_R \ 4, mix(ball.kolor, _RGB32(255, 255, 255), 0.6)
    END IF

    d = TRAIL_R * 2 + 1
    dot_img = _NEWIMAGE(d, d, 32)
    _DEST dot_img
    _DONTBLEND
    LINE (0, 0)-(d - 1, d - 1), _RGBA32(0, 0, 0, 0), BF
    _BLEND
    disc TRAIL_R, TRAIL_R, TRAIL_R, mix(ball.kolor, bg_kolor, 0.45)

    _DEST old_dest
END SUB


'------------------------------------------------------------------------------
' BLOCKS
'------------------------------------------------------------------------------

SUB blocks_new
    ' New colors and num_blocks random blocks on the grid. Blocks keep a
    ' ball-width gap around the ball so it never starts touching one.
    DIM AS INTEGER i, w, h, gx, gy, tries, clear_of_ball
    DIM AS SINGLE x1, y1, x2, y2
    bg_kolor   = mix(ega(rand_int(0, 7)), _RGB32(0, 0, 0), 0.6)
    ball.kolor = ega(rand_int(9, 15))
    sprites_build

    blk_count = 0
    FOR i = 1 TO num_blocks
        w = rand_int(1, BLOCK_MAX_W)
        h = rand_int(1, BLOCK_MAX_H)
        tries = 0
        DO
            gx = rand_int(0, level_w \ GRID - w)
            gy = rand_int(0, level_h \ GRID - h)
            x1 = gx * GRID: x2 = x1 + w * GRID - 1
            y1 = gy * GRID: y2 = y1 + h * GRID - 1
            clear_of_ball = ball.x < x1 - BALL_R * 2 OR ball.x > x2 + BALL_R * 2 OR _
                            ball.y < y1 - BALL_R * 2 OR ball.y > y2 + BALL_R * 2
            tries = tries + 1
        LOOP UNTIL clear_of_ball OR tries >= 100
        IF clear_of_ball THEN
            blk_count = blk_count + 1
            blk(blk_count).x1 = x1: blk(blk_count).y1 = y1
            blk(blk_count).x2 = x2: blk(blk_count).y2 = y2
            blk(blk_count).kolor = ega(rand_int(8, 15))
        END IF
    NEXT i

    canvas_redraw
    _PUTIMAGE , canvas, scr
    _PUTIMAGE (ball.x - BALL_R, ball.y - BALL_R), ball_img, scr
    last_new_blocks = TIMER
    sfx_new_blocks
END SUB


SUB canvas_redraw
    ' Background and blocks, no trail.
    DIM i AS INTEGER
    DIM c AS _UNSIGNED LONG
    _DEST canvas
    LINE (0, 0)-(SCREEN_W - 1, SCREEN_H - 1), bg_kolor, BF
    FOR i = 1 TO blk_count
        c = blk(i).kolor
        LINE (blk(i).x1, blk(i).y1)-(blk(i).x2, blk(i).y2), mix(c, _RGB32(0, 0, 0), 0.45), BF
        LINE (blk(i).x1, blk(i).y1)-(blk(i).x2 - BEVEL, blk(i).y2 - BEVEL), mix(c, _RGB32(255, 255, 255), 0.4), BF
        LINE (blk(i).x1 + BEVEL, blk(i).y1 + BEVEL)-(blk(i).x2 - BEVEL, blk(i).y2 - BEVEL), c, BF
    NEXT i
    _DEST scr
END SUB


'------------------------------------------------------------------------------
' HUD
'------------------------------------------------------------------------------

SUB hud_draw
    DIM AS STRING keys, stats
    DIM line_h AS INTEGER
    keys = "ESC:QUIT  SPACE:NEW  ,/.:BLOCKS  -/+:SPEED  S:SOUND  F1:TRACE  F4:BALL"
    stats = "BOUNCES  T" + n$(hits_top) + "  R" + n$(hits_right) + _
            "  B" + n$(hits_bot) + "  L" + n$(hits_left) + _
            "  BLOCK" + n$(hits_block) + _
            "    ANGLE " + n$(CLNG(ball.angle)) + _
            "    SPEED " + n$(CLNG(ball.speed)) + _
            "    BLOCKS " + n$(CLNG(blk_count))
    IF trace_on THEN stats = stats + "    TRACE"
    IF sound_on THEN stats = stats + "    SOUND" ELSE stats = stats + "    MUTE"
    line_h = _FONTHEIGHT + 8
    LINE (0, level_h)-(SCREEN_W - 1, SCREEN_H - 1), _RGB32(0, 0, 0), BF
    COLOR _RGB32(255, 255, 255), _RGB32(0, 0, 0)
    _PRINTSTRING (24, level_h + (HUD_H - line_h * 2) \ 2), keys
    _PRINTSTRING (24, level_h + (HUD_H - line_h * 2) \ 2 + line_h), stats
END SUB


FUNCTION load_font& (size AS INTEGER)
    ' A monospace TTF if one is around, else QB64's built-in 16 px font.
    DIM i AS INTEGER
    DIM f AS LONG
    DIM p AS STRING
    FOR i = 1 TO 4
        SELECT CASE i
            CASE 1: p = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf"
            CASE 2: p = "/usr/share/fonts/TTF/DejaVuSansMono-Bold.ttf"
            CASE 3: p = ENVIRON$("SYSTEMROOT") + "\Fonts\consolab.ttf"
            CASE 4: p = "/System/Library/Fonts/Menlo.ttc"
        END SELECT
        IF _FILEEXISTS(p) THEN
            f = _LOADFONT(p, size, "MONOSPACE")
            IF f > 0 THEN load_font& = f: EXIT FUNCTION
        END IF
    NEXT i
    load_font& = 16
END FUNCTION


'------------------------------------------------------------------------------
' SOUND - all in the background (MB) so a bounce never stalls the frame
'------------------------------------------------------------------------------

SUB sfx (notes AS STRING)
    IF sound_on THEN PLAY "MB " + notes
END SUB


SUB sfx_hit (kind AS INTEGER, dx AS INTEGER, dy AS INTEGER)
    ' Count the bounce and play its sound. dx/dy say which side was hit.
    IF kind = HIT_BLOCK THEN
        hits_block = hits_block + 1
        SELECT CASE rand_int(1, 6)
            CASE 1: sfx "V70 O1 T180 MS L32 C"
            CASE 2: sfx "V70 O1 T180 MS L32 G"
            CASE 3: sfx "V70 O1 T180 MS L32 D"
            CASE 4: sfx "V70 O1 T180 MS L32 F"
            CASE 5: sfx "V70 O1 T180 MS L32 G"
            CASE 6: sfx "V70 O3 T255 MS L64 A"
        END SELECT
    ELSEIF dx = 1 THEN
        hits_right = hits_right + 1
        sfx "V50 O3 T180 MS L32 G"
    ELSEIF dx = -1 THEN
        hits_left = hits_left + 1
        sfx "V50 O3 T180 MS L32 F"
    ELSEIF dy = -1 THEN
        hits_top = hits_top + 1
        sfx "V50 O4 T180 MS L32 C"
    ELSE
        hits_bot = hits_bot + 1
        sfx "V50 O3 T180 MS L32 C"
    END IF
END SUB


SUB sfx_new_blocks
    SELECT CASE rand_int(1, 6)
        CASE 1: sfx "V70 O3 T180 MS L32 C,C#,D,D# O4 C,C#,D,D# O5 C,C#,D,D#"
        CASE 2: sfx "V70 O3 T180 MS L32 G,G#,A,A# O4 G,G#,A,A# O5 G,G#,A,A#"
        CASE 3: sfx "V70 O3 T180 MS L32 D,D#,E,E# O4 D,D#,E,E# O5 D,D#,E,E#"
        CASE 4: sfx "V70 O3 T180 MS L32 F,F#,G,G# O4 F,F#,G,G# O5 F,F#,G,G#"
        CASE 5: sfx "V70 O3 T180 MS L32 B,B#,C,C# O4 B,B#,C,C# O5 B,B#,C,C#"
        CASE 6: sfx "V70 O3 T255 MS L32 A,A#,C,C# O4 A,A#,C,C# O5 A,A#,C,C#"
    END SELECT
END SUB


'------------------------------------------------------------------------------
' DRAWING HELPERS
'------------------------------------------------------------------------------

SUB disc (cx AS INTEGER, cy AS INTEGER, r AS INTEGER, c AS _UNSIGNED LONG)
    ' Filled circle, one horizontal line per row.
    DIM AS INTEGER dy, half
    FOR dy = -r TO r
        half = INT(SQR(r * r - dy * dy) + 0.5)
        LINE (cx - half, cy + dy)-(cx + half, cy + dy), c
    NEXT dy
END SUB


SUB ring (cx AS INTEGER, cy AS INTEGER, r_out AS INTEGER, r_in AS INTEGER, c AS _UNSIGNED LONG)
    ' Hollow circle: each row is the outer span minus the inner span.
    DIM AS INTEGER dy, outer, inner
    FOR dy = -r_out TO r_out
        outer = INT(SQR(r_out * r_out - dy * dy) + 0.5)
        IF ABS(dy) < r_in THEN
            inner = INT(SQR(r_in * r_in - dy * dy) + 0.5)
            LINE (cx - outer, cy + dy)-(cx - inner, cy + dy), c
            LINE (cx + inner, cy + dy)-(cx + outer, cy + dy), c
        ELSE
            LINE (cx - outer, cy + dy)-(cx + outer, cy + dy), c
        END IF
    NEXT dy
END SUB


FUNCTION ega~& (i AS INTEGER)
    ' The 16 classic text mode colors.
    SELECT CASE i
        CASE 0: ega~& = _RGB32(0, 0, 0)
        CASE 1: ega~& = _RGB32(0, 0, 170)
        CASE 2: ega~& = _RGB32(0, 170, 0)
        CASE 3: ega~& = _RGB32(0, 170, 170)
        CASE 4: ega~& = _RGB32(170, 0, 0)
        CASE 5: ega~& = _RGB32(170, 0, 170)
        CASE 6: ega~& = _RGB32(170, 85, 0)
        CASE 7: ega~& = _RGB32(170, 170, 170)
        CASE 8: ega~& = _RGB32(85, 85, 85)
        CASE 9: ega~& = _RGB32(85, 85, 255)
        CASE 10: ega~& = _RGB32(85, 255, 85)
        CASE 11: ega~& = _RGB32(85, 255, 255)
        CASE 12: ega~& = _RGB32(255, 85, 85)
        CASE 13: ega~& = _RGB32(255, 85, 255)
        CASE 14: ega~& = _RGB32(255, 255, 85)
        CASE ELSE: ega~& = _RGB32(255, 255, 255)
    END SELECT
END FUNCTION


FUNCTION mix~& (a AS _UNSIGNED LONG, b AS _UNSIGNED LONG, t AS SINGLE)
    ' Blend color a toward color b by t (0 = all a, 1 = all b).
    mix~& = _RGB32(_RED32(a) + (_RED32(b) - _RED32(a)) * t, _
                   _GREEN32(a) + (_GREEN32(b) - _GREEN32(a)) * t, _
                   _BLUE32(a) + (_BLUE32(b) - _BLUE32(a)) * t)
END FUNCTION


'------------------------------------------------------------------------------
' HELPERS
'------------------------------------------------------------------------------

FUNCTION clampf! (v AS SINGLE, lo AS SINGLE, hi AS SINGLE)
    IF v < lo THEN
        clampf! = lo
    ELSEIF v > hi THEN
        clampf! = hi
    ELSE
        clampf! = v
    END IF
END FUNCTION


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
