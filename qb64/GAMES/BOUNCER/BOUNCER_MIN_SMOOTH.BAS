''
' BOUNCER_MIN_SMOOTH - BOUNCER_MIN, but the ball glides. ESC quits.
'
' It looks like text mode - a 640 x 400 world with an 8 x 16 "O" - but
' it's drawn at the monitor's real resolution. The game math happens in
' 640 x 400 with decimals, and `scale` turns that into real screen pixels,
' so on a 4K screen the ball moves in steps about 5x finer than a
' 640 x 400 pixel. That's the "subpixel" part.
'
OPTION _EXPLICIT

CONST W = 640      ' 80 columns x 8 pixels
CONST H = 400      ' 25 rows x 16 pixels
CONST BALL_W = 8   ' the "O" is one character cell
CONST BALL_H = 16
CONST FPS = 60     ' frames per second (how often we draw)
CONST SPEED = 120  ' pixels per SECOND (how fast the ball goes, whatever the FPS)

DIM AS SINGLE x, y   ' top-left of the ball, in pixels (decimals allowed)
DIM AS SINGLE dx, dy ' velocity in pixels per second
DIM AS DOUBLE now, last_time, dt ' dt = seconds since the last frame
DIM bounced AS INTEGER
DIM AS INTEGER draw_x, draw_y ' where the ball was last drawn (real screen pixels)
DIM AS SINGLE scale, ox, oy    ' 640 x 400 world -> real screen: size and offset
DIM AS INTEGER sw, sh          ' ball size on the real screen
DIM sprite AS LONG             ' the "O", drawn once

RANDOMIZE TIMER

x = 320: y = 200
dx = SPEED: dy = SPEED

SCREEN _NEWIMAGE(_DESKTOPWIDTH, _DESKTOPHEIGHT, 32) ' the monitor's real size
_FULLSCREEN
CLS ' once, to start solid black (never every frame - that's what flickered)

' Fit the 640 x 400 world on the screen as big as it goes, centered.
scale = _HEIGHT / H
IF _WIDTH / W < scale THEN scale = _WIDTH / W
ox = (_WIDTH - W * scale) / 2
oy = (_HEIGHT - H * scale) / 2
sw = CINT(BALL_W * scale)
sh = CINT(BALL_H * scale)

' Draw the "O" once into a tiny 8 x 16 image. Each frame it gets
' stretched up to sw x sh - without smoothing, so it stays chunky.
sprite = _NEWIMAGE(BALL_W, BALL_H, 32)
_DEST sprite
COLOR _RGB32(170, 170, 170), _RGB32(0, 0, 0) ' text mode gray on black
_PRINTSTRING (0, 0), "O"
_DEST _DISPLAY

last_time = TIMER(.001)

DO
    _LIMIT FPS ' many small steps a second instead of a few big ones

    ' How much real time passed since last frame? Frames are never exactly
    ' 1/60 s apart, so move by velocity * time, not a fixed amount.
    now = TIMER(.001)
    dt = now - last_time
    last_time = now
    IF dt < 0 THEN dt = dt + 86400 ' TIMER goes back to 0 at midnight
    IF dt > .1 THEN dt = .1        ' after a stall (window moved, etc.) don't leap

    x = x + dx * dt ' move: distance = speed * time
    y = y + dy * dt

    ' Bounce: if it went past a wall, mirror it back by the amount it
    ' overshot, and flip that direction. (Wall at 0: x = -x. Wall at
    ' the right: x = 2 * right - x.) So it bounces exactly at the wall.
    bounced = 0
    IF x < 0 THEN x = -x: dx = -dx: bounced = -1
    IF x > W - BALL_W THEN x = 2 * (W - BALL_W) - x: dx = -dx: bounced = -1
    IF y < 0 THEN y = -y: dy = -dy: bounced = -1
    IF y > H - BALL_H THEN y = 2 * (H - BALL_H) - y: dy = -dy: bounced = -1

    ' The randomness: half the bounces pick a new speed for each axis,
    ' which changes the angle. SGN keeps the direction (+1 or -1).
    IF bounced AND RND < .5 THEN
        dx = SGN(dx) * SPEED * (.5 + RND) ' half to 1.5 times SPEED
        dy = SGN(dy) * SPEED * (.5 + RND)
        SOUND 17000.0, 0.1, 0.5, 0, 1
    END IF
    IF bounced THEN
        SOUND 15000.0, 0.1, 0.5, 0, 1
    END IF

    ' erase only the old ball (not the whole screen), then draw the new one
    LINE (draw_x, draw_y)-(draw_x + sw - 1, draw_y + sh - 1), _RGB32(0, 0, 0), BF
    draw_x = CINT(ox + x * scale) ' world position -> real screen pixel
    draw_y = CINT(oy + y * scale)
    _PUTIMAGE (draw_x, draw_y)-(draw_x + sw - 1, draw_y + sh - 1), sprite
    _DISPLAY ' show the finished frame
    SOUND RESUME
LOOP UNTIL INKEY$ = CHR$(27)
