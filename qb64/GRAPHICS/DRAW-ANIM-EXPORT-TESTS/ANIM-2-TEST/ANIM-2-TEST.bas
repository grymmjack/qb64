' ANIM-2-TEST.bas - animation player
' Exported by DRAW 2.7.0 (https://github.com/grymmjack/DRAW) on 11-08-2026
' 8 frames of 32x32 at 15 fps, forward
' The frames are cut out of ANIM-2-TEST.png (keep it beside this program).
' The soundtrack is ANIM-2-TEST-sound.wav (keep it beside this program; without it, no sound).
' Keys: SPACE pause / play, LEFT / RIGHT step a frame, + / - speed, R restart, ESC quit
' Run with --frames DIR to write one loop as DIR/frame_0001.png ... + DIR/frames.txt
' (step, frame, ms on screen) and exit.
'
' How it works: each frame is a 32-bit image; with colour cycling an 8-bit
' overlay holds that frame's cycling pixels (index 0 clear) and its palette
' entries are rotated with _PALETTECOLOR. A frame is up for hold / fps s.
' Compile: qb64pe -x ANIM-2-TEST.bas

$SCREENHIDE
OPTION _EXPLICIT
OPTION _EXPLICITARRAY
CONST CRNG_UNIT = 16384

DIM blob AS STRING, b64 AS STRING, chunk AS STRING
RESTORE anim_data
DO
    READ chunk
    IF chunk = "*" THEN EXIT DO
    b64 = b64 + chunk
LOOP
blob = _INFLATE$(_BASE64DECODE$(b64))
IF LEFT$(blob, 4) <> "DANM" THEN _SCREENSHOW: PRINT "Bad animation data": END

DIM SHARED fw AS INTEGER, fh AS INTEGER, nFr AS INTEGER, fps AS INTEGER, loopMode AS INTEGER, nOrd AS INTEGER
DIM SHARED nCol AS INTEGER, nRng AS INTEGER
DIM p AS LONG, i AS LONG, j AS INTEGER, rate AS LONG, m AS _MEM, px AS STRING
p = 7 ' after magic + version
fw = CVI(MID$(blob, p, 2)): fh = CVI(MID$(blob, p + 2, 2)): nFr = CVI(MID$(blob, p + 4, 2))
fps = CVI(MID$(blob, p + 6, 2)): loopMode = CVI(MID$(blob, p + 8, 2)): nOrd = CVI(MID$(blob, p + 10, 2)): p = p + 12
DIM SHARED ord(1 TO nOrd) AS INTEGER, hold(1 TO nFr) AS INTEGER ' loop mode 0 forward, 1 reverse, 2 ping-pong, 3 once
FOR i = 1 TO nOrd: ord(i) = CVI(MID$(blob, p, 2)): p = p + 2: NEXT
FOR i = 1 TO nFr: hold(i) = CVI(MID$(blob, p, 2)): p = p + 2: NEXT
nCol = CVI(MID$(blob, p, 2)): p = p + 2
DIM SHARED pal(0 TO 255) AS _UNSIGNED LONG
FOR i = 0 TO nCol - 1: pal(i) = _CV(_UNSIGNED LONG, MID$(blob, p, 4)): p = p + 4: NEXT
nRng = CVI(MID$(blob, p, 2)): p = p + 2
DIM SHARED rLo(1 TO 16) AS INTEGER, rHi(1 TO 16) AS INTEGER, rOvl(1 TO 16) AS INTEGER, rShift(1 TO 16) AS INTEGER
DIM SHARED rSps(1 TO 16) AS SINGLE, rMode(1 TO 16) AS INTEGER, rOn(1 TO 16) AS INTEGER, rPhase0(1 TO 16) AS DOUBLE
FOR i = 1 TO nRng
    rLo(i) = CVI(MID$(blob, p, 2)): rHi(i) = CVI(MID$(blob, p + 2, 2)): rOvl(i) = CVI(MID$(blob, p + 4, 2))
    rate = CVL(MID$(blob, p + 6, 4)): rSps(i) = rate * 60 / CRNG_UNIT ' steps per second
    rMode(i) = CVI(MID$(blob, p + 10, 2)): rOn(i) = CVI(MID$(blob, p + 12, 2)): rPhase0(i) = CVL(MID$(blob, p + 14, 4))
    p = p + 18
NEXT

' --- the frames: a 32-bit image each, and a cycling overlay with ranges ---
DIM SHARED art(1 TO nFr) AS LONG, ovl(1 TO nFr) AS LONG, frame AS LONG
DIM sheet AS LONG, rx AS LONG, ry AS LONG
sheet = _LOADIMAGE("ANIM-2-TEST.png", 32)
IF sheet >= -1 THEN ' not in the current folder: beside the program
    px = COMMAND$(0): rx = _INSTRREV(px, "/"): ry = _INSTRREV(px, CHR$(92)): IF ry > rx THEN rx = ry
    IF rx > 0 THEN sheet = _LOADIMAGE(LEFT$(px, rx) + "ANIM-2-TEST.png", 32)
END IF
IF sheet >= -1 THEN _SCREENSHOW: PRINT "Cannot load ANIM-2-TEST.png - keep it beside this program": END
RESTORE frame_rects
FOR i = 1 TO nFr
    art(i) = _NEWIMAGE(fw, fh, 32)
    READ rx, ry
    _DONTBLEND art(i): _PUTIMAGE (0, 0), sheet, art(i), (rx, ry)-(rx + fw - 1, ry + fh - 1): _BLEND art(i)
    IF nRng > 0 THEN
        ovl(i) = _NEWIMAGE(fw, fh, 256)
        px = MID$(blob, p, fw * fh): p = p + fw * fh
        m = _MEMIMAGE(ovl(i)): _MEMPUT m, m.OFFSET, px: _MEMFREE m
        _CLEARCOLOR 0, ovl(i)
    END IF
NEXT
_FREEIMAGE sheet
frame = _NEWIMAGE(fw, fh, 32)

' --- the soundtrack: frame f starts at the earlier frames' time (holds / fps) ---
DIM SHARED snd AS LONG, sndLen AS DOUBLE, sndStop AS DOUBLE, sndF AS INTEGER
CONST SND_OFS = 0 ' s into the sound where frame 1 starts
DIM sp AS STRING, sx AS LONG
snd = _SNDOPEN("ANIM-2-TEST-sound.wav")
IF snd < 1 THEN ' not in the current folder: beside the program
    sp = COMMAND$(0): sx = _INSTRREV(sp, "/"): IF _INSTRREV(sp, CHR$(92)) > sx THEN sx = _INSTRREV(sp, CHR$(92))
    IF sx > 0 THEN snd = _SNDOPEN(LEFT$(sp, sx) + "ANIM-2-TEST-sound.wav")
END IF
IF snd > 0 THEN sndLen = _SNDLEN(snd)

' --- --frames DIR: one loop to PNGs, then exit ---
DIM k AS INTEGER, ticks AS LONG, ff AS INTEGER, outDir AS STRING
IF LCASE$(COMMAND$(1)) = "--frames" THEN
    outDir = COMMAND$(2): IF outDir = "" THEN outDir = "."
    ff = FREEFILE: OPEN outDir + "/frames.txt" FOR OUTPUT AS #ff
    FOR k = 1 TO nOrd
        j = shifts_at(ticks / fps)
        compose ord(k)
        _SAVEIMAGE outDir + "/frame_" + RIGHT$("000" + LTRIM$(STR$(k)), 4) + ".png", frame
        PRINT #ff, LTRIM$(STR$(k)); " "; LTRIM$(STR$(ord(k))); " "; LTRIM$(STR$(INT(1000 * hold(ord(k)) / fps + 0.5)))
        ticks = ticks + hold(ord(k))
    NEXT
    CLOSE #ff
    OPEN outDir + "/sound.txt" FOR OUTPUT AS #ff ' the soundtrack, then per step: step, frame, its time (ms)
    PRINT #ff, "ANIM-2-TEST-sound.wav"; " "; LTRIM$(STR$(snd > 0)); " "; LTRIM$(STR$(INT(sndLen * 1000 + 0.5)))
    FOR k = 1 TO nOrd: PRINT #ff, LTRIM$(STR$(k)); " "; LTRIM$(STR$(ord(k))); " "; LTRIM$(STR$(INT(snd_time(ord(k)) * 1000 + 0.5))): NEXT
    CLOSE #ff
    SYSTEM
END IF

' --- window: the largest whole-number zoom that fits the desktop ---
DIM zoom AS INTEGER: zoom = 1
DO WHILE fw * (zoom + 1) <= _DESKTOPWIDTH * 0.9 AND fh * (zoom + 1) <= _DESKTOPHEIGHT * 0.85
    zoom = zoom + 1
LOOP
SCREEN _NEWIMAGE(fw * zoom, fh * zoom, 32)
_SCREENSHOW
_TITLE "ANIM-2-TEST.bas (SPACE pause, LEFT/RIGHT step, +/- speed, ESC quit)"

' --- main loop: each frame up for its hold, the cycles on their own clock ---
DIM lastT AS DOUBLE, nowT AS DOUBLE, dt AS DOUBLE, speed AS SINGLE, acc AS DOUBLE, tCyc AS DOUBLE
DIM paused AS INTEGER, ended AS INTEGER, changed AS INTEGER, kh AS LONG
speed = 1: k = 1: lastT = TIMER(.001): changed = -1
DO
    nowT = TIMER(.001): dt = nowT - lastT: lastT = nowT
    IF dt < 0 OR dt > 1 THEN dt = 0 ' midnight wrap / stall
    IF paused = 0 THEN
        tCyc = tCyc + dt * speed
        IF ended = 0 THEN acc = acc + dt * speed * fps
        DO WHILE ended = 0 AND acc >= hold(ord(k))
            acc = acc - hold(ord(k)): changed = -1
            IF k < nOrd THEN
                k = k + 1
            ELSEIF loopMode = 3 THEN
                ended = -1: acc = 0 ' play once: stay on the last frame
            ELSE
                k = 1
            END IF
        LOOP
    END IF
    IF shifts_at(tCyc) THEN changed = -1
    snd_follow ord(k), paused = 0 AND ended = 0 AND ABS(speed - 1) < .01, paused <> 0 ' only at 1x
    IF changed THEN
        compose ord(k)
        CLS , _RGB32(0, 0, 0)
        _PUTIMAGE , frame, 0
        _DISPLAY
        changed = 0
    END IF
    kh = _KEYHIT
    SELECT CASE kh
        CASE 27: SYSTEM
        CASE 32: paused = NOT paused
        CASE 19200: k = k - 1: IF k < 1 THEN k = nOrd ' LEFT
        CASE 19712: k = k + 1: IF k > nOrd THEN k = 1 ' RIGHT
        CASE 43, 61: IF speed < 8 THEN speed = speed * 1.25
        CASE 45, 95: IF speed > 0.1 THEN speed = speed / 1.25
        CASE 82, 114: k = 1: acc = 0: tCyc = 0: ended = 0
    END SELECT
    IF kh = 19200 OR kh = 19712 OR kh = 82 OR kh = 114 THEN acc = 0: ended = 0: changed = -1
    IF kh = 32 OR kh = 43 OR kh = 61 OR kh = 45 OR kh = 95 OR kh = 82 OR kh = 114 THEN sndF = 0 ' pause / speed / restart: the sound follows again
    _LIMIT 120
LOOP

' --- where each frame is in ANIM-2-TEST.png (x, y) ---
frame_rects:
DATA 0,0
DATA 32,0
DATA 64,0
DATA 0,32
DATA 32,32
DATA 64,32
DATA 0,64
DATA 32,64
' --- frames, timing, palette, cycle ranges: deflate + base64 ---
anim_data:
DATA "eNpVk1dM0AcYxP/M4sDijDsoSgRHEZC4MKJIRYGIq06iKEQBreCoOw407LBlhx122GGHHXbZYZcddtlh+iv61u++3OXu5Z5OU0NP"
DATA "V0SQXYKU8KsgLLGIICqICeKChCAp/PLT/x8/XkBERARRUVHExMQQFxdHQkICSUlJpKSkWLZsGcuXL2fFihWsXLkSaWlpVq1ahYyM"
DATA "DKtXr2bNmjWsXbuWdevWsX79ejZs2MDGjRvZtGkTmzdvZsuWLWzdupVt27axfft2ZGVl2bFjBzt37kROTo5du3axe/du5OXl2bNn"
DATA "DwoKCigqKrJ371727dvH/v37OXDgAEpKShw8eBBlZWVUVFRQVVXl0KFDqKmpcfjwYY4cOcLRo0c5duwYx48fR11dnRMnTnDy5Ek0"
DATA "NDQ4deoUp0+fRlNTkzNnzqClpcXZs2fR1tbm3LlznD9/Hh0dHXR1ddHT0+PChQvo6+tz8eJFLl26xOXLl7ly5QpXr17l2rVrXL9+"
DATA "nRs3bnDz5k1u3brF7du3MTAw4M6dO9y9exdDQ0Pu3bvH/fv3MTIywtjYmAcPHvDw4UNMTEwwNTXFzMyMR48e8fjxY548eYK5uTkW"
DATA "FhY8ffqUZ8+e8fz5c168eMHLly959eoVr1+/5s2bN7x9+5Z3797x/v17Pnz4wMePH/n06ROfP3/G0tKSL1++8PXrV6ysrLC2tsbG"
DATA "xgZbW1vs7Oywt7fHwcEBR0dHnJyccHZ2xsXFBVdXV9zc3HB3d8fDwwNPT0+8vLzw9vbGx8cHX19f/Pz88Pf3JyAggMDAQIKCgggO"
DATA "DiYkJITQ0FDCwsIIDw8nIiKCyMhIoqKiiI6OJiYmhtjYWOLi4oiPjychIYHExESSkpJITk4mJSWF1NRU0tLSSE9PJyMjg8zMTLKy"
DATA "ssjOziYnJ4fc3Fzy8vLIz8+noKCAwsJCioqKKC4upqSkhNLSUsrKyigvL6eiooLKykqqqqqorq6mpqaG2tpa6urqqK+vp6GhgcbG"
DATA "RpqammhubqalpYXW1lba2tpob2+no6ODzs5Ourq66O7upqenh97eXvr6+ujv72dgYIDBwUGGhoYYHh5mZGSE0dFRxsbGGB8fZ2Ji"
DATA "gsnJSaamppienmZmZobZ2Vnm5uaYn59nYWGBxcVFfpy0pICxkoCRssD8N+FnJioiiqasBEZqEks7kmfMRAFhURUVOXUM07UIUPyd"
DATA "P3S0+VvfgO9Kxvxpbkbvb3/h+c0dR/96UjMakDHtR2x8jH8sxxEXm8Kidop/PaaZHZxBWOoXhEUEj+9L+h/6O3rK"
DATA *

' The cycle ranges' shifts at t s; TRUE when one changed (palette entries set).
FUNCTION shifts_at% (t AS DOUBLE)
    DIM i AS INTEGER, n AS INTEGER, s AS INTEGER, k AS LONG
    FOR i = 1 TO nRng
        n = rHi(i) - rLo(i) + 1
        IF rOn(i) <> 0 THEN k = INT(rPhase0(i) + t * rSps(i)) ELSE k = INT(rPhase0(i))
        SELECT CASE rMode(i)
            CASE 1 ' reverse
                s = (n - (k MOD n)) MOD n
            CASE 2 ' ping-pong: 0, 1 .. n-1 .. 1, 0
                IF n > 1 THEN s = k MOD (2 * (n - 1)) ELSE s = 0
                IF s > n - 1 THEN s = 2 * (n - 1) - s
            CASE ELSE ' forward
                s = k MOD n
        END SELECT
        IF s <> rShift(i) OR t = 0 THEN rShift(i) = s: shifts_at% = -1
    NEXT
END FUNCTION

' Frame f into the image "frame": its pixels, then its cycling pixels.
SUB compose (f AS INTEGER)
    DIM i AS INTEGER, j AS INTEGER, n AS INTEGER, d AS LONG
    d = _DEST: _DEST frame
    _DONTBLEND frame: CLS , _RGBA32(0, 0, 0, 0): _PUTIMAGE , art(f), frame: _BLEND frame
    _DEST d
    IF nRng = 0 THEN EXIT SUB
    FOR i = 1 TO nRng
        n = rHi(i) - rLo(i) + 1
        FOR j = 0 TO n - 1 ' overlay colour j shows palette colour (j - shift) of the range
            _PALETTECOLOR rOvl(i) + j, pal(rLo(i) + ((j - rShift(i)) MOD n + n) MOD n), ovl(f)
        NEXT
    NEXT
    _PUTIMAGE , ovl(f), frame
END SUB

' Seconds into the soundtrack where frame f starts.
FUNCTION snd_time# (f AS INTEGER)
    DIM i AS INTEGER, t AS DOUBLE
    FOR i = 1 TO f - 1: t = t + hold(i) / fps: NEXT
    snd_time# = t + SND_OFS
END FUNCTION

' Play the soundtrack from t s, until stopAt (TIMER; 0 = to the end).
SUB snd_at (t AS DOUBLE, stopAt AS DOUBLE)
    IF snd < 1 THEN EXIT SUB
    _SNDSTOP snd: sndStop = 0
    IF t < 0 OR t >= sndLen THEN EXIT SUB
    _SNDSETPOS snd, t: _SNDPLAY snd: sndStop = stopAt
END SUB

' Keep the soundtrack with frame f: playing, the next frame carries on
' unless it has drifted, any other frame starts it at that frame's time;
' paused, a new frame plays just its own slice; else it is quiet.
SUB snd_follow (f AS INTEGER, playing AS INTEGER, scrub AS INTEGER)
    IF snd < 1 THEN EXIT SUB
    IF sndStop > 0 AND TIMER(.001) >= sndStop THEN _SNDSTOP snd: sndStop = 0
    IF f = sndF THEN
        IF playing = 0 AND sndStop = 0 AND _SNDPLAYING(snd) THEN _SNDSTOP snd
        EXIT SUB
    END IF
    IF playing THEN
        IF f = sndF + 1 AND sndF > 0 AND _SNDPLAYING(snd) AND sndStop = 0 THEN
            IF ABS(_SNDGETPOS(snd) - snd_time(f)) > 0.1 + 1 / fps THEN snd_at snd_time(f), 0
        ELSE
            snd_at snd_time(f), 0
        END IF
    ELSEIF scrub AND sndF > 0 THEN
        snd_at snd_time(f), TIMER(.001) + _MAX(hold(f) / fps, 0.06)
    ELSE
        _SNDSTOP snd: sndStop = 0
    END IF
    sndF = f
END SUB
