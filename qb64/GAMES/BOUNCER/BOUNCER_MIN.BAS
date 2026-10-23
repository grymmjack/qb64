''
' BOUNCER_MIN - a ball bouncing around the screen. ESC quits.
'
' The text screen is a grid: columns 1 to 80 across (x), rows 1 to 25
' down (y). Each frame the ball moves one cell, and bounces off the edges.
'
OPTION _EXPLICIT

CONST COLS = 80 ' x goes 1 to COLS, left to right
CONST ROWS = 25 ' y goes 1 to ROWS, top to bottom

DIM AS INTEGER x, y   ' where the ball is
DIM AS INTEGER dx, dy ' how far it moves each frame: 1 = right/down, -1 = left/up
DIM AS INTEGER mx, my ' the move this frame (usually dx, dy)
DIM bounced AS INTEGER

RANDOMIZE TIMER ' a different random sequence every run

x = 40: y = 12
dx = 1: dy = 1

SCREEN 0
_FULLSCREEN
DO
    _LIMIT 30 ' frames per second

    LOCATE y, x: PRINT " "; ' erase the ball where it is now

    ' Look ahead: if the next step would leave the screen, reverse that
    ' direction first. A side wall only flips dx, the top/bottom only dy.
    bounced = 0
    IF x + dx < 1 OR x + dx > COLS THEN dx = -dx: bounced = -1
    IF y + dy < 1 OR y + dy > ROWS THEN dy = -dy: bounced = -1

    ' The randomness: after half the bounces, make this one step straight
    ' (only across, or only up/down) instead of diagonal. That one-cell
    ' kink puts the ball on a new path.
    mx = dx: my = dy
    IF bounced AND RND < .5 THEN
        IF RND < .5 THEN mx = 0 ELSE my = 0
        SOUND 17000.0, 0.1, 0.5, 0, 1
    END IF

    x = x + mx ' move
    y = y + my

    IF bounced THEN
      SOUND 15000.0, 0.1, 0.5, 0, 1
    END IF
    LOCATE y, x: PRINT "O"; ' draw it in the new spot
    _DISPLAY ' show the finished frame (erase + draw together, never half done)
    SOUND RESUME
LOOP UNTIL INKEY$ = CHR$(27)
