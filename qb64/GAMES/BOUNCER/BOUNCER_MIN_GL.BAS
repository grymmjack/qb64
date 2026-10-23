''
' BOUNCER_MIN_GL - BOUNCER_MIN_SMOOTH, drawn with OpenGL. ESC quits.
'
' Why OpenGL: QB64PE puts the picture on the monitor from its own display
' thread, once per screen refresh (it waits for the monitor - "vsync").
' Our main loop runs on its own clock (_LIMIT), which drifts against the
' monitor's, so now and then a frame gets shown twice or skipped. That's
' the hitch you can see.
'
' SUB _GL is called BY that display thread, right before each refresh.
' So if the ball moves inside SUB _GL, it moves exactly once per refresh,
' always by the same amount - perfectly even. OpenGL also draws the ball
' at fractional positions on the real screen (true subpixel placement).
'
OPTION _EXPLICIT

CONST W = 640      ' the world is 640 x 400, like 80 x 25 text mode
CONST H = 400
CONST BALL_W = 8   ' the "O" is one 8 x 16 character
CONST BALL_H = 16
CONST SPEED = 120  ' world pixels per second

' Shared with SUB _GL (it runs on the display thread)
DIM SHARED AS SINGLE x, y, dx, dy ' ball position and velocity (per second)
DIM SHARED AS LONG bounces, turns ' counted in SUB _GL, heard in the main loop
DIM SHARED AS DOUBLE last_time, frame_time, show_time
DIM SHARED AS LONG frames_seen

' TIMER only counts whole milliseconds - too rough on a 120 Hz screen
' (a frame is 8.3 ms; the Mac stuttered with TIMER). QB64PE has a precise
' clock inside itself (seconds, to the microsecond, the same on Windows,
' macOS and Linux). It isn't a BASIC keyword, so these lines let us call it.
DECLARE LIBRARY
    FUNCTION GLUTEmu_TimeGet# ()
END DECLARE
DIM SHARED AS SINGLE view_l, view_r, view_t, view_b ' what part of the world the window shows
DIM SHARED dot_x(1 TO BALL_W * BALL_H) AS INTEGER ' the lit pixels of the "O"
DIM SHARED dot_y(1 TO BALL_W * BALL_H) AS INTEGER
DIM SHARED dots AS LONG
DIM SHARED ready AS INTEGER

DIM AS LONG sprite, heard_bounces, heard_turns, px, py
DIM aspect AS SINGLE

RANDOMIZE TIMER
x = 320: y = 200
dx = SPEED: dy = SPEED

SCREEN _NEWIMAGE(W, H, 32)
_FULLSCREEN

' Our screen (all black) first, then OpenGL on top. Drawing our screen is
' what makes QB64PE size OpenGL's drawing area to the whole window - with
' only _GLRENDER, OpenGL drew into a 640 x 400 corner.
_DISPLAYORDER _SOFTWARE , _GLRENDER

' _FPS is a speed LIMIT for QB64PE's display thread, not a speed it
' runs at. The display also waits for the monitor to finish each refresh
' (vsync), so the slower of the two wins. The default limit, 60, fights
' a 60 Hz monitor (two clocks that never quite agree - now and then a
' refresh gets skipped) and caps a 120 Hz screen at half speed. 200 (the
' most QB64PE allows) is never the slower one, so the monitor alone sets
' the pace: 60 frames a second on a 60 Hz monitor, 120 on 120 Hz.
' It doesn't draw 200 frames a second and costs no extra CPU.
_FPS 200

' Print the "O" once into a tiny 8 x 16 image, then remember which of its
' pixels are lit. SUB _GL draws one small gray square per lit pixel.
' (It used to be a texture - a picture stretched over a rectangle - but
' on KDE that rectangle sometimes came out plain white. Plain squares
' have no picture to lose.)
sprite = _NEWIMAGE(BALL_W, BALL_H, 32)
_DEST sprite
COLOR _RGB32(170, 170, 170), _RGB32(0, 0, 0) ' text mode gray on black
_PRINTSTRING (0, 0), "O"
_DEST 0
_SOURCE sprite
FOR py = 0 TO BALL_H - 1
    FOR px = 0 TO BALL_W - 1
        IF POINT(px, py) <> _RGB32(0, 0, 0) THEN
            dots = dots + 1
            dot_x(dots) = px: dot_y(dots) = py
        END IF
    NEXT
NEXT
_SOURCE 0
_FREEIMAGE sprite

' Fit the 640 x 400 world in the middle of the screen, as big as it
' goes, by widening (or heightening) the view to the screen's shape.
' Black bars fill the rest, like real text mode in full screen.
aspect = _DESKTOPWIDTH / _DESKTOPHEIGHT
IF aspect > W / H THEN
    view_t = 0: view_b = H
    view_l = (W - H * aspect) / 2: view_r = W - view_l
ELSE
    view_l = 0: view_r = W
    view_t = (H - W / aspect) / 2: view_b = H - view_t
END IF

frame_time = 1 / 60 ' a first guess; SUB _GL measures the real one
ready = -1

' One _DISPLAY turns QB64PE's automatic display off. Our screen is just
' black and never changes, so it gets sent to the graphics card once,
' instead of over and over (which can stall the display thread).
_DISPLAY

' The main loop only handles keys and sound. The ball lives in SUB _GL.
' Before each SUB _GL, QB64PE pauses this loop at a safe spot (so the two
' never touch x and y at the same time) - and a loop that's asleep inside
' _LIMIT can't be paused until it wakes. _LIMIT 60 sleeps up to ~10 ms at
' a time, long enough to make SUB _GL late for the refresh. _LIMIT 500
' wakes every 2 ms, so SUB _GL never waits long. Each pass does almost
' nothing and then sleeps again: about 6% of ONE CPU core in testing.
DO
    _LIMIT 500
    IF bounces <> heard_bounces THEN
        heard_bounces = bounces
        SOUND 15000.0, 0.1, 0.5, 0, 1
    END IF
    IF turns <> heard_turns THEN
        heard_turns = turns
        SOUND 17000.0, 0.1, 0.5, 0, 1
    END IF
    SOUND RESUME
LOOP UNTIL INKEY$ = CHR$(27)
SYSTEM


SUB _GL
    DIM AS DOUBLE now, dt, stp, drift
    DIM ticks AS INTEGER
    IF NOT ready THEN EXIT SUB

    ' TIMING. The picture only changes when the monitor refreshes, so the
    ' ball should move the same amount every refresh. But SUB _GL isn't
    ' called at exactly even times (a few ms early or late), so moving by
    ' the measured time would look shaky. Instead:
    '  1. Learn how long one refresh is (frame_time): a running average of
    '     the time between calls. 1/60 s on 60 Hz, 1/120 s on 120 Hz.
    '  2. Move by whole refreshes: ticks = 1 normally, 2 if one got skipped.
    '  3. Keep that in step with the real clock: show_time is where the
    '     ball's clock is; if it drifts from the real time, close a tenth of
    '     the gap each frame - too gently to see, but it never falls behind.
    now = GLUTEmu_TimeGet#
    IF last_time = 0 THEN last_time = now: show_time = now
    dt = now - last_time
    last_time = now
    frames_seen = frames_seen + 1
    IF frames_seen < 60 THEN
        IF dt > 0 AND dt < .1 THEN frame_time = frame_time * .8 + dt * .2 ' learning fast
    ELSEIF dt > frame_time * .5 AND dt < frame_time * 1.5 THEN
        frame_time = frame_time * .95 + dt * .05 ' then following any change
    END IF
    ticks = CINT(dt / frame_time)
    IF ticks > 6 THEN ticks = 6 ' after a long stall don't leap across the screen
    stp = ticks * frame_time
    show_time = show_time + stp
    drift = now - show_time ' + = ball's clock is behind, - = ahead
    IF ABS(drift) > .25 THEN show_time = now: drift = 0 ' after a stall, just carry on from now
    stp = stp + drift * .1
    show_time = show_time + drift * .1
    IF stp > 0 THEN ball_move stp

    ' DRAWING. Clear, set the view to our 640 x 400 world (y going down,
    ' like the screen), and draw the "O" as 1 x 1 squares at x, y.
    _glClearColor 0, 0, 0, 1
    _glClear _GL_COLOR_BUFFER_BIT

    _glMatrixMode _GL_PROJECTION
    _glLoadIdentity
    _glOrtho view_l, view_r, view_b, view_t, -1, 1
    _glMatrixMode _GL_MODELVIEW
    _glLoadIdentity

    DIM i AS LONG
    DIM AS SINGLE qx, qy
    _glColor4f 170 / 255, 170 / 255, 170 / 255, 1 ' text mode gray
    _glBegin _GL_QUADS
    FOR i = 1 TO dots
        qx = x + dot_x(i): qy = y + dot_y(i)
        _glVertex2f qx, qy
        _glVertex2f qx + 1, qy
        _glVertex2f qx + 1, qy + 1
        _glVertex2f qx, qy + 1
    NEXT
    _glEnd
END SUB


SUB ball_move (t AS DOUBLE)
    ' Same math as BOUNCER_MIN_SMOOTH: distance = speed * time, then
    ' mirror back anything that went past a wall.
    DIM bounced AS INTEGER
    x = x + dx * t
    y = y + dy * t
    IF x < 0 THEN x = -x: dx = -dx: bounced = -1
    IF x > W - BALL_W THEN x = 2 * (W - BALL_W) - x: dx = -dx: bounced = -1
    IF y < 0 THEN y = -y: dy = -dy: bounced = -1
    IF y > H - BALL_H THEN y = 2 * (H - BALL_H) - y: dy = -dy: bounced = -1
    IF bounced THEN
        bounces = bounces + 1
        IF RND < .5 THEN ' half the bounces pick a new angle
            dx = SGN(dx) * SPEED * (.5 + RND)
            dy = SGN(dy) * SPEED * (.5 + RND)
            turns = turns + 1
        END IF
    END IF
END SUB
